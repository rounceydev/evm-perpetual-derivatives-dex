// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Types} from "./Types.sol";

library OrderHash {
    bytes32 internal constant ORDER_TYPEHASH = keccak256(
        "Order(address trader,bytes32 marketId,uint8 side,uint8 orderType,uint256 price,uint256 size,uint256 expiry,uint256 nonce,uint8 flags)"
    );

    function hash(Types.Order memory order) internal pure returns (bytes32) {
        return keccak256(
            abi.encode(
                ORDER_TYPEHASH,
                order.trader,
                order.marketId,
                order.side,
                order.orderType,
                order.price,
                order.size,
                order.expiry,
                order.nonce,
                order.flags
            )
        );
    }

    function hasFlag(uint8 flags, uint8 flag) internal pure returns (bool) {
        return flags & flag == flag;
    }
}
