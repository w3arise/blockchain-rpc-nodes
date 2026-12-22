# Berachain (bera-reth + beacon-kit)

Mainnet node. Chain data: `$HOME/berachain-beacond-data`, `$HOME/berachain-reth-data`.

## Start

```bash
./configure.sh          # create .env, set EXT_IP
./init-database.sh
docker compose up -d
```

Both pins are **tag-only**: `./scripts/apply-tag-only.sh berachain` (bera-reth) and `./scripts/apply-tag-only.sh berachain-beacon` (beacon-kit).

## Snapshot

Restore snapshot data into `$HOME/berachain-beacond-data` and `$HOME/berachain-reth-data`, then skip `init-database.sh`:

```bash
cp env.template .env    # set EXT_IP
./create-jwt.sh
./run-setup-initialisation.sh
docker compose up -d
```

## Host ports

When running a public replica, allow inbound P2P: `P2P_PORT` (bera-reth execution, default `6444`, TCP + UDP), `DISCOVERY_V5_PORT` (discv5, default `9200`, UDP), and `BEACON_P2P_PORT` (beacon-kit, default `20656`, TCP + UDP). RPC stays localhost-only by default (`RPC_BIND_ADDR=127.0.0.1`).

Docs: [Node quickstart](https://docs.berachain.com/validators/operations/quickstart) · [berachain/beacon-kit](https://github.com/berachain/beacon-kit) · [berachain/bera-reth](https://github.com/berachain/bera-reth)
