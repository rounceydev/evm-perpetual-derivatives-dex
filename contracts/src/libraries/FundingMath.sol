// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {FixedPoint} from "./FixedPoint.sol";

library FundingMath {
    uint256 internal constant FUNDING_INTERVAL = 1 hours;

    /// @notice Premium of mark over index, scaled to 1e18.
    function premium(uint256 markPrice, uint256 indexPrice) internal pure returns (int256) {
        if (indexPrice == 0) return 0;
        return (int256(markPrice) - int256(indexPrice)) * int256(FixedPoint.ONE) / int256(indexPrice);
    }

    /// @notice Hourly funding rate clamped to +/- maxRate.
    function hourlyRate(uint256 markPrice, uint256 indexPrice, uint256 maxRate) internal pure returns (int256) {
        int256 raw = premium(markPrice, indexPrice) / 8;
        return FixedPoint.clamp(raw, -int256(maxRate), int256(maxRate));
    }

    function nextIndex(int256 currentIndex, int256 rate, uint256 markPrice, uint256 elapsed) internal pure returns (int256) {
        if (elapsed == 0) return currentIndex;
        int256 delta = (rate * int256(markPrice) * int256(elapsed)) / int256(FUNDING_INTERVAL) / int256(FixedPoint.ONE);
        return currentIndex + delta;
    }
}
