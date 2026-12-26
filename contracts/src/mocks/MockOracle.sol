// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IOracle} from "../interfaces/IOracle.sol";

contract MockOracle is IOracle {
    mapping(bytes32 => uint256) public prices;
    mapping(bytes32 => uint256) public updatedAt;
    address public owner;

    error NotOwner();

    constructor() {
        owner = msg.sender;
    }

    function setPrice(bytes32 marketId, uint256 price) external {
        if (msg.sender != owner) revert NotOwner();
        prices[marketId] = price;
        updatedAt[marketId] = block.timestamp;
    }

    function getPrice(bytes32 marketId) external view override returns (uint256 price, uint256 updated) {
        return (prices[marketId], updatedAt[marketId]);
    }

    function getIndexPrice(bytes32 marketId) external view override returns (uint256 price, uint256 updated) {
        return (prices[marketId], updatedAt[marketId]);
    }
}
