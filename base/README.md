# Base (base-reth-node + base-consensus)

Mainnet L2 (chain ID 8453), **archive**. Both clients ship in one image from [base/base](https://github.com/base/base). Chain data: `$HOME/base-reth-data` and `$HOME/base-consensus-data`.

Signed transactions are forwarded to `https://mainnet-sequencer.base.org`.

## Start

```bash
./configure.sh          # create .env, set EXT_IP
# edit .env — set BASE_NODE_L1_ETH_RPC, BASE_NODE_L1_BEACON
./create-jwt.sh
# restore the archive snapshot (next section)
docker compose up -d
```

RPC: `http://127.0.0.1:9561` · WS: `ws://127.0.0.1:9562`

## Snapshot

Restore the official archive snapshot ([chain.base.org/snapshots](https://chain.base.org/snapshots), about 4.5 TB to download, larger once extracted) before the first start. The client downloads it straight into `$HOME/base-reth-data`:

```bash
docker compose run --rm --no-deps -e RETH_EXTRA_FLAGS= base-reth-node \
  download --chain=base --archive --datadir=/data
```

Run it in `tmux` or `screen`. If it stops, run the same command again to resume.

`BASE_NODE_L1_BEACON` must serve blobs back to the snapshot date. Beacon nodes keep them for about 18 days by default, so start the node soon after the download.

## State retention

Archive: receipts, logs and state from genesis. The client's `--full` mode keeps only about 31 days of receipts, logs and state, which is not enough for historical log RPC. If that is all you need, download with `--full` instead of `--archive` and set `RETH_EXTRA_FLAGS=--full`. Do not switch modes on an existing datadir.

## RPC options

`HTTP_API` and `WS_API` set the namespaces (add `debug,trace` for tracing). `RETH_EXTRA_FLAGS` appends extra `base-reth-node node` flags, space-separated. It cannot repeat a flag that `docker-compose.yml` already sets.

## Host ports

RPC stays localhost-only by default (`RPC_BIND_ADDR=127.0.0.1`). Inbound P2P (TCP + UDP): `P2P_PORT` (base-reth-node, default `10431`) and `CONSENSUS_P2P_PORT` (base-consensus, default `9234`). New blocks arrive over the consensus port, so open it first. The consensus RPC (`optimism_syncStatus`) is `CONSENSUS_RPC_PORT` (`9563`).

## Upgrade

Copy `BASE_NODE_IMAGE` from `env.template` into `.env`, then `docker compose pull && docker compose up -d`. Check the [release notes](https://github.com/base/base/releases) first: releases can remove flags or change defaults. For a merged same-series pin, from the repo root:

```bash
./scripts/apply-tag-only.sh base
```

## Testnet

For Base Sepolia (chain ID 84532), set the values at the end of `env.template` and use `--chain=base-sepolia` in the snapshot command.

To run mainnet and Sepolia on one host, use a separate checkout for each. Give the second one its own `COMPOSE_PROJECT_NAME`, `CONTAINER_PREFIX`, ports, `HOST_DATADIR` and `HOST_CONSENSUS_DATADIR`.

Docs: [Run a node](https://docs.base.org/specifications/node-operators/run-a-node) · [Snapshots](https://docs.base.org/specifications/node-operators/snapshots) · [Performance](https://docs.base.org/specifications/node-operators/performance-tuning)
