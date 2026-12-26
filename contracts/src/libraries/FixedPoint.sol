// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @notice 18-decimal fixed point helpers used across margin, funding, and PnL math.
library FixedPoint {
    uint256 internal constant ONE = 1e18;
    uint256 internal constant BPS = 10_000;

    error DivisionByZero();

    function mulDown(uint256 a, uint256 b) internal pure returns (uint256) {
        return (a * b) / ONE;
    }

    function mulUp(uint256 a, uint256 b) internal pure returns (uint256) {
        uint256 product = a * b;
        return product == 0 ? 0 : ((product - 1) / ONE) + 1;
    }

    function divDown(uint256 a, uint256 b) internal pure returns (uint256) {
        if (b == 0) revert DivisionByZero();
        return (a * ONE) / b;
    }

    function divUp(uint256 a, uint256 b) internal pure returns (uint256) {
        if (b == 0) revert DivisionByZero();
        uint256 scaled = a * ONE;
        return scaled == 0 ? 0 : ((scaled - 1) / b) + 1;
    }

    function bpsDown(uint256 amount, uint256 bps) internal pure returns (uint256) {
        return (amount * bps) / BPS;
    }

    function abs(int256 x) internal pure returns (uint256) {
        return uint256(x >= 0 ? x : -x);
    }

    function min(uint256 a, uint256 b) internal pure returns (uint256) {
        return a < b ? a : b;
    }

    function max(uint256 a, uint256 b) internal pure returns (uint256) {
        return a > b ? a : b;
    }

    function clamp(int256 value, int256 minValue, int256 maxValue) internal pure returns (int256) {
        if (value < minValue) return minValue;
        if (value > maxValue) return maxValue;
        return value;
    }
}
