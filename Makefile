.PHONY: help contracts-build contracts-test matching-engine api indexer keeper frontend docker-up

help:
	@echo "contracts-build   Compile Solidity with Foundry"
	@echo "contracts-test    Run Foundry tests"
	@echo "matching-engine   Start the off-chain CLOB"
	@echo "api               Start the REST/WebSocket gateway"
	@echo "indexer           Start the chain indexer"
	@echo "keeper            Start funding and liquidation keepers"
	@echo "frontend          Start the trading UI"
	@echo "docker-up         Start Postgres and Redis"

contracts-build:
	cd contracts && forge build

contracts-test:
	cd contracts && forge test -vvv

matching-engine:
	cd services/matching-engine && npm run dev

api:
	cd services/api && npm run dev

indexer:
	cd services/indexer && npm run dev

keeper:
	cd services/keeper && npm run dev

frontend:
	cd frontend && npm run dev

docker-up:
	docker compose up -d
