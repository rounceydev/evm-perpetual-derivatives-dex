// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {AccessControl} from "../utils/AccessControl.sol";
import {Pausable} from "../utils/Pausable.sol";
import {ReentrancyGuard} from "../utils/ReentrancyGuard.sol";
import {EIP712} from "../utils/EIP712.sol";
import {ECDSA} from "../utils/ECDSA.sol";
import {IERC20} from "../utils/IERC20.sol";
import {Types} from "../libraries/Types.sol";
import {FixedPoint} from "../libraries/FixedPoint.sol";
import {PositionMath} from "../libraries/PositionMath.sol";
import {MarginMath} from "../libraries/MarginMath.sol";
import {FundingMath} from "../libraries/FundingMath.sol";
import {OrderHash} from "../libraries/OrderHash.sol";
import {Vault} from "./Vault.sol";
import {MarketRegistry} from "./MarketRegistry.sol";
import {InsuranceFund} from "./InsuranceFund.sol";
import {OracleRouter} from "../oracle/OracleRouter.sol";

/// @title ClearingHouse
/// @notice On-chain settlement, margin, funding, and liquidation for a hybrid CLOB perpetual DEX.
contract ClearingHouse is AccessControl, Pausable, ReentrancyGuard, EIP712 {
    using OrderHash for Types.Order;

    bytes32 public constant SETTLER_ROLE = keccak256("SETTLER_ROLE");
    bytes32 public constant KEEPER_ROLE = keccak256("KEEPER_ROLE");
    bytes32 public constant GUARDIAN_ROLE = keccak256("GUARDIAN_ROLE");

    uint256 public constant MAX_MARKETS_PER_ACCOUNT = 8;
    uint256 public constant LIQUIDATOR_SHARE_BPS = 5_000;

    Vault public immutable vault;
    MarketRegistry public immutable registry;
    OracleRouter public immutable oracle;
    InsuranceFund public immutable insuranceFund;
    IERC20 public immutable collateralToken;

    mapping(address => Types.Account) public accounts;
    mapping(address => mapping(bytes32 => Types.Position)) public positions;
    mapping(address => bytes32[]) private _accountMarkets;
    mapping(bytes32 => Types.MarketState) public marketStates;
    mapping(bytes32 => uint256) public filledAmount;
    mapping(bytes32 => bool) public cancelledOrders;
    mapping(address => uint256) public minNonce;

    uint256 public protocolFees;
    uint256 public maxMarketSlippageBps = 50;

    event Deposited(address indexed trader, uint256 amount);
    event Withdrawn(address indexed trader, uint256 amount);
    event OrderCancelled(address indexed trader, bytes32 indexed orderHash);
    event NonceInvalidated(address indexed trader, uint256 minNonce);
    event FillSettled(
        bytes32 indexed marketId,
        address indexed maker,
        address indexed taker,
        uint256 fillSize,
        uint256 fillPrice,
        int256 makerPnl,
        int256 takerPnl
    );
    event FundingUpdated(bytes32 indexed marketId, int256 fundingIndex, int256 rate, uint256 markPrice);
    event Liquidated(
        address indexed trader,
        bytes32 indexed marketId,
        address indexed liquidator,
        uint256 closeSize,
        uint256 markPrice,
        int256 equity
    );
    event BadDebt(address indexed trader, bytes32 indexed marketId, uint256 amount);

    error MarketInactive(bytes32 marketId);
    error InvalidFill();
    error InvalidSignature();
    error OrderExpired();
    error OrderCancelledOrFilled();
    error NonceTooLow();
    error SelfTrade();
    error PriceOutOfBounds();
    error ReduceOnlyViolation();
    error InsufficientMargin();
    error NotLiquidatable();
    error TooManyMarkets();
    error TickSizeViolation();
    error StepSizeViolation();
    error WithdrawExceedsFreeCollateral();
    error FundingTooSoon();

    constructor(
        Vault vault_,
        MarketRegistry registry_,
        OracleRouter oracle_,
        InsuranceFund insuranceFund_,
        IERC20 collateralToken_
    ) EIP712("PerpDEX", "1") {
        vault = vault_;
        registry = registry_;
        oracle = oracle_;
        insuranceFund = insuranceFund_;
        collateralToken = collateralToken_;
        _grantRole(GUARDIAN_ROLE, msg.sender);
        _grantRole(SETTLER_ROLE, msg.sender);
        _grantRole(KEEPER_ROLE, msg.sender);
    }

    function pause() external onlyRole(GUARDIAN_ROLE) {
        _pause();
    }

    function unpause() external onlyRole(GUARDIAN_ROLE) {
        _unpause();
    }

    function deposit(uint256 tokenAmount) external nonReentrant whenNotPaused {
        uint256 credited = vault.deposit(msg.sender, tokenAmount);
        accounts[msg.sender].collateral += credited;
        accounts[msg.sender].lastUpdated = uint64(block.timestamp);
        emit Deposited(msg.sender, credited);
    }

    function withdraw(uint256 internalAmount) external nonReentrant whenNotPaused {
        _realizeAccountFunding(msg.sender);
        int256 equity = getAccountEquity(msg.sender);
        uint256 imr = initialMarginRequired(msg.sender);
        uint256 free = MarginMath.freeCollateral(equity, imr);
        if (internalAmount > free || internalAmount > accounts[msg.sender].collateral) {
            revert WithdrawExceedsFreeCollateral();
        }
        accounts[msg.sender].collateral -= internalAmount;
        vault.withdraw(msg.sender, internalAmount);
        emit Withdrawn(msg.sender, internalAmount);
    }

    function cancelOrder(Types.Order calldata order) external {
        if (order.trader != msg.sender) revert InvalidSignature();
        bytes32 digest = _hashTypedDataV4(order.hash());
        cancelledOrders[digest] = true;
        emit OrderCancelled(msg.sender, digest);
    }

    function invalidateNonce(uint256 newMinNonce) external {
        if (newMinNonce <= minNonce[msg.sender]) revert NonceTooLow();
        minNonce[msg.sender] = newMinNonce;
        emit NonceInvalidated(msg.sender, newMinNonce);
    }

    function settleFills(Types.Fill[] calldata fills) external onlyRole(SETTLER_ROLE) nonReentrant whenNotPaused {
        uint256 length = fills.length;
        for (uint256 i = 0; i < length; ++i) {
            _settleFill(fills[i]);
        }
    }

    function updateFunding(bytes32 marketId) public {
        Types.Market memory market = registry.getMarket(marketId);
        Types.MarketState storage state = marketStates[marketId];
        if (state.lastFundingTime == 0) {
            state.lastFundingTime = block.timestamp;
        }
        uint256 elapsed = block.timestamp - state.lastFundingTime;
        if (elapsed < FundingMath.FUNDING_INTERVAL && msg.sender != address(this)) {
            revert FundingTooSoon();
        }

        (uint256 mark,) = oracle.getPrice(marketId);
        (uint256 index,) = oracle.getIndexPrice(marketId);
        int256 rate = FundingMath.hourlyRate(mark, index, market.maxFundingRate);
        state.fundingIndex = FundingMath.nextIndex(state.fundingIndex, rate, mark, elapsed == 0 ? 1 : elapsed);
        state.lastFundingTime = block.timestamp;
        state.markPrice = mark;
        state.indexPrice = index;
        emit FundingUpdated(marketId, state.fundingIndex, rate, mark);
    }

    function liquidate(address trader, bytes32 marketId) external nonReentrant whenNotPaused {
        _realizeFunding(trader, marketId);
        Types.Market memory market = registry.getMarket(marketId);
        Types.Position storage position = positions[trader][marketId];
        if (position.size == 0) revert NotLiquidatable();

        (uint256 mark,) = oracle.getPrice(marketId);
        int256 equity = _positionEquity(trader, marketId, mark);
        uint256 notionalValue = PositionMath.notional(position.size, mark);
        uint256 mmr = MarginMath.requirement(notionalValue, market.maintenanceMarginRatio);
        if (MarginMath.isHealthy(equity, mmr) && !position.isolated) {
            int256 accountEquity = getAccountEquity(trader);
            uint256 accountMmr = maintenanceMarginRequired(trader);
            if (MarginMath.isHealthy(accountEquity, accountMmr)) revert NotLiquidatable();
        } else if (position.isolated && MarginMath.isHealthy(equity, mmr)) {
            revert NotLiquidatable();
        }

        uint256 closeSize = FixedPoint.abs(position.size);
        int256 signedClose = position.size > 0 ? -int256(closeSize) : int256(closeSize);
        (Types.Position memory next, int256 realized) = PositionMath.applyFill(position, signedClose, mark);
        _applyRealized(trader, marketId, realized);
        _updateOpenInterest(marketId, position.size, next.size);
        if (position.isolated && position.isolatedMargin > 0) {
            accounts[trader].collateral += position.isolatedMargin;
            next.isolatedMargin = 0;
        }
        positions[trader][marketId] = next;

        uint256 penalty = FixedPoint.bpsDown(notionalValue, market.liquidationPenaltyBps);
        uint256 liquidatorCut = FixedPoint.bpsDown(penalty, LIQUIDATOR_SHARE_BPS);
        uint256 insuranceCut = penalty - liquidatorCut;

        if (accounts[trader].collateral >= penalty) {
            accounts[trader].collateral -= penalty;
            accounts[msg.sender].collateral += liquidatorCut;
            protocolFees += insuranceCut;
        } else {
            uint256 remaining = penalty - accounts[trader].collateral;
            accounts[trader].collateral = 0;
            emit BadDebt(trader, marketId, remaining);
        }

        int256 equityAfter = getAccountEquity(trader);
        if (equityAfter < 0) {
            emit BadDebt(trader, marketId, uint256(-equityAfter));
        }

        emit Liquidated(trader, marketId, msg.sender, closeSize, mark, equity);
    }

    function getPosition(address trader, bytes32 marketId) external view returns (Types.Position memory) {
        return positions[trader][marketId];
    }

    function getAccountMarkets(address trader) external view returns (bytes32[] memory) {
        return _accountMarkets[trader];
    }

    function getAccountEquity(address trader) public view returns (int256) {
        int256 equity = int256(accounts[trader].collateral);
        bytes32[] memory markets = _accountMarkets[trader];
        for (uint256 i = 0; i < markets.length; ++i) {
            bytes32 marketId = markets[i];
            Types.Position memory position = positions[trader][marketId];
            if (position.size == 0) continue;
            (uint256 mark,) = oracle.getPrice(marketId);
            equity += PositionMath.unrealizedPnl(position.size, position.entryPrice, mark);
            equity -= PositionMath.fundingPayment(
                position.size, position.lastFundingIndex, marketStates[marketId].fundingIndex
            );
        }
        return equity;
    }

    function initialMarginRequired(address trader) public view returns (uint256 required) {
        bytes32[] memory markets = _accountMarkets[trader];
        for (uint256 i = 0; i < markets.length; ++i) {
            Types.Market memory market = registry.getMarket(markets[i]);
            Types.Position memory position = positions[trader][markets[i]];
            if (position.size == 0) continue;
            (uint256 mark,) = oracle.getPrice(markets[i]);
            required += MarginMath.requirement(PositionMath.notional(position.size, mark), market.initialMarginRatio);
        }
    }

    function maintenanceMarginRequired(address trader) public view returns (uint256 required) {
        bytes32[] memory markets = _accountMarkets[trader];
        for (uint256 i = 0; i < markets.length; ++i) {
            Types.Market memory market = registry.getMarket(markets[i]);
            Types.Position memory position = positions[trader][markets[i]];
            if (position.size == 0) continue;
            (uint256 mark,) = oracle.getPrice(markets[i]);
            required += MarginMath.requirement(PositionMath.notional(position.size, mark), market.maintenanceMarginRatio);
        }
    }

    function hashOrder(Types.Order calldata order) external view returns (bytes32) {
        return _hashTypedDataV4(order.hash());
    }

    function addIsolatedMargin(bytes32 marketId, uint256 amount) external whenNotPaused {
        Types.Position storage position = positions[msg.sender][marketId];
        if (!position.isolated || position.size == 0) revert InvalidFill();
        if (accounts[msg.sender].collateral < amount) revert InsufficientMargin();
        accounts[msg.sender].collateral -= amount;
        position.isolatedMargin += amount;
    }

    function removeIsolatedMargin(bytes32 marketId, uint256 amount) external whenNotPaused {
        Types.Position storage position = positions[msg.sender][marketId];
        if (!position.isolated || position.isolatedMargin < amount) revert InvalidFill();
        position.isolatedMargin -= amount;
        (uint256 mark,) = oracle.getPrice(marketId);
        Types.Market memory market = registry.getMarket(marketId);
        int256 equity = _positionEquity(msg.sender, marketId, mark);
        uint256 required = MarginMath.requirement(PositionMath.notional(position.size, mark), market.initialMarginRatio);
        if (!MarginMath.isHealthy(equity, required)) revert InsufficientMargin();
        accounts[msg.sender].collateral += amount;
    }

    function collectFees(address to) external onlyRole(DEFAULT_ADMIN_ROLE) {
        uint256 amount = protocolFees;
        protocolFees = 0;
        vault.payout(to, amount);
    }

    function _settleFill(Types.Fill calldata fill) internal {
        Types.Order memory maker = fill.maker;
        Types.Order memory taker = fill.taker;
        if (maker.marketId != taker.marketId || maker.side == taker.side) revert InvalidFill();
        if (maker.trader == taker.trader) revert SelfTrade();
        if (fill.fillSize == 0) revert InvalidFill();

        Types.Market memory market = registry.getMarket(maker.marketId);
        if (!market.active) revert MarketInactive(maker.marketId);
        if (fill.fillSize % market.stepSize != 0) revert StepSizeViolation();
        if (fill.fillPrice % market.tickSize != 0) revert TickSizeViolation();

        bytes32 makerDigest = _validateOrder(maker, fill.makerSig, fill.fillSize, fill.fillPrice, market);
        bytes32 takerDigest = _validateOrder(taker, fill.takerSig, fill.fillSize, fill.fillPrice, market);

        filledAmount[makerDigest] += fill.fillSize;
        filledAmount[takerDigest] += fill.fillSize;

        _realizeFunding(maker.trader, maker.marketId);
        _realizeFunding(taker.trader, taker.marketId);

        int256 makerPnl = _applyTrade(maker, fill.fillSize, fill.fillPrice, market, true);
        int256 takerPnl = _applyTrade(taker, fill.fillSize, fill.fillPrice, market, false);

        _assertMargin(maker.trader, maker, market);
        _assertMargin(taker.trader, taker, market);

        emit FillSettled(maker.marketId, maker.trader, taker.trader, fill.fillSize, fill.fillPrice, makerPnl, takerPnl);
    }

    function _validateOrder(
        Types.Order memory order,
        bytes memory signature,
        uint256 fillSize,
        uint256 fillPrice,
        Types.Market memory market
    ) internal view returns (bytes32 digest) {
        if (order.expiry != 0 && block.timestamp > order.expiry) revert OrderExpired();
        if (order.nonce < minNonce[order.trader]) revert NonceTooLow();
        digest = _hashTypedDataV4(order.hash());
        if (cancelledOrders[digest]) revert OrderCancelledOrFilled();
        if (filledAmount[digest] + fillSize > order.size) revert OrderCancelledOrFilled();
        if (ECDSA.recover(digest, signature) != order.trader) revert InvalidSignature();

        if (order.orderType == Types.ORDER_LIMIT) {
            if (order.side == Types.SIDE_BUY && fillPrice > order.price) revert PriceOutOfBounds();
            if (order.side == Types.SIDE_SELL && fillPrice < order.price) revert PriceOutOfBounds();
        } else {
            (uint256 mark,) = oracle.getPrice(order.marketId);
            uint256 maxSlip = FixedPoint.bpsDown(mark, maxMarketSlippageBps);
            if (fillPrice > mark + maxSlip || fillPrice + maxSlip < mark) revert PriceOutOfBounds();
        }

        if (market.reduceOnly || OrderHash.hasFlag(order.flags, Types.FLAG_REDUCE_ONLY)) {
            Types.Position memory position = positions[order.trader][order.marketId];
            int256 signedFill = PositionMath.signedSize(order.side, fillSize);
            if (position.size == 0) revert ReduceOnlyViolation();
            if ((position.size > 0 && signedFill > 0) || (position.size < 0 && signedFill < 0)) {
                revert ReduceOnlyViolation();
            }
            if (FixedPoint.abs(signedFill) > FixedPoint.abs(position.size)) revert ReduceOnlyViolation();
        }

    }

    function _applyTrade(
        Types.Order memory order,
        uint256 fillSize,
        uint256 fillPrice,
        Types.Market memory market,
        bool isMaker
    ) internal returns (int256 realized) {
        _ensureMarketTracked(order.trader, order.marketId);
        Types.Position storage stored = positions[order.trader][order.marketId];
        if (OrderHash.hasFlag(order.flags, Types.FLAG_ISOLATED)) {
            stored.isolated = true;
        }

        int256 signedFill = PositionMath.signedSize(order.side, fillSize);
        Types.Position memory current = stored;
        Types.Position memory next;
        (next, realized) = PositionMath.applyFill(current, signedFill, fillPrice);
        next.lastFundingIndex = marketStates[order.marketId].fundingIndex;
        next.isolated = stored.isolated;

        _updateOpenInterest(order.marketId, current.size, next.size);
        stored.size = next.size;
        stored.entryPrice = next.entryPrice;
        stored.lastFundingIndex = next.lastFundingIndex;
        stored.isolated = next.isolated;
        if (next.size == 0) {
            if (stored.isolatedMargin > 0) {
                accounts[order.trader].collateral += stored.isolatedMargin;
                stored.isolatedMargin = 0;
            }
        } else if (stored.isolated) {
            (uint256 mark,) = oracle.getPrice(order.marketId);
            uint256 required =
                MarginMath.requirement(PositionMath.notional(next.size, mark), market.initialMarginRatio);
            if (stored.isolatedMargin < required) {
                uint256 need = required - stored.isolatedMargin;
                if (accounts[order.trader].collateral < need) revert InsufficientMargin();
                accounts[order.trader].collateral -= need;
                stored.isolatedMargin += need;
            }
        }

        _applyRealized(order.trader, order.marketId, realized);

        uint256 feeBps = isMaker ? market.makerFeeBps : market.takerFeeBps;
        uint256 fee = FixedPoint.bpsDown(PositionMath.notional(signedFill, fillPrice), feeBps);
        if (accounts[order.trader].collateral < fee) revert InsufficientMargin();
        accounts[order.trader].collateral -= fee;
        protocolFees += fee;
    }

    function _assertMargin(address trader, Types.Order memory order, Types.Market memory market) internal view {
        if (OrderHash.hasFlag(order.flags, Types.FLAG_REDUCE_ONLY)) return;
        Types.Position memory position = positions[trader][order.marketId];
        if (position.size == 0) return;
        (uint256 mark,) = oracle.getPrice(order.marketId);
        if (position.isolated) {
            int256 equity = _positionEquity(trader, order.marketId, mark);
            uint256 required = MarginMath.requirement(PositionMath.notional(position.size, mark), market.initialMarginRatio);
            if (!MarginMath.isHealthy(equity, required)) revert InsufficientMargin();
        } else {
            int256 equity = getAccountEquity(trader);
            uint256 required = initialMarginRequired(trader);
            if (!MarginMath.isHealthy(equity, required)) revert InsufficientMargin();
        }
    }

    function _positionEquity(address trader, bytes32 marketId, uint256 mark) internal view returns (int256) {
        Types.Position memory position = positions[trader][marketId];
        if (position.isolated) {
            return int256(position.isolatedMargin) + PositionMath.unrealizedPnl(position.size, position.entryPrice, mark);
        }
        return getAccountEquity(trader);
    }

    function _applyRealized(address trader, bytes32 marketId, int256 realized) internal {
        marketId;
        if (realized >= 0) {
            accounts[trader].collateral += uint256(realized);
        } else {
            uint256 loss = uint256(-realized);
            if (accounts[trader].collateral >= loss) {
                accounts[trader].collateral -= loss;
            } else {
                uint256 deficit = loss - accounts[trader].collateral;
                accounts[trader].collateral = 0;
                emit BadDebt(trader, marketId, deficit);
            }
        }
    }

    function _realizeFunding(address trader, bytes32 marketId) internal {
        Types.Position storage position = positions[trader][marketId];
        if (position.size == 0) {
            position.lastFundingIndex = marketStates[marketId].fundingIndex;
            return;
        }
        int256 payment =
            PositionMath.fundingPayment(position.size, position.lastFundingIndex, marketStates[marketId].fundingIndex);
        position.lastFundingIndex = marketStates[marketId].fundingIndex;
        _applyRealized(trader, marketId, -payment);
    }

    function _realizeAccountFunding(address trader) internal {
        bytes32[] memory markets = _accountMarkets[trader];
        for (uint256 i = 0; i < markets.length; ++i) {
            _realizeFunding(trader, markets[i]);
        }
    }

    function _updateOpenInterest(bytes32 marketId, int256 oldSize, int256 newSize) internal {
        Types.MarketState storage state = marketStates[marketId];
        if (oldSize > 0) state.openInterestLong -= uint256(oldSize);
        if (oldSize < 0) state.openInterestShort -= uint256(-oldSize);
        if (newSize > 0) state.openInterestLong += uint256(newSize);
        if (newSize < 0) state.openInterestShort += uint256(-newSize);

        Types.Market memory market = registry.getMarket(marketId);
        if (state.openInterestLong > market.maxOpenInterest || state.openInterestShort > market.maxOpenInterest) {
            revert InvalidFill();
        }
    }

    function _ensureMarketTracked(address trader, bytes32 marketId) internal {
        bytes32[] storage markets = _accountMarkets[trader];
        for (uint256 i = 0; i < markets.length; ++i) {
            if (markets[i] == marketId) return;
        }
        if (markets.length >= MAX_MARKETS_PER_ACCOUNT) revert TooManyMarkets();
        markets.push(marketId);
    }
}
