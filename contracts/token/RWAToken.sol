// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/token/ERC20/extensions/ERC20Burnable.sol";
import "@openzeppelin/contracts/access/AccessControl.sol";
import "@openzeppelin/contracts/utils/Pausable.sol";
import "../core/FTHEnforcer.sol";

/**
 * @title RWAToken
 * @notice ERC20 token representing fractional ownership in real estate
 * @dev All operations gated by FTH enforcement
 */
contract RWAToken is ERC20, ERC20Burnable, AccessControl, Pausable {

    // ============ Roles ============
    bytes32 public constant MINTER_ROLE = keccak256("MINTER_ROLE");
    bytes32 public constant COMPLIANCE_ROLE = keccak256("COMPLIANCE_ROLE");

    // ============ State ============
    FTHEnforcer public fthEnforcer;
    bytes32 public propertyId;
    
    // Investor tracking for compliance
    mapping(address => bool) public isAccreditedInvestor;
    mapping(address => uint256) public firstPurchaseTime;
    mapping(address => string) public investorJurisdiction;
    
    // Transfer whitelist
    mapping(address => bool) public isWhitelisted;
    
    // Reg D holding period (365 days)
    uint256 public constant HOLDING_PERIOD = 365 days;
    
    // Maximum investors for 506(b)
    uint256 public constant MAX_NON_ACCREDITED = 35;
    uint256 public nonAccreditedCount;

    // ============ Events ============
    event InvestorWhitelisted(address indexed investor, string jurisdiction);
    event InvestorAccredited(address indexed investor, bool status);
    event TransferBlocked(address indexed from, address indexed to, string reason);

    // ============ Constructor ============
    constructor(
        string memory name,
        string memory symbol,
        bytes32 _propertyId,
        address _fthEnforcer
    ) ERC20(name, symbol) {
        propertyId = _propertyId;
        fthEnforcer = FTHEnforcer(_fthEnforcer);
        
        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
        _grantRole(MINTER_ROLE, msg.sender);
        _grantRole(COMPLIANCE_ROLE, msg.sender);
    }

    // ============ Minting ============

    /**
     * @notice Mint tokens - requires FTH approval
     */
    function mint(address to, uint256 amount) external onlyRole(MINTER_ROLE) whenNotPaused {
        // Check FTH enforcement
        (bool allowed, string memory reason) = fthEnforcer.canMint(propertyId, amount, msg.sender);
        require(allowed, reason);
        
        // Check investor compliance
        require(isWhitelisted[to], "Recipient not whitelisted");
        
        // Record mint with FTH
        fthEnforcer.recordMint(propertyId, amount, msg.sender);
        
        // Record first purchase time
        if (firstPurchaseTime[to] == 0) {
            firstPurchaseTime[to] = block.timestamp;
        }
        
        _mint(to, amount);
    }

    // ============ Transfer Override ============

    /**
     * @notice Override _update to enforce FTH rules (OpenZeppelin v5)
     */
    function _update(
        address from,
        address to,
        uint256 amount
    ) internal virtual override(ERC20) whenNotPaused {
        // Skip checks for minting/burning
        if (from != address(0) && to != address(0)) {
            // Check 1: FTH enforcement
            (bool fthAllowed, string memory fthReason) = fthEnforcer.canTransfer(propertyId, from, to, amount);
            if (!fthAllowed) {
                emit TransferBlocked(from, to, fthReason);
                revert(fthReason);
            }

            // Check 2: Recipient whitelisted
            require(isWhitelisted[to], "Recipient not whitelisted");

            // Check 3: Holding period (Reg D)
            if (firstPurchaseTime[from] > 0) {
                require(
                    block.timestamp >= firstPurchaseTime[from] + HOLDING_PERIOD,
                    "Holding period not complete"
                );
            }

            // Check 4: Jurisdiction compatibility
            // In production, would check sender/receiver jurisdiction rules

            // Record first purchase for recipient
            if (firstPurchaseTime[to] == 0) {
                firstPurchaseTime[to] = block.timestamp;
            }
        }
        
        super._update(from, to, amount);
    }

    // ============ Compliance Functions ============

    /**
     * @notice Whitelist an investor (KYC/AML verified)
     */
    function whitelistInvestor(
        address investor,
        string calldata jurisdiction,
        bool accredited
    ) external onlyRole(COMPLIANCE_ROLE) {
        isWhitelisted[investor] = true;
        investorJurisdiction[investor] = jurisdiction;
        
        if (accredited) {
            isAccreditedInvestor[investor] = true;
            emit InvestorAccredited(investor, true);
        } else {
            require(nonAccreditedCount < MAX_NON_ACCREDITED, "Max non-accredited reached");
            nonAccreditedCount++;
        }
        
        emit InvestorWhitelisted(investor, jurisdiction);
    }

    /**
     * @notice Remove investor from whitelist
     */
    function removeFromWhitelist(address investor) external onlyRole(COMPLIANCE_ROLE) {
        isWhitelisted[investor] = false;
        
        if (!isAccreditedInvestor[investor]) {
            nonAccreditedCount--;
        }
    }

    /**
     * @notice Update accreditation status
     */
    function setAccreditedStatus(address investor, bool status) external onlyRole(COMPLIANCE_ROLE) {
        bool wasAccredited = isAccreditedInvestor[investor];
        isAccreditedInvestor[investor] = status;
        
        if (wasAccredited && !status) {
            require(nonAccreditedCount < MAX_NON_ACCREDITED, "Max non-accredited reached");
            nonAccreditedCount++;
        } else if (!wasAccredited && status) {
            nonAccreditedCount--;
        }
        
        emit InvestorAccredited(investor, status);
    }

    // ============ View Functions ============

    /**
     * @notice Check if transfer would be allowed
     */
    function canTransfer(address from, address to, uint256 amount) 
        external 
        view 
        returns (bool, string memory) 
    {
        if (!isWhitelisted[to]) {
            return (false, "Recipient not whitelisted");
        }

        if (firstPurchaseTime[from] > 0 && 
            block.timestamp < firstPurchaseTime[from] + HOLDING_PERIOD) {
            return (false, "Holding period not complete");
        }

        return fthEnforcer.canTransfer(propertyId, from, to, amount);
    }

    /**
     * @notice Get time remaining in holding period
     */
    function holdingPeriodRemaining(address investor) external view returns (uint256) {
        if (firstPurchaseTime[investor] == 0) {
            return 0;
        }
        
        uint256 unlockTime = firstPurchaseTime[investor] + HOLDING_PERIOD;
        if (block.timestamp >= unlockTime) {
            return 0;
        }
        
        return unlockTime - block.timestamp;
    }

    // ============ Admin Functions ============

    function pause() external onlyRole(DEFAULT_ADMIN_ROLE) {
        _pause();
    }

    function unpause() external onlyRole(DEFAULT_ADMIN_ROLE) {
        _unpause();
    }

    function updateFTHEnforcer(address newEnforcer) external onlyRole(DEFAULT_ADMIN_ROLE) {
        fthEnforcer = FTHEnforcer(newEnforcer);
    }
}
