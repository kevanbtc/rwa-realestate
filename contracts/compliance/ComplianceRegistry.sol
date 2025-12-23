// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/access/AccessControl.sol";

/**
 * @title ComplianceRegistry
 * @notice Central compliance registry for investor verification
 * @dev Handles KYC/AML, accreditation, and jurisdiction rules
 */
contract ComplianceRegistry is AccessControl {

    // ============ Roles ============
    bytes32 public constant COMPLIANCE_OFFICER = keccak256("COMPLIANCE_OFFICER");
    bytes32 public constant KYC_PROVIDER = keccak256("KYC_PROVIDER");
    bytes32 public constant ACCREDITATION_VERIFIER = keccak256("ACCREDITATION_VERIFIER");

    // ============ Structs ============

    struct InvestorProfile {
        address wallet;
        bytes32 identityHash;       // Hash of PII (never stored directly)
        InvestorType investorType;
        AccreditationStatus accreditation;
        string jurisdiction;        // ISO country code
        uint256 kycVerifiedAt;
        uint256 kycExpiresAt;
        uint256 accreditationExpiresAt;
        bool isActive;
        bool isSanctioned;
    }

    struct AccreditationProof {
        address investor;
        AccreditationType proofType;
        bytes32 documentHash;
        address verifier;
        uint256 verifiedAt;
        uint256 expiresAt;
    }

    struct JurisdictionRules {
        string jurisdiction;
        bool allowsTokenization;
        bool requiresAccreditation;
        uint256 minHoldingPeriod;   // In seconds
        uint256 maxInvestors;
        uint256 maxNonAccredited;
        bool allowsCrossJurisdiction;
    }

    struct OfferingCompliance {
        bytes32 offeringId;
        RegulationType regType;
        string[] allowedJurisdictions;
        uint256 maxRaise;
        uint256 minInvestment;
        uint256 maxInvestors;
        uint256 holdingPeriod;
        bool requiresAccreditation;
        bool isActive;
    }

    enum InvestorType {
        INDIVIDUAL,
        ENTITY,
        TRUST,
        IRA,
        FOREIGN_INDIVIDUAL,
        FOREIGN_ENTITY
    }

    enum AccreditationStatus {
        NONE,
        PENDING,
        VERIFIED,
        EXPIRED,
        REVOKED
    }

    enum AccreditationType {
        INCOME,             // $200k/$300k income test
        NET_WORTH,          // $1M net worth test
        PROFESSIONAL,       // Series 7, 65, 82
        ENTITY,             // $5M assets entity
        QUALIFIED_PURCHASER // $5M investments
    }

    enum RegulationType {
        REG_D_506B,         // Up to 35 non-accredited
        REG_D_506C,         // Accredited only, general solicitation OK
        REG_S,              // Non-US only
        REG_A_TIER1,        // Up to $20M
        REG_A_TIER2,        // Up to $75M
        REG_CF              // Crowdfunding up to $5M
    }

    // ============ State ============
    mapping(address => InvestorProfile) public investors;
    mapping(address => AccreditationProof) public accreditationProofs;
    mapping(string => JurisdictionRules) public jurisdictionRules;
    mapping(bytes32 => OfferingCompliance) public offerings;
    mapping(bytes32 => mapping(address => bool)) public offeringWhitelist;
    mapping(bytes32 => uint256) public offeringInvestorCount;
    
    // Sanctions list (OFAC compliance)
    mapping(address => bool) public sanctionedAddresses;
    mapping(bytes32 => bool) public sanctionedIdentities;

    // ============ Events ============
    event InvestorRegistered(address indexed investor, string jurisdiction, InvestorType investorType);
    event KYCVerified(address indexed investor, uint256 expiresAt);
    event AccreditationVerified(address indexed investor, AccreditationType proofType, uint256 expiresAt);
    event AccreditationExpired(address indexed investor);
    event InvestorSanctioned(address indexed investor);
    event OfferingCreated(bytes32 indexed offeringId, RegulationType regType);
    event InvestorWhitelisted(bytes32 indexed offeringId, address indexed investor);

    // ============ Constructor ============
    constructor() {
        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
        _grantRole(COMPLIANCE_OFFICER, msg.sender);
        
        _initializeJurisdictionRules();
    }

    // ============ Investor Registration ============

    /**
     * @notice Register new investor with KYC
     */
    function registerInvestor(
        address wallet,
        bytes32 identityHash,
        InvestorType investorType,
        string calldata jurisdiction,
        uint256 kycValidityPeriod
    ) external onlyRole(KYC_PROVIDER) {
        require(!sanctionedAddresses[wallet], "Address is sanctioned");
        require(!sanctionedIdentities[identityHash], "Identity is sanctioned");

        investors[wallet] = InvestorProfile({
            wallet: wallet,
            identityHash: identityHash,
            investorType: investorType,
            accreditation: AccreditationStatus.NONE,
            jurisdiction: jurisdiction,
            kycVerifiedAt: block.timestamp,
            kycExpiresAt: block.timestamp + kycValidityPeriod,
            accreditationExpiresAt: 0,
            isActive: true,
            isSanctioned: false
        });

        emit InvestorRegistered(wallet, jurisdiction, investorType);
        emit KYCVerified(wallet, block.timestamp + kycValidityPeriod);
    }

    /**
     * @notice Verify investor accreditation
     */
    function verifyAccreditation(
        address investor,
        AccreditationType proofType,
        bytes32 documentHash,
        uint256 validityPeriod
    ) external onlyRole(ACCREDITATION_VERIFIER) {
        require(investors[investor].isActive, "Investor not registered");

        uint256 expiresAt = block.timestamp + validityPeriod;

        accreditationProofs[investor] = AccreditationProof({
            investor: investor,
            proofType: proofType,
            documentHash: documentHash,
            verifier: msg.sender,
            verifiedAt: block.timestamp,
            expiresAt: expiresAt
        });

        investors[investor].accreditation = AccreditationStatus.VERIFIED;
        investors[investor].accreditationExpiresAt = expiresAt;

        emit AccreditationVerified(investor, proofType, expiresAt);
    }

    // ============ Compliance Checks ============

    /**
     * @notice Check if investor can participate in offering
     */
    function canInvest(bytes32 offeringId, address investor, uint256 amount) 
        external 
        view 
        returns (bool allowed, string memory reason) 
    {
        InvestorProfile storage profile = investors[investor];
        OfferingCompliance storage offering = offerings[offeringId];

        // Check 1: Investor active
        if (!profile.isActive) {
            return (false, "Investor not active");
        }

        // Check 2: Not sanctioned
        if (profile.isSanctioned) {
            return (false, "Investor is sanctioned");
        }

        // Check 3: KYC valid
        if (block.timestamp > profile.kycExpiresAt) {
            return (false, "KYC expired");
        }

        // Check 4: Jurisdiction allowed
        bool jurisdictionAllowed = false;
        for (uint i = 0; i < offering.allowedJurisdictions.length; i++) {
            if (keccak256(bytes(offering.allowedJurisdictions[i])) == 
                keccak256(bytes(profile.jurisdiction))) {
                jurisdictionAllowed = true;
                break;
            }
        }
        if (!jurisdictionAllowed) {
            return (false, "Jurisdiction not allowed");
        }

        // Check 5: Accreditation if required
        if (offering.requiresAccreditation) {
            if (profile.accreditation != AccreditationStatus.VERIFIED) {
                return (false, "Accreditation required");
            }
            if (block.timestamp > profile.accreditationExpiresAt) {
                return (false, "Accreditation expired");
            }
        }

        // Check 6: Minimum investment
        if (amount < offering.minInvestment) {
            return (false, "Below minimum investment");
        }

        // Check 7: Investor count
        if (offeringInvestorCount[offeringId] >= offering.maxInvestors) {
            return (false, "Max investors reached");
        }

        // Check 8: Whitelisted
        if (!offeringWhitelist[offeringId][investor]) {
            return (false, "Not whitelisted for offering");
        }

        return (true, "");
    }

    /**
     * @notice Check if address is compliant for transfers
     */
    function isCompliantForTransfer(address from, address to) 
        external 
        view 
        returns (bool) 
    {
        // Both must be active, non-sanctioned, KYC valid
        InvestorProfile storage sender = investors[from];
        InvestorProfile storage receiver = investors[to];

        return sender.isActive && 
               receiver.isActive && 
               !sender.isSanctioned && 
               !receiver.isSanctioned &&
               block.timestamp <= sender.kycExpiresAt &&
               block.timestamp <= receiver.kycExpiresAt;
    }

    /**
     * @notice Quick accreditation check
     */
    function isAccredited(address investor) external view returns (bool) {
        InvestorProfile storage profile = investors[investor];
        return profile.accreditation == AccreditationStatus.VERIFIED &&
               block.timestamp <= profile.accreditationExpiresAt;
    }

    // ============ Offering Management ============

    /**
     * @notice Create new offering with compliance parameters
     */
    function createOffering(
        bytes32 offeringId,
        RegulationType regType,
        string[] calldata allowedJurisdictions,
        uint256 maxRaise,
        uint256 minInvestment,
        uint256 maxInvestors,
        uint256 holdingPeriod,
        bool requiresAccreditation
    ) external onlyRole(COMPLIANCE_OFFICER) {
        offerings[offeringId] = OfferingCompliance({
            offeringId: offeringId,
            regType: regType,
            allowedJurisdictions: allowedJurisdictions,
            maxRaise: maxRaise,
            minInvestment: minInvestment,
            maxInvestors: maxInvestors,
            holdingPeriod: holdingPeriod,
            requiresAccreditation: requiresAccreditation,
            isActive: true
        });

        emit OfferingCreated(offeringId, regType);
    }

    /**
     * @notice Whitelist investor for specific offering
     */
    function whitelistForOffering(bytes32 offeringId, address investor) 
        external 
        onlyRole(COMPLIANCE_OFFICER) 
    {
        require(investors[investor].isActive, "Investor not registered");
        require(offerings[offeringId].isActive, "Offering not active");

        offeringWhitelist[offeringId][investor] = true;
        offeringInvestorCount[offeringId]++;

        emit InvestorWhitelisted(offeringId, investor);
    }

    /**
     * @notice Batch whitelist investors
     */
    function batchWhitelist(bytes32 offeringId, address[] calldata investorList) 
        external 
        onlyRole(COMPLIANCE_OFFICER) 
    {
        require(offerings[offeringId].isActive, "Offering not active");

        for (uint i = 0; i < investorList.length; i++) {
            if (investors[investorList[i]].isActive && 
                !offeringWhitelist[offeringId][investorList[i]]) {
                offeringWhitelist[offeringId][investorList[i]] = true;
                offeringInvestorCount[offeringId]++;
                emit InvestorWhitelisted(offeringId, investorList[i]);
            }
        }
    }

    // ============ Sanctions ============

    /**
     * @notice Add address to sanctions list
     */
    function sanctionAddress(address target) external onlyRole(COMPLIANCE_OFFICER) {
        sanctionedAddresses[target] = true;
        if (investors[target].isActive) {
            investors[target].isSanctioned = true;
            investors[target].isActive = false;
        }
        emit InvestorSanctioned(target);
    }

    /**
     * @notice Add identity hash to sanctions list
     */
    function sanctionIdentity(bytes32 identityHash) external onlyRole(COMPLIANCE_OFFICER) {
        sanctionedIdentities[identityHash] = true;
    }

    // ============ View Functions ============

    function getInvestorProfile(address investor) external view returns (InvestorProfile memory) {
        return investors[investor];
    }

    function getOfferingCompliance(bytes32 offeringId) external view returns (OfferingCompliance memory) {
        return offerings[offeringId];
    }

    function getJurisdictionRules(string calldata jurisdiction) 
        external 
        view 
        returns (JurisdictionRules memory) 
    {
        return jurisdictionRules[jurisdiction];
    }

    // ============ Internal Functions ============

    function _initializeJurisdictionRules() internal {
        // US Rules
        jurisdictionRules["US"] = JurisdictionRules({
            jurisdiction: "US",
            allowsTokenization: true,
            requiresAccreditation: false, // Depends on offering type
            minHoldingPeriod: 365 days,   // Reg D
            maxInvestors: 2000,           // 12(g) threshold
            maxNonAccredited: 35,         // 506(b)
            allowsCrossJurisdiction: true
        });

        // UK Rules
        jurisdictionRules["GB"] = JurisdictionRules({
            jurisdiction: "GB",
            allowsTokenization: true,
            requiresAccreditation: true,
            minHoldingPeriod: 0,
            maxInvestors: 0,              // No limit
            maxNonAccredited: 0,
            allowsCrossJurisdiction: true
        });

        // Singapore Rules
        jurisdictionRules["SG"] = JurisdictionRules({
            jurisdiction: "SG",
            allowsTokenization: true,
            requiresAccreditation: true,
            minHoldingPeriod: 0,
            maxInvestors: 0,
            maxNonAccredited: 0,
            allowsCrossJurisdiction: true
        });

        // Blocked jurisdictions
        jurisdictionRules["KP"] = JurisdictionRules({
            jurisdiction: "KP",
            allowsTokenization: false,
            requiresAccreditation: false,
            minHoldingPeriod: 0,
            maxInvestors: 0,
            maxNonAccredited: 0,
            allowsCrossJurisdiction: false
        });
    }
}
