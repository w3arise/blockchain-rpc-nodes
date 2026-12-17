# Linea (Besu + Maru)

Mainnet node (Linea Besu package + Maru consensus). Chain data: `$HOME/besu-db`, `$HOME/linea-maru-db`.

Two compose files — pick one execution client:

- **Besu** (default): `besu-compose.yml` — `docker compose up -d`
- **Nethermind**: set `COMPOSE_FILE=nether-compose.yml` in `.env` (Linea-recommended `1.32.4`)

Besu uses the image profile `--profile=advanced-mainnet` (`linea_estimateGas` / `LINEA` APIs). Operator ports, P2P, JWT, gas cap, and Bonsai history are compose CLI overrides. Do not remount a local Besu toml.

## Start

```bash
./configure.sh
sudo chown -R 1000:1000 ~/besu-db ~/linea-maru-db    # first start / after non-root image migrate
# optional: docker compose --profile init run --rm maru-init
docker compose up -d
```

Existing node: copy only `BESU_IMAGE`, `MARU_IMAGE`, `NETHERMIND_VERSION`, `GAS_CAP`, `RPC_MAX_ACTIVE_CONNECTIONS`, `SNAPSYNC_TRANSACTION_INDEXING_ENABLED`, and `DISCOVERY_MODE` from `env.template` into `.env`, then `docker compose up -d`. Do not recopy the whole template. Enabling SNAP tx indexing on an already-synced datadir does not backfill the historical hash index.

## Snapshot

No official snapshot. Sync from P2P / genesis.

## Pruning Mode

Bonsai + `SNAP`. `--bonsai-historical-block-limit` bounds **state** (default `5000` blocks). Receipts/logs stay available for RPC. `--snapsync-synchronizer-transaction-indexing-enabled` (default on) builds the tx-hash index during SNAP so `eth_getTransactionByHash` / `eth_getTransactionReceipt` work for history. Linea’s advanced profile keeps parallel tx processing **off**.

## Host ports

Besu+Maru use host networking. JSON-RPC `HTTP_PORT` / `WS_PORT` (defaults `38545` / `38546`). P2P `P2P_PORT` (`31303`, TCP+UDP). Engine API `8550` on localhost. Maru P2P `9000` TCP+UDP.

Linea publishes execution [bootnodes](https://docs.linea.build/network/how-to/run-a-node/bootnodes) as `enode://` (DiscV4) only. Compose sets `--discovery-mode=V4` so Besu 3.0 does not start DiscV5 with no `enr:` bootstrap. If Linea publishes `enr:` bootnodes, append them to `BOOTNODES` and set `DISCOVERY_MODE=BOTH`.

Docs: [Run a Linea node](https://docs.linea.build/network/how-to/run-a-node) · [Linea Besu](https://docs.linea.build/network/how-to/run-a-node/linea-besu) · [getting-started compose](https://github.com/Consensys/linea-monorepo/blob/main/docs/getting-started/linea-mainnet/docker-compose.yml)

## Upgrade

Copy `BESU_IMAGE` / `MARU_IMAGE` (and related RPC caps) from `env.template` into `.env`. After non-root image bumps, ensure Besu and Maru datadirs are owned by UID **1000**, then recreate. Follow the getting-started compose pin and [Linea node docs](https://docs.linea.build/network/how-to/run-a-node).
