// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {AccessControl} from "../utils/AccessControl.sol";
import {IOracle} from "../interfaces/IOracle.sol";

/// @notice Routes market prices to registered oracles and enforces freshness.
contract OracleRouter is AccessControl, IOracle {
    bytes32 public constant ORACLE_ADMIN_ROLE = keccak256("ORACLE_ADMIN_ROLE");

    struct Feed {
        address oracle;
        uint256 maxStaleness;
        uint256 maxDeviationBps;
        uint256 lastPrice;
    }

    mapping(bytes32 => Feed) public feeds;

    event FeedSet(bytes32 indexed marketId, address oracle, uint256 maxStaleness);

    error UnknownMarket(bytes32 marketId);
    error StalePrice(bytes32 marketId, uint256 updatedAt);
    error InvalidPrice(bytes32 marketId);
    error DeviationTooLarge(bytes32 marketId, uint256 previous, uint256 next);

    constructor() {
        _grantRole(ORACLE_ADMIN_ROLE, msg.sender);
    }

    function setFeed(bytes32 marketId, address oracle, uint256 maxStaleness, uint256 maxDeviationBps)
        external
        onlyRole(ORACLE_ADMIN_ROLE)
    {
        feeds[marketId] = Feed({
            oracle: oracle,
            maxStaleness: maxStaleness,
            maxDeviationBps: maxDeviationBps,
            lastPrice: 0
        });
        emit FeedSet(marketId, oracle, maxStaleness);
    }

    function getPrice(bytes32 marketId) public view override returns (uint256 price, uint256 updatedAt) {
        Feed memory feed = feeds[marketId];
        if (feed.oracle == address(0)) revert UnknownMarket(marketId);
        (price, updatedAt) = IOracle(feed.oracle).getPrice(marketId);
        if (price == 0) revert InvalidPrice(marketId);
        if (block.timestamp - updatedAt > feed.maxStaleness) revert StalePrice(marketId, updatedAt);
    }

    function getIndexPrice(bytes32 marketId) public view override returns (uint256 price, uint256 updatedAt) {
        Feed memory feed = feeds[marketId];
        if (feed.oracle == address(0)) revert UnknownMarket(marketId);
        (price, updatedAt) = IOracle(feed.oracle).getIndexPrice(marketId);
        if (price == 0) revert InvalidPrice(marketId);
        if (block.timestamp - updatedAt > feed.maxStaleness) revert StalePrice(marketId, updatedAt);
    }

    function poke(bytes32 marketId) external returns (uint256 price) {
        uint256 updatedAt;
        (price, updatedAt) = getPrice(marketId);
        Feed storage feed = feeds[marketId];
        if (feed.lastPrice != 0 && feed.maxDeviationBps != 0) {
            uint256 previous = feed.lastPrice;
            uint256 diff = price > previous ? price - previous : previous - price;
            if ((diff * 10_000) / previous > feed.maxDeviationBps) {
                revert DeviationTooLarge(marketId, previous, price);
            }
        }
        feed.lastPrice = price;
        updatedAt;
    }
}
