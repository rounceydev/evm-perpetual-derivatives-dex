import http from "http";
import { MatchingEngine } from "./engine";

const port = Number(process.env.MATCHING_ENGINE_PORT || 8081);
const engine = new MatchingEngine();

const server = http.createServer(async (req, res) => {
  const url = new URL(req.url || "/", `http://127.0.0.1:${port}`);
  res.setHeader("content-type", "application/json");
  res.setHeader("access-control-allow-origin", "*");
  res.setHeader("access-control-allow-headers", "content-type");

  if (req.method === "OPTIONS") {
    res.writeHead(204);
    res.end();
    return;
  }

  try {
    if (req.method === "GET" && url.pathname.startsWith("/orderbook/")) {
      const marketId = decodeURIComponent(url.pathname.replace("/orderbook/", ""));
      res.end(JSON.stringify(engine.snapshot(marketId)));
      return;
    }

    if (req.method === "GET" && url.pathname === "/trades") {
      res.end(JSON.stringify(engine.recentTrades()));
      return;
    }

    if (req.method === "POST" && url.pathname === "/orders") {
      const body = await readJson(req);
      const result = engine.submit(body);
      res.end(
        JSON.stringify({
          trades: result.trades.map(serializeTrade),
          resting: result.resting ? { id: result.resting.id, remaining: result.resting.remaining.toString() } : null
        })
      );
      return;
    }

    if (req.method === "POST" && url.pathname === "/cancel") {
      const body = await readJson(req);
      res.end(JSON.stringify({ cancelled: engine.cancel(body.marketId, body.orderId) }));
      return;
    }

    res.writeHead(404);
    res.end(JSON.stringify({ error: "not_found" }));
  } catch (error) {
    res.writeHead(400);
    res.end(JSON.stringify({ error: error instanceof Error ? error.message : "bad_request" }));
  }
});

server.listen(port, () => {
  console.log(`matching engine listening on ${port}`);
});

function serializeTrade(trade: {
  marketId: string;
  price: bigint;
  size: bigint;
  timestamp: number;
  maker: { id: string; trader: string };
  taker: { id: string; trader: string };
}) {
  return {
    marketId: trade.marketId,
    price: trade.price.toString(),
    size: trade.size.toString(),
    timestamp: trade.timestamp,
    makerOrderId: trade.maker.id,
    takerOrderId: trade.taker.id,
    maker: trade.maker.trader,
    taker: trade.taker.trader
  };
}

function readJson(req: http.IncomingMessage): Promise<any> {
  return new Promise((resolve, reject) => {
    const chunks: Buffer[] = [];
    req.on("data", (chunk) => chunks.push(chunk));
    req.on("end", () => {
      try {
        resolve(JSON.parse(Buffer.concat(chunks).toString() || "{}"));
      } catch (error) {
        reject(error);
      }
    });
    req.on("error", reject);
  });
}
