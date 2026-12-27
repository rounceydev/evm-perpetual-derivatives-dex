import { OrderBook, BookOrder, Trade } from "./orderbook";

export interface IncomingOrder {
  id: string;
  trader: string;
  marketId: string;
  side: "buy" | "sell";
  price: string;
  size: string;
  postOnly?: boolean;
  reduceOnly?: boolean;
  payload: unknown;
}

export class MatchingEngine {
  private books = new Map<string, OrderBook>();
  private trades: Trade[] = [];

  getBook(marketId: string): OrderBook {
    let book = this.books.get(marketId);
    if (!book) {
      book = new OrderBook(marketId);
      this.books.set(marketId, book);
    }
    return book;
  }

  submit(order: IncomingOrder) {
    const bookOrder: BookOrder = {
      id: order.id,
      trader: order.trader,
      marketId: order.marketId,
      side: order.side,
      price: BigInt(order.price),
      size: BigInt(order.size),
      remaining: BigInt(order.size),
      timestamp: Date.now(),
      postOnly: Boolean(order.postOnly),
      reduceOnly: Boolean(order.reduceOnly),
      payload: order.payload
    };
    const result = this.getBook(order.marketId).submit(bookOrder);
    this.trades.push(...result.trades);
    return result;
  }

  cancel(marketId: string, orderId: string) {
    return this.getBook(marketId).cancel(orderId);
  }

  snapshot(marketId: string) {
    return this.getBook(marketId).snapshot();
  }

  recentTrades(limit = 50) {
    return this.trades.slice(-limit);
  }
}
