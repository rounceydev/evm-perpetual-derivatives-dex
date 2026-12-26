// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {FixedPoint} from "./FixedPoint.sol";
import {Types} from "./Types.sol";

library PositionMath {
    using FixedPoint for uint256;

    function notional(int256 size, uint256 price) internal pure returns (uint256) {
        return FixedPoint.mulDown(FixedPoint.abs(size), price);
    }

    function unrealizedPnl(int256 size, uint256 entryPrice, uint256 markPrice) internal pure returns (int256) {
        if (size == 0 || entryPrice == 0) return 0;
        int256 delta = int256(markPrice) - int256(entryPrice);
        return (size * delta) / int256(FixedPoint.ONE);
    }

    function fundingPayment(int256 size, int256 lastIndex, int256 currentIndex) internal pure returns (int256) {
        if (size == 0) return 0;
        return (size * (currentIndex - lastIndex)) / int256(FixedPoint.ONE);
    }

    function applyFill(
        Types.Position memory position,
        int256 signedFill,
        uint256 fillPrice
    ) internal pure returns (Types.Position memory next, int256 realizedPnl) {
        next = position;
        int256 oldSize = position.size;
        int256 newSize = oldSize + signedFill;

        if (oldSize == 0) {
            next.size = newSize;
            next.entryPrice = fillPrice;
            return (next, 0);
        }

        bool sameDirection = (oldSize > 0 && signedFill > 0) || (oldSize < 0 && signedFill < 0);
        if (sameDirection) {
            uint256 oldAbs = FixedPoint.abs(oldSize);
            uint256 fillAbs = FixedPoint.abs(signedFill);
            next.entryPrice = ((oldAbs * position.entryPrice) + (fillAbs * fillPrice)) / (oldAbs + fillAbs);
            next.size = newSize;
            return (next, 0);
        }

        uint256 closeAbs = FixedPoint.min(FixedPoint.abs(oldSize), FixedPoint.abs(signedFill));
        int256 closedSize = oldSize > 0 ? int256(closeAbs) : -int256(closeAbs);
        realizedPnl = unrealizedPnl(closedSize, position.entryPrice, fillPrice);

        if (newSize == 0) {
            next.size = 0;
            next.entryPrice = 0;
            next.isolatedMargin = 0;
        } else if ((oldSize > 0 && newSize > 0) || (oldSize < 0 && newSize < 0)) {
            next.size = newSize;
        } else {
            next.size = newSize;
            next.entryPrice = fillPrice;
        }
    }

    function signedSize(uint8 side, uint256 size) internal pure returns (int256) {
        return side == Types.SIDE_BUY ? int256(size) : -int256(size);
    }
}
