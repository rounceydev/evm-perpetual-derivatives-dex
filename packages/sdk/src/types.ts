export const SIDE_BUY = 0;
export const SIDE_SELL = 1;
export const ORDER_LIMIT = 0;
export const ORDER_MARKET = 1;
export const FLAG_REDUCE_ONLY = 1;
export const FLAG_POST_ONLY = 2;
export const FLAG_ISOLATED = 4;

export type Side = "buy" | "sell";
export type OrderType = "limit" | "market";

export interface MarketConfig {
  id: string;
  symbol: string;
  tickSize: string;
  stepSize: string;
  initialMarginRatio: string;
  maintenanceMarginRatio: string;
  maxLeverage: number;
}

export interface Order {
  trader: string;
  marketId: string;
  side: number;
  orderType: number;
  price: string;
  size: string;
  expiry: number;
  nonce: number;
  flags: number;
}

export interface SignedOrder {
  order: Order;
  signature: string;
}

export interface Position {
  marketId: string;
  size: string;
  entryPrice: string;
  markPrice: string;
  unrealizedPnl: string;
  isolated: boolean;
}

export interface AccountSnapshot {
  trader: string;
  collateral: string;
  equity: string;
  freeCollateral: string;
  positions: Position[];
}

export interface OrderBookLevel {
  price: string;
  size: string;
}

export interface OrderBookSnapshot {
  marketId: string;
  bids: OrderBookLevel[];
  asks: OrderBookLevel[];
  sequence: number;
}
