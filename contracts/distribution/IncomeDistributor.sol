// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/access/AccessControl.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "../token/RWAToken.sol";

/**
 * @title IncomeDistributor
 * @notice Distributes rental income and other proceeds to token holders
 * @dev Pro-rata distribution based on token holdings at snapshot
 */
contract IncomeDistributor is AccessControl, ReentrancyGuard {

    // ============ Roles ============
    bytes32 public constant DISTRIBUTOR_ROLE = keccak256("DISTRIBUTOR_ROLE");

    // ============ Structs ============
    struct Distribution {
        uint256 id;
        uint256 totalAmount;
        uint256 snapshotSupply;
        uint256 timestamp;
        uint256 claimedAmount;
        string description;         // "Q4 2025 Rent", "Sale Proceeds", etc.
        bool finalized;
    }

    struct ClaimInfo {
        uint256 amount;
        bool claimed;
    }

    // ============ State ============
    RWAToken public rwaToken;
    IERC20 public paymentToken;     // USDC, USDT, etc. (address(0) for ETH)
    
    uint256 public distributionCount;
    mapping(uint256 => Distribution) public distributions;
    mapping(uint256 => mapping(address => ClaimInfo)) public claims;
    
    // Snapshot balances at distribution time
    mapping(uint256 => mapping(address => uint256)) public snapshotBalances;
    mapping(uint256 => address[]) public snapshotHolders;

    // ============ Events ============
    event DistributionCreated(uint256 indexed id, uint256 amount, string description);
    event DistributionFinalized(uint256 indexed id);
    event Claimed(uint256 indexed distributionId, address indexed holder, uint256 amount);
    event EmergencyWithdraw(address indexed token, uint256 amount);

    // ============ Constructor ============
    constructor(address _rwaToken, address _paymentToken) {
        rwaToken = RWAToken(_rwaToken);
        paymentToken = IERC20(_paymentToken);
        
        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
        _grantRole(DISTRIBUTOR_ROLE, msg.sender);
    }

    // ============ Distribution Functions ============

    /**
     * @notice Create a new distribution (e.g., quarterly rent)
     * @param amount Total amount to distribute
     * @param description Human-readable description
     * @param holders Array of token holder addresses to snapshot
     */
    function createDistribution(
        uint256 amount,
        string calldata description,
        address[] calldata holders
    ) external payable onlyRole(DISTRIBUTOR_ROLE) nonReentrant returns (uint256) {
        require(amount > 0, "Amount must be positive");
        
        // Transfer funds to this contract
        if (address(paymentToken) != address(0)) {
            require(
                paymentToken.transferFrom(msg.sender, address(this), amount),
                "Transfer failed"
            );
        } else {
            require(msg.value == amount, "ETH amount mismatch");
        }

        uint256 id = distributionCount++;
        uint256 totalSupply = rwaToken.totalSupply();
        
        distributions[id] = Distribution({
            id: id,
            totalAmount: amount,
            snapshotSupply: totalSupply,
            timestamp: block.timestamp,
            claimedAmount: 0,
            description: description,
            finalized: false
        });

        // Snapshot balances
        for (uint256 i = 0; i < holders.length; i++) {
            address holder = holders[i];
            uint256 balance = rwaToken.balanceOf(holder);
            if (balance > 0) {
                snapshotBalances[id][holder] = balance;
                snapshotHolders[id].push(holder);
            }
        }

        emit DistributionCreated(id, amount, description);
        return id;
    }

    /**
     * @notice Finalize distribution after snapshot is complete
     */
    function finalizeDistribution(uint256 distributionId) external onlyRole(DISTRIBUTOR_ROLE) {
        Distribution storage dist = distributions[distributionId];
        require(!dist.finalized, "Already finalized");
        
        dist.finalized = true;
        emit DistributionFinalized(distributionId);
    }

    /**
     * @notice Claim distribution for a specific distribution ID
     */
    function claim(uint256 distributionId) external nonReentrant {
        Distribution storage dist = distributions[distributionId];
        require(dist.finalized, "Distribution not finalized");
        
        ClaimInfo storage claimInfo = claims[distributionId][msg.sender];
        require(!claimInfo.claimed, "Already claimed");
        
        uint256 holderBalance = snapshotBalances[distributionId][msg.sender];
        require(holderBalance > 0, "No balance at snapshot");
        
        // Calculate pro-rata share
        uint256 share = (dist.totalAmount * holderBalance) / dist.snapshotSupply;
        require(share > 0, "Share too small");
        
        claimInfo.amount = share;
        claimInfo.claimed = true;
        dist.claimedAmount += share;
        
        // Transfer funds
        if (address(paymentToken) != address(0)) {
            require(paymentToken.transfer(msg.sender, share), "Transfer failed");
        } else {
            (bool success, ) = msg.sender.call{value: share}("");
            require(success, "ETH transfer failed");
        }
        
        emit Claimed(distributionId, msg.sender, share);
    }

    /**
     * @notice Claim all pending distributions
     */
    function claimAll() external nonReentrant {
        for (uint256 i = 0; i < distributionCount; i++) {
            if (distributions[i].finalized && !claims[i][msg.sender].claimed) {
                uint256 holderBalance = snapshotBalances[i][msg.sender];
                if (holderBalance > 0) {
                    _claimInternal(i);
                }
            }
        }
    }

    function _claimInternal(uint256 distributionId) internal {
        Distribution storage dist = distributions[distributionId];
        ClaimInfo storage claimInfo = claims[distributionId][msg.sender];
        
        uint256 holderBalance = snapshotBalances[distributionId][msg.sender];
        uint256 share = (dist.totalAmount * holderBalance) / dist.snapshotSupply;
        
        if (share > 0) {
            claimInfo.amount = share;
            claimInfo.claimed = true;
            dist.claimedAmount += share;
            
            if (address(paymentToken) != address(0)) {
                paymentToken.transfer(msg.sender, share);
            } else {
                (bool success, ) = msg.sender.call{value: share}("");
                require(success, "ETH transfer failed");
            }
            
            emit Claimed(distributionId, msg.sender, share);
        }
    }

    // ============ View Functions ============

    /**
     * @notice Get pending claim amount for a holder
     */
    function getPendingClaim(uint256 distributionId, address holder) external view returns (uint256) {
        Distribution storage dist = distributions[distributionId];
        if (!dist.finalized || claims[distributionId][holder].claimed) {
            return 0;
        }
        
        uint256 holderBalance = snapshotBalances[distributionId][holder];
        if (holderBalance == 0) {
            return 0;
        }
        
        return (dist.totalAmount * holderBalance) / dist.snapshotSupply;
    }

    /**
     * @notice Get all pending claims for a holder
     */
    function getAllPendingClaims(address holder) external view returns (uint256 total) {
        for (uint256 i = 0; i < distributionCount; i++) {
            Distribution storage dist = distributions[i];
            if (dist.finalized && !claims[i][holder].claimed) {
                uint256 holderBalance = snapshotBalances[i][holder];
                if (holderBalance > 0) {
                    total += (dist.totalAmount * holderBalance) / dist.snapshotSupply;
                }
            }
        }
    }

    /**
     * @notice Get distribution details
     */
    function getDistribution(uint256 distributionId) external view returns (Distribution memory) {
        return distributions[distributionId];
    }

    // ============ Admin Functions ============

    /**
     * @notice Emergency withdraw (admin only)
     */
    function emergencyWithdraw(address token, uint256 amount) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (token == address(0)) {
            (bool success, ) = msg.sender.call{value: amount}("");
            require(success, "ETH transfer failed");
        } else {
            IERC20(token).transfer(msg.sender, amount);
        }
        emit EmergencyWithdraw(token, amount);
    }

    /**
     * @notice Update RWA token address
     */
    function updateRWAToken(address _rwaToken) external onlyRole(DEFAULT_ADMIN_ROLE) {
        rwaToken = RWAToken(_rwaToken);
    }

    /**
     * @notice Update payment token address
     */
    function updatePaymentToken(address _paymentToken) external onlyRole(DEFAULT_ADMIN_ROLE) {
        paymentToken = IERC20(_paymentToken);
    }

    // Allow receiving ETH
    receive() external payable {}
}
