// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {AccessControl} from "../utils/AccessControl.sol";
import {IERC20} from "../utils/IERC20.sol";
import {SafeERC20} from "../utils/SafeERC20.sol";
import {ReentrancyGuard} from "../utils/ReentrancyGuard.sol";

contract InsuranceFund is AccessControl, ReentrancyGuard {
    using SafeERC20 for IERC20;

    bytes32 public constant CLEARING_ROLE = keccak256("CLEARING_ROLE");
    bytes32 public constant FUND_ADMIN_ROLE = keccak256("FUND_ADMIN_ROLE");

    IERC20 public immutable collateral;
    uint256 public balance;

    event Donated(address indexed from, uint256 amount);
    event Covered(address indexed to, uint256 amount);
    event Withdrawn(address indexed to, uint256 amount);

    error InsufficientBalance(uint256 requested, uint256 available);

    constructor(IERC20 collateral_) {
        collateral = collateral_;
        _grantRole(FUND_ADMIN_ROLE, msg.sender);
    }

    function donate(uint256 amount) external nonReentrant {
        collateral.safeTransferFrom(msg.sender, address(this), amount);
        balance += amount;
        emit Donated(msg.sender, amount);
    }

    function credit(uint256 amount) external onlyRole(CLEARING_ROLE) {
        balance += amount;
        emit Donated(msg.sender, amount);
    }

    function cover(address to, uint256 amount) external onlyRole(CLEARING_ROLE) nonReentrant returns (uint256 paid) {
        paid = amount > balance ? balance : amount;
        if (paid == 0) return 0;
        balance -= paid;
        collateral.safeTransfer(to, paid);
        emit Covered(to, paid);
    }

    function withdraw(address to, uint256 amount) external onlyRole(FUND_ADMIN_ROLE) nonReentrant {
        if (amount > balance) revert InsufficientBalance(amount, balance);
        balance -= amount;
        collateral.safeTransfer(to, amount);
        emit Withdrawn(to, amount);
    }
}
