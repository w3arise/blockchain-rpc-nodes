# Lisk (op-reth + op-node) — historical

> **Historical.** The Lisk Chain (OP Stack L2) is shut down ([announcement](https://lisk.com/blog/posts/lisk-chain-has-closed/)). This directory is kept for archive / read-only RPC against an existing datadir. No further pin bumps; not on the tag-only auto-upgrade allowlist.

Chain data: `$HOME/lisk-op-reth-data`, `$HOME/lisk-op-node-data`.

## Start

```bash
./configure.sh          # create .env, set EXT_IP and P2P advertise IP
# edit .env — set OP_NODE_L1_ETH_RPC, OP_NODE_L1_BEACON
./create-jwt.sh
docker compose up -d
```

Expect no new blocks after the network halt. The explorer is read-only: [blockscout.lisk.com](https://blockscout.lisk.com/).

## Snapshot

Archival op-reth datadir snapshots (if still published): [snapshots.lisk.com/mainnet](https://snapshots.lisk.com/mainnet) (`latest-reth-datadir`). Gelato mirror: [lisk.snapshots.gelato.cloud](https://lisk.snapshots.gelato.cloud/index.html) (`reth/archival/datadir`).

```bash
# example — resolve latest name from snapshots.lisk.com/mainnet/latest-reth-datadir, then:
tar --directory "$HOME/lisk-op-reth-data" -I lz4 -xf lisk-reth-archival-datadir-*.tar.lz4
# or: tar --directory "$HOME/lisk-op-reth-data" -xf <snapshot>.tar.gz
docker compose up -d
```

Skip a fresh genesis sync after restore.

## Host ports

When running a public replica, allow inbound P2P (TCP + UDP): `P2P_PORT` (op-reth, default `10411`) and `OP_NODE_P2P_PORT` (op-node, default `9222`). RPC stays localhost-only by default (`RPC_BIND_ADDR=127.0.0.1`).

## Testnet

Lisk Sepolia was decommissioned with the L2. The compose comments for `--chain=lisk-sepolia` remain for historical reference only.

Docs: [LiskHQ/lisk-node](https://github.com/LiskHQ/lisk-node) · [Optimism node operators](https://docs.optimism.io/node-operators/tutorials/node-from-docker)
