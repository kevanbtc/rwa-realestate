// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/access/AccessControl.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "../core/TruthEngine.sol";
import "../core/TEVCalculator.sol";
import "../core/FTHEnforcer.sol";
import "../token/RWAToken.sol";

/**
 * @title RedemptionManager
 * @notice Handles investor exits and token redemptions
 * @dev Supports both voluntary exits and forced liquidations
 */
contract RedemptionManager is AccessControl, ReentrancyGuard {

    // ============ Roles ============
    bytes32 public constant REDEMPTION_ADMIN = keccak256("REDEMPTION_ADMIN");

    // ============ Enums ============
    enum RedemptionType { VOLUNTARY, FORCED, MATURITY }
    enum RedemptionStatus { PENDING, APPROVED, COMPLETED, CANCELLED }

    // ============ Structs ============
    struct RedemptionRequest {
        uint256 id;
        bytes32 propertyId;
        address holder;
        uint256 tokenAmount;
        uint256 requestedValue;      // Based on TEV at request time
        uint256 approvedValue;       // Final approved amount
        RedemptionType redemptionType;
        RedemptionStatus status;
        uint256 requestTimestamp;
        uint256 processedTimestamp;
        string notes;
    }

    struct RedemptionWindow {
        uint256 startTime;
        uint256 endTime;
        uint256 maxRedemptionPercent; // Max % of supply redeemable (basis points)
        uint256 totalRedeemed;
        bool active;
    }

    // ============ State ============
    TruthEngine public truthEngine;
    TEVCalculator public tevCalculator;
    FTHEnforcer public fthEnforcer;
    
    mapping(bytes32 => RWAToken) public propertyTokens;
    mapping(bytes32 => RedemptionWindow) public redemptionWindows;
    
    uint256 public requestCount;
    mapping(uint256 => RedemptionRequest) public requests;
    mapping(address => uint256[]) public userRequests;
    
    // Queue for processing
    uint256[] public pendingQueue;
    
    // Cooldown between redemptions for same user
    uint256 public redemptionCooldown = 90 days;
    mapping(address => uint256) public lastRedemption;

    // ============ Events ============
    event RedemptionRequested(uint256 indexed requestId, bytes32 indexed propertyId, address holder, uint256 amount);
    event RedemptionApproved(uint256 indexed requestId, uint256 approvedValue);
    event RedemptionCompleted(uint256 indexed requestId, uint256 paidAmount);
    event RedemptionCancelled(uint256 indexed requestId, string reason);
    event RedemptionWindowOpened(bytes32 indexed propertyId, uint256 startTime, uint256 endTime);
    event RedemptionWindowClosed(bytes32 indexed propertyId);

    // ============ Constructor ============
    constructor(
        address _truthEngine,
        address _tevCalculator,
        address _fthEnforcer
    ) {
        truthEngine = TruthEngine(_truthEngine);
        tevCalculator = TEVCalculator(_tevCalculator);
        fthEnforcer = FTHEnforcer(_fthEnforcer);
        
        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
        _grantRole(REDEMPTION_ADMIN, msg.sender);
    }

    // ============ Redemption Functions ============

    /**
     * @notice Request voluntary redemption
     */
    function requestRedemption(
        bytes32 propertyId,
        uint256 tokenAmount
    ) external nonReentrant returns (uint256) {
        require(tokenAmount > 0, "Amount must be positive");
        
        RWAToken token = propertyTokens[propertyId];
        require(address(token) != address(0), "Property not registered");
        require(token.balanceOf(msg.sender) >= tokenAmount, "Insufficient balance");
        
        // Check redemption window
        RedemptionWindow storage window = redemptionWindows[propertyId];
        if (window.active) {
            require(block.timestamp >= window.startTime, "Window not open");
            require(block.timestamp <= window.endTime, "Window closed");
        }
        
        // Check cooldown
        require(
            block.timestamp >= lastRedemption[msg.sender] + redemptionCooldown,
            "Cooldown not complete"
        );
        
        // Calculate value based on current TEV
        uint256 tev = tevCalculator.getTEV(propertyId);
        uint256 totalSupply = token.totalSupply();
        uint256 requestedValue = (tev * tokenAmount) / totalSupply;
        
        uint256 requestId = requestCount++;
        requests[requestId] = RedemptionRequest({
            id: requestId,
            propertyId: propertyId,
            holder: msg.sender,
            tokenAmount: tokenAmount,
            requestedValue: requestedValue,
            approvedValue: 0,
            redemptionType: RedemptionType.VOLUNTARY,
            status: RedemptionStatus.PENDING,
            requestTimestamp: block.timestamp,
            processedTimestamp: 0,
            notes: ""
        });
        
        userRequests[msg.sender].push(requestId);
        pendingQueue.push(requestId);
        
        emit RedemptionRequested(requestId, propertyId, msg.sender, tokenAmount);
        return requestId;
    }

    /**
     * @notice Approve redemption request
     */
    function approveRedemption(
        uint256 requestId,
        uint256 approvedValue,
        string calldata notes
    ) external onlyRole(REDEMPTION_ADMIN) {
        RedemptionRequest storage request = requests[requestId];
        require(request.status == RedemptionStatus.PENDING, "Not pending");
        
        request.approvedValue = approvedValue;
        request.status = RedemptionStatus.APPROVED;
        request.notes = notes;
        
        emit RedemptionApproved(requestId, approvedValue);
    }

    /**
     * @notice Complete redemption (burn tokens, send funds)
     */
    function completeRedemption(uint256 requestId) external payable nonReentrant onlyRole(REDEMPTION_ADMIN) {
        RedemptionRequest storage request = requests[requestId];
        require(request.status == RedemptionStatus.APPROVED, "Not approved");
        require(msg.value >= request.approvedValue, "Insufficient funds");
        
        RWAToken token = propertyTokens[request.propertyId];
        
        // Transfer tokens from holder and burn
        token.transferFrom(request.holder, address(this), request.tokenAmount);
        token.burn(request.tokenAmount);
        
        // Send funds to holder
        (bool success, ) = request.holder.call{value: request.approvedValue}("");
        require(success, "Transfer failed");
        
        // Update state
        request.status = RedemptionStatus.COMPLETED;
        request.processedTimestamp = block.timestamp;
        lastRedemption[request.holder] = block.timestamp;
        
        // Update window tracking
        RedemptionWindow storage window = redemptionWindows[request.propertyId];
        if (window.active) {
            window.totalRedeemed += request.tokenAmount;
        }
        
        emit RedemptionCompleted(requestId, request.approvedValue);
        
        // Refund excess
        if (msg.value > request.approvedValue) {
            (bool refundSuccess, ) = msg.sender.call{value: msg.value - request.approvedValue}("");
            require(refundSuccess, "Refund failed");
        }
    }

    /**
     * @notice Cancel redemption request
     */
    function cancelRedemption(uint256 requestId, string calldata reason) external {
        RedemptionRequest storage request = requests[requestId];
        require(
            request.holder == msg.sender || hasRole(REDEMPTION_ADMIN, msg.sender),
            "Not authorized"
        );
        require(request.status == RedemptionStatus.PENDING, "Cannot cancel");
        
        request.status = RedemptionStatus.CANCELLED;
        request.notes = reason;
        
        emit RedemptionCancelled(requestId, reason);
    }

    // ============ Window Management ============

    /**
     * @notice Open redemption window for a property
     */
    function openRedemptionWindow(
        bytes32 propertyId,
        uint256 duration,
        uint256 maxRedemptionPercent
    ) external onlyRole(REDEMPTION_ADMIN) {
        require(maxRedemptionPercent <= 10000, "Max 100%");
        
        redemptionWindows[propertyId] = RedemptionWindow({
            startTime: block.timestamp,
            endTime: block.timestamp + duration,
            maxRedemptionPercent: maxRedemptionPercent,
            totalRedeemed: 0,
            active: true
        });
        
        emit RedemptionWindowOpened(propertyId, block.timestamp, block.timestamp + duration);
    }

    /**
     * @notice Close redemption window
     */
    function closeRedemptionWindow(bytes32 propertyId) external onlyRole(REDEMPTION_ADMIN) {
        redemptionWindows[propertyId].active = false;
        emit RedemptionWindowClosed(propertyId);
    }

    // ============ Admin Functions ============

    /**
     * @notice Register property token
     */
    function registerPropertyToken(bytes32 propertyId, address tokenAddress) external onlyRole(DEFAULT_ADMIN_ROLE) {
        propertyTokens[propertyId] = RWAToken(tokenAddress);
    }

    /**
     * @notice Update redemption cooldown
     */
    function setRedemptionCooldown(uint256 _cooldown) external onlyRole(DEFAULT_ADMIN_ROLE) {
        redemptionCooldown = _cooldown;
    }

    // ============ View Functions ============

    /**
     * @notice Get user's redemption requests
     */
    function getUserRequests(address user) external view returns (uint256[] memory) {
        return userRequests[user];
    }

    /**
     * @notice Get redemption request details
     */
    function getRequest(uint256 requestId) external view returns (RedemptionRequest memory) {
        return requests[requestId];
    }

    /**
     * @notice Check if redemption window is open
     */
    function isWindowOpen(bytes32 propertyId) external view returns (bool) {
        RedemptionWindow storage window = redemptionWindows[propertyId];
        return window.active && 
               block.timestamp >= window.startTime && 
               block.timestamp <= window.endTime;
    }

    /**
     * @notice Get pending queue length
     */
    function getPendingCount() external view returns (uint256) {
        return pendingQueue.length;
    }

    receive() external payable {}
}
