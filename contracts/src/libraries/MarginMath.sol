// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {FixedPoint} from "./FixedPoint.sol";

library MarginMath {
    function equity(uint256 collateral, int256 unrealizedPnl, int256 pendingFunding) internal pure returns (int256) {
        return int256(collateral) + unrealizedPnl - pendingFunding;
    }

    function requirement(uint256 notionalValue, uint256 ratio) internal pure returns (uint256) {
        return FixedPoint.mulUp(notionalValue, ratio);
    }

    function isHealthy(int256 accountEquity, uint256 requiredMargin) internal pure returns (bool) {
        return accountEquity >= int256(requiredMargin);
    }

    function freeCollateral(int256 accountEquity, uint256 initialMargin) internal pure returns (uint256) {
        if (accountEquity <= int256(initialMargin)) return 0;
        return uint256(accountEquity) - initialMargin;
    }

    function marginRatio(int256 accountEquity, uint256 notionalValue) internal pure returns (uint256) {
        if (notionalValue == 0) return type(uint256).max;
        if (accountEquity <= 0) return 0;
        return FixedPoint.divDown(uint256(accountEquity), notionalValue);
    }
}
