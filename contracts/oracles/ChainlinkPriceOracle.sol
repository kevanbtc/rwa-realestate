// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/access/AccessControl.sol";
import "@chainlink/contracts/src/v0.8/shared/interfaces/AggregatorV3Interface.sol";
import "../core/TEVCalculator.sol";

/**
 * @title ChainlinkPriceOracle
 * @notice Integrates Chainlink price feeds for real estate indices
 * @dev Can be used as additional valuation input for TEV
 */
contract ChainlinkPriceOracle is AccessControl {

    // ============ Roles ============
    bytes32 public constant ORACLE_ADMIN = keccak256("ORACLE_ADMIN");

    // ============ Structs ============
    struct PriceFeed {
        address feedAddress;
        string description;
        uint256 heartbeat;          // Max age in seconds
        uint8 decimals;
        bool active;
    }

    struct PropertyIndex {
        bytes32 propertyId;
        bytes32 indexType;          // "CASE_SHILLER", "ZILLOW_HVI", etc.
        int256 baselineValue;       // Value at tokenization
        uint256 baselineTimestamp;
    }

    // ============ State ============
    mapping(bytes32 => PriceFeed) public priceFeeds;         // indexType => feed
    mapping(bytes32 => PropertyIndex) public propertyIndices; // propertyId => index config
    
    TEVCalculator public tevCalculator;

    // ============ Events ============
    event PriceFeedAdded(bytes32 indexed indexType, address feedAddress);
    event PriceFeedUpdated(bytes32 indexed indexType, address feedAddress);
    event PropertyIndexSet(bytes32 indexed propertyId, bytes32 indexType, int256 baselineValue);
    event PriceAdjustment(bytes32 indexed propertyId, int256 indexChange, uint256 adjustedValue);

    // ============ Errors ============
    error StalePrice();
    error InvalidPrice();
    error FeedNotActive();
    error FeedNotFound();

    // ============ Constructor ============
    constructor(address _tevCalculator) {
        tevCalculator = TEVCalculator(_tevCalculator);
        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
        _grantRole(ORACLE_ADMIN, msg.sender);
    }

    // ============ Admin Functions ============

    /**
     * @notice Add a Chainlink price feed for an index type
     * @param indexType Identifier for the index (e.g., keccak256("CASE_SHILLER_NYC"))
     * @param feedAddress Chainlink aggregator address
     * @param description Human-readable description
     * @param heartbeat Maximum age of price data in seconds
     */
    function addPriceFeed(
        bytes32 indexType,
        address feedAddress,
        string calldata description,
        uint256 heartbeat
    ) external onlyRole(ORACLE_ADMIN) {
        AggregatorV3Interface feed = AggregatorV3Interface(feedAddress);
        
        priceFeeds[indexType] = PriceFeed({
            feedAddress: feedAddress,
            description: description,
            heartbeat: heartbeat,
            decimals: feed.decimals(),
            active: true
        });

        emit PriceFeedAdded(indexType, feedAddress);
    }

    /**
     * @notice Deactivate a price feed
     */
    function deactivateFeed(bytes32 indexType) external onlyRole(ORACLE_ADMIN) {
        priceFeeds[indexType].active = false;
    }

    /**
     * @notice Set property index baseline (at tokenization time)
     */
    function setPropertyIndex(
        bytes32 propertyId,
        bytes32 indexType
    ) external onlyRole(ORACLE_ADMIN) {
        PriceFeed storage feed = priceFeeds[indexType];
        if (!feed.active) revert FeedNotActive();

        int256 currentValue = getLatestPrice(indexType);
        
        propertyIndices[propertyId] = PropertyIndex({
            propertyId: propertyId,
            indexType: indexType,
            baselineValue: currentValue,
            baselineTimestamp: block.timestamp
        });

        emit PropertyIndexSet(propertyId, indexType, currentValue);
    }

    // ============ Price Functions ============

    /**
     * @notice Get latest price from Chainlink feed
     */
    function getLatestPrice(bytes32 indexType) public view returns (int256) {
        PriceFeed storage feed = priceFeeds[indexType];
        if (feed.feedAddress == address(0)) revert FeedNotFound();
        if (!feed.active) revert FeedNotActive();

        AggregatorV3Interface priceFeed = AggregatorV3Interface(feed.feedAddress);
        
        (
            uint80 roundId,
            int256 price,
            ,
            uint256 updatedAt,
            uint80 answeredInRound
        ) = priceFeed.latestRoundData();

        // Validate price data
        if (price <= 0) revert InvalidPrice();
        if (answeredInRound < roundId) revert StalePrice();
        if (block.timestamp - updatedAt > feed.heartbeat) revert StalePrice();

        return price;
    }

    /**
     * @notice Calculate index-adjusted value for a property
     * @dev Returns percentage change from baseline (in basis points)
     */
    function getIndexAdjustment(bytes32 propertyId) external view returns (int256 basisPointChange) {
        PropertyIndex storage propIndex = propertyIndices[propertyId];
        if (propIndex.baselineValue == 0) return 0;

        int256 currentValue = getLatestPrice(propIndex.indexType);
        
        // Calculate percentage change in basis points (1 bp = 0.01%)
        // (current - baseline) / baseline * 10000
        basisPointChange = ((currentValue - propIndex.baselineValue) * 10000) / propIndex.baselineValue;
    }

    /**
     * @notice Get suggested TEV adjustment based on index
     * @param propertyId Property to check
     * @param currentTEV Current TEV value
     * @return adjustedTEV TEV adjusted by index change
     */
    function getSuggestedTEV(
        bytes32 propertyId,
        uint256 currentTEV
    ) external view returns (uint256 adjustedTEV) {
        PropertyIndex storage propIndex = propertyIndices[propertyId];
        if (propIndex.baselineValue == 0) return currentTEV;

        int256 currentValue = getLatestPrice(propIndex.indexType);
        
        // Calculate adjustment factor
        // If index went up 10%, new TEV = currentTEV * 1.10
        // If index went down 5%, new TEV = currentTEV * 0.95
        
        if (currentValue >= propIndex.baselineValue) {
            // Index increased
            uint256 increase = uint256(currentValue - propIndex.baselineValue);
            adjustedTEV = currentTEV + (currentTEV * increase / uint256(propIndex.baselineValue));
        } else {
            // Index decreased
            uint256 decrease = uint256(propIndex.baselineValue - currentValue);
            uint256 reduction = currentTEV * decrease / uint256(propIndex.baselineValue);
            adjustedTEV = currentTEV > reduction ? currentTEV - reduction : 0;
        }
    }

    // ============ View Functions ============

    /**
     * @notice Get price feed details
     */
    function getPriceFeed(bytes32 indexType) external view returns (PriceFeed memory) {
        return priceFeeds[indexType];
    }

    /**
     * @notice Get property index configuration
     */
    function getPropertyIndex(bytes32 propertyId) external view returns (PropertyIndex memory) {
        return propertyIndices[propertyId];
    }

    /**
     * @notice Check if price data is fresh
     */
    function isPriceFresh(bytes32 indexType) external view returns (bool) {
        PriceFeed storage feed = priceFeeds[indexType];
        if (feed.feedAddress == address(0) || !feed.active) return false;

        AggregatorV3Interface priceFeed = AggregatorV3Interface(feed.feedAddress);
        (, , , uint256 updatedAt, ) = priceFeed.latestRoundData();
        
        return (block.timestamp - updatedAt) <= feed.heartbeat;
    }

    /**
     * @notice Update TEV calculator reference
     */
    function updateTEVCalculator(address _tevCalculator) external onlyRole(DEFAULT_ADMIN_ROLE) {
        tevCalculator = TEVCalculator(_tevCalculator);
    }
}
