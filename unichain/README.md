# Unichain (op-reth + op-node or kona-node)

Mainnet OP Stack L2 (chain ID 130). Chain data: `$HOME/unichain-op-reth-data`, plus `$HOME/unichain-op-node-data` or `$HOME/unichain-kona-data`.

Signed transactions are forwarded to `https://mainnet-sequencer.unichain.org`.

## Start

```bash
./configure.sh          # create .env, set EXT_IP and P2P advertise IP
# edit .env — set OP_NODE_L1_ETH_RPC, OP_NODE_L1_BEACON
./create-jwt.sh
docker compose up -d    # COMPOSE_PROFILES=op-node by default
```

RPC: `http://127.0.0.1:9541` · WS: `ws://127.0.0.1:9542`

## Rollup client

`COMPOSE_PROFILES` picks the rollup client. op-reth always starts. Run only one rollup client at a time.

| Value | Container | Datadir |
| --- | --- | --- |
| `op-node` (default) | `unichain-op-node` | `$HOME/unichain-op-node-data` |
| `kona` | `unichain-kona-node` | `$HOME/unichain-kona-data` |

To switch, stop the running rollup container first:

```bash
docker stop unichain-op-node          # or unichain-kona-node
# edit .env — COMPOSE_PROFILES=kona   # or op-node
docker compose up -d
```

An `.env` without `COMPOSE_PROFILES` starts no rollup client. Rerun `./configure.sh` to add it.

Kona runs as uid 10001 and must own its datadir. The user that runs the node cannot change that owner, so run this once **as root** before the first Kona start. Use the full path (`HOST_KONA_DATADIR`), because root has a different `$HOME`:

```bash
chown 10001:10001 /home/<NODE_USER>/unichain-kona-data
```

Kona is not the production rollup client. [OP Labs](https://docs.optimism.io/node-operators/kona-node/run/docker) says production deployments should use op-node. Kona checks the unsafe block signer with `eth_getProof`, so its L1 RPC must serve proofs for recent blocks (on a Reth L1, raise `--rpc.eth-proof-window`).

## Snapshot

No official datadir snapshot. Sync from genesis with `OP_NODE_SYNCMODE=execution-layer`. Peer bootstrap uses `OP_RETH_BOOTNODES` from `env.template`.

## State retention

Archive op-reth (no `--full` or `--minimal`). Receipts and logs are kept from genesis. Account and storage history stay in the datadir.

To shrink state only, stop op-reth, set `[prune.segments.account_history]` and `[prune.segments.storage_history]` in `$HOME/unichain-op-reth-data/reth.toml` (`distance` ≥ 10064), run offline `op-reth prune --chain=unichain --datadir=/data --storage.v2=true`, then start `node` with the same segments. `--full` also windows receipts and logs.

## Upgrade

op-reth and op-node share one target; Kona has its own (`./scripts/apply-tag-only.sh unichain-kona-node`). If your `.env` has no `KONA_NODE_IMAGE` line, add it (copy it from `env.template`), also when you do not run Kona: without it auto-apply refuses the Kona target. After the pin PR merges, from the repo root:

```bash
./scripts/apply-tag-only.sh unichain
```

See [op-reth releases](https://docs.optimism.io/releases/op-reth) and [op-node releases](https://docs.optimism.io/releases/op-node).

## Host ports

RPC stays localhost-only by default (`RPC_BIND_ADDR=127.0.0.1`). Inbound P2P (TCP + UDP): `P2P_PORT` (op-reth, default `10405`) and the active rollup port, `OP_NODE_P2P_PORT` (op-node, default `9230`) or `KONA_P2P_PORT` (kona, default `9232`). Rollup RPC is `OP_NODE_RPC_PORT` (`9543`) or `KONA_RPC_PORT` (`9544`).

## Testnet

For Unichain Sepolia (chain ID 1301), edit `docker-compose.yml` (`--chain=unichain-sepolia`, sequencer `https://sepolia-sequencer.unichain.org`, and `--chain=1301` for kona) and swap the `OP_NODE_*` network/L1 vars in `.env` — see comments in `env.template`.

Docs: [Set up a node](https://developers.uniswap.org/docs/unichain/getting-started/set-up-a-node) · [Uniswap/unichain-node](https://github.com/Uniswap/unichain-node) · [Kona node](https://docs.optimism.io/node-operators/kona-node/run/docker) · [Optimism node operators](https://docs.optimism.io/node-operators/tutorials/node-from-docker)
