import http from "http";
import { WebSocketServer } from "ws";
import { MARKETS } from "./markets";

const port = Number(process.env.API_PORT || 8080);
const matchingUrl = process.env.MATCHING_ENGINE_URL || "http://127.0.0.1:8081";

const accounts = new Map<string, { collateral: string; orders: unknown[] }>();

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
    if (req.method === "GET" && url.pathname === "/health") {
      res.end(JSON.stringify({ ok: true, service: "api" }));
      return;
    }

    if (req.method === "GET" && url.pathname === "/v1/markets") {
      res.end(JSON.stringify(MARKETS));
      return;
    }

    const bookMatch = url.pathname.match(/^\/v1\/markets\/([^/]+)\/orderbook$/);
    if (req.method === "GET" && bookMatch) {
      const book = await fetchJson(`${matchingUrl}/orderbook/${encodeURIComponent(bookMatch[1])}`);
      res.end(JSON.stringify(book));
      return;
    }

    const accountMatch = url.pathname.match(/^\/v1\/accounts\/([^/]+)$/);
    if (req.method === "GET" && accountMatch) {
      const trader = accountMatch[1].toLowerCase();
      const account = accounts.get(trader) || { collateral: "0", orders: [] };
      res.end(
        JSON.stringify({
          trader,
          collateral: account.collateral,
          equity: account.collateral,
          freeCollateral: account.collateral,
          positions: [],
          orders: account.orders
        })
      );
      return;
    }

    if (req.method === "POST" && url.pathname === "/v1/orders") {
      const body = await readJson(req);
      const order = body.order;
      if (!order?.trader || !body.signature) {
        res.writeHead(400);
        res.end(JSON.stringify({ error: "signed_order_required" }));
        return;
      }

      const orderId = `${order.trader}-${order.nonce}`;
      const match = await fetchJson(`${matchingUrl}/orders`, {
        method: "POST",
        body: JSON.stringify({
          id: orderId,
          trader: order.trader,
          marketId: body.marketSymbol || order.marketId,
          side: order.side === 0 ? "buy" : "sell",
          price: order.orderType === 1 ? "0" : order.price,
          size: order.size,
          postOnly: (order.flags & 2) === 2,
          reduceOnly: (order.flags & 1) === 1,
          payload: body
        })
      });

      const trader = String(order.trader).toLowerCase();
      const account = accounts.get(trader) || { collateral: "0", orders: [] };
      account.orders.push({ orderId, status: match.resting ? "open" : "filled", order });
      accounts.set(trader, account);

      broadcast({ type: "order", orderId, match });
      res.end(JSON.stringify({ orderId, status: match.resting ? "open" : "filled", match }));
      return;
    }

    if (req.method === "POST" && url.pathname === "/v1/orders/cancel") {
      const body = await readJson(req);
      const result = await fetchJson(`${matchingUrl}/cancel`, {
        method: "POST",
        body: JSON.stringify({ marketId: body.marketId, orderId: body.orderId })
      });
      res.end(JSON.stringify(result));
      return;
    }

    res.writeHead(404);
    res.end(JSON.stringify({ error: "not_found" }));
  } catch (error) {
    res.writeHead(502);
    res.end(JSON.stringify({ error: error instanceof Error ? error.message : "upstream_error" }));
  }
});

const wss = new WebSocketServer({ server, path: "/ws" });
wss.on("connection", (socket) => {
  socket.send(JSON.stringify({ type: "hello", markets: MARKETS.map((market) => market.symbol) }));
});

function broadcast(message: unknown) {
  const payload = JSON.stringify(message);
  for (const client of wss.clients) {
    if (client.readyState === 1) client.send(payload);
  }
}

server.listen(port, () => {
  console.log(`api listening on ${port}`);
});

async function fetchJson(url: string, init?: RequestInit) {
  const response = await fetch(url, {
    ...init,
    headers: { "content-type": "application/json", ...(init?.headers || {}) }
  });
  if (!response.ok) throw new Error(`matching engine ${response.status}`);
  return response.json();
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
