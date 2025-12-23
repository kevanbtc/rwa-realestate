// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/access/AccessControl.sol";
import "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import "@openzeppelin/contracts/utils/cryptography/MessageHashUtils.sol";

/**
 * @title TruthEngine
 * @notice Layer 1: Objective reality ingestion and verification
 * @dev All truth inputs are hash-sealed, time-bound, and revocable
 */
contract TruthEngine is AccessControl {
    using ECDSA for bytes32;
    using MessageHashUtils for bytes32;

    // ============ Roles ============
    bytes32 public constant ORACLE_ROLE = keccak256("ORACLE_ROLE");
    bytes32 public constant TITLE_COMPANY_ROLE = keccak256("TITLE_COMPANY_ROLE");
    bytes32 public constant APPRAISER_ROLE = keccak256("APPRAISER_ROLE");
    bytes32 public constant AUDITOR_ROLE = keccak256("AUDITOR_ROLE");

    // ============ Structs ============
    
    /**
     * @notice Legal reality for a property
     */
    struct LegalTruth {
        bytes32 deedHash;           // Hash of recorded deed
        bytes32 legalDescription;   // Lot, block, metes & bounds
        string jurisdiction;        // County, State
        string parcelId;            // APN or PIN
        address[] lienHolders;      // Active lien holders
        uint256 recordedTimestamp;  // County recording date
        uint256 verifiedTimestamp;  // Our verification date
        bool isValid;
    }

    /**
     * @notice Financial reality for a property
     */
    struct FinancialTruth {
        uint256 annualRent;         // Gross rent if income property
        uint256 operatingExpenses;  // Annual OpEx
        uint256 propertyTaxes;      // Annual tax burden
        uint256 insuranceCost;      // Annual insurance
        uint256 noi;                // Net Operating Income
        uint256 capRate;            // Capitalization rate (basis points)
        uint256 verifiedTimestamp;
        bool isValid;
    }

    /**
     * @notice Physical reality for a property
     */
    struct PhysicalTruth {
        uint256 appraisedValue;     // Most recent appraisal
        address appraiser;          // Licensed appraiser
        uint256 appraisalDate;
        uint256 appraisalExpiry;    // Typically 6-12 months
        bytes32 inspectionHash;     // Inspection report hash
        bytes32 environmentalHash;  // Phase I/II hash
        uint8 occupancyStatus;      // 0=vacant, 1=owner, 2=tenant
        bool isValid;
    }

    /**
     * @notice Control reality - who can do what
     */
    struct ControlTruth {
        address legalOwner;         // Wrapper entity
        address authorizedSeller;
        address authorizedPledgor;
        address authorizedTokenizer;
        bool canSell;
        bool canEncumber;
        bool canPledge;
        bool canTokenize;
        uint256 verifiedTimestamp;
        bool isValid;
    }

    /**
     * @notice Complete truth bundle for a property
     */
    struct PropertyTruth {
        bytes32 propertyId;
        LegalTruth legal;
        FinancialTruth financial;
        PhysicalTruth physical;
        ControlTruth control;
        uint256 truthScore;         // 0-1000 (100.0%)
        TruthStatus status;
    }

    enum TruthStatus {
        UNVERIFIED,
        PARTIAL,
        COMPLETE,
        DISPUTED,
        FROZEN
    }

    // ============ State ============
    mapping(bytes32 => PropertyTruth) public properties;
    mapping(bytes32 => bytes32[]) public truthHistory;
    mapping(address => bool) public trustedOracles;
    
    uint256 public constant TRUTH_STALENESS_THRESHOLD = 180 days;
    uint256 public constant MIN_TRUTH_SCORE = 800; // 80% minimum

    // ============ Events ============
    event TruthIngested(bytes32 indexed propertyId, string truthType, bytes32 dataHash);
    event TruthDisputed(bytes32 indexed propertyId, address disputer, string reason);
    event TruthFrozen(bytes32 indexed propertyId, string reason);
    event TruthRestored(bytes32 indexed propertyId);
    event TruthScoreUpdated(bytes32 indexed propertyId, uint256 oldScore, uint256 newScore);

    // ============ Constructor ============
    constructor() {
        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
    }

    // ============ Truth Ingestion ============

    /**
     * @notice Ingest legal truth from title company oracle
     */
    function ingestLegalTruth(
        bytes32 propertyId,
        bytes32 deedHash,
        bytes32 legalDescription,
        string calldata jurisdiction,
        string calldata parcelId,
        address[] calldata lienHolders,
        uint256 recordedTimestamp,
        bytes calldata oracleSignature
    ) external onlyRole(TITLE_COMPANY_ROLE) {
        // Verify oracle signature
        bytes32 messageHash = keccak256(abi.encodePacked(
            propertyId, deedHash, legalDescription, jurisdiction, parcelId, recordedTimestamp
        ));
        require(_verifyOracleSignature(messageHash, oracleSignature), "Invalid oracle signature");

        PropertyTruth storage prop = properties[propertyId];
        prop.propertyId = propertyId;
        prop.legal = LegalTruth({
            deedHash: deedHash,
            legalDescription: legalDescription,
            jurisdiction: jurisdiction,
            parcelId: parcelId,
            lienHolders: lienHolders,
            recordedTimestamp: recordedTimestamp,
            verifiedTimestamp: block.timestamp,
            isValid: true
        });

        _updateTruthScore(propertyId);
        _recordTruthHistory(propertyId, "LEGAL", deedHash);
        
        emit TruthIngested(propertyId, "LEGAL", deedHash);
    }

    /**
     * @notice Ingest financial truth from auditor oracle
     */
    function ingestFinancialTruth(
        bytes32 propertyId,
        uint256 annualRent,
        uint256 operatingExpenses,
        uint256 propertyTaxes,
        uint256 insuranceCost,
        uint256 capRate,
        bytes calldata oracleSignature
    ) external onlyRole(AUDITOR_ROLE) {
        bytes32 messageHash = keccak256(abi.encodePacked(
            propertyId, annualRent, operatingExpenses, propertyTaxes, insuranceCost, capRate
        ));
        require(_verifyOracleSignature(messageHash, oracleSignature), "Invalid oracle signature");

        uint256 noi = annualRent > operatingExpenses ? annualRent - operatingExpenses : 0;

        PropertyTruth storage prop = properties[propertyId];
        prop.financial = FinancialTruth({
            annualRent: annualRent,
            operatingExpenses: operatingExpenses,
            propertyTaxes: propertyTaxes,
            insuranceCost: insuranceCost,
            noi: noi,
            capRate: capRate,
            verifiedTimestamp: block.timestamp,
            isValid: true
        });

        _updateTruthScore(propertyId);
        _recordTruthHistory(propertyId, "FINANCIAL", messageHash);
        
        emit TruthIngested(propertyId, "FINANCIAL", messageHash);
    }

    /**
     * @notice Ingest physical truth from appraiser oracle
     */
    function ingestPhysicalTruth(
        bytes32 propertyId,
        uint256 appraisedValue,
        uint256 appraisalExpiry,
        bytes32 inspectionHash,
        bytes32 environmentalHash,
        uint8 occupancyStatus,
        bytes calldata oracleSignature
    ) external onlyRole(APPRAISER_ROLE) {
        bytes32 messageHash = keccak256(abi.encodePacked(
            propertyId, appraisedValue, appraisalExpiry, inspectionHash, environmentalHash
        ));
        require(_verifyOracleSignature(messageHash, oracleSignature), "Invalid oracle signature");

        PropertyTruth storage prop = properties[propertyId];
        prop.physical = PhysicalTruth({
            appraisedValue: appraisedValue,
            appraiser: msg.sender,
            appraisalDate: block.timestamp,
            appraisalExpiry: appraisalExpiry,
            inspectionHash: inspectionHash,
            environmentalHash: environmentalHash,
            occupancyStatus: occupancyStatus,
            isValid: true
        });

        _updateTruthScore(propertyId);
        _recordTruthHistory(propertyId, "PHYSICAL", messageHash);
        
        emit TruthIngested(propertyId, "PHYSICAL", messageHash);
    }

    /**
     * @notice Ingest control truth from legal oracle
     */
    function ingestControlTruth(
        bytes32 propertyId,
        address legalOwner,
        address authorizedSeller,
        address authorizedPledgor,
        address authorizedTokenizer,
        bool canSell,
        bool canEncumber,
        bool canPledge,
        bool canTokenize,
        bytes calldata oracleSignature
    ) external onlyRole(ORACLE_ROLE) {
        bytes32 messageHash = keccak256(abi.encodePacked(
            propertyId, legalOwner, authorizedSeller, authorizedPledgor, authorizedTokenizer
        ));
        require(_verifyOracleSignature(messageHash, oracleSignature), "Invalid oracle signature");

        PropertyTruth storage prop = properties[propertyId];
        prop.control = ControlTruth({
            legalOwner: legalOwner,
            authorizedSeller: authorizedSeller,
            authorizedPledgor: authorizedPledgor,
            authorizedTokenizer: authorizedTokenizer,
            canSell: canSell,
            canEncumber: canEncumber,
            canPledge: canPledge,
            canTokenize: canTokenize,
            verifiedTimestamp: block.timestamp,
            isValid: true
        });

        _updateTruthScore(propertyId);
        _recordTruthHistory(propertyId, "CONTROL", messageHash);
        
        emit TruthIngested(propertyId, "CONTROL", messageHash);
    }

    // ============ Truth Queries ============

    /**
     * @notice Check if property has complete, valid truth
     */
    function hasSufficientTruth(bytes32 propertyId) external view returns (bool) {
        PropertyTruth storage prop = properties[propertyId];
        return prop.truthScore >= MIN_TRUTH_SCORE && 
               prop.status == TruthStatus.COMPLETE &&
               !_isTruthStale(propertyId);
    }

    /**
     * @notice Get truth score (0-1000)
     */
    function getTruthScore(bytes32 propertyId) external view returns (uint256) {
        return properties[propertyId].truthScore;
    }

    /**
     * @notice Check if any truth component is stale
     */
    function isTruthStale(bytes32 propertyId) external view returns (bool) {
        return _isTruthStale(propertyId);
    }

    /**
     * @notice Get complete property truth bundle
     */
    function getPropertyTruth(bytes32 propertyId) external view returns (PropertyTruth memory) {
        return properties[propertyId];
    }

    // ============ Dispute & Freeze ============

    /**
     * @notice Dispute truth - freezes property immediately
     */
    function disputeTruth(bytes32 propertyId, string calldata reason) external {
        require(
            hasRole(ORACLE_ROLE, msg.sender) || 
            hasRole(TITLE_COMPANY_ROLE, msg.sender) ||
            hasRole(AUDITOR_ROLE, msg.sender),
            "Not authorized to dispute"
        );

        properties[propertyId].status = TruthStatus.DISPUTED;
        emit TruthDisputed(propertyId, msg.sender, reason);
    }

    /**
     * @notice Freeze property truth - blocks all operations
     */
    function freezeTruth(bytes32 propertyId, string calldata reason) 
        external 
        onlyRole(DEFAULT_ADMIN_ROLE) 
    {
        properties[propertyId].status = TruthStatus.FROZEN;
        emit TruthFrozen(propertyId, reason);
    }

    /**
     * @notice Restore truth after dispute resolution
     */
    function restoreTruth(bytes32 propertyId) 
        external 
        onlyRole(DEFAULT_ADMIN_ROLE) 
    {
        _updateTruthScore(propertyId);
        emit TruthRestored(propertyId);
    }

    // ============ Internal Functions ============

    function _updateTruthScore(bytes32 propertyId) internal {
        PropertyTruth storage prop = properties[propertyId];
        uint256 oldScore = prop.truthScore;
        uint256 newScore = 0;

        // Legal truth: 300 points max
        if (prop.legal.isValid) {
            newScore += 250;
            if (prop.legal.lienHolders.length == 0) newScore += 50; // Bonus for clean title
        }

        // Financial truth: 200 points max
        if (prop.financial.isValid) {
            newScore += 200;
        }

        // Physical truth: 300 points max
        if (prop.physical.isValid) {
            newScore += 200;
            if (prop.physical.environmentalHash != bytes32(0)) newScore += 50; // Has environmental
            if (block.timestamp < prop.physical.appraisalExpiry) newScore += 50; // Fresh appraisal
        }

        // Control truth: 200 points max
        if (prop.control.isValid) {
            newScore += 200;
        }

        prop.truthScore = newScore;

        // Update status
        if (newScore >= 900) {
            prop.status = TruthStatus.COMPLETE;
        } else if (newScore >= 500) {
            prop.status = TruthStatus.PARTIAL;
        } else {
            prop.status = TruthStatus.UNVERIFIED;
        }

        emit TruthScoreUpdated(propertyId, oldScore, newScore);
    }

    function _isTruthStale(bytes32 propertyId) internal view returns (bool) {
        PropertyTruth storage prop = properties[propertyId];
        
        // Check physical truth (appraisal expiry)
        if (prop.physical.isValid && block.timestamp > prop.physical.appraisalExpiry) {
            return true;
        }

        // Check general staleness
        uint256 latestVerification = _max(
            prop.legal.verifiedTimestamp,
            _max(prop.financial.verifiedTimestamp, prop.control.verifiedTimestamp)
        );

        return block.timestamp > latestVerification + TRUTH_STALENESS_THRESHOLD;
    }

    function _recordTruthHistory(bytes32 propertyId, string memory truthType, bytes32 dataHash) internal {
        bytes32 historyEntry = keccak256(abi.encodePacked(
            block.timestamp, truthType, dataHash, msg.sender
        ));
        truthHistory[propertyId].push(historyEntry);
    }

    function _verifyOracleSignature(bytes32 messageHash, bytes calldata signature) internal view returns (bool) {
        address signer = messageHash.toEthSignedMessageHash().recover(signature);
        return trustedOracles[signer];
    }

    function _max(uint256 a, uint256 b) internal pure returns (uint256) {
        return a > b ? a : b;
    }

    // ============ Admin Functions ============

    function addTrustedOracle(address oracle) external onlyRole(DEFAULT_ADMIN_ROLE) {
        trustedOracles[oracle] = true;
    }

    function removeTrustedOracle(address oracle) external onlyRole(DEFAULT_ADMIN_ROLE) {
        trustedOracles[oracle] = false;
    }
}
