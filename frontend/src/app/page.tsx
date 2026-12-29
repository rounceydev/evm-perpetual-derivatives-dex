"use client";

import { useEffect, useMemo, useState } from "react";
import { formatPrice, formatUnits } from "../lib/format";

type Market = {
  id: string;
  symbol: string;
  markPrice: string;
  maxLeverage: number;
};

type Level = { price: string; size: string };

const API = process.env.NEXT_PUBLIC_API_URL || "http://127.0.0.1:8080";

const FALLBACK_MARKETS: Market[] = [
  { id: "BTC-USD", symbol: "BTC-USD", markPrice: "65000000000000000000000", maxLeverage: 20 },
  { id: "ETH-USD", symbol: "ETH-USD", markPrice: "3500000000000000000000", maxLeverage: 20 },
  { id: "SOL-USD", symbol: "SOL-USD", markPrice: "150000000000000000000", maxLeverage: 10 }
];

export default function TradePage() {
  const [markets, setMarkets] = useState<Market[]>(FALLBACK_MARKETS);
  const [symbol, setSymbol] = useState("BTC-USD");
  const [side, setSide] = useState<"buy" | "sell">("buy");
  const [orderType, setOrderType] = useState<"limit" | "market">("limit");
  const [price, setPrice] = useState("65000");
  const [size, setSize] = useState("0.10");
  const [leverage, setLeverage] = useState(10);
  const [bids, setBids] = useState<Level[]>([]);
  const [asks, setAsks] = useState<Level[]>([]);
  const [status, setStatus] = useState("Connect a wallet to trade. Demo book is available locally.");
  const [wallet, setWallet] = useState<string>("");

  const market = useMemo(() => markets.find((item) => item.symbol === symbol) || markets[0], [markets, symbol]);

  useEffect(() => {
    fetch(`${API}/v1/markets`)
      .then((res) => (res.ok ? res.json() : FALLBACK_MARKETS))
      .then(setMarkets)
      .catch(() => setMarkets(FALLBACK_MARKETS));
  }, []);

  useEffect(() => {
    let cancelled = false;
    const load = async () => {
      try {
        const res = await fetch(`${API}/v1/markets/${symbol}/orderbook`);
        if (!res.ok) throw new Error("book");
        const book = await res.json();
        if (!cancelled) {
          setBids(book.bids || []);
          setAsks(book.asks || []);
        }
      } catch {
        if (!cancelled) {
          setBids(seedBook(market.markPrice, "bid"));
          setAsks(seedBook(market.markPrice, "ask"));
        }
      }
    };
    load();
    const timer = setInterval(load, 1500);
    return () => {
      cancelled = true;
      clearInterval(timer);
    };
  }, [symbol, market.markPrice]);

  async function connect() {
    const ethereum = (window as unknown as { ethereum?: { request: (args: { method: string }) => Promise<string[]> } }).ethereum;
    if (!ethereum) {
      setStatus("No injected wallet found. You can still inspect markets.");
      return;
    }
    const accounts = await ethereum.request({ method: "eth_requestAccounts" });
    setWallet(accounts[0]);
    setStatus(`Connected ${accounts[0]}`);
  }

  async function submit() {
    if (!wallet) {
      setStatus("Connect a wallet before submitting a signed order.");
      return;
    }
    setStatus("Order submission requires the API, matching engine, and a wallet signature.");
    try {
      const res = await fetch(`${API}/v1/orders`, {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify({
          marketSymbol: symbol,
          signature: "demo",
          order: {
            trader: wallet,
            marketId: symbol,
            side: side === "buy" ? 0 : 1,
            orderType: orderType === "limit" ? 0 : 1,
            price: toWei(price),
            size: toWei(size),
            expiry: Math.floor(Date.now() / 1000) + 3600,
            nonce: Date.now(),
            flags: 0
          }
        })
      });
      const body = await res.json();
      setStatus(res.ok ? `Order ${body.orderId} ${body.status}` : body.error || "submit failed");
    } catch {
      setStatus("API is offline. Start matching-engine and api to place orders.");
    }
  }

  return (
    <div className="app">
      <header className="topbar">
        <div className="brand">
          PERP<span>DEX</span>
        </div>
        <div className="top-actions">
          <div className="pill">EVM L2 hybrid CLOB</div>
          <div className="pill">{market.symbol} {formatPrice(market.markPrice)}</div>
          <button className="submit" style={{ width: "auto", padding: "8px 12px" }} onClick={connect}>
            {wallet ? `${wallet.slice(0, 6)}…${wallet.slice(-4)}` : "Connect wallet"}
          </button>
        </div>
      </header>

      <div className="layout">
        <aside className="markets">
          <h2>Markets</h2>
          {markets.map((item) => (
            <button
              key={item.symbol}
              className={`market-btn ${item.symbol === symbol ? "active" : ""}`}
              onClick={() => {
                setSymbol(item.symbol);
                setPrice(formatPrice(item.markPrice).replace(/,/g, ""));
              }}
            >
              <div>{item.symbol}</div>
              <div className="muted">{item.maxLeverage}x max · {formatPrice(item.markPrice)}</div>
            </button>
          ))}
        </aside>

        <section className="chart">
          <h2>{symbol} mark</h2>
          <div className="chart-box">
            <Sparkline seed={Number(market.markPrice.slice(0, 6))} />
          </div>
          <p className="muted" style={{ marginTop: 12 }}>{status}</p>
        </section>

        <aside className="book">
          <h2>Order book</h2>
          {asks.slice().reverse().map((level, index) => (
            <div className="book-row red" key={`a-${index}`}>
              <span>{formatPrice(level.price)}</span>
              <span>{formatUnits(level.size, 18, 4)}</span>
            </div>
          ))}
          <div className="price" style={{ padding: "8px 0", fontWeight: 700 }}>{formatPrice(market.markPrice)}</div>
          {bids.map((level, index) => (
            <div className="book-row green" key={`b-${index}`}>
              <span>{formatPrice(level.price)}</span>
              <span>{formatUnits(level.size, 18, 4)}</span>
            </div>
          ))}
        </aside>

        <aside className="ticket">
          <h2>Order ticket</h2>
          <div className="side-toggle">
            <button className="buy" onClick={() => setSide("buy")}>Long / Buy</button>
            <button className="sell" onClick={() => setSide("sell")}>Short / Sell</button>
          </div>
          <div className="field">
            <label className="muted">Type</label>
            <select value={orderType} onChange={(event) => setOrderType(event.target.value as "limit" | "market")}>
              <option value="limit">Limit</option>
              <option value="market">Market</option>
            </select>
          </div>
          <div className="field">
            <label className="muted">Price</label>
            <input value={price} onChange={(event) => setPrice(event.target.value)} disabled={orderType === "market"} />
          </div>
          <div className="field">
            <label className="muted">Size</label>
            <input value={size} onChange={(event) => setSize(event.target.value)} />
          </div>
          <div className="field">
            <label className="muted">Leverage {leverage}x</label>
            <input type="range" min={1} max={market.maxLeverage} value={leverage} onChange={(event) => setLeverage(Number(event.target.value))} />
          </div>
          <div className="stat"><span className="muted">Notional</span><span>{(Number(price) * Number(size)).toFixed(2)} USD</span></div>
          <div className="stat"><span className="muted">Initial margin</span><span>{((Number(price) * Number(size)) / leverage).toFixed(2)} USD</span></div>
          <button className="submit" onClick={submit}>{side === "buy" ? "Buy / Long" : "Sell / Short"} {symbol}</button>
        </aside>

        <section className="blotter">
          <h2>Positions / orders</h2>
          <div className="muted">No open positions in this session. Fills appear here after settlement.</div>
        </section>
      </div>
    </div>
  );
}

function toWei(value: string): string {
  const [whole, frac = ""] = value.split(".");
  return `${whole}${frac.padEnd(18, "0").slice(0, 18)}`.replace(/^0+/, "") || "0";
}

function seedBook(mark: string, side: "bid" | "ask"): Level[] {
  const mid = BigInt(mark);
  return Array.from({ length: 8 }, (_, index) => {
    const step = BigInt(index + 1) * 10n ** 18n;
    const price = side === "bid" ? mid - step * 5n : mid + step * 5n;
    return { price: price.toString(), size: ((index + 2) * 10n ** 16n).toString() };
  });
}

function Sparkline({ seed }: { seed: number }) {
  const points = Array.from({ length: 48 }, (_, index) => {
    const y = 140 + Math.sin((index + seed) / 4) * 40 + Math.cos(index / 3) * 12;
    return `${(index / 47) * 640},${y}`;
  }).join(" ");
  return (
    <svg viewBox="0 0 640 280" preserveAspectRatio="none">
      <polyline fill="none" stroke="#6ea8ff" strokeWidth="3" points={points} />
    </svg>
  );
}
