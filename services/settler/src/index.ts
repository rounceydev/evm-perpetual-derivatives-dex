import { Contract, JsonRpcProvider, Wallet } from "ethers";
import { CLEARING_HOUSE_ABI } from "@perpdex/sdk";

const rpcUrl = process.env.RPC_URL || "http://127.0.0.1:8545";
const matchingUrl = process.env.MATCHING_ENGINE_URL || "http://127.0.0.1:8081";
const clearingAddress = process.env.CLEARING_HOUSE_ADDRESS;
const settlerKey = process.env.SETTLER_PRIVATE_KEY;

async function main() {
  if (!clearingAddress || !settlerKey) {
    console.log("Settler idle: set CLEARING_HOUSE_ADDRESS and SETTLER_PRIVATE_KEY.");
    return;
  }

  const provider = new JsonRpcProvider(rpcUrl);
  const wallet = new Wallet(settlerKey, provider);
  const clearing = new Contract(clearingAddress, CLEARING_HOUSE_ABI, wallet);
  const seen = new Set<string>();

  console.log(`settler running as ${wallet.address}`);

  setInterval(async () => {
    const response = await fetch(`${matchingUrl}/trades`);
    const trades = (await response.json()) as Array<{
      makerOrderId: string;
      takerOrderId: string;
      timestamp: number;
      makerPayload?: { order: unknown; signature: string };
      takerPayload?: { order: unknown; signature: string };
      price: string;
      size: string;
    }>;

    const fills = [];
    for (const trade of trades) {
      const key = `${trade.makerOrderId}:${trade.takerOrderId}:${trade.timestamp}`;
      if (seen.has(key)) continue;
      seen.add(key);
      if (!trade.makerPayload || !trade.takerPayload) continue;
      fills.push({
        maker: trade.makerPayload.order,
        makerSig: trade.makerPayload.signature,
        taker: trade.takerPayload.order,
        takerSig: trade.takerPayload.signature,
        fillSize: trade.size,
        fillPrice: trade.price
      });
    }

    if (fills.length === 0) return;
    const tx = await clearing.settleFills(fills);
    await tx.wait();
    console.log(`settled ${fills.length} fills in ${tx.hash}`);
  }, 2_000);
}

main().catch((error) => {
  console.error(error);
  process.exit(1);
});
