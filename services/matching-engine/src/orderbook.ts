export type Side = "buy" | "sell";

export interface BookOrder {
  id: string;
  trader: string;
  marketId: string;
  side: Side;
  price: bigint;
  size: bigint;
  remaining: bigint;
  timestamp: number;
  postOnly: boolean;
  reduceOnly: boolean;
  payload: unknown;
}

export interface Trade {
  marketId: string;
  maker: BookOrder;
  taker: BookOrder;
  price: bigint;
  size: bigint;
  timestamp: number;
}

export class OrderBook {
  private bids: BookOrder[] = [];
  private asks: BookOrder[] = [];
  sequence = 0;

  constructor(public readonly marketId: string) {}

  submit(order: BookOrder): { trades: Trade[]; resting?: BookOrder } {
    if (order.postOnly && this.wouldTake(order)) {
      throw new Error("POST_ONLY_WOULD_TAKE");
    }

    const trades: Trade[] = [];
    const opposite = order.side === "buy" ? this.asks : this.bids;

    while (order.remaining > 0n && opposite.length > 0) {
      const best = opposite[0];
      const crosses = order.side === "buy" ? order.price >= best.price : order.price <= best.price;
      if (!crosses && order.price !== 0n) break;
      if (best.trader.toLowerCase() === order.trader.toLowerCase()) {
        opposite.shift();
        continue;
      }

      const size = order.remaining < best.remaining ? order.remaining : best.remaining;
      trades.push({
        marketId: this.marketId,
        maker: best,
        taker: order,
        price: best.price,
        size,
        timestamp: Date.now()
      });
      order.remaining -= size;
      best.remaining -= size;
      if (best.remaining === 0n) opposite.shift();
    }

    let resting: BookOrder | undefined;
    if (order.remaining > 0n && order.price !== 0n) {
      resting = order;
      this.insert(order);
    }

    this.sequence += 1;
    return { trades, resting };
  }

  cancel(orderId: string): boolean {
    const before = this.bids.length + this.asks.length;
    this.bids = this.bids.filter((order) => order.id !== orderId);
    this.asks = this.asks.filter((order) => order.id !== orderId);
    const cancelled = this.bids.length + this.asks.length !== before;
    if (cancelled) this.sequence += 1;
    return cancelled;
  }

  snapshot(depth = 25) {
    return {
      marketId: this.marketId,
      bids: this.aggregate(this.bids, depth),
      asks: this.aggregate(this.asks, depth),
      sequence: this.sequence
    };
  }

  private wouldTake(order: BookOrder): boolean {
    if (order.side === "buy") return this.asks.length > 0 && order.price >= this.asks[0].price;
    return this.bids.length > 0 && order.price <= this.bids[0].price;
  }

  private insert(order: BookOrder) {
    const book = order.side === "buy" ? this.bids : this.asks;
    book.push(order);
    book.sort((a, b) => {
      if (a.price === b.price) return a.timestamp - b.timestamp;
      if (order.side === "buy") return a.price > b.price ? -1 : 1;
      return a.price < b.price ? -1 : 1;
    });
  }

  private aggregate(orders: BookOrder[], depth: number) {
    const levels: { price: string; size: string }[] = [];
    for (const order of orders) {
      const last = levels[levels.length - 1];
      if (last && last.price === order.price.toString()) {
        last.size = (BigInt(last.size) + order.remaining).toString();
      } else if (levels.length < depth) {
        levels.push({ price: order.price.toString(), size: order.remaining.toString() });
      }
    }
    return levels;
  }
}
