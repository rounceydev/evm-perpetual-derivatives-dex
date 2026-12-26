// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {AccessControl} from "../utils/AccessControl.sol";
import {IERC20} from "../utils/IERC20.sol";
import {SafeERC20} from "../utils/SafeERC20.sol";
import {ReentrancyGuard} from "../utils/ReentrancyGuard.sol";

/// @notice Pooled collateral custody. Per-account ledgers live in ClearingHouse.
contract Vault is AccessControl, ReentrancyGuard {
    using SafeERC20 for IERC20;

    bytes32 public constant CLEARING_ROLE = keccak256("CLEARING_ROLE");

    IERC20 public immutable collateral;
    uint8 public immutable tokenDecimals;
    uint256 public totalDeposits;

    event Deposited(address indexed trader, uint256 tokenAmount, uint256 internalAmount);
    event Withdrawn(address indexed trader, uint256 tokenAmount, uint256 internalAmount);

    error InvalidAmount();
    error InsufficientBalance();

    constructor(IERC20 collateral_) {
        collateral = collateral_;
        tokenDecimals = collateral_.decimals();
    }

    function toInternal(uint256 tokenAmount) public view returns (uint256) {
        if (tokenDecimals == 18) return tokenAmount;
        if (tokenDecimals < 18) return tokenAmount * (10 ** (18 - tokenDecimals));
        return tokenAmount / (10 ** (tokenDecimals - 18));
    }

    function toToken(uint256 internalAmount) public view returns (uint256) {
        if (tokenDecimals == 18) return internalAmount;
        if (tokenDecimals < 18) return internalAmount / (10 ** (18 - tokenDecimals));
        return internalAmount * (10 ** (tokenDecimals - 18));
    }

    function deposit(address trader, uint256 tokenAmount)
        external
        onlyRole(CLEARING_ROLE)
        nonReentrant
        returns (uint256)
    {
        if (tokenAmount == 0) revert InvalidAmount();
        collateral.safeTransferFrom(trader, address(this), tokenAmount);
        uint256 internalAmount = toInternal(tokenAmount);
        totalDeposits += internalAmount;
        emit Deposited(trader, tokenAmount, internalAmount);
        return internalAmount;
    }

    function withdraw(address trader, uint256 internalAmount)
        external
        onlyRole(CLEARING_ROLE)
        nonReentrant
        returns (uint256)
    {
        if (internalAmount == 0) revert InvalidAmount();
        if (totalDeposits < internalAmount) revert InsufficientBalance();
        uint256 tokenAmount = toToken(internalAmount);
        totalDeposits -= internalAmount;
        collateral.safeTransfer(trader, tokenAmount);
        emit Withdrawn(trader, tokenAmount, internalAmount);
        return tokenAmount;
    }

    function payout(address to, uint256 internalAmount) external onlyRole(CLEARING_ROLE) nonReentrant {
        if (internalAmount == 0) revert InvalidAmount();
        if (totalDeposits < internalAmount) revert InsufficientBalance();
        totalDeposits -= internalAmount;
        collateral.safeTransfer(to, toToken(internalAmount));
    }
}
