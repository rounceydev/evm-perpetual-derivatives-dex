// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

interface IVault {
    function deposit(address trader, uint256 tokenAmount) external returns (uint256);
    function withdraw(address trader, uint256 internalAmount) external returns (uint256);
    function toInternal(uint256 tokenAmount) external view returns (uint256);
    function toToken(uint256 internalAmount) external view returns (uint256);
}
