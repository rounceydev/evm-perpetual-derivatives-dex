// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {Types} from "../src/libraries/Types.sol";
import {PositionMath} from "../src/libraries/PositionMath.sol";
import {FundingMath} from "../src/libraries/FundingMath.sol";
import {MarginMath} from "../src/libraries/MarginMath.sol";

contract PositionMathTest is Test {
    function testIncreaseLongAveragesEntry() public pure {
        Types.Position memory position =
            Types.Position({size: 1e18, entryPrice: 100e18, lastFundingIndex: 0, isolatedMargin: 0, isolated: false});
        (Types.Position memory next, int256 pnl) = PositionMath.applyFill(position, 1e18, 120e18);
        assertEq(next.size, 2e18);
        assertEq(next.entryPrice, 110e18);
        assertEq(pnl, 0);
    }

    function testPartialCloseRealizesPnl() public pure {
        Types.Position memory position =
            Types.Position({size: 2e18, entryPrice: 100e18, lastFundingIndex: 0, isolatedMargin: 0, isolated: false});
        (Types.Position memory next, int256 pnl) = PositionMath.applyFill(position, -1e18, 130e18);
        assertEq(next.size, 1e18);
        assertEq(next.entryPrice, 100e18);
        assertEq(pnl, 30e18);
    }

    function testFundingPremiumSign() public pure {
        int256 premium = FundingMath.premium(101e18, 100e18);
        assertGt(premium, 0);
        int256 rate = FundingMath.hourlyRate(101e18, 100e18, 5e15);
        assertGt(rate, 0);
    }

    function testMarginRequirement() public pure {
        uint256 required = MarginMath.requirement(100_000e18, 5e16);
        assertEq(required, 5_000e18);
        assertTrue(MarginMath.isHealthy(5_000e18, required));
        assertFalse(MarginMath.isHealthy(4_999e18, required));
    }
}
