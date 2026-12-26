// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Types} from "../libraries/Types.sol";

interface IClearingHouse {
    function deposit(uint256 amount) external;
    function withdraw(uint256 amount) external;
    function settleFills(Types.Fill[] calldata fills) external;
    function liquidate(address trader, bytes32 marketId) external;
    function updateFunding(bytes32 marketId) external;
    function getAccountEquity(address trader) external view returns (int256);
    function getPosition(address trader, bytes32 marketId) external view returns (Types.Position memory);
}
