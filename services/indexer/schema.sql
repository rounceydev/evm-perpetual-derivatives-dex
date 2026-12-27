CREATE TABLE IF NOT EXISTS checkpoints (
  id TEXT PRIMARY KEY,
  block_number BIGINT NOT NULL,
  block_hash TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS deposits (
  tx_hash TEXT NOT NULL,
  log_index INTEGER NOT NULL,
  trader TEXT NOT NULL,
  amount NUMERIC NOT NULL,
  block_number BIGINT NOT NULL,
  PRIMARY KEY (tx_hash, log_index)
);

CREATE TABLE IF NOT EXISTS withdrawals (
  tx_hash TEXT NOT NULL,
  log_index INTEGER NOT NULL,
  trader TEXT NOT NULL,
  amount NUMERIC NOT NULL,
  block_number BIGINT NOT NULL,
  PRIMARY KEY (tx_hash, log_index)
);

CREATE TABLE IF NOT EXISTS fills (
  tx_hash TEXT NOT NULL,
  log_index INTEGER NOT NULL,
  market_id TEXT NOT NULL,
  maker TEXT NOT NULL,
  taker TEXT NOT NULL,
  fill_size NUMERIC NOT NULL,
  fill_price NUMERIC NOT NULL,
  block_number BIGINT NOT NULL,
  PRIMARY KEY (tx_hash, log_index)
);

CREATE TABLE IF NOT EXISTS liquidations (
  tx_hash TEXT NOT NULL,
  log_index INTEGER NOT NULL,
  trader TEXT NOT NULL,
  market_id TEXT NOT NULL,
  liquidator TEXT NOT NULL,
  close_size NUMERIC NOT NULL,
  mark_price NUMERIC NOT NULL,
  block_number BIGINT NOT NULL,
  PRIMARY KEY (tx_hash, log_index)
);

CREATE TABLE IF NOT EXISTS funding_updates (
  tx_hash TEXT NOT NULL,
  log_index INTEGER NOT NULL,
  market_id TEXT NOT NULL,
  funding_index NUMERIC NOT NULL,
  rate NUMERIC NOT NULL,
  mark_price NUMERIC NOT NULL,
  block_number BIGINT NOT NULL,
  PRIMARY KEY (tx_hash, log_index)
);
