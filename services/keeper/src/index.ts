import { Contract, JsonRpcProvider, Wallet, keccak256, toUtf8Bytes } from "ethers";
import { CLEARING_HOUSE_ABI } from "@perpdex/sdk";

const rpcUrl = process.env.RPC_URL || "http://127.0.0.1:8545";
const clearingAddress = process.env.CLEARING_HOUSE_ADDRESS;
const keeperKey = process.env.KEEPER_PRIVATE_KEY;
const markets = ["BTC-USD", "ETH-USD", "SOL-USD"].map((symbol) => keccak256(toUtf8Bytes(symbol)));

async function main() {
  if (!clearingAddress || !keeperKey) {
    console.log("Keeper idle: set CLEARING_HOUSE_ADDRESS and KEEPER_PRIVATE_KEY.");
    return;
  }

  const provider = new JsonRpcProvider(rpcUrl);
  const wallet = new Wallet(keeperKey, provider);
  const clearing = new Contract(clearingAddress, CLEARING_HOUSE_ABI, wallet);

  console.log(`keeper running as ${wallet.address}`);

  setInterval(async () => {
    for (const marketId of markets) {
      try {
        const tx = await clearing.updateFunding(marketId);
        await tx.wait();
        console.log(`funding updated for ${marketId}`);
      } catch (error) {
        const message = error instanceof Error ? error.message : String(error);
        if (!message.includes("FundingTooSoon")) {
          console.error(`funding ${marketId}: ${message}`);
        }
      }
    }
  }, 60_000);
}

main().catch((error) => {
  console.error(error);
  process.exit(1);
});
