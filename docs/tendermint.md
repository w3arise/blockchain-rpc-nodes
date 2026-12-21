# Tendermint / CometBFT-style setup

Read when adding or changing a Cosmos SDK / Ethermint-style chain (init, `patch-config.sh`, genesis, snapshots).

Cosmos SDK, Ethermint-style EVM, and similar chains in this repo use **`seid` / `tacchaind` / `movad` init** plus **`patch-config.sh`**. Reference: [`sei/`](../sei), [`tac/`](../tac), [`cronos/`](../cronos), [`mova/`](../mova).

## Init generates config; patch operator fields

1. **`init-database.sh`** runs `<binary> init … --home /data` (usually via `docker compose run` with `--entrypoint`).
2. **Keep** the generated **`config.toml`** and **`app.toml`**. Do **not** commit or `cp` a full vendored mainnet `config.toml` over init output — that hides client default changes between versions and is not the Tendermint/CometBFT convention.
3. **`patch-config.sh`** is **idempotent**: moniker, `persistent_peers`, P2P `laddr` / `external_address`, `[tx_index] indexer`, `app.toml` pruning, and chain-specific RPC caps (e.g. Tac `gas-cap`, Mova `noderpc.toml`). Values come from `.env`.
4. If patch **errors on a missing key**, init did not emit that key — add **only that flag** (or section) after validating on **linux/amd64** (or the chain’s published arch). Do not restore a full copied config to silence the error.
5. Do **not** pre-apply community-only P2P hardening (`pex = false`, `max_num_inbound_peers = 0`, etc.) until a real init + sync shows it is required. Persistent peers may live in `.env`; do **not** link third-party repos in README or `CHAIN_LINKS.md`.

## Genesis is separate from config

- Init always writes a **local** `genesis.json`. For a public network, **replace** it with the chain genesis: download at init time, **sha256-check**, verify `chain_id`. Do **not** commit genesis when gentx memos or validator metadata contain **operator IPs** or other sensitive host data.
- Sei may ship genesis via init; Tac and Mova download after init — same rule: checksum + chain id, no committed file with operator IPs.

## Chain-specific files init does not create

Some clients use extra TOML (e.g. Mova **`noderpc.toml`** for `rpc_gas_limit` / log caps). Install from repo **`only when init did not create the file`**, then patch. Do not treat operator copies of those files as official chain publishes.

## Sources: official in docs, scripts elsewhere

- **Documentation** (README, `CHAIN_LINKS.md`, `env.template` comments, `AGENTS.md`, `CLIENT_UPDATES.md`): link **only official** publishers for that chain ID — see [Official documentation in git](../AGENTS.md#official-documentation-in-git).
- **Scripts** may download genesis or seed peers from non-official URLs when the vendor publishes no file; keep URLs in code, checksum in script, genesis out of git. Do not copy those URLs into docs.
- Verify network identity with live `eth_chainId` and the pinned image — do not assume docs or chainlist entries for another chain ID on the same brand apply.

## Ports and health

- Same as other L1s here: `RPC_BIND_ADDR` + `HTTP_PORT` / `WS_PORT`; P2P **TCP + UDP** on a public host port; CometBFT RPC on localhost (`26657` typical).
- Some Ethermint gateways return **`eth_syncing` as an object** even when caught up — prefer **block head / block time** for health checks, not `result === false` alone.

## Snapshot source preference (Tendermint / Cosmos SDK)

Same product goal as Geth: **full history** (blocks → logs / receipts), **not** full **state** history by default. On Tendermint / CosmoseVM chains, retaining full blocks (with a working tx indexer) is enough for historical logs/receipts; pruning old app state is fine.

When researching snapshots (incl. CosmoseVM / Ethermint-style EVM, e.g. Tac):

1. **Prefer official `full` first** — full block history (and indexer where applicable); state may be pruned. Example for Tac: Ankr `tac-*-full-latest` in [`NETWORKS.md`](https://github.com/TacBuild/tacchain/blob/main/NETWORKS.md) (`snapshot.tac.ankr.com`).
2. **Archive next** — full state history (`pruning = "nothing"` / official `archive` snapshots). Use when historical `eth_call` / state at old heights is required, or when no viable `full` snapshot exists.
3. Treat other community snapshots (NodeStake, etc.) as usable only after checking block retention and whether the tx **indexer** is retained (not `indexer = "null"`).
4. **[Polkachu Tendermint snapshots](https://www.polkachu.com/tendermint_snapshots)** — useful catalog for many Cosmos/Tendermint chains, but **always pruned** for operator/validator bootstrap (`pruning-keep-recent` ~100, often `indexer = "null"`, sometimes state-synced so size stays tiny). **Last resort** for this repo’s historical receipts/logs RPC goal — document as pruned tip-only and only after `full` / `archive` sources are unavailable or broken.

When documenting a chain, list the preferred **`full`** URL in `CHAIN_LINKS.md` / README first (then archive if needed); mention Polkachu only as a pruned fallback if needed.


## Checklist for new chain

Applies in addition to the **All chains** items in [AGENTS.md](../AGENTS.md#checklist-for-new-chain); the numbering continues from there.

### Tendermint / CometBFT (Cosmos SDK, Ethermint EVM)

23. **`init-database.sh`**: binary `init` only; **do not** overwrite generated `config.toml` / `app.toml` with a vendored full config — [Tendermint / CometBFT-style setup](#tendermint--cometbft-style-setup).
24. **`patch-config.sh`**: idempotent operator patches from `.env`; genesis download + checksum when init’s genesis is not the public chain.
25. **`indexer = "kv"`** (or chain-required equivalent) for historical tx/log RPC unless documented otherwise; pruning in `app.toml` / CLI aligned with user choice — warn that pruning cannot change after first start when the client enforces it.
26. **Official links only** in README and `CHAIN_LINKS.md`; genesis download URLs stay in scripts. Never commit genesis with operator IPs in gentx memos.
