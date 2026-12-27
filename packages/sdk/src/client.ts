import { AccountSnapshot, MarketConfig, OrderBookSnapshot, SignedOrder } from "./types";

export class PerpDexClient {
  constructor(private readonly baseUrl: string) {}

  async markets(): Promise<MarketConfig[]> {
    return this.get("/v1/markets");
  }

  async orderbook(marketId: string): Promise<OrderBookSnapshot> {
    return this.get(`/v1/markets/${marketId}/orderbook`);
  }

  async account(trader: string): Promise<AccountSnapshot> {
    return this.get(`/v1/accounts/${trader}`);
  }

  async submitOrder(order: SignedOrder): Promise<{ orderId: string; status: string }> {
    return this.post("/v1/orders", order);
  }

  async cancelOrder(trader: string, orderId: string): Promise<{ status: string }> {
    return this.post("/v1/orders/cancel", { trader, orderId });
  }

  private async get<T>(path: string): Promise<T> {
    const response = await fetch(`${this.baseUrl}${path}`);
    if (!response.ok) throw new Error(`GET ${path} failed: ${response.status}`);
    return response.json() as Promise<T>;
  }

  private async post<T>(path: string, body: unknown): Promise<T> {
    const response = await fetch(`${this.baseUrl}${path}`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify(body)
    });
    if (!response.ok) throw new Error(`POST ${path} failed: ${response.status}`);
    return response.json() as Promise<T>;
  }
}
