import { Contract, JsonRpcProvider } from "ethers";
import { Pool } from "pg";
import { CLEARING_HOUSE_ABI } from "@perpdex/sdk";

const rpcUrl = process.env.RPC_URL || "http://127.0.0.1:8545";
const clearingAddress = process.env.CLEARING_HOUSE_ADDRESS;
const databaseUrl = process.env.DATABASE_URL || "postgres://perpdex:perpdex@127.0.0.1:5432/perpdex";

async function main() {
  if (!clearingAddress) {
    console.log("CLEARING_HOUSE_ADDRESS is not set; indexer is idle until deployment.");
    return;
  }

  const provider = new JsonRpcProvider(rpcUrl);
  const pool = new Pool({ connectionString: databaseUrl });
  const clearing = new Contract(clearingAddress, CLEARING_HOUSE_ABI, provider);

  const checkpoint = await pool.query("SELECT block_number FROM checkpoints WHERE id = $1", ["clearing"]);
  let fromBlock = checkpoint.rows[0] ? Number(checkpoint.rows[0].block_number) + 1 : 0;

  console.log(`indexer starting from block ${fromBlock}`);

  provider.on("block", async (blockNumber) => {
    if (blockNumber < fromBlock) return;
    await indexRange(clearing, pool, fromBlock, blockNumber);
    fromBlock = blockNumber + 1;
  });
}

async function indexRange(clearing: Contract, pool: Pool, fromBlock: number, toBlock: number) {
  const events = await clearing.queryFilter("*", fromBlock, toBlock);
  for (const event of events) {
    if (!("args" in event) || !event.args) continue;
    const name = "eventName" in event ? String(event.eventName) : "";
    if (name === "Deposited") {
      await pool.query(
        `INSERT INTO deposits (tx_hash, log_index, trader, amount, block_number)
         VALUES ($1,$2,$3,$4,$5) ON CONFLICT DO NOTHING`,
        [event.transactionHash, event.index, event.args.trader, event.args.amount.toString(), event.blockNumber]
      );
    }
    if (name === "Withdrawn") {
      await pool.query(
        `INSERT INTO withdrawals (tx_hash, log_index, trader, amount, block_number)
         VALUES ($1,$2,$3,$4,$5) ON CONFLICT DO NOTHING`,
        [event.transactionHash, event.index, event.args.trader, event.args.amount.toString(), event.blockNumber]
      );
    }
    if (name === "FillSettled") {
      await pool.query(
        `INSERT INTO fills (tx_hash, log_index, market_id, maker, taker, fill_size, fill_price, block_number)
         VALUES ($1,$2,$3,$4,$5,$6,$7,$8) ON CONFLICT DO NOTHING`,
        [
          event.transactionHash,
          event.index,
          event.args.marketId,
          event.args.maker,
          event.args.taker,
          event.args.fillSize.toString(),
          event.args.fillPrice.toString(),
          event.blockNumber
        ]
      );
    }
    if (name === "Liquidated") {
      await pool.query(
        `INSERT INTO liquidations (tx_hash, log_index, trader, market_id, liquidator, close_size, mark_price, block_number)
         VALUES ($1,$2,$3,$4,$5,$6,$7,$8) ON CONFLICT DO NOTHING`,
        [
          event.transactionHash,
          event.index,
          event.args.trader,
          event.args.marketId,
          event.args.liquidator,
          event.args.closeSize.toString(),
          event.args.markPrice.toString(),
          event.blockNumber
        ]
      );
    }
  }

  const block = await clearing.runner?.provider?.getBlock(toBlock);
  await pool.query(
    `INSERT INTO checkpoints (id, block_number, block_hash)
     VALUES ($1,$2,$3)
     ON CONFLICT (id) DO UPDATE SET block_number = EXCLUDED.block_number, block_hash = EXCLUDED.block_hash`,
    ["clearing", toBlock, block?.hash || ""]
  );
}

main().catch((error) => {
  console.error(error);
  process.exit(1);
});
