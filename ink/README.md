# Ink (op-reth + op-node)

Mainnet OP Stack L2 (chain ID 57073). Chain data: `$HOME/ink-op-reth-data`, `$HOME/ink-op-node-data`.

Signed transactions are forwarded to `https://rpc-gel.inkonchain.com`.

## Start

```bash
./configure.sh          # create .env, set EXT_IP and P2P advertise IP
# edit .env — set OP_NODE_L1_ETH_RPC, OP_NODE_L1_BEACON
./create-jwt.sh
docker compose up -d
```

RPC: `http://127.0.0.1:21145` · WS: `ws://127.0.0.1:21146`

## Snapshot

Ink snapshots are published at [snapshots.optimism.io](https://snapshots.optimism.io/) for
network `ink-mainnet-0`. Both `full` and `archive` NODE_TYPE options are available as
`.tar.zst` op-reth datadirs.

For archive runtime (this setup), restore from an archive-tier snapshot:

```bash
# Download (follow redirect; aria2c or curl)
curl -LOJ https://snapshots.optimism.io/api/snapshots/ink-mainnet-0/latest/archive/checksum
curl -LOJ https://snapshots.optimism.io/api/snapshots/ink-mainnet-0/latest/archive/archive
sha256sum -c ink-mainnet-0-op-reth-archive-*.tar.zst.sha256sum
# Extract into datadir (same filesystem preferred — mv is a rename)
mkdir -p "$HOME/ink-op-reth-data"
tar --use-compress-program=zstd -xf ink-mainnet-0-op-reth-archive-*.tar.zst \
  -C "$HOME/ink-op-reth-data"
```

After restore, run `./configure.sh` and `./create-jwt.sh` if not done yet, then start normally.
Skip genesis sync when restoring from a snapshot; op-node will derive from the snapshot tip.

## State retention

Archive op-reth (no `--full` or `--minimal`). Receipts and logs are kept from genesis.
Account and storage history stay in the datadir.

To shrink state only (keep receipts/logs), stop op-reth, set
`[prune.segments.account_history]` and `[prune.segments.storage_history]` in
`$HOME/ink-op-reth-data/reth.toml` (`distance` ≥ 10064), run offline
`op-reth prune --chain=ink --datadir=/data --storage.v2=true`, then start `node` with the
same segments. `--full` also windows receipts and logs — do not use it for state-only shrink.

## Host ports

RPC stays localhost-only by default (`RPC_BIND_ADDR=127.0.0.1`). Inbound P2P (TCP + UDP):
`P2P_PORT` (op-reth, default `10451`) and `OP_NODE_P2P_PORT` (op-node, default `9231`).

## Upgrade

Stop the stack, copy `OP_RETH_IMAGE` and `OP_NODE_IMAGE` from `env.template` into `.env`,
then `docker compose pull && docker compose up -d`. Same-series Superchain patches are
tag-only. After the pin PR merges, from the repo root:

```bash
./scripts/apply-tag-only.sh ink
```

See [op-reth releases](https://docs.optimism.io/releases/op-reth) and
[op-node releases](https://docs.optimism.io/releases/op-node).

Docs: [Running Ink Nodes](https://github.com/inkonchain/node) · [Ink docs](https://docs.inkonchain.com/) · [Optimism node operators](https://docs.optimism.io/node-operators/tutorials/node-from-docker)
