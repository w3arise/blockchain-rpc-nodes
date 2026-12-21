# Arbitrum Nitro (PathDB / PBSS)

Read when adding or changing an Arbitrum Nitro chain, or when touching `state-history` / forwarding settings.

All Nitro setups in this repo prefer **PathDB** (`--execution.caching.state-scheme=path`, or `"state-scheme": "path"` in a config file).

## Archive vs pruned (state history)

Two flags control retention on PathDB nodes:

| Flag | Default | Meaning |
| --- | --- | --- |
| `--execution.caching.state-history` | `345600` (~24h at 250ms blocks) | Recent blocks of state history to retain. **`0` = unlimited** (archive). PathDB only. |
| `--execution.caching.archive` | off | Required for archival nodes; retains past block state. |

**Archive mode** — both together with `state-history=0`:

```
--execution.caching.state-scheme=path
--execution.caching.state-history=0
--execution.caching.archive
```

**Pruned full node** — set `state-history` to a non-zero value (e.g. `345600` for ~24h) and omit `--execution.caching.archive` (or `"archive": false` in a config file).

**Repo default for archive setups:** `STATE_HISTORY=0` plus `--execution.caching.archive` in compose.

## Transaction forwarding (writes)

Non-sequencer Nitro nodes do **not** accept `eth_sendRawTransaction` locally. They must **forward** signed txs to the chain’s sequencer RPC via `--execution.forwarding-target`.

| Setup | Forwarding |
| --- | --- |
| **Replica / archive RPC node** (this repo’s default) | Set `FORWARDING_TARGET` in `env.template` to the chain’s official **sequencer** URL (from chain docs or `connecting` page). Wire `--execution.forwarding-target=${FORWARDING_TARGET}` in compose. Reads are served from the local datadir; writes are relayed upstream. |
| **Built-in Nitro preset** (e.g. Arbitrum One with `--chain.id=42161`) | Nitro may auto-fill the sequencer URL from embedded chain info when the sequencer is disabled — verify with a test `eth_sendRawTransaction` after scaffold. |
| **Custom `chain.info` file** (Robinhood, Plume, Conduit Orbit, …) | Auto-fill usually does **not** apply — **`FORWARDING_TARGET` is required**. |

**Do not** set `--execution.forwarding-target=null` on RPC nodes in this repo — Nitro drops incoming transactions and clients fail with errors such as *publishing transactions not supported by this endpoint*. Use `null` only for batch posters / sequencers that publish txs themselves (not our RPC replicas).

Reference: [`plume/env.template`](../plume/env.template), [`robinhood/env.template`](../robinhood/env.template).

## Critical: do not change `state-history` casually

Tested behavior on existing datadirs:

- **Archive → pruned:** changing `state-history` from `0` to any non-zero value **immediately prunes** retained history.
- **Snapshot restore:** starting with `state-history != 0` against a restored archive snapshot **prunes the DB on first start**. Keep `state-history=0` when restoring archive snapshots unless you intentionally want a pruned node.

For pruned full-node behavior after a safe archive restore, change `STATE_HISTORY` only once you confirm the node is synced and you accept the pruning.

Flag this in every Nitro chain README under a **State retention** section (see `arbitrum/README.md`).


## Checklist for new chain

Applies in addition to the **All chains** items in [AGENTS.md](../AGENTS.md#checklist-for-new-chain); the numbering continues from there.

### Nitro (PathDB / PBSS)

20. Use `STATE_SCHEME=path`, `STATE_HISTORY=0`, and `--execution.caching.archive` for archive defaults (see [Arbitrum Nitro (PathDB / PBSS)](#arbitrum-nitro-pathdb--pbss)).
21. Add a **State retention** section to the chain README — warn that non-zero `state-history` prunes on change or snapshot restore.
22. Wire **`FORWARDING_TARGET`** + `--execution.forwarding-target=${FORWARDING_TARGET}` for non-sequencer RPC nodes (see [Transaction forwarding (writes)](#transaction-forwarding-writes)). Do not use `null` unless the chain is intentionally read-only. Document in the chain README that writes are forwarded to the sequencer.
