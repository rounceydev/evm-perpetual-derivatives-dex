// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console2} from "forge-std/Script.sol";
import {MockUSDC} from "../src/mocks/MockUSDC.sol";
import {MockOracle} from "../src/mocks/MockOracle.sol";
import {OracleRouter} from "../src/oracle/OracleRouter.sol";
import {MarketRegistry} from "../src/core/MarketRegistry.sol";
import {Vault} from "../src/core/Vault.sol";
import {InsuranceFund} from "../src/core/InsuranceFund.sol";
import {ClearingHouse} from "../src/core/ClearingHouse.sol";
import {IERC20} from "../src/utils/IERC20.sol";
import {Types} from "../src/libraries/Types.sol";

contract Deploy is Script {
    function run() external {
        uint256 pk = vm.envUint("DEPLOYER_PRIVATE_KEY");
        address deployer = vm.addr(pk);

        vm.startBroadcast(pk);

        MockUSDC usdc = new MockUSDC();
        MockOracle mockOracle = new MockOracle();
        OracleRouter oracle = new OracleRouter();
        MarketRegistry registry = new MarketRegistry();
        Vault vault = new Vault(IERC20(address(usdc)));
        InsuranceFund insurance = new InsuranceFund(IERC20(address(usdc)));
        ClearingHouse clearing = new ClearingHouse(vault, registry, oracle, insurance, IERC20(address(usdc)));

        vault.grantRole(vault.CLEARING_ROLE(), address(clearing));
        insurance.grantRole(insurance.CLEARING_ROLE(), address(clearing));

        bytes32 btc = keccak256("BTC-USD");
        bytes32 eth = keccak256("ETH-USD");
        bytes32 sol = keccak256("SOL-USD");

        mockOracle.setPrice(btc, 65_000e18);
        mockOracle.setPrice(eth, 3_500e18);
        mockOracle.setPrice(sol, 150e18);

        oracle.setFeed(btc, address(mockOracle), 1 hours, 2_000);
        oracle.setFeed(eth, address(mockOracle), 1 hours, 2_000);
        oracle.setFeed(sol, address(mockOracle), 1 hours, 2_500);

        registry.listMarket(_market(btc, "BTC-USD", 1e16, 1e14, 5e16, 25e15, 20));
        registry.listMarket(_market(eth, "ETH-USD", 1e16, 1e15, 5e16, 25e15, 20));
        registry.listMarket(_market(sol, "SOL-USD", 1e15, 1e16, 1e17, 5e16, 10));

        usdc.mint(deployer, 10_000_000e6);

        vm.stopBroadcast();

        console2.log("USDC", address(usdc));
        console2.log("OracleRouter", address(oracle));
        console2.log("MarketRegistry", address(registry));
        console2.log("Vault", address(vault));
        console2.log("InsuranceFund", address(insurance));
        console2.log("ClearingHouse", address(clearing));
    }

    function _market(
        bytes32 id,
        string memory symbol,
        uint256 tick,
        uint256 step,
        uint256 imr,
        uint256 mmr,
        uint256 maxLev
    ) internal pure returns (Types.Market memory) {
        return Types.Market({
            id: id,
            symbol: symbol,
            oracle: address(0),
            tickSize: tick,
            stepSize: step,
            initialMarginRatio: imr,
            maintenanceMarginRatio: mmr,
            maxLeverage: maxLev,
            maxOpenInterest: 1_000_000e18,
            makerFeeBps: 2,
            takerFeeBps: 5,
            liquidationPenaltyBps: 100,
            maxFundingRate: 5e15,
            active: true,
            reduceOnly: false
        });
    }
}
