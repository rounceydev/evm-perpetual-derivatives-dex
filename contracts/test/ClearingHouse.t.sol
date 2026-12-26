// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {MockUSDC} from "../src/mocks/MockUSDC.sol";
import {MockOracle} from "../src/mocks/MockOracle.sol";
import {OracleRouter} from "../src/oracle/OracleRouter.sol";
import {MarketRegistry} from "../src/core/MarketRegistry.sol";
import {Vault} from "../src/core/Vault.sol";
import {InsuranceFund} from "../src/core/InsuranceFund.sol";
import {ClearingHouse} from "../src/core/ClearingHouse.sol";
import {IERC20} from "../src/utils/IERC20.sol";
import {Types} from "../src/libraries/Types.sol";
import {PositionMath} from "../src/libraries/PositionMath.sol";
import {FixedPoint} from "../src/libraries/FixedPoint.sol";

contract ClearingHouseTest is Test {
    MockUSDC usdc;
    MockOracle mockOracle;
    OracleRouter oracle;
    MarketRegistry registry;
    Vault vault;
    InsuranceFund insurance;
    ClearingHouse clearing;

    uint256 makerPk = 0xA11CE;
    uint256 takerPk = 0xB0B;
    address maker;
    address taker;
    bytes32 btc = keccak256("BTC-USD");

    function setUp() public {
        maker = vm.addr(makerPk);
        taker = vm.addr(takerPk);

        usdc = new MockUSDC();
        mockOracle = new MockOracle();
        oracle = new OracleRouter();
        registry = new MarketRegistry();
        vault = new Vault(IERC20(address(usdc)));
        insurance = new InsuranceFund(IERC20(address(usdc)));
        clearing = new ClearingHouse(vault, registry, oracle, insurance, IERC20(address(usdc)));

        vault.grantRole(vault.CLEARING_ROLE(), address(clearing));
        insurance.grantRole(insurance.CLEARING_ROLE(), address(clearing));

        mockOracle.setPrice(btc, 65_000e18);
        oracle.setFeed(btc, address(mockOracle), 1 hours, 5_000);
        registry.listMarket(
            Types.Market({
                id: btc,
                symbol: "BTC-USD",
                oracle: address(mockOracle),
                tickSize: 1e16,
                stepSize: 1e14,
                initialMarginRatio: 5e16,
                maintenanceMarginRatio: 25e15,
                maxLeverage: 20,
                maxOpenInterest: 1_000_000e18,
                makerFeeBps: 2,
                takerFeeBps: 5,
                liquidationPenaltyBps: 100,
                maxFundingRate: 5e15,
                active: true,
                reduceOnly: false
            })
        );

        usdc.mint(maker, 1_000_000e6);
        usdc.mint(taker, 1_000_000e6);

        vm.prank(maker);
        usdc.approve(address(vault), type(uint256).max);
        vm.prank(taker);
        usdc.approve(address(vault), type(uint256).max);

        vm.prank(maker);
        clearing.deposit(100_000e6);
        vm.prank(taker);
        clearing.deposit(100_000e6);
    }

    function testDepositCreditsInternalCollateral() public view {
        (uint256 collateral,,) = clearing.accounts(maker);
        assertEq(collateral, 100_000e18);
    }

    function testWithdrawFreeCollateral() public {
        vm.prank(maker);
        clearing.withdraw(10_000e18);
        (uint256 collateral,,) = clearing.accounts(maker);
        assertEq(collateral, 90_000e18);
        assertEq(usdc.balanceOf(maker), 910_000e6);
    }

    function testSettleLimitFillOpensPositions() public {
        Types.Order memory makerOrder = _order(maker, Types.SIDE_SELL, 65_000e18, 1e18, 1);
        Types.Order memory takerOrder = _order(taker, Types.SIDE_BUY, 65_000e18, 1e18, 1);

        Types.Fill[] memory fills = new Types.Fill[](1);
        fills[0] = Types.Fill({
            maker: makerOrder,
            makerSig: _sign(makerPk, makerOrder),
            taker: takerOrder,
            takerSig: _sign(takerPk, takerOrder),
            fillSize: 1e18,
            fillPrice: 65_000e18
        });

        clearing.settleFills(fills);

        Types.Position memory makerPos = clearing.getPosition(maker, btc);
        Types.Position memory takerPos = clearing.getPosition(taker, btc);
        assertEq(makerPos.size, -1e18);
        assertEq(takerPos.size, 1e18);
        assertEq(makerPos.entryPrice, 65_000e18);
        assertEq(takerPos.entryPrice, 65_000e18);
    }

    function testRejectsSelfTrade() public {
        Types.Order memory a = _order(maker, Types.SIDE_SELL, 65_000e18, 1e18, 1);
        Types.Order memory b = _order(maker, Types.SIDE_BUY, 65_000e18, 1e18, 2);
        Types.Fill[] memory fills = new Types.Fill[](1);
        fills[0] = Types.Fill({
            maker: a,
            makerSig: _sign(makerPk, a),
            taker: b,
            takerSig: _sign(makerPk, b),
            fillSize: 1e18,
            fillPrice: 65_000e18
        });
        vm.expectRevert(ClearingHouse.SelfTrade.selector);
        clearing.settleFills(fills);
    }

    function testUnrealizedPnlMovesWithMark() public {
        testSettleLimitFillOpensPositions();
        mockOracle.setPrice(btc, 66_000e18);
        int256 longEquity = clearing.getAccountEquity(taker);
        int256 shortEquity = clearing.getAccountEquity(maker);
        assertGt(longEquity, 100_000e18);
        assertLt(shortEquity, 100_000e18);
    }

    function testPositionMathFlip() public pure {
        Types.Position memory position =
            Types.Position({size: 1e18, entryPrice: 100e18, lastFundingIndex: 0, isolatedMargin: 0, isolated: false});
        (Types.Position memory next, int256 pnl) = PositionMath.applyFill(position, -2e18, 110e18);
        assertEq(next.size, -1e18);
        assertEq(next.entryPrice, 110e18);
        assertEq(pnl, 10e18);
    }

    function testFixedPointMulDown() public pure {
        assertEq(FixedPoint.mulDown(2e18, 3e18), 6e18);
    }

    function _order(address trader, uint8 side, uint256 price, uint256 size, uint256 nonce)
        internal
        view
        returns (Types.Order memory)
    {
        return Types.Order({
            trader: trader,
            marketId: btc,
            side: side,
            orderType: Types.ORDER_LIMIT,
            price: price,
            size: size,
            expiry: block.timestamp + 1 days,
            nonce: nonce,
            flags: 0
        });
    }

    function _sign(uint256 pk, Types.Order memory order) internal view returns (bytes memory) {
        bytes32 digest = clearing.hashOrder(order);
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(pk, digest);
        return abi.encodePacked(r, s, v);
    }
}
