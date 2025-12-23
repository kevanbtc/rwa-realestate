// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/access/AccessControl.sol";
import "./TruthEngine.sol";

/**
 * @title TEVCalculator
 * @notice Layer 2: Truth-Enforced Value calculation
 * @dev TEV is NOT price. TEV is admissible value under constraint.
 */
contract TEVCalculator is AccessControl {
    
    // ============ Roles ============
    bytes32 public constant TEV_ADMIN_ROLE = keccak256("TEV_ADMIN_ROLE");
    bytes32 public constant ORACLE_ROLE = keccak256("ORACLE_ROLE");

    // ============ Dependencies ============
    TruthEngine public truthEngine;

    // ============ Structs ============

    struct TEVResult {
        bytes32 propertyId;
        uint256 appraisedValue;
        uint256 incomeValue;         // NOI / Cap Rate
        uint256 ltvCappedValue;      // Jurisdictional cap applied
        uint256 encumbranceAdjusted; // After liens
        uint256 finalTEV;            // MIN of all above
        uint256 calculatedAt;
        TEVStatus status;
    }

    struct JurisdictionConfig {
        uint256 maxLTV;              // Basis points (e.g., 7500 = 75%)
        uint256 minCapRate;          // Basis points (e.g., 500 = 5%)
        uint256 maxCapRate;          // Basis points
        bool isActive;
    }

    struct TEVOverride {
        uint256 overrideValue;
        string reason;
        address approvedBy;
        uint256 approvedAt;
        uint256 expiresAt;
    }

    enum TEVStatus {
        INVALID,
        CALCULATED,
        STALE,
        FROZEN,
        MANUAL_OVERRIDE
    }

    // ============ State ============
    mapping(bytes32 => TEVResult) public tevResults;
    mapping(bytes32 => TEVOverride) public manualOverrides;
    mapping(string => JurisdictionConfig) public jurisdictionConfigs;
    mapping(bytes32 => uint256[]) public tevHistory;

    // TEV Parameters
    uint256 public constant BASIS_POINTS = 10000;
    uint256 public constant DEFAULT_MAX_LTV = 7500;        // 75%
    uint256 public constant DEVIATION_THRESHOLD = 500;     // 5%
    uint256 public constant TEV_STALENESS = 30 days;

    // ============ Events ============
    event TEVCalculated(bytes32 indexed propertyId, uint256 finalTEV, uint256 timestamp);
    event TEVFrozen(bytes32 indexed propertyId, string reason);
    event TEVDeviation(bytes32 indexed propertyId, uint256 oldTEV, uint256 newTEV, uint256 deviationBps);
    event JurisdictionConfigured(string jurisdiction, uint256 maxLTV, uint256 minCapRate);
    event ManualOverrideApplied(bytes32 indexed propertyId, uint256 overrideValue, address approver);

    // ============ Constructor ============
    constructor(address _truthEngine) {
        truthEngine = TruthEngine(_truthEngine);
        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
        _grantRole(TEV_ADMIN_ROLE, msg.sender);
        
        // Set default jurisdiction configs
        _setDefaultJurisdictions();
    }

    // ============ TEV Calculation ============

    /**
     * @notice Calculate TEV for a property
     * @dev TEV = MIN(Appraised, Income-Based, LTV-Capped, Encumbrance-Adjusted)
     */
    function calculateTEV(bytes32 propertyId) external returns (uint256) {
        // Verify truth sufficiency
        require(truthEngine.hasSufficientTruth(propertyId), "Insufficient truth");
        
        TruthEngine.PropertyTruth memory truth = truthEngine.getPropertyTruth(propertyId);
        
        // 1. Appraised Value (from physical truth)
        uint256 appraisedValue = truth.physical.appraisedValue;
        
        // 2. Income-Based Value (NOI / Cap Rate)
        uint256 incomeValue = _calculateIncomeValue(truth);
        
        // 3. LTV-Capped Value
        uint256 ltvCappedValue = _calculateLTVCappedValue(appraisedValue, truth.legal.jurisdiction);
        
        // 4. Encumbrance-Adjusted Value
        uint256 encumbranceAdjusted = _calculateEncumbranceAdjusted(appraisedValue, truth);
        
        // 5. Final TEV = MIN of all
        uint256 finalTEV = _min(
            _min(appraisedValue, incomeValue),
            _min(ltvCappedValue, encumbranceAdjusted)
        );

        // Check for deviation from previous TEV
        _checkDeviation(propertyId, finalTEV);

        // Store result
        tevResults[propertyId] = TEVResult({
            propertyId: propertyId,
            appraisedValue: appraisedValue,
            incomeValue: incomeValue,
            ltvCappedValue: ltvCappedValue,
            encumbranceAdjusted: encumbranceAdjusted,
            finalTEV: finalTEV,
            calculatedAt: block.timestamp,
            status: TEVStatus.CALCULATED
        });

        // Record history
        tevHistory[propertyId].push(finalTEV);

        emit TEVCalculated(propertyId, finalTEV, block.timestamp);
        return finalTEV;
    }

    /**
     * @notice Get current TEV (reverts if stale or invalid)
     */
    function getTEV(bytes32 propertyId) external view returns (uint256) {
        TEVResult storage result = tevResults[propertyId];
        
        require(result.status == TEVStatus.CALCULATED || result.status == TEVStatus.MANUAL_OVERRIDE, "TEV not valid");
        require(block.timestamp <= result.calculatedAt + TEV_STALENESS, "TEV is stale");
        
        // Check for manual override
        if (manualOverrides[propertyId].expiresAt > block.timestamp) {
            return manualOverrides[propertyId].overrideValue;
        }
        
        return result.finalTEV;
    }

    /**
     * @notice Get TEV with detailed breakdown
     */
    function getTEVDetails(bytes32 propertyId) external view returns (TEVResult memory) {
        return tevResults[propertyId];
    }

    /**
     * @notice Check if TEV is valid and current
     */
    function isTEVValid(bytes32 propertyId) external view returns (bool) {
        TEVResult storage result = tevResults[propertyId];
        return (result.status == TEVStatus.CALCULATED || result.status == TEVStatus.MANUAL_OVERRIDE) &&
               block.timestamp <= result.calculatedAt + TEV_STALENESS;
    }

    // ============ TEV Components ============

    function _calculateIncomeValue(TruthEngine.PropertyTruth memory truth) internal pure returns (uint256) {
        if (truth.financial.noi == 0 || truth.financial.capRate == 0) {
            // Non-income property, use appraised value
            return truth.physical.appraisedValue;
        }
        
        // Income Value = NOI / Cap Rate
        // Cap rate is in basis points, so multiply by 10000
        return (truth.financial.noi * BASIS_POINTS) / truth.financial.capRate;
    }

    function _calculateLTVCappedValue(uint256 appraisedValue, string memory jurisdiction) 
        internal 
        view 
        returns (uint256) 
    {
        JurisdictionConfig storage config = jurisdictionConfigs[jurisdiction];
        
        uint256 maxLTV = config.isActive ? config.maxLTV : DEFAULT_MAX_LTV;
        
        return (appraisedValue * maxLTV) / BASIS_POINTS;
    }

    function _calculateEncumbranceAdjusted(
        uint256 appraisedValue, 
        TruthEngine.PropertyTruth memory truth
    ) internal pure returns (uint256) {
        // Reduce value based on number of lien holders
        // Each lien holder represents potential senior claim
        uint256 lienCount = truth.legal.lienHolders.length;
        
        if (lienCount == 0) {
            return appraisedValue;
        }
        
        // Conservative: reduce by 10% per lien holder, max 50% reduction
        uint256 reduction = lienCount * 1000; // 10% per lien in basis points
        if (reduction > 5000) reduction = 5000; // Cap at 50%
        
        return appraisedValue * (BASIS_POINTS - reduction) / BASIS_POINTS;
    }

    function _checkDeviation(bytes32 propertyId, uint256 newTEV) internal {
        TEVResult storage previous = tevResults[propertyId];
        
        if (previous.finalTEV == 0) return; // First calculation
        
        uint256 deviation;
        if (newTEV > previous.finalTEV) {
            deviation = ((newTEV - previous.finalTEV) * BASIS_POINTS) / previous.finalTEV;
        } else {
            deviation = ((previous.finalTEV - newTEV) * BASIS_POINTS) / previous.finalTEV;
        }
        
        if (deviation > DEVIATION_THRESHOLD) {
            emit TEVDeviation(propertyId, previous.finalTEV, newTEV, deviation);
            // Note: Could auto-freeze here based on business rules
        }
    }

    // ============ Admin Functions ============

    /**
     * @notice Configure jurisdiction-specific LTV and cap rate limits
     */
    function configureJurisdiction(
        string calldata jurisdiction,
        uint256 maxLTV,
        uint256 minCapRate,
        uint256 maxCapRate
    ) external onlyRole(TEV_ADMIN_ROLE) {
        require(maxLTV <= BASIS_POINTS, "LTV cannot exceed 100%");
        require(minCapRate < maxCapRate, "Invalid cap rate range");
        
        jurisdictionConfigs[jurisdiction] = JurisdictionConfig({
            maxLTV: maxLTV,
            minCapRate: minCapRate,
            maxCapRate: maxCapRate,
            isActive: true
        });
        
        emit JurisdictionConfigured(jurisdiction, maxLTV, minCapRate);
    }

    /**
     * @notice Apply manual TEV override (requires multi-sig in production)
     */
    function applyManualOverride(
        bytes32 propertyId,
        uint256 overrideValue,
        string calldata reason,
        uint256 duration
    ) external onlyRole(TEV_ADMIN_ROLE) {
        require(overrideValue > 0, "Override value must be positive");
        require(duration <= 90 days, "Override duration too long");
        
        manualOverrides[propertyId] = TEVOverride({
            overrideValue: overrideValue,
            reason: reason,
            approvedBy: msg.sender,
            approvedAt: block.timestamp,
            expiresAt: block.timestamp + duration
        });
        
        tevResults[propertyId].status = TEVStatus.MANUAL_OVERRIDE;
        
        emit ManualOverrideApplied(propertyId, overrideValue, msg.sender);
    }

    /**
     * @notice Freeze TEV calculation
     */
    function freezeTEV(bytes32 propertyId, string calldata reason) external onlyRole(TEV_ADMIN_ROLE) {
        tevResults[propertyId].status = TEVStatus.FROZEN;
        emit TEVFrozen(propertyId, reason);
    }

    // ============ Internal Helpers ============

    function _min(uint256 a, uint256 b) internal pure returns (uint256) {
        return a < b ? a : b;
    }

    function _setDefaultJurisdictions() internal {
        // Example default configurations
        jurisdictionConfigs["CA"] = JurisdictionConfig(7000, 400, 800, true);  // 70% LTV, 4-8% cap
        jurisdictionConfigs["NY"] = JurisdictionConfig(6500, 350, 700, true);  // 65% LTV, 3.5-7% cap
        jurisdictionConfigs["TX"] = JurisdictionConfig(7500, 500, 900, true);  // 75% LTV, 5-9% cap
        jurisdictionConfigs["FL"] = JurisdictionConfig(7000, 450, 850, true);  // 70% LTV, 4.5-8.5% cap
    }
}
