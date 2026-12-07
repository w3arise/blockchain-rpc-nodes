# Neo X v0.6.x → v0.7.0 (Undulation)

One-shot upgrade for an **existing** Neo X datadir. Fresh nodes use [`neox/init-database.sh`](neox/init-database.sh) only — do not follow this doc on an empty `$HOST_DATADIR`.

Upstream: [bane-labs/go-ethereum v0.7.0](https://github.com/bane-labs/go-ethereum/releases/tag/v0.7.0).

This is **needs-config**, not tag-only. Do **not** run `./scripts/apply-tag-only.sh neox` for this bump.

## Why

v0.7.0 requires an offline PebbleDB migrate and a genesis re-init that keeps chain data. `init-database.sh` is the wrong path: it offers to wipe an existing `geth` database.

Repo pin: `GETH_VERSION=v0.7.0`. Genesis files under `neox/config/` are refreshed from the release assets (adds `neoXPrepareRequestExtensionBlock`).

Extension halt heights (from the release): MainNet **8530000**, TestNet **11388000**. Verify the tip is past the halt after start; do not put those heights in durable chain docs.

## Steps

Run from `neox/` with the node **stopped**. Cold-copy `$HOST_DATADIR` first when you need a rollback.

```bash
# 1. Pin
# Copy GETH_VERSION=v0.7.0 from env.template into .env

# 2. Build the local image
docker compose build

# 3. Offline PebbleDB upgrade
docker compose run --rm \
  --entrypoint geth \
  -v "${HOST_DATADIR:-$HOME/neox-data}:/data" \
  neox-node db pebble-upgrade --datadir /data

# 4. Re-init genesis (keeps existing DB)
# mainnet:
docker compose run --rm \
  --entrypoint geth \
  -v "${HOST_DATADIR:-$HOME/neox-data}:/data" \
  -v "$(pwd)/config/genesis_mainnet.json:/config/genesis.json:ro" \
  neox-node init --datadir /data /config/genesis.json

# testnet: use config/genesis_testnet.json instead

# 5. Start
docker compose up -d
```

Optional hold while catching up past the extension height: `AUTO_APPLY_HOLD=1` in `.env`, clear it after the tip is past the halt.

## Do not

- Run `./init-database.sh` against a populated datadir for this upgrade.
- Use `./scripts/apply-tag-only.sh neox` for the v0.7.0 bump.
- Change `HOST_DATADIR` mid-migrate.
