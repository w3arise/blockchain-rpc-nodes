# HashKey Chain (op-reth + op-node)

Mainnet archive replica. Chain ID **177**. Custom gas token (HSK). Chain data: `$HOME/hashkey-op-reth-data`, `$HOME/hashkey-op-node-data`.

## Start

```bash
./configure.sh
# set OP_NODE_L1_ETH_RPC and OP_NODE_L1_BEACON in .env (Ethereum mainnet)
./create-jwt.sh
./fetch-config.sh
docker compose up -d
```

RPC: `http://127.0.0.1:8111` (HTTP), `http://127.0.0.1:8112` (WS). op-node admin RPC: `http://127.0.0.1:8113`.

op-reth loads `config/genesis.json` on startup. There is no genesis init step.

## Host ports

Public P2P (TCP + UDP): op-reth `${P2P_PORT}` (default 10415), op-node `${OP_NODE_P2P_PORT}` (default 10429). `./configure.sh` sets `EXT_IP` and `OP_NODE_P2P_ADVERTISE_IP`. RPC stays on `RPC_BIND_ADDR` (default `127.0.0.1`).

## Snapshot

Archive op-reth chaindata from the [official snapshot guide](https://docs.hskchain.net/docs/Build-on-HashKey-Chain/RPC-Node-Provider#syncing-from-a-snapshot). Keep `RETH_MODE=archive`.

```bash
mkdir -p "$HOME/hashkey-snapshot-tmp"
cd "$HOME/hashkey-snapshot-tmp"
URL="$(curl -fsSL https://snapshot.hashkeychain.net/mainnet/reth/latest.txt)"
# aria2c -c or curl -C - into this directory. Do not delete the archive.
tar --use-compress-program=zstd -tvf "$(basename "$URL")" | head
```

Inspect the archive, then move the op-reth database into `$HOME/hashkey-op-reth-data` (the directory mounted at `/data`). If the tarball has a wrapping top-level directory, strip it. Skip `./fetch-config.sh` only when `config/genesis.json` and `config/rollup.json` are already current, then `docker compose up -d`.

Stage the download on the same volume as the datadir. `mv` across filesystems copies the database.

## State retention

Default is archive (`RETH_MODE=archive`): full receipts, logs, and state. `RETH_MODE=full` passes `--full` and prunes receipts and logs to a short window. Set that only on a fresh datadir.

An op-geth datadir cannot be opened by op-reth. Point `HOST_DATADIR` at a new directory or restore an op-reth snapshot. Leave the old geth directory in place until you delete it yourself.

## Upgrade

Stop the stack, copy `OP_RETH_IMAGE` and `OP_NODE_IMAGE` from `env.template` into `.env`, run `./fetch-config.sh`, then `docker compose pull` and `docker compose up -d`. Fork times come from `config/genesis.json` (op-reth) and `config/rollup.json` (op-node).

Docs: [RPC & Node Provider](https://docs.hskchain.net/docs/Build-on-HashKey-Chain/RPC-Node-Provider) · [Beryl upgrade](https://docs.hskchain.net/docs/Notices/Beryl-Upgrade)

## Testnet

Chain ID **133**, L1 Sepolia. Point `GENESIS_URL` and `ROLLUP_CONFIG_URL` at the testnet objects, run `./fetch-config.sh`, set `SEQUENCER_HTTP=https://testnet.hsk.xyz`, and replace `OP_RETH_TRUSTED_PEERS` and `OP_NODE_P2P_STATIC` from the [official template](https://docs.hskchain.net/docs/Build-on-HashKey-Chain/RPC-Node-Provider). Snapshot pointer: `https://snapshot.hashkeychain.net/testnet/reth/latest.txt`. Keep `RETH_MODE=archive` when restoring that archive snapshot.

Docs: [RPC & Node Provider](https://docs.hskchain.net/docs/Build-on-HashKey-Chain/RPC-Node-Provider) · [Network info](https://docs.hskchain.net/docs/Build-on-HashKey-Chain/network-info)
