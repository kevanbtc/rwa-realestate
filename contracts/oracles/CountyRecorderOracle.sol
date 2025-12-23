// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/access/AccessControl.sol";
import "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import "@openzeppelin/contracts/utils/cryptography/MessageHashUtils.sol";

/**
 * @title CountyRecorderOracle
 * @notice Oracle interface for county recorder data
 * @dev Ingests deed records, liens, and ownership data from authoritative sources
 */
contract CountyRecorderOracle is AccessControl {
    using ECDSA for bytes32;
    using MessageHashUtils for bytes32;

    // ============ Roles ============
    bytes32 public constant ORACLE_OPERATOR = keccak256("ORACLE_OPERATOR");
    bytes32 public constant DATA_PROVIDER = keccak256("DATA_PROVIDER");

    // ============ Structs ============

    struct DeedRecord {
        bytes32 propertyId;
        string parcelNumber;        // APN/PIN
        string jurisdiction;        // County, State
        bytes32 deedHash;           // Hash of deed document
        string grantorName;         // Seller
        string granteeName;         // Buyer
        uint256 recordingDate;
        string documentNumber;      // Recording reference
        uint256 considerationAmount;
        DeedType deedType;
        bool isVerified;
        uint256 verifiedAt;
    }

    struct LienRecord {
        bytes32 propertyId;
        bytes32 lienId;
        LienType lienType;
        address lienHolder;
        uint256 amount;
        uint256 priority;           // 1 = first, 2 = second, etc.
        uint256 recordingDate;
        uint256 maturityDate;
        bool isActive;
        bool isVerified;
    }

    struct OwnershipChain {
        bytes32 propertyId;
        bytes32[] previousOwners;   // Hashes of previous deed records
        uint256 chainDepth;         // How many transfers back verified
        uint256 verifiedAt;
        bool hasGaps;               // Any missing links
    }

    struct TitleStatus {
        bytes32 propertyId;
        bool isMarketable;          // Clean title
        bool hasDefects;
        string[] defectDescriptions;
        uint256 lastTitleSearchDate;
        address titleCompany;
        bytes32 titlePolicyHash;
    }

    enum DeedType {
        WARRANTY,
        QUITCLAIM,
        SPECIAL_WARRANTY,
        GRANT,
        BARGAIN_SALE,
        TRUSTEE
    }

    enum LienType {
        MORTGAGE,
        DEED_OF_TRUST,
        MECHANICS,
        TAX,
        JUDGMENT,
        HOA,
        IRS,
        OTHER
    }

    // ============ State ============
    mapping(bytes32 => DeedRecord) public deedRecords;
    mapping(bytes32 => LienRecord[]) public propertyLiens;
    mapping(bytes32 => OwnershipChain) public ownershipChains;
    mapping(bytes32 => TitleStatus) public titleStatuses;
    mapping(string => bool) public supportedJurisdictions;
    mapping(address => bool) public trustedProviders;

    // Data freshness requirements
    uint256 public constant MAX_DATA_AGE = 30 days;
    uint256 public constant MIN_CHAIN_DEPTH = 3; // Minimum ownership lookback

    // ============ Events ============
    event DeedRecorded(bytes32 indexed propertyId, string parcelNumber, string jurisdiction);
    event LienRecorded(bytes32 indexed propertyId, bytes32 lienId, LienType lienType, uint256 amount);
    event LienReleased(bytes32 indexed propertyId, bytes32 lienId);
    event OwnershipChainVerified(bytes32 indexed propertyId, uint256 chainDepth);
    event TitleSearchCompleted(bytes32 indexed propertyId, bool isMarketable);
    event JurisdictionAdded(string jurisdiction);
    event DataProviderAdded(address provider);

    // ============ Constructor ============
    constructor() {
        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
        _grantRole(ORACLE_OPERATOR, msg.sender);
        
        // Initialize common jurisdictions
        _initializeJurisdictions();
    }

    // ============ Deed Recording ============

    /**
     * @notice Record a deed from county recorder data
     */
    function recordDeed(
        bytes32 propertyId,
        string calldata parcelNumber,
        string calldata jurisdiction,
        bytes32 deedHash,
        string calldata grantorName,
        string calldata granteeName,
        uint256 recordingDate,
        string calldata documentNumber,
        uint256 considerationAmount,
        DeedType deedType,
        bytes calldata providerSignature
    ) external onlyRole(DATA_PROVIDER) {
        // Verify jurisdiction supported
        require(supportedJurisdictions[jurisdiction], "Jurisdiction not supported");

        // Verify signature from trusted provider
        bytes32 messageHash = keccak256(abi.encodePacked(
            propertyId, parcelNumber, jurisdiction, deedHash, recordingDate
        ));
        require(_verifyProviderSignature(messageHash, providerSignature), "Invalid provider signature");

        deedRecords[propertyId] = DeedRecord({
            propertyId: propertyId,
            parcelNumber: parcelNumber,
            jurisdiction: jurisdiction,
            deedHash: deedHash,
            grantorName: grantorName,
            granteeName: granteeName,
            recordingDate: recordingDate,
            documentNumber: documentNumber,
            considerationAmount: considerationAmount,
            deedType: deedType,
            isVerified: true,
            verifiedAt: block.timestamp
        });

        emit DeedRecorded(propertyId, parcelNumber, jurisdiction);
    }

    // ============ Lien Recording ============

    /**
     * @notice Record a lien against property
     */
    function recordLien(
        bytes32 propertyId,
        bytes32 lienId,
        LienType lienType,
        address lienHolder,
        uint256 amount,
        uint256 priority,
        uint256 recordingDate,
        uint256 maturityDate,
        bytes calldata providerSignature
    ) external onlyRole(DATA_PROVIDER) {
        bytes32 messageHash = keccak256(abi.encodePacked(
            propertyId, lienId, uint8(lienType), amount, priority
        ));
        require(_verifyProviderSignature(messageHash, providerSignature), "Invalid provider signature");

        propertyLiens[propertyId].push(LienRecord({
            propertyId: propertyId,
            lienId: lienId,
            lienType: lienType,
            lienHolder: lienHolder,
            amount: amount,
            priority: priority,
            recordingDate: recordingDate,
            maturityDate: maturityDate,
            isActive: true,
            isVerified: true
        }));

        emit LienRecorded(propertyId, lienId, lienType, amount);
    }

    /**
     * @notice Release a lien
     */
    function releaseLien(
        bytes32 propertyId,
        bytes32 lienId,
        bytes calldata providerSignature
    ) external onlyRole(DATA_PROVIDER) {
        bytes32 messageHash = keccak256(abi.encodePacked(propertyId, lienId, "RELEASE"));
        require(_verifyProviderSignature(messageHash, providerSignature), "Invalid provider signature");

        LienRecord[] storage liens = propertyLiens[propertyId];
        for (uint i = 0; i < liens.length; i++) {
            if (liens[i].lienId == lienId) {
                liens[i].isActive = false;
                emit LienReleased(propertyId, lienId);
                break;
            }
        }
    }

    // ============ Ownership Chain ============

    /**
     * @notice Verify ownership chain
     */
    function verifyOwnershipChain(
        bytes32 propertyId,
        bytes32[] calldata previousOwners,
        bool hasGaps,
        bytes calldata providerSignature
    ) external onlyRole(DATA_PROVIDER) {
        bytes32 messageHash = keccak256(abi.encodePacked(
            propertyId, previousOwners.length, hasGaps
        ));
        require(_verifyProviderSignature(messageHash, providerSignature), "Invalid provider signature");

        ownershipChains[propertyId] = OwnershipChain({
            propertyId: propertyId,
            previousOwners: previousOwners,
            chainDepth: previousOwners.length,
            verifiedAt: block.timestamp,
            hasGaps: hasGaps
        });

        emit OwnershipChainVerified(propertyId, previousOwners.length);
    }

    // ============ Title Status ============

    /**
     * @notice Record title search results
     */
    function recordTitleSearch(
        bytes32 propertyId,
        bool isMarketable,
        bool hasDefects,
        string[] calldata defectDescriptions,
        bytes32 titlePolicyHash,
        bytes calldata providerSignature
    ) external onlyRole(DATA_PROVIDER) {
        bytes32 messageHash = keccak256(abi.encodePacked(
            propertyId, isMarketable, hasDefects, titlePolicyHash
        ));
        require(_verifyProviderSignature(messageHash, providerSignature), "Invalid provider signature");

        titleStatuses[propertyId] = TitleStatus({
            propertyId: propertyId,
            isMarketable: isMarketable,
            hasDefects: hasDefects,
            defectDescriptions: defectDescriptions,
            lastTitleSearchDate: block.timestamp,
            titleCompany: msg.sender,
            titlePolicyHash: titlePolicyHash
        });

        emit TitleSearchCompleted(propertyId, isMarketable);
    }

    // ============ Query Functions ============

    /**
     * @notice Get complete title status for Truth Engine
     */
    function getTitleStatus(bytes32 propertyId) 
        external 
        view 
        returns (
            bool isMarketable,
            bool hasActiveLiens,
            uint256 totalLienAmount,
            uint256 lienCount,
            bool chainVerified,
            bool dataFresh
        ) 
    {
        TitleStatus storage title = titleStatuses[propertyId];
        isMarketable = title.isMarketable;
        
        // Count active liens
        LienRecord[] storage liens = propertyLiens[propertyId];
        for (uint i = 0; i < liens.length; i++) {
            if (liens[i].isActive) {
                hasActiveLiens = true;
                totalLienAmount += liens[i].amount;
                lienCount++;
            }
        }
        
        // Check ownership chain
        OwnershipChain storage chain = ownershipChains[propertyId];
        chainVerified = chain.chainDepth >= MIN_CHAIN_DEPTH && !chain.hasGaps;
        
        // Check data freshness
        dataFresh = block.timestamp <= title.lastTitleSearchDate + MAX_DATA_AGE;
    }

    /**
     * @notice Get all active liens for property
     */
    function getActiveLiens(bytes32 propertyId) 
        external 
        view 
        returns (LienRecord[] memory activeLiens) 
    {
        LienRecord[] storage allLiens = propertyLiens[propertyId];
        uint256 activeCount = 0;
        
        // Count active liens
        for (uint i = 0; i < allLiens.length; i++) {
            if (allLiens[i].isActive) activeCount++;
        }
        
        // Build array
        activeLiens = new LienRecord[](activeCount);
        uint256 j = 0;
        for (uint i = 0; i < allLiens.length; i++) {
            if (allLiens[i].isActive) {
                activeLiens[j] = allLiens[i];
                j++;
            }
        }
    }

    /**
     * @notice Get lien holders for FTH enforcement
     */
    function getLienHolders(bytes32 propertyId) external view returns (address[] memory) {
        LienRecord[] storage allLiens = propertyLiens[propertyId];
        uint256 activeCount = 0;
        
        for (uint i = 0; i < allLiens.length; i++) {
            if (allLiens[i].isActive) activeCount++;
        }
        
        address[] memory holders = new address[](activeCount);
        uint256 j = 0;
        for (uint i = 0; i < allLiens.length; i++) {
            if (allLiens[i].isActive) {
                holders[j] = allLiens[i].lienHolder;
                j++;
            }
        }
        
        return holders;
    }

    /**
     * @notice Check if deed data is fresh
     */
    function isDeedDataFresh(bytes32 propertyId) external view returns (bool) {
        DeedRecord storage deed = deedRecords[propertyId];
        return deed.isVerified && block.timestamp <= deed.verifiedAt + MAX_DATA_AGE;
    }

    // ============ Admin Functions ============

    function addJurisdiction(string calldata jurisdiction) external onlyRole(ORACLE_OPERATOR) {
        supportedJurisdictions[jurisdiction] = true;
        emit JurisdictionAdded(jurisdiction);
    }

    function addDataProvider(address provider) external onlyRole(DEFAULT_ADMIN_ROLE) {
        trustedProviders[provider] = true;
        _grantRole(DATA_PROVIDER, provider);
        emit DataProviderAdded(provider);
    }

    function removeDataProvider(address provider) external onlyRole(DEFAULT_ADMIN_ROLE) {
        trustedProviders[provider] = false;
        _revokeRole(DATA_PROVIDER, provider);
    }

    // ============ Internal Functions ============

    function _verifyProviderSignature(bytes32 messageHash, bytes calldata signature) 
        internal 
        view 
        returns (bool) 
    {
        address signer = messageHash.toEthSignedMessageHash().recover(signature);
        return trustedProviders[signer];
    }

    function _initializeJurisdictions() internal {
        // Major US states
        supportedJurisdictions["CA"] = true;
        supportedJurisdictions["NY"] = true;
        supportedJurisdictions["TX"] = true;
        supportedJurisdictions["FL"] = true;
        supportedJurisdictions["IL"] = true;
        supportedJurisdictions["PA"] = true;
        supportedJurisdictions["OH"] = true;
        supportedJurisdictions["GA"] = true;
        supportedJurisdictions["NC"] = true;
        supportedJurisdictions["MI"] = true;
    }
}
