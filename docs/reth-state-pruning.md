# Reth / op-reth state pruning

Policy and procedure for bounding account/storage history on reth-family nodes while keeping receipts and logs. Read when adding or changing a reth / op-reth chain, or when pruning an existing datadir. Client choice and retention basics stay in [AGENTS.md](../AGENTS.md#client-selection-historical-receipts--logs).

**Policy:** Default archive, no extra prune flags. Optional state window: edit `$DATADIR/reth.toml` → offline **`reth prune` / `op-reth prune`** (execution client **stopped**) → start **`node`** with the same segment config; do not rely on live prune alone to shrink an archive datadir.

**Defaults for new setups**

- Run **`node`** in **archive** mode (no `--full` / `--minimal`) when historical log/receipt RPC is the goal.
- Match **snapshot tier** to runtime: an **archive** snapshot with archive runtime; a **full** or **minimal** publisher snapshot with `--full` or `--minimal` on `node`. Do **not** bootstrap from an **archive** snapshot and then add `--prune.account-history.distance` / `--prune.storage-history.distance` on live **`node`** — that forces a huge online Prune backlog and can stall the head (fix is tier alignment or offline prune, not lowering distance below **10064**).
- **`NODE_TYPE=archive` (or archive runtime) plus state-pruning flags or `[prune.segments.account_history]` / `storage_history` in `$DATADIR/reth.toml` is only admitted when the datadir is built by sync from scratch** (genesis / P2P, no archive-tier snapshot import). Pruning then happens incrementally during sync. After an **archive snapshot** restore, use plain archive **without** those segments on first start, or a **full/minimal** snapshot tier, or **offline `prune`** once import is done — not archive snapshot + state-prune config on bootstrap.

**Geth-style full (receipts/logs kept, state windowed)**

- Use **only** `[prune.segments.account_history]` and `[prune.segments.storage_history]` with the same `distance` (≥ **10064**, Reth minimum unwind distance). Leave receipts, bodies, sender recovery, and transaction lookup segments unset unless the chain README says otherwise.
- **Offline:** put segments in **`$DATADIR/reth.toml`**, stop the client, run **`prune`** with **`--chain`**, **`--datadir`**, and storage flags (e.g. **`--storage.v2=true`**). On some forks (e.g. **celo-reth**), **`prune` does not accept `--prune.*`** — config must be in **`reth.toml`**. **`node`** still accepts `--prune.*` for ongoing policy; keep it aligned with what offline **`prune`** applied.
- **Do not** use Reth **`--full`** or **`--minimal`** when the goal is state-only shrink; **`--full`** also windows receipts/logs.

**Pruned replica from day one**

- Restore a publisher **pruned full** snapshot and use the matching **`--full`** (+ segment flags required by that snapshot). Conduit OP Stack layout and checkpoint rules: [`docs/op-reth-storage-v2.md`](op-reth-storage-v2.md).

**OP Stack L2**

- Do not prune **block bodies** below what **op-node** EL sync needs (L1-info deposit tx in retained bodies). Avoid **`--minimal`** where chain or Optimism docs forbid it.

**Documentation**

- Chain **`README.md`**: **State retention** — default mode, snapshot tier, and optional offline prune pointer when the chain uses op-reth/reth (example: [`celo/README.md`](../celo/README.md)).
