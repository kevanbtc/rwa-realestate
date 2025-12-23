// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/access/AccessControl.sol";
import "@openzeppelin/contracts/utils/Pausable.sol";
import "./TruthEngine.sol";
import "./TEVCalculator.sol";

/**
 * @title FTHEnforcer
 * @notice Layer 3: Financial Truth Hooks - Where enforcement happens
 * @dev Nothing moves unless truth allows it
 */
contract FTHEnforcer is AccessControl, Pausable {

    // ============ Roles ============
    bytes32 public constant ENFORCER_ROLE = keccak256("ENFORCER_ROLE");
    bytes32 public constant COMPLIANCE_ROLE = keccak256("COMPLIANCE_ROLE");
    bytes32 public constant BRIDGE_ROLE = keccak256("BRIDGE_ROLE");

    // ============ Dependencies ============
    TruthEngine public truthEngine;
    TEVCalculator public tevCalculator;

    // ============ Structs ============

    struct EnforcementRule {
        bytes32 ruleId;
        RuleType ruleType;
        uint256 threshold;          // Value threshold if applicable
        bool isActive;
        string description;
    }

    struct AssetLock {
        bytes32 propertyId;
        LockType lockType;
        address lockedBy;
        uint256 lockedAt;
        uint256 unlockTime;
        string reason;
    }

    struct TransferRestriction {
        bool isRestricted;
        address[] allowedRecipients;
        uint256 holdingPeriod;      // Minimum holding in seconds
        uint256 maxTransferAmount;
        bool requiresApproval;
    }

    struct CollateralPosition {
        bytes32 propertyId;
        address lender;
        uint256 loanAmount;
        uint256 maxLTV;             // Basis points
        uint256 currentLTV;
        uint256 liquidationLTV;     // Trigger for liquidation
        bool isActive;
    }

    enum RuleType {
        MINT_CONTROL,
        TRANSFER_CONTROL,
        COLLATERAL_CONTROL,
        REDEMPTION_CONTROL,
        BRIDGE_CONTROL
    }

    enum LockType {
        NONE,
        COMPLIANCE_HOLD,
        COLLATERAL_LOCK,
        DISPUTE_FREEZE,
        REGULATORY_HOLD,
        COURT_ORDER
    }

    enum EnforcementAction {
        ALLOW,
        DENY,
        FREEZE,
        REQUIRE_APPROVAL,
        REDUCE_LIMIT
    }

    // ============ State ============
    mapping(bytes32 => EnforcementRule[]) public propertyRules;
    mapping(bytes32 => AssetLock) public assetLocks;
    mapping(bytes32 => TransferRestriction) public transferRestrictions;
    mapping(bytes32 => CollateralPosition) public collateralPositions;
    mapping(bytes32 => mapping(address => bool)) public approvedTransfers;
    mapping(bytes32 => uint256) public mintedSupply;
    mapping(bytes32 => uint256) public maxMintableSupply;

    // Global parameters
    uint256 public constant MIN_TRUTH_SCORE = 800;
    uint256 public constant DEFAULT_HOLDING_PERIOD = 12 * 30 days; // 12 months for Reg D
    uint256 public constant MAX_LTV_CEILING = 8000; // 80% absolute max

    // ============ Events ============
    event MintApproved(bytes32 indexed propertyId, uint256 amount, address minter);
    event MintDenied(bytes32 indexed propertyId, string reason);
    event TransferApproved(bytes32 indexed propertyId, address from, address to, uint256 amount);
    event TransferDenied(bytes32 indexed propertyId, address from, address to, string reason);
    event AssetLocked(bytes32 indexed propertyId, LockType lockType, string reason);
    event AssetUnlocked(bytes32 indexed propertyId);
    event CollateralPositionCreated(bytes32 indexed propertyId, address lender, uint256 amount);
    event CollateralLiquidationTriggered(bytes32 indexed propertyId, uint256 currentLTV);
    event EnforcementRuleAdded(bytes32 indexed propertyId, bytes32 ruleId, RuleType ruleType);
    event BridgeDenied(bytes32 indexed propertyId, uint256 targetChain, string reason);

    // ============ Constructor ============
    constructor(address _truthEngine, address _tevCalculator) {
        truthEngine = TruthEngine(_truthEngine);
        tevCalculator = TEVCalculator(_tevCalculator);
        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
        _grantRole(ENFORCER_ROLE, msg.sender);
    }

    // ============ Mint Control ============

    /**
     * @notice Check if minting is allowed for a property
     * @dev This is called before any token minting
     */
    function canMint(bytes32 propertyId, uint256 amount, address minter) 
        external 
        view 
        returns (bool allowed, string memory reason) 
    {
        // Check 1: Asset not locked
        if (assetLocks[propertyId].lockType != LockType.NONE) {
            return (false, "Asset is locked");
        }

        // Check 2: Sufficient truth
        if (!truthEngine.hasSufficientTruth(propertyId)) {
            return (false, "Insufficient truth score");
        }

        // Check 3: Valid TEV
        if (!tevCalculator.isTEVValid(propertyId)) {
            return (false, "TEV is invalid or stale");
        }

        // Check 4: Minter is authorized
        TruthEngine.PropertyTruth memory truth = truthEngine.getPropertyTruth(propertyId);
        if (truth.control.authorizedTokenizer != minter) {
            return (false, "Minter not authorized");
        }

        // Check 5: Can tokenize flag
        if (!truth.control.canTokenize) {
            return (false, "Tokenization not permitted");
        }

        // Check 6: Within mint cap
        uint256 maxSupply = maxMintableSupply[propertyId];
        if (maxSupply > 0 && mintedSupply[propertyId] + amount > maxSupply) {
            return (false, "Exceeds mint cap");
        }

        // Check 7: Amount within TEV
        uint256 currentTEV = tevCalculator.getTEV(propertyId);
        if (amount > currentTEV) {
            return (false, "Amount exceeds TEV");
        }

        return (true, "");
    }

    /**
     * @notice Record successful mint
     */
    function recordMint(bytes32 propertyId, uint256 amount, address minter) 
        external 
        onlyRole(ENFORCER_ROLE) 
    {
        mintedSupply[propertyId] += amount;
        emit MintApproved(propertyId, amount, minter);
    }

    // ============ Transfer Control ============

    /**
     * @notice Check if transfer is allowed
     * @dev This is the core FTH enforcement point for transfers
     */
    function canTransfer(
        bytes32 propertyId,
        address from,
        address to,
        uint256 amount
    ) external view returns (bool allowed, string memory reason) {
        // Check 1: Asset not locked
        AssetLock storage lock = assetLocks[propertyId];
        if (lock.lockType != LockType.NONE && block.timestamp < lock.unlockTime) {
            return (false, "Asset is locked");
        }

        // Check 2: Restrictions check
        TransferRestriction storage restrictions = transferRestrictions[propertyId];
        
        if (restrictions.isRestricted) {
            // Check holding period
            // In production, this would check on-chain holding timestamps
            
            // Check allowed recipients
            if (restrictions.allowedRecipients.length > 0) {
                bool isAllowed = false;
                for (uint i = 0; i < restrictions.allowedRecipients.length; i++) {
                    if (restrictions.allowedRecipients[i] == to) {
                        isAllowed = true;
                        break;
                    }
                }
                if (!isAllowed) {
                    return (false, "Recipient not on allowlist");
                }
            }

            // Check max transfer
            if (restrictions.maxTransferAmount > 0 && amount > restrictions.maxTransferAmount) {
                return (false, "Exceeds max transfer amount");
            }

            // Check approval requirement
            if (restrictions.requiresApproval && !approvedTransfers[propertyId][to]) {
                return (false, "Transfer requires approval");
            }
        }

        // Check 3: Truth still valid
        if (!truthEngine.hasSufficientTruth(propertyId)) {
            return (false, "Truth degraded - transfers blocked");
        }

        // Check 4: Not in dispute
        TruthEngine.PropertyTruth memory truth = truthEngine.getPropertyTruth(propertyId);
        if (truth.status == TruthEngine.TruthStatus.DISPUTED || 
            truth.status == TruthEngine.TruthStatus.FROZEN) {
            return (false, "Property in dispute or frozen");
        }

        return (true, "");
    }

    /**
     * @notice Pre-approve a transfer recipient
     */
    function approveTransferRecipient(bytes32 propertyId, address recipient) 
        external 
        onlyRole(COMPLIANCE_ROLE) 
    {
        approvedTransfers[propertyId][recipient] = true;
    }

    // ============ Collateral Control ============

    /**
     * @notice Check if property can be used as collateral
     */
    function canPledgeAsCollateral(bytes32 propertyId, uint256 loanAmount) 
        external 
        view 
        returns (bool allowed, uint256 maxLoan, string memory reason) 
    {
        // Check 1: Not already pledged
        if (collateralPositions[propertyId].isActive) {
            return (false, 0, "Already pledged");
        }

        // Check 2: Not locked
        if (assetLocks[propertyId].lockType != LockType.NONE) {
            return (false, 0, "Asset is locked");
        }

        // Check 3: Truth and control
        TruthEngine.PropertyTruth memory truth = truthEngine.getPropertyTruth(propertyId);
        if (!truth.control.canPledge) {
            return (false, 0, "Pledging not permitted");
        }

        // Check 4: Calculate max loan
        uint256 tev = tevCalculator.getTEV(propertyId);
        uint256 calculatedMaxLoan = (tev * MAX_LTV_CEILING) / 10000;

        if (loanAmount > calculatedMaxLoan) {
            return (false, calculatedMaxLoan, "Loan exceeds max LTV");
        }

        return (true, calculatedMaxLoan, "");
    }

    /**
     * @notice Create collateral position
     */
    function createCollateralPosition(
        bytes32 propertyId,
        address lender,
        uint256 loanAmount,
        uint256 maxLTV,
        uint256 liquidationLTV
    ) external onlyRole(ENFORCER_ROLE) {
        require(maxLTV <= MAX_LTV_CEILING, "LTV exceeds ceiling");
        require(liquidationLTV > maxLTV, "Invalid liquidation LTV");

        uint256 tev = tevCalculator.getTEV(propertyId);
        uint256 currentLTV = (loanAmount * 10000) / tev;

        collateralPositions[propertyId] = CollateralPosition({
            propertyId: propertyId,
            lender: lender,
            loanAmount: loanAmount,
            maxLTV: maxLTV,
            currentLTV: currentLTV,
            liquidationLTV: liquidationLTV,
            isActive: true
        });

        // Lock asset
        assetLocks[propertyId] = AssetLock({
            propertyId: propertyId,
            lockType: LockType.COLLATERAL_LOCK,
            lockedBy: lender,
            lockedAt: block.timestamp,
            unlockTime: type(uint256).max, // Until loan repaid
            reason: "Collateral for loan"
        });

        emit CollateralPositionCreated(propertyId, lender, loanAmount);
        emit AssetLocked(propertyId, LockType.COLLATERAL_LOCK, "Collateral for loan");
    }

    /**
     * @notice Update LTV based on new TEV
     */
    function updateCollateralLTV(bytes32 propertyId) external {
        CollateralPosition storage position = collateralPositions[propertyId];
        require(position.isActive, "No active position");

        uint256 newTEV = tevCalculator.getTEV(propertyId);
        uint256 newLTV = (position.loanAmount * 10000) / newTEV;
        position.currentLTV = newLTV;

        // Check liquidation trigger
        if (newLTV >= position.liquidationLTV) {
            emit CollateralLiquidationTriggered(propertyId, newLTV);
        }
    }

    // ============ Bridge Control ============

    /**
     * @notice Check if cross-chain bridge is allowed
     */
    function canBridge(bytes32 propertyId, uint256 targetChain) 
        external 
        view 
        returns (bool allowed, string memory reason) 
    {
        // Check 1: Not locked
        if (assetLocks[propertyId].lockType != LockType.NONE) {
            return (false, "Asset is locked");
        }

        // Check 2: Not pledged as collateral
        if (collateralPositions[propertyId].isActive) {
            return (false, "Asset pledged as collateral");
        }

        // Check 3: Truth valid
        if (!truthEngine.hasSufficientTruth(propertyId)) {
            return (false, "Insufficient truth for bridge");
        }

        // Check 4: Jurisdiction allows bridge
        // In production, this would check jurisdiction-specific rules
        TruthEngine.PropertyTruth memory truth = truthEngine.getPropertyTruth(propertyId);
        if (truth.status == TruthEngine.TruthStatus.DISPUTED || 
            truth.status == TruthEngine.TruthStatus.FROZEN) {
            return (false, "Property status blocks bridge");
        }

        return (true, "");
    }

    // ============ Lock Management ============

    /**
     * @notice Lock an asset
     */
    function lockAsset(
        bytes32 propertyId,
        LockType lockType,
        uint256 duration,
        string calldata reason
    ) external onlyRole(COMPLIANCE_ROLE) {
        require(lockType != LockType.NONE, "Invalid lock type");

        assetLocks[propertyId] = AssetLock({
            propertyId: propertyId,
            lockType: lockType,
            lockedBy: msg.sender,
            lockedAt: block.timestamp,
            unlockTime: duration == 0 ? type(uint256).max : block.timestamp + duration,
            reason: reason
        });

        emit AssetLocked(propertyId, lockType, reason);
    }

    /**
     * @notice Unlock an asset
     */
    function unlockAsset(bytes32 propertyId) external onlyRole(COMPLIANCE_ROLE) {
        delete assetLocks[propertyId];
        emit AssetUnlocked(propertyId);
    }

    // ============ Restriction Management ============

    /**
     * @notice Set transfer restrictions for a property
     */
    function setTransferRestrictions(
        bytes32 propertyId,
        bool isRestricted,
        address[] calldata allowedRecipients,
        uint256 holdingPeriod,
        uint256 maxTransferAmount,
        bool requiresApproval
    ) external onlyRole(COMPLIANCE_ROLE) {
        transferRestrictions[propertyId] = TransferRestriction({
            isRestricted: isRestricted,
            allowedRecipients: allowedRecipients,
            holdingPeriod: holdingPeriod,
            maxTransferAmount: maxTransferAmount,
            requiresApproval: requiresApproval
        });
    }

    /**
     * @notice Set maximum mintable supply
     */
    function setMaxMintableSupply(bytes32 propertyId, uint256 maxSupply) 
        external 
        onlyRole(ENFORCER_ROLE) 
    {
        maxMintableSupply[propertyId] = maxSupply;
    }

    // ============ Rule Management ============

    /**
     * @notice Add enforcement rule for a property
     */
    function addEnforcementRule(
        bytes32 propertyId,
        bytes32 ruleId,
        RuleType ruleType,
        uint256 threshold,
        string calldata description
    ) external onlyRole(ENFORCER_ROLE) {
        propertyRules[propertyId].push(EnforcementRule({
            ruleId: ruleId,
            ruleType: ruleType,
            threshold: threshold,
            isActive: true,
            description: description
        }));

        emit EnforcementRuleAdded(propertyId, ruleId, ruleType);
    }

    // ============ View Functions ============

    function getAssetLock(bytes32 propertyId) external view returns (AssetLock memory) {
        return assetLocks[propertyId];
    }

    function getTransferRestrictions(bytes32 propertyId) external view returns (TransferRestriction memory) {
        return transferRestrictions[propertyId];
    }

    function getCollateralPosition(bytes32 propertyId) external view returns (CollateralPosition memory) {
        return collateralPositions[propertyId];
    }
}
