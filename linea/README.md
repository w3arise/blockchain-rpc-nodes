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

Existing node: copy only `BESU_IMAGE`, `MARU_IMAGE`, `NETHERMIND_VERSION`, `GAS_CAP`, `RPC_MAX_ACTIVE_CONNECTIONS`, and `SNAPSYNC_TRANSACTION_INDEXING_ENABLED` from `env.template` into `.env`, then `docker compose up -d`. Do not recopy the whole template. Enabling SNAP tx indexing on an already-synced datadir does not backfill the historical hash index.

## Snapshot

No official snapshot. Sync from P2P / genesis.

## Pruning Mode

Bonsai + `SNAP`. `--bonsai-historical-block-limit` bounds **state** (default `5000` blocks). Receipts/logs stay available for RPC. `--snapsync-synchronizer-transaction-indexing-enabled` (default on) builds the tx-hash index during SNAP so `eth_getTransactionByHash` / `eth_getTransactionReceipt` work for history. Linea’s advanced profile keeps parallel tx processing **off**.

## Host ports

Besu+Maru use host networking. JSON-RPC `HTTP_PORT` / `WS_PORT` (defaults `38545` / `38546`). P2P `P2P_PORT` (`31303`, TCP+UDP). Engine API `8550` on localhost. Maru P2P `9000` TCP+UDP.

Docs: [Run a Linea node](https://docs.linea.build/network/how-to/run-a-node) · [Linea Besu](https://docs.linea.build/network/how-to/run-a-node/linea-besu) · [getting-started compose](https://github.com/LFDT-Lineth/lineth-monorepo/blob/main/docs/getting-started/linea-mainnet/docker-compose.yml)

## Upgrade

Besu path: after the pin PR merges, run `./scripts/apply-tag-only.sh linea` from the repo root (`BESU_IMAGE` and `MARU_IMAGE`). Copy any other new keys (such as RPC caps) into `.env` by hand. A new image can change the datadir owner (Besu and Maru run as UID **1000**) or paths: check the [getting-started compose](https://github.com/LFDT-Lineth/lineth-monorepo/blob/main/docs/getting-started/linea-mainnet/docker-compose.yml) and the [Linea node docs](https://docs.linea.build/network/how-to/run-a-node) before merging. On Nethermind hosts `NETHERMIND_VERSION` and `MARU_IMAGE` are bumped by hand.

**Existing Nethermind host** whose Maru service is still named `maru` (now `maru-nether`): update in this order, or auto-apply can start Besu on the host.

```bash
# in linea/
echo "AUTO_APPLY_HOLD=1" >> .env
docker stop linea-cl && docker rm linea-cl
git pull --ff-only
docker compose -f nether-compose.yml up -d
# only when linea-cl runs again:
sed -i '/^AUTO_APPLY_HOLD=1$/d' .env
```
