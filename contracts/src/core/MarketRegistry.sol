// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {AccessControl} from "../utils/AccessControl.sol";
import {Types} from "../libraries/Types.sol";

contract MarketRegistry is AccessControl {
    bytes32 public constant MARKET_ADMIN_ROLE = keccak256("MARKET_ADMIN_ROLE");

    bytes32[] public marketIds;
    mapping(bytes32 => Types.Market) private _markets;
    mapping(bytes32 => bool) public exists;

    event MarketListed(bytes32 indexed marketId, string symbol);
    event MarketUpdated(bytes32 indexed marketId);
    event MarketStatusChanged(bytes32 indexed marketId, bool active, bool reduceOnly);

    error MarketExists(bytes32 marketId);
    error UnknownMarket(bytes32 marketId);
    error InvalidMarketParams();

    constructor() {
        _grantRole(MARKET_ADMIN_ROLE, msg.sender);
    }

    function listMarket(Types.Market calldata market) external onlyRole(MARKET_ADMIN_ROLE) {
        if (exists[market.id]) revert MarketExists(market.id);
        _validate(market);
        _markets[market.id] = market;
        exists[market.id] = true;
        marketIds.push(market.id);
        emit MarketListed(market.id, market.symbol);
    }

    function updateMarket(Types.Market calldata market) external onlyRole(MARKET_ADMIN_ROLE) {
        if (!exists[market.id]) revert UnknownMarket(market.id);
        _validate(market);
        _markets[market.id] = market;
        emit MarketUpdated(market.id);
    }

    function setStatus(bytes32 marketId, bool active, bool reduceOnly) external onlyRole(MARKET_ADMIN_ROLE) {
        if (!exists[marketId]) revert UnknownMarket(marketId);
        _markets[marketId].active = active;
        _markets[marketId].reduceOnly = reduceOnly;
        emit MarketStatusChanged(marketId, active, reduceOnly);
    }

    function getMarket(bytes32 marketId) external view returns (Types.Market memory) {
        if (!exists[marketId]) revert UnknownMarket(marketId);
        return _markets[marketId];
    }

    function marketCount() external view returns (uint256) {
        return marketIds.length;
    }

    function _validate(Types.Market calldata market) internal pure {
        if (
            market.id == bytes32(0) || market.tickSize == 0 || market.stepSize == 0
                || market.initialMarginRatio == 0 || market.maintenanceMarginRatio == 0
                || market.maintenanceMarginRatio >= market.initialMarginRatio || market.maxLeverage == 0
        ) revert InvalidMarketParams();
    }
}
