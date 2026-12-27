export const ERC20_ABI = [
  "function approve(address spender, uint256 amount) returns (bool)",
  "function allowance(address owner, address spender) view returns (uint256)",
  "function balanceOf(address account) view returns (uint256)",
  "function decimals() view returns (uint8)"
];

export const VAULT_ABI = [
  "function deposit(address trader, uint256 tokenAmount) returns (uint256)",
  "function toInternal(uint256 tokenAmount) view returns (uint256)"
];

export const CLEARING_HOUSE_ABI = [
  "function deposit(uint256 tokenAmount)",
  "function withdraw(uint256 internalAmount)",
  "function cancelOrder((address trader,bytes32 marketId,uint8 side,uint8 orderType,uint256 price,uint256 size,uint256 expiry,uint256 nonce,uint8 flags) order)",
  "function invalidateNonce(uint256 newMinNonce)",
  "function liquidate(address trader, bytes32 marketId)",
  "function updateFunding(bytes32 marketId)",
  "function getAccountEquity(address trader) view returns (int256)",
  "function getPosition(address trader, bytes32 marketId) view returns (int256 size, uint256 entryPrice, int256 lastFundingIndex, uint256 isolatedMargin, bool isolated)",
  "function accounts(address trader) view returns (uint256 collateral, uint256 lockedMargin, uint64 lastUpdated)",
  "function hashOrder((address trader,bytes32 marketId,uint8 side,uint8 orderType,uint256 price,uint256 size,uint256 expiry,uint256 nonce,uint8 flags) order) view returns (bytes32)",
  "event Deposited(address indexed trader, uint256 amount)",
  "event Withdrawn(address indexed trader, uint256 amount)",
  "event FillSettled(bytes32 indexed marketId, address indexed maker, address indexed taker, uint256 fillSize, uint256 fillPrice, int256 makerPnl, int256 takerPnl)",
  "event Liquidated(address indexed trader, bytes32 indexed marketId, address indexed liquidator, uint256 closeSize, uint256 markPrice, int256 equity)",
  "event FundingUpdated(bytes32 indexed marketId, int256 fundingIndex, int256 rate, uint256 markPrice)"
];
