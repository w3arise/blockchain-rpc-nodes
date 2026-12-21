# ApeChain (Caldera Nitro)

Mainnet pruned replica. Settles on Arbitrum One. Chain data: `$HOME/apechain-data`.

Requires a synced **Arbitrum One** RPC (`arbitrum/` or private endpoint).

The Caldera image runs as **`user` (UID 1000, GID 1000)**. Datadir inside the container: `/home/user/.arbitrum`.

## State retention

PathDB pruned replica: `"archive": false` in `config/nodeConfig.json`.

For archive mode, set `"archive": true` and `"state-history": 0` in `config/nodeConfig.json` (much larger disk).

**Do not set `state-history` to a non-zero value** on an existing archive datadir or after restoring an archive snapshot — Nitro prunes history immediately. See [docs/nitro.md](../docs/nitro.md#arbitrum-nitro-pathdb--pbss).

## Datadir permissions

Docker cannot create bind-mount host directories as UID 1000 — if `$HOME/apechain-data` is missing, the daemon creates it as **root**. Nitro then fails to write chain data.

**Before the first `docker compose up`**, create the directory with the correct owner:

```bash
mkdir -p "$HOME/apechain-data"
sudo chown -R 1000:1000 "$HOME/apechain-data"
```

If your login user is already UID 1000, `mkdir -p "$HOME/apechain-data"` alone is enough (skip `chown`).

If compose already created a root-owned datadir:

```bash
docker compose down
sudo chown -R 1000:1000 "$HOME/apechain-data"
docker compose up -d
```

## Start

```bash
mkdir -p "$HOME/apechain-data"
sudo chown -R 1000:1000 "$HOME/apechain-data"   # skip if your UID is already 1000
cp env.template .env    # set PARENT_CHAIN_RPC (Arbitrum One)
docker compose up -d
```

## Snapshot

Official snapshot ([ApeChain run-node docs](https://docs.apechain.com/run-node)): [Caldera S3](https://caldera-chain-data-snapshots.s3.us-west-2.amazonaws.com/exported-snapshots/nitro-apechain/nitro-apechain-2026-Jul-30.tar.zst) (`tar.zst`, unpacks to `nitro/`).

Restore into `$HOME/apechain-data/apechain/nitro/`, then start compose. Verify the URL is reachable from your host before downloading.

Alternatively, add `--init.url=<snapshot-url>` to `docker-compose.yml` command for a one-time first start with an empty datadir.

## Upgrade

1. `docker compose down`
2. Copy `NITRO_IMAGE` from `env.template` into `.env` (keep parent RPC / ports).
3. Pull the updated `config/nodeConfig.json` from this repo (v3.12+ uses `node.da.anytrust` and feed `allowed-addresses`).
4. `docker compose pull && docker compose up -d`
5. Follow [ApeChain run-node docs](https://docs.apechain.com/run-node) for release-specific checks.

## Testnet

Curtis testnet uses image `public.ecr.aws/i6b2w2n6/nitro-node:curtis4` and Arbitrum Sepolia as parent. See [ApeChain run-node docs](https://docs.apechain.com/run-node).

Docs: [Run a replica node](https://docs.apechain.com/run-node)
