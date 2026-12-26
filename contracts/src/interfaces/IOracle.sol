// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

interface IOracle {
    function getPrice(bytes32 marketId) external view returns (uint256 price, uint256 updatedAt);
    function getIndexPrice(bytes32 marketId) external view returns (uint256 price, uint256 updatedAt);
}
