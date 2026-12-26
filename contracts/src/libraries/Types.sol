// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

library Types {
    uint8 internal constant SIDE_BUY = 0;
    uint8 internal constant SIDE_SELL = 1;

    uint8 internal constant ORDER_LIMIT = 0;
    uint8 internal constant ORDER_MARKET = 1;

    uint8 internal constant FLAG_REDUCE_ONLY = 1;
    uint8 internal constant FLAG_POST_ONLY = 2;
    uint8 internal constant FLAG_ISOLATED = 4;

    struct Market {
        bytes32 id;
        string symbol;
        address oracle;
        uint256 tickSize;
        uint256 stepSize;
        uint256 initialMarginRatio;
        uint256 maintenanceMarginRatio;
        uint256 maxLeverage;
        uint256 maxOpenInterest;
        uint256 makerFeeBps;
        uint256 takerFeeBps;
        uint256 liquidationPenaltyBps;
        uint256 maxFundingRate;
        bool active;
        bool reduceOnly;
    }

    struct Position {
        int256 size;
        uint256 entryPrice;
        int256 lastFundingIndex;
        uint256 isolatedMargin;
        bool isolated;
    }

    struct Account {
        uint256 collateral;
        uint256 lockedMargin;
        uint64 lastUpdated;
    }

    struct Order {
        address trader;
        bytes32 marketId;
        uint8 side;
        uint8 orderType;
        uint256 price;
        uint256 size;
        uint256 expiry;
        uint256 nonce;
        uint8 flags;
    }

    struct Fill {
        Order maker;
        bytes makerSig;
        Order taker;
        bytes takerSig;
        uint256 fillSize;
        uint256 fillPrice;
    }

    struct MarketState {
        int256 fundingIndex;
        uint256 lastFundingTime;
        uint256 openInterestLong;
        uint256 openInterestShort;
        uint256 markPrice;
        uint256 indexPrice;
    }
}
