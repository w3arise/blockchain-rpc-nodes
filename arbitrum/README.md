# Arbitrum (nitro)

Mainnet node, archive by default. Chain data: `$HOME/arbitrum-data`.

## State retention

| Mode | `.env` | Old state |
| --- | --- | --- |
| Archive (default) | `ARCHIVE=true`, `STATE_HISTORY=0` | All state since the datadir became an archive |
| Full node | `ARCHIVE=false`, `STATE_HISTORY=345600` | Not served |

Both modes keep all blocks, receipts and logs. Set the two variables together, and match the mode the datadir already has. Switching a full node to archive does not bring back older state.

**Do not set `STATE_HISTORY` to a non-zero value** on an existing archive datadir or after restoring an archive snapshot — Nitro prunes history immediately. For pruned full-node behavior (~24h retention), set `STATE_HISTORY=345600` and `ARCHIVE=false` only on a fresh sync or when you accept the prune. See [docs/nitro.md](../docs/nitro.md#arbitrum-nitro-pathdb--pbss).

## Log search index

`LOG_HISTORY` sets how many recent blocks `eth_getLogs` can search through the index (default `9400000`, the Nitro default). `0` indexes all blocks, which suits historical log queries.

## Start

```bash
cp env.template .env    # set L1_URL, L1_BEACON_URL
docker compose up -d
```

## Upgrades

Same-series patch tags are **tag-only** — see [AUTO_UPGRADES.md](../AUTO_UPGRADES.md). CI may open a pin PR; after merge, apply on the host (do not recopy `env.template` — that wipes `L1_URL` / `L1_BEACON_URL`):

```bash
# from the repo root (hosts: clean arbitrum/ checkout)
./scripts/apply-tag-only.sh arbitrum
```

Series jumps come as a separate PR and apply the same way: read the release notes before merging. When Offchain Labs release notes or docs say one-way / cannot downgrade (historically Nitro 3.8 and 3.10), set `AUTO_APPLY_HOLD=1` in `.env` before the merge, stop compose and cold-copy `$HOME/arbitrum-data` first.

Keep `STATE_HISTORY` and `ARCHIVE` as they are on an existing datadir.

Docs: [Run an Arbitrum full node](https://docs.arbitrum.io/run-arbitrum-node/run-full-node) · [OffchainLabs/nitro](https://github.com/OffchainLabs/nitro)
