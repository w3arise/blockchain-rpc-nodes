# Agent guide

Conventions for adding and maintaining chain nodes in this repo (L1, L2, OP Stack, ZK Stack, and others). OP Stack / Conduit-specific notes are in their own sections below.

This repository is **public**. Do not commit or write secrets, live `.env` values, JWT keys, credentialed RPC URLs, operator IPs/hostnames, or a living host-vs-pin table. Also never commit cloud credentials, Discord/webhook secrets, or unpublished snapshot URLs with auth. Commit messages and PR bodies stay as generic as the code. Placeholders in `env.template` stay empty. Host evidence and audit canvases stay **local** (local uncommitted audit sheets, gitignored `scripts/.client-audit-cache.json`) — see [CLIENT_UPDATES.md](CLIENT_UPDATES.md).

**Strongly recommended before every `git push`:** run [gitleaks](https://github.com/gitleaks/gitleaks) on the commits you are about to send. Exit code `1` means leaks found — fix them before pushing. Example (range vs the default branch):

```bash
gitleaks detect --source . --log-opts="origin/main..HEAD" --redact --no-banner
```

Omit `--log-opts` to scan the whole history when needed. Gitleaks catches secrets; still review the same range for operator IPs, hostnames, and personal data (those are often not secret-shaped). Use a repo `.gitleaks.toml` when present.

Nodes in this repo are meant to run on **Linux hosts**. Do not target macOS for deployment scripts.

## Client selection (historical receipts & logs)

**Primary product goals:**

1. **Historical receipts and logs** — block/`eth_getLogs` history from genesis or a long window (drives client/mode selection below).
2. **Transaction submission** — `eth_sendRawTransaction` (and equivalent write RPC) must work on every JSON-RPC endpoint this repo ships, unless a chain README explicitly documents a read-only exception.

Historical **state** queries (`eth_call` / proofs at old blocks) are secondary and often intentionally omitted.

Client “full” vs “archive” means different things — do not assume they match:

| Family | Typical “full” | Typical “archive” |
| --- | --- | --- |
| **Geth / geth forks** (incl. BSC-lineage, Core, op-geth, …) | Keeps **full block / receipt / log** history; **prunes old state**. Enough for our receipts/logs goal. | Also keeps historical **state** (much heavier on hash scheme). |
| **Reth** (incl. op-reth; prefer Storage V2 when available, else V1) | Default `--full` prunes receipts/logs to a short window (~**10k** blocks). **Not enough** for historical log RPC. | Keeps full receipts/logs (and state unless separately pruned). |

### Choosing the client family

When a chain offers **both** reth-family and geth-family clients:

1. Rank viable modes inside each family (sections below).
2. **Present the options to the user** (client, mode letter, receipts/logs retention, state retention, snapshot/HW notes).
3. **Do not implement until the user picks.** Lean recommendation when asked: **prefer Reth** (usually archive / state-pruned archive) over Geth for new setups, unless HW, snapshots, or chain support clearly favor Geth.

When only one family exists, still present the ranked modes for that family and confirm before building. Document the chosen mode and retention flags in `<chain>/README.md` (**Pruning Mode** / **State retention**).

### Geth-based (within-family ranking)

Most preferred → least preferred:

1. **A. PBSS archive** (`--state.scheme=path`, archive / configurable state history) — full receipts/logs; **state history is configurable** (retain recent `X` states via `--history.state` / equivalent). Best when PBSS is supported and snapshots/docs allow it.
2. **B. PBSS full** (`--state.scheme=path`, non-archive) — almost the same for our use case (full receipts/logs); less flexible if you later want a bounded recent-state window. Prefer A when state-history is configurable.
3. **C. Hash full** (`--state.scheme=hash`, `--gcmode=full`) — full blocks/receipts/logs from genesis (or snapshot tip); no historical state. Prefer over hash archive.
4. **D. Hash archive** (`--gcmode=archive` on hash) — only if A–C are unavailable. Full data including state; **much heavier** disk/CPU. Avoid when a full (non-archive) hash or any PBSS option exists.
5. **E. Heavily pruned snapshots** (ancient/block prune from a cutoff) — last resort. Prefer snapshots that retain at least **~6 months** of block/receipt/log history over ~1-week (or shorter) pruned tips.

Notes:

- Do **not** enable `--pruneancient` / equivalent if it drops receipts/logs older than a short window.
- Prefer official **PBSS/path** snapshots when choosing A/B; hash and path datadirs are incompatible.
- On many geth forks, `--gcmode=archive` **forces hash** scheme — treat that as D, not A.

### Reth-based (within-family ranking)

Most preferred → least preferred:

1. **A. Archive** — only stock mode that keeps **full receipts and logs**. Default choice for reth when historical log RPC is required.
2. **B. `--full`** — prunes receipts/logs to ~last 10k blocks. Use only when historical logs are explicitly not needed.

**Operator preference (reth):** start from **archive**, then bound **account/storage history** only if the admin wants Geth-style “full receipts/logs, pruned state.” Do not use Reth **`--full`** for that — it prunes receipts/logs too. See [Reth / op-reth state pruning](#reth--op-reth-state-pruning).

### Reth / op-reth state pruning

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

- Restore a publisher **pruned full** snapshot and use the matching **`--full`** (+ segment flags required by that snapshot). Conduit OP Stack layout and checkpoint rules: [`docs/op-reth-storage-v2.md`](docs/op-reth-storage-v2.md).

**OP Stack L2**

- Do not prune **block bodies** below what **op-node** EL sync needs (L1-info deposit tx in retained bodies). Avoid **`--minimal`** where chain or Optimism docs forbid it.

**Documentation**

- Chain **`README.md`**: **State retention** — default mode, snapshot tier, and optional offline prune pointer when the chain uses op-reth/reth (example: [`celo/README.md`](celo/README.md)).

### Checklist reminder

When researching a new chain, list viable options (Reth A–B and/or Geth A–E) with trade-offs, recommend **Reth** when both families work, and **wait for the user to choose** before scaffolding. See also [Archive and state retention (general)](#archive-and-state-retention-general).

## RPC gas cap

Unless a chain’s docs or operator requirements say otherwise, set the execution client’s RPC gas cap to **`600000000`** (600M) via env (typically `GAS_CAP`) and wire it to the client flag (e.g. `--rpc.gascap=${GAS_CAP}`). This matches the BSC / DRPC default used elsewhere in the repo. Prefer making it env-configurable rather than hardcoding.

## RPC host bind and HTTP port

Every compose deployment that publishes JSON-RPC (or an equivalent HTTP API) must use env-configurable **host bind** and **host HTTP port**. Do not hardcode `127.0.0.1:8341:8545` (or any host IP / host port) in `docker-compose.yml`.

In `env.template` under `### Ports ###`:

| Variable | Default | Role |
| --- | --- | --- |
| `RPC_BIND_ADDR` | `127.0.0.1` | Host bind for HTTP / WS / admin RPC. Change to `0.0.0.0` only when LAN access is intentional. |
| `METRICS_BIND_ADDR` | `127.0.0.1` | Host bind for a published Prometheus / metrics port. Keep this separate from `RPC_BIND_ADDR`. |
| `HTTP_PORT` | chain-specific | Host port mapped to the client’s in-container HTTP listen port. |
| `WS_PORT` | chain-specific | Same for WebSocket, when the client exposes it. |

Compose mapping — host side from env, container side **fixed** at the client default (e.g. `8545` / `8546`). Prefer a **fail-safe** compose default for published binds so an unset var does not open the port on all interfaces:

```yaml
ports:
  - ${RPC_BIND_ADDR:-127.0.0.1}:${HTTP_PORT}:8545
  - ${RPC_BIND_ADDR:-127.0.0.1}:${WS_PORT}:8546
  - ${METRICS_BIND_ADDR:-127.0.0.1}:${METRICS_PORT}:6060
```

Same idea for other sensitive host publishes and for client listen flags that interpolate the bind (`--http.addr=${RPC_BIND_ADDR:-127.0.0.1}`). Do not fail-safe P2P ports to localhost — those must stay reachable. An explicit value in `.env` always overrides the compose fail-safe.

Do not make both sides the same env var unless the client requires it.

Published metrics use `METRICS_BIND_ADDR`, so opening RPC to the LAN does not also publish metrics.

`network_mode: host` binds through the client listen flags (`--http.addr`, `HTTP_ADDR` / `WS_ADDR`, and the same for metrics). Add `RPC_BIND_ADDR` or `METRICS_BIND_ADDR` only when compose or those flags interpolate the variable. An alias that nothing reads does not change the bind — leave it out (BSC, Fantom, Linea, Sonic).

New setups use these names. Family-specific aliases (`EN_HTTP_PORT` / `EN_WS_PORT` for ZK Stack, `OP_GETH_HTTP_PORT` on some OP Geth nodes) are fine when they already exist — still pair them with `RPC_BIND_ADDR`. Tag-only apply health checks (`health_mode: block_time` / `health_path`) read `HTTP_PORT` and `RPC_BIND_ADDR`; see [`AUTO_UPGRADES.md`](AUTO_UPGRADES.md).

P2P (public TCP + UDP) and OP Stack extra ports: [Ports, connectivity, and P2P (L2)](#ports-connectivity-and-p2p-l2).

## Chain links (`CHAIN_LINKS.md`)

When adding or updating a chain setup, add **only official** documentation and repositories for **that network** to [`CHAIN_LINKS.md`](CHAIN_LINKS.md) (node run guides, network specs, vendor client repos/releases). Do **not** list community operator Docker repos, third-party genesis hosts, or docs for a **different** chain ID on the same brand. Scripts may download from non-official URLs when no official file exists — do not link those URLs in `CHAIN_LINKS.md` or chain READMEs.

Use this table format — one row per chain:

| Chain | Explorer | Links | Snapshot |
| --- | --- | --- | --- |
| … | … | … | … |

- **Explorer** — official block explorer URL when the chain has one (e.g. [soneium.blockscout.com](https://soneium.blockscout.com/)). Use `—` if none. Verify the URL responds before adding (e.g. `curl -L -o /dev/null -w "%{http_code}"`).
- **Links** — docs, repos, network specs, and other setup references. Multiple links in one cell, separated by ` · `.
- **Snapshot** — official or documented snapshot download / recovery pages. Use `—` if none.

Keep rows sorted **alphabetically by Chain** (case-insensitive).

## Chain README (`<chain>/README.md`)

Each chain directory gets a **minimal** `README.md` with the exact steps to run it. Keep it short — see `neox/README.md` or `berachain/README.md` for tone and length.

Include:

- One-line description (client, network role)
- Host datadir path(s)
- **Start** — numbered shell commands from a fresh setup (configure, build, init, compose up). CometBFT-style chains: init → patch → compose (see [Tendermint / CometBFT-style setup](#tendermint--cometbft-style-setup)).
- **Snapshot** — restore path and which init steps to skip. When adding a chain, **prefer finding an official or community snapshot source** (chain docs, client repo, explorer/provider pages). Document the source URL and restore steps in the README; if none exists, state that explicitly and sync from genesis/P2P. Note whether recovery uses a tarball, genesis prime file, or both.
- **Pruning Mode** or **State retention** — when the client has archive/pruning flags or init-time choices; see [Archive and state retention (general)](#archive-and-state-retention-general).
- **Testnet** — only if the setup supports it
- **Host ports** — document RPC (`RPC_BIND_ADDR`, `HTTP_PORT`) and inbound P2P ports; see [RPC host bind and HTTP port](#rpc-host-bind-and-http-port) and [Ports, connectivity, and P2P (L2)](#ports-connectivity-and-p2p-l2)
- **Upgrade** (when the chain has a pin or package version) — the **durable** host procedure only: stop services, copy the pin from `env.template` into `.env`, pull/build/install, recreate or start, verify. Link to the chain’s official upgrade docs. Do not copy release-specific migration steps into the README.
- Link to **official** run docs only — no third-party operator repos or hoster guides in README prose (see [Official documentation in git](#official-documentation-in-git))

Do not duplicate `env.template` comments or long troubleshooting guides.

Do not put **transient upgrade or time-bound content** in chain READMEs. That includes upcoming fork activations, upgrade deadlines, "as of YYYY-MM-DD" version notes, "upgrade from X to Y" checklists, testnet-only build warnings, and one-off datadir migrations tied to a single release. Those details belong in the **pin PR body** (Summary / Test plan / operator notes) and in upstream release or upgrade instructions — not in git after the bump merges. Pin image tags and package versions in **`env.template`**; pin fork timestamps and overrides in **`env.template`**, **`config/`**, or helper scripts (e.g. `check-genesis.sh` printing `OP_NODE_OVERRIDE_*` from Conduit). READMEs may describe *how* to refresh (run the script, check the API) without calendar dates. On a pin PR, edit `<chain>/README.md` only for **lasting** setup changes (new script, env var, or compose flag that stays).

If the compose setup includes **Prometheus and/or Grafana**, add a **first-start ownership** step in **Start** (see [Prometheus and Grafana](#prometheus-and-grafana-optional-monitoring) below).

## Prometheus and Grafana (optional monitoring)

Some chain setups include Prometheus and Grafana (e.g. `abstract/`). These use the **official** images; the internal users are fixed by the image tag, not the chain.

| Image | Internal user | UID | GID |
| --- | --- | --- | --- |
| `prom/prometheus` (e.g. `v2.35.0`) | `nobody` | 65534 | 65534 |
| `grafana/grafana` (e.g. `9.3.6`) | `grafana` | 472 | 0 |

When compose bind-mounts host datadirs for these services, the operator must **`chown` the directories on the host after creating them and before first start**. Docker creates empty mount paths as root; the containers cannot write TSDB or Grafana state without correct ownership.

Example (adjust paths to the chain):

```bash
mkdir -p "$HOME/<chain>-prometheus-data" "$HOME/<chain>-grafana-data"
sudo chown -R 65534:65534 "$HOME/<chain>-prometheus-data"
sudo chown -R 472:0 "$HOME/<chain>-grafana-data"
```

For chains that ship Grafana/Prometheus in compose:

- Document datadir paths and the `chown` commands in `<chain>/README.md` **Start** steps (first start only).
- Pin the image tag in `docker-compose.yml` or `env.template`. If the tag changes, re-check the user: `docker run --rm --entrypoint id <image>`.

## ZK Stack / ZKsync external nodes

Chains built on the ZK Stack (e.g. Abstract, ZKsync Era, Lens) typically run a **`matterlabs/external-node`** container. In upstream compose files the service is usually named **`external-node`**.

These nodes use **RocksDB** for state (`state_keeper`, `lightweight` trees). During snapshot recovery or catch-up, RocksDB opens many `.sst` files at once. Docker’s default `nofile` limit (~1024) is too low and causes:

```
Too many open files ... While open a file for random read: ./db/ext-node/state_keeper/....sst
```

Set **`ulimits.nofile`** on the external-node service (and recreate the container after adding):

```yaml
external-node:
  image: matterlabs/external-node:${EN_VERSION}
  ulimits:
    nofile:
      soft: 1048576
      hard: 1048576
  stop_signal: SIGINT
  stop_grace_period: 120s
```

See `abstract/docker-compose.yml` for a working example. If the limit still appears low inside the container (`docker compose exec external-node sh -c 'ulimit -n'`), raise the host hard limit (`ulimit -Hn`, `/etc/security/limits.conf`).

### Stop signal (SIGINT)

`zksync_external_node` only handles **SIGINT**. Its `SigintHandlerLayer` uses `ctrlc::set_handler` without the crate’s `termination` feature, so **SIGTERM and SIGHUP are ignored**. As PID 1, Linux then drops Docker’s default stop signal and the container waits out `stop_grace_period` before **SIGKILL** (exit 137) — RocksDB is not flushed.

Set **`stop_signal: SIGINT`** on every `external-node` service (keep `stop_grace_period: 120s`). That matches Abstract helm’s workaround (`lifecycle.stopSignal: SIGINT` / a TERM→INT wrapper). Recreate the container after adding it so the create-time stop signal applies.

Do **not** use `init: true` as a substitute: tini forwards SIGTERM to a non-PID-1 process, which then dies with the default terminate action and skips graceful RocksDB/Postgres drain.

Confirm: `docker compose stop` (or `docker kill -s INT`) logs `Received SIGINT signal`. A raw `docker stop` without this setting typically exits 137 with no such log line.

## Arbitrum Nitro (PathDB / PBSS)

All Nitro setups in this repo prefer **PathDB** (`--execution.caching.state-scheme=path`, or `"state-scheme": "path"` in a config file).

### Archive vs pruned (state history)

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

### Transaction forwarding (writes)

Non-sequencer Nitro nodes do **not** accept `eth_sendRawTransaction` locally. They must **forward** signed txs to the chain’s sequencer RPC via `--execution.forwarding-target`.

| Setup | Forwarding |
| --- | --- |
| **Replica / archive RPC node** (this repo’s default) | Set `FORWARDING_TARGET` in `env.template` to the chain’s official **sequencer** URL (from chain docs or `connecting` page). Wire `--execution.forwarding-target=${FORWARDING_TARGET}` in compose. Reads are served from the local datadir; writes are relayed upstream. |
| **Built-in Nitro preset** (e.g. Arbitrum One with `--chain.id=42161`) | Nitro may auto-fill the sequencer URL from embedded chain info when the sequencer is disabled — verify with a test `eth_sendRawTransaction` after scaffold. |
| **Custom `chain.info` file** (Robinhood, Plume, Conduit Orbit, …) | Auto-fill usually does **not** apply — **`FORWARDING_TARGET` is required**. |

**Do not** set `--execution.forwarding-target=null` on RPC nodes in this repo — Nitro drops incoming transactions and clients fail with errors such as *publishing transactions not supported by this endpoint*. Use `null` only for batch posters / sequencers that publish txs themselves (not our RPC replicas).

Reference: [`plume/env.template`](plume/env.template), [`robinhood/env.template`](robinhood/env.template).

### Critical: do not change `state-history` casually

Tested behavior on existing datadirs:

- **Archive → pruned:** changing `state-history` from `0` to any non-zero value **immediately prunes** retained history.
- **Snapshot restore:** starting with `state-history != 0` against a restored archive snapshot **prunes the DB on first start**. Keep `state-history=0` when restoring archive snapshots unless you intentionally want a pruned node.

For pruned full-node behavior after a safe archive restore, change `STATE_HISTORY` only once you confirm the node is synced and you accept the pruning.

Flag this in every Nitro chain README under a **State retention** section (see `arbitrum/README.md`).

## Architecture (OP Stack)

```
L1 (Ethereum) ──► op-node ──► Engine API (JWT) ──► op-reth ──► JSON-RPC
                      │
                      └── P2P (bootnodes / static peers)
```

- **op-reth**: stores chain data, serves HTTP/WS RPC, exposes Engine API to op-node (Docker-internal only — see [Ports](#ports-connectivity-and-p2p-l2)).
- **op-node**: derives L2 from L1, drives op-reth via Engine API, syncs unsafe blocks from P2P peers.
- Both must share the **same JWT** for Engine API auth — see [JWT (Engine API)](#jwt-engine-api).

## Ports, connectivity, and P2P (L2)

All **L2** setups (OP Stack, Nitro, ZK Stack external nodes, etc.) must follow the same port and connectivity rules. Reference implementation: [`katana/`](katana/).

### General rules

1. Follow [RPC host bind and HTTP port](#rpc-host-bind-and-http-port) — `RPC_BIND_ADDR` + `HTTP_PORT` (+ `WS_PORT`) in `### Ports ###`. Published metrics use `METRICS_BIND_ADDR`. Never hardcode host RPC IP or port in compose. op-node admin RPC uses the same bind (`RPC_BIND_ADDR` + `OP_NODE_RPC_PORT`).
2. **P2P ports** bind on **all interfaces** (no `127.0.0.1` prefix) — peers must reach them from the internet when the node advertises P2P.
3. **P2P needs TCP and UDP** on the same host port — two compose mappings are required, not redundant:
   ```yaml
   - ${P2P_PORT}:${P2P_PORT}
   - ${P2P_PORT}:${P2P_PORT}/udp
   ```

### OP Stack (op-reth + op-node)

Typical `env.template` ports block:

| Variable | Default (example) | Role |
| --- | --- | --- |
| `RPC_BIND_ADDR` | `127.0.0.1` | Host bind for HTTP / WS / op-node admin RPC |
| `HTTP_PORT` | chain-specific | Host → op-reth container `8545` |
| `WS_PORT` | chain-specific | Host → op-reth container `8546` |
| `OP_NODE_RPC_PORT` | chain-specific | op-node admin RPC (e.g. `optimism_syncStatus`) |
| `OP_NODE_P2P_PORT` | `9222` (Conduit default) | op-node rollup P2P — host mapping **and** in-container listen (TCP + UDP, public); wired via compose `environment` |
| `P2P_PORT` | chain-specific | op-reth execution P2P (TCP + UDP, public) |

**Compose mappings (op-reth):**

```yaml
ports:
  - ${RPC_BIND_ADDR:-127.0.0.1}:${HTTP_PORT}:8545
  - ${RPC_BIND_ADDR:-127.0.0.1}:${WS_PORT}:8546
  - ${P2P_PORT}:${P2P_PORT}
  - ${P2P_PORT}:${P2P_PORT}/udp
```

Inside the container, op-reth listens on fixed `8545` / `8546` (`--http.port=8545`, `--ws.port=8546`). Engine API stays on the Docker network only (e.g. `9551`) — do not publish it to the host.

**op-reth P2P flags** — set `--port`, `--discovery.port`, and `--discovery.v5.port` to the **same** `${P2P_PORT}` (plus `--discovery.addr=0.0.0.0` and `--nat=extip:${EXT_IP}`):

```yaml
- --port=${P2P_PORT}
- --discovery.addr=0.0.0.0
- --discovery.port=${P2P_PORT}
- --discovery.v5.port=${P2P_PORT}
```

Do not put discovery v5 on a separate port unless chain docs explicitly require it. See [`katana/docker-compose.yml`](katana/docker-compose.yml).

**Compose mappings (op-node):**

```yaml
ports:
  - ${RPC_BIND_ADDR:-127.0.0.1}:${OP_NODE_RPC_PORT}:${OP_NODE_RPC_PORT}
  - ${OP_NODE_P2P_PORT}:${OP_NODE_P2P_PORT}
  - ${OP_NODE_P2P_PORT}:${OP_NODE_P2P_PORT}/udp
```

**Single source of truth for op-node P2P port:** `${OP_NODE_P2P_PORT}:${OP_NODE_P2P_PORT}` maps host → container on the same port, so op-node must listen on that port inside the container. Do **not** add separate `OP_NODE_P2P_LISTEN_TCP*` / `OP_NODE_P2P_LISTEN_UDP*` vars in `env.template` — they are easy to drift from `OP_NODE_P2P_PORT` and break P2P silently.

Wire listen ports from compose instead (official op-node env names use the `_PORT` suffix):

```yaml
zircuit-op-node:
  env_file: .env
  environment:
    OP_NODE_P2P_LISTEN_TCP_PORT: ${OP_NODE_P2P_PORT}
    OP_NODE_P2P_LISTEN_UDP_PORT: ${OP_NODE_P2P_PORT}
```

Reference: [`zircuit/docker-compose.yml`](zircuit/docker-compose.yml).

Set in `env.template` for op-node listen/advertise (ports defined once under `### Ports ###` above — do not duplicate `OP_NODE_RPC_PORT` or `OP_NODE_P2P_PORT` in the op-node section):

```
OP_NODE_RPC_ADDR=0.0.0.0
OP_NODE_P2P_LISTEN_IP=0.0.0.0
OP_NODE_P2P_ADVERTISE_IP=<YOUR_PUBLIC_IP>
```

op-node runtime config (sync mode, rollup, P2P bootnodes, fork overrides) belongs in **`env.template`** as `OP_NODE_*` vars loaded via `env_file: .env` — not duplicated as CLI flags in compose unless a flag cannot be set via env.

### Public IP and `configure.sh`

When the chain exposes P2P, **`configure.sh`** must fetch the host public IP (e.g. via `ip.me`) and set:

| Variable | Used by |
| --- | --- |
| `EXT_IP` | Execution client NAT (e.g. op-reth `--nat=extip`) |
| `OP_NODE_P2P_ADVERTISE_IP` | op-node P2P advertise (OP Stack only) |

Write the placeholder explicitly in `env.template` so it is obvious the operator must supply a public IP. Quote it. If `configure.sh` `source`s `.env`, replace the line **before** that `source`:

```
EXT_IP="<YOUR_PUBLIC_IP>"
OP_NODE_P2P_ADVERTISE_IP="<YOUR_PUBLIC_IP>"
```

An unquoted `EXT_IP=<YOUR_PUBLIC_IP>` is a bash redirect (`syntax error near unexpected token`). Quoting the template does not fix an `.env` already copied from an older template: rewrite `^EXT_IP=` / `^OP_NODE_P2P_ADVERTISE_IP=` to the host IP first, then `source`. Strip quotes when comparing. Reference: `mova/configure.sh`.

`./configure.sh` replaces those lines with the host public IP before first start. Re-run after a public IP change. Do not commit a real address.

Document inbound P2P ports (`P2P_PORT`, `OP_NODE_P2P_PORT` — TCP + UDP) in `<chain>/README.md` when the node is a public replica. RPC stays localhost-only by default (`RPC_BIND_ADDR=127.0.0.1`).

### Conduit bootnodes (OP Stack)

Fetch current lists — do not copy from another chain (Mode ≠ BOB):

```
https://api.conduit.xyz/public/network/bootnodes/<network-slug>
https://api.conduit.xyz/public/network/staticPeers/<network-slug>
```

Example slugs: `mode-mainnet-0`, `bob-mainnet-0`, `katana`.

Set in `env.template`:

```
OP_NODE_P2P_BOOTNODES=enode://...
OP_NODE_P2P_STATIC=/ip4/.../tcp/9222/p2p/...
OP_NODE_P2P_SYNC_ONLYREQTOSTATIC=true
```

Some Conduit bootnodes (e.g. `bootnode.conduit.xyz`) are shared across chains; the first enode and static peer are chain-specific.

### Other L2 stacks

Apply the same split: [RPC host bind and HTTP port](#rpc-host-bind-and-http-port) for JSON-RPC/admin APIs; **public + configurable host port** for P2P (TCP + UDP). Nitro uses `HTTP_PORT` / `WS_PORT` with fixed in-container ports; ZK Stack external nodes use `EN_HTTP_PORT` / `EN_WS_PORT` with `RPC_BIND_ADDR`. Name vars per chain, keep the pattern.

## Standard layout per chain directory

```
chain/
├── docker-compose.yml
├── env.template          # copy to .env; never commit .env
├── README.md             # minimal start steps
├── configure.sh          # optional: create .env, set public IP (see Ports section)
├── init-database.sh      # optional: genesis / datadir init
├── Dockerfile            # optional: local image build
├── create-jwt.sh         # OP Stack only: writes config/jwt.hex
└── config/               # genesis, rollup, JWT, chain params
```

- Store **chain data** under `$HOME`, not inside the repo.
- Prefer **`$HOME/<chain>-data`** (e.g. `$HOME/neox-data`, `$HOME/sonic-data`) over hidden paths like `$HOME/.chain`.
- Expose the host path as **`HOST_DATADIR`** in `env.template` and mount it in compose, e.g. `${HOST_DATADIR:-$HOME/<chain>-data}:/data`. Use **`/data`** as the in-container datadir when the client allows it.
- Add setup scripts only when the chain needs them (not every chain uses JWT, Docker build, or genesis init).

### env.template and configure.sh

- **`env.template`** — setup steps in header comments; group vars (`### Network ###`, `### Ports ###`, `### RPC ###`, etc.); pin client versions; set `GAS_CAP=600000000` unless the chain requires otherwise. Host RPC bind/port: [RPC host bind and HTTP port](#rpc-host-bind-and-http-port). P2P and public IP vars: [Ports, connectivity, and P2P (L2)](#ports-connectivity-and-p2p-l2).
- **`configure.sh`** — optional; creates `.env` from `env.template` and sets public IP. See [Ports, connectivity, and P2P (L2)](#ports-connectivity-and-p2p-l2). Do not embed secrets. It must stay safe to rerun on a live datadir — see [configure.sh vs init and snapshots](#configuresh-vs-init-and-snapshots).
- **`docker-compose.yml`** — load `.env` with `env_file: .env` on services that need runtime vars (typically op-node); keep runtime services only (no init-container chown hacks). Set **`stop_grace_period: 120s`** (minimum) on every **execution client** service — geth, reth, op-geth, op-reth, Nitro, external-node, besu, nethermind, erigon, etc. Longer values (e.g. `5m`) are fine when the client needs more shutdown time. Does **not** apply to op-node, postgres, or monitoring sidecars.

## configure.sh vs init and snapshots

`./configure.sh` is the repeatable host setup. Operators rerun it after a public-IP change or to pick up new `.env` keys while the chain data is already on disk. A large download or an import in that script repeats work they do not want.

| Script | Owns | Skip when |
| --- | --- | --- |
| **`configure.sh`** | `.env` from `env.template`, public IP, `mkdir` datadirs, small repeatable config (bootnodes, a KB–MB genesis JSON, waypoint) | Always safe to rerun. Replacing those files does not rebuild chain data. |
| **`init-database.sh`**, **`sonic-init.sh`**, **`restore-snapshot.sh`** | Genesis prime files, snapshot tarballs, and the import that builds the datadir | The datadir is already initialized. Use the client’s own marker (`geth/`, Sonic `chaindata` **and** `carmen`, …). |

Rules:

- **configure.sh does not** download multi-GB genesis files or snapshot archives, prime or import a datadir, or run `docker compose up`. Print build / init / restore / up as **Next**.
- **Init and restore download.** Put the URL in `.env` (`GENESIS_URL`, `SNAPSHOT_URL`). Stage with [Snapshot downloads (temp space)](#snapshot-downloads-temp-space). Resume and keep the archive.
- **An initialized datadir skips both the download and the import.** An empty directory created by `configure.sh` is not initialized.
- **A local path argument** (`./sonic-init.sh /path/to/file.g`) uses that file and does not contact the network.
- **A partial import** (Sonic `chaindata/unfinished`, or only one of the two DB dirs) stays on disk. Say how to clear it and rerun. Do not fetch a new archive on top of it.

Reference: [`sonic/configure.sh`](sonic/configure.sh) and [`sonic/sonic-init.sh`](sonic/sonic-init.sh).

## Archive and state retention (general)

**Receipts/logs first:** choose client mode using [Client selection (historical receipts & logs)](#client-selection-historical-receipts--logs) before tuning state retention. “Full” on geth usually keeps receipts/logs; “full” on reth usually does not.

Some clients prune history at **startup flags**, **init/priming time**, or **both**. Nitro uses `state-history` / `archive` — see [Arbitrum Nitro (PathDB / PBSS)](#arbitrum-nitro-pathdb--pbss). Others (e.g. Sonic/Fantom `sonicd`) use **`--mode validator`** for live pruning vs default **`rpc`** mode for RPC/archive nodes, and may offer **pruned vs archive genesis files** when priming the DB.

For any chain with non-obvious retention behavior:

- Add a **Pruning Mode** or **State retention** section to `<chain>/README.md` — which flags/modes keep **receipts/logs**, which only affect **state**, and what triggers pruning. **Reth / op-reth:** follow [Reth / op-reth state pruning](#reth--op-reth-state-pruning).
- **Do not re-run init/priming** (genesis import, snapshot restore script, etc.) against an existing **archive** datadir using a **pruned** source unless you intend to discard history.
- When documenting snapshots, distinguish **chaindata tarballs** from **genesis/state prime files** (`.g`, vendor-specific exports) if the chain uses the latter. Note whether a snapshot is **PBSS/path vs hash**, and whether it is **receipt/log-complete** vs tip-pruned.

## Snapshot downloads (temp space)

Large snapshot downloads must **not** use `/tmp` (or default `TMPDIR` on the OS partition). `/tmp` is usually small; multi‑GB / TB tarballs will fill the root disk during download + extract.

For `restore-snapshot.sh` (and README snapshot steps that download tarballs):

- Put download/extract staging under **`$HOME/<chain>-snapshot-tmp`** (or another path on the **same large volume as `HOST_DATADIR`**).
- Allow override via **`SNAPSHOT_TMPDIR`** when set.
- Prefer `aria2c` for large HTTP(S) tarballs when available; fall back to `curl`.
- **Never delete** the downloaded archive or its siblings (`.sha256sum`). Use a **stable** staging path (not `mktemp`) so resume works. Do not `trap` `rm -rf` on the tarball. If the archive already exists on start, print a warning with path and size and reuse it. Print the same warning on success or failure so the operator can remove it themselves. Tiny `mktemp` in `configure.sh` is unchanged; confirmed wipes of a live `HOST_DATADIR` are unchanged.
- After unpack, **move** the extracted DB into `HOST_DATADIR` (`mv`, same filesystem = rename). Do not `cp`/`rsync` the unpacked tree — that needs a second copy of the DB. Warn if staging and datadir are on different devices (GNU `mv` then copies).

Do not change this for tiny `mktemp` usage in `configure.sh` (sed helpers, etc.).

```bash
# BAD: EXIT wipes a finished multi-hundred-GiB tarball after a later curl 403
TMP_DIR="$(mktemp -d "${TMP_BASE}/XXXXXX")"
trap 'rm -rf "${TMP_DIR}"' EXIT

# GOOD: stable path; download to ARCHIVE, print path + size, never rm it
ARCHIVE="${TMP_BASE}/${OBJECT}"
```

## Official documentation in git

Committed **documentation** must cite **only official** sources for the chain being documented:

| OK in README / `CHAIN_LINKS.md` / doc comments | Not in committed docs |
| --- | --- |
| Vendor client repo and releases, official node run docs, official explorer, official snapshot pages, published images from the chain/client publisher | Community Docker repos, hoster runbooks, forum posts, third-party genesis or config mirrors, docs or repos for a **different** chain ID, aggregator listings unless maintained by the chain |

Implementation detail (download URLs, peer enodes in `.env`) belongs in scripts and templates **without** naming non-official publishers in comments when avoidable. If official run docs do not exist for the network, say so and link only what is official (image, explorer, snapshot host).


## Tendermint / CometBFT-style setup

Cosmos SDK, Ethermint-style EVM, and similar chains in this repo use **`seid` / `tacchaind` / `movad` init** plus **`patch-config.sh`**. Reference: [`sei/`](sei/), [`tac/`](tac/), [`cronos/`](cronos/), [`mova/`](mova/).

### Init generates config; patch operator fields

1. **`init-database.sh`** runs `<binary> init … --home /data` (usually via `docker compose run` with `--entrypoint`).
2. **Keep** the generated **`config.toml`** and **`app.toml`**. Do **not** commit or `cp` a full vendored mainnet `config.toml` over init output — that hides client default changes between versions and is not the Tendermint/CometBFT convention.
3. **`patch-config.sh`** is **idempotent**: moniker, `persistent_peers`, P2P `laddr` / `external_address`, `[tx_index] indexer`, `app.toml` pruning, and chain-specific RPC caps (e.g. Tac `gas-cap`, Mova `noderpc.toml`). Values come from `.env`.
4. If patch **errors on a missing key**, init did not emit that key — add **only that flag** (or section) after validating on **linux/amd64** (or the chain’s published arch). Do not restore a full copied config to silence the error.
5. Do **not** pre-apply community-only P2P hardening (`pex = false`, `max_num_inbound_peers = 0`, etc.) until a real init + sync shows it is required. Persistent peers may live in `.env`; do **not** link third-party repos in README or `CHAIN_LINKS.md`.

### Genesis is separate from config

- Init always writes a **local** `genesis.json`. For a public network, **replace** it with the chain genesis: download at init time, **sha256-check**, verify `chain_id`. Do **not** commit genesis when gentx memos or validator metadata contain **operator IPs** or other sensitive host data.
- Sei may ship genesis via init; Tac and Mova download after init — same rule: checksum + chain id, no committed file with operator IPs.

### Chain-specific files init does not create

Some clients use extra TOML (e.g. Mova **`noderpc.toml`** for `rpc_gas_limit` / log caps). Install from repo **`only when init did not create the file`**, then patch. Do not treat operator copies of those files as official chain publishes.

### Sources: official in docs, scripts elsewhere

- **Documentation** (README, `CHAIN_LINKS.md`, `env.template` comments, `AGENTS.md`, `CLIENT_UPDATES.md`): link **only official** publishers for that chain ID — see [Official documentation in git](#official-documentation-in-git).
- **Scripts** may download genesis or seed peers from non-official URLs when the vendor publishes no file; keep URLs in code, checksum in script, genesis out of git. Do not copy those URLs into docs.
- Verify network identity with live `eth_chainId` and the pinned image — do not assume docs or chainlist entries for another chain ID on the same brand apply.

### Ports and health

- Same as other L1s here: `RPC_BIND_ADDR` + `HTTP_PORT` / `WS_PORT`; P2P **TCP + UDP** on a public host port; CometBFT RPC on localhost (`26657` typical).
- Some Ethermint gateways return **`eth_syncing` as an object** even when caught up — prefer **block head / block time** for health checks, not `result === false` alone.

### Genesis binary pin

Genesis sync must use the **binary the chain was created with** (image tag + commit in release notes or `web3_clientVersion`). Do not point a **fresh** datadir at a newer client tag unless upstream release notes say it can sync from height 0. Document the pin in `env.template` and [`CLIENT_UPDATES.md`](CLIENT_UPDATES.md) (`needs-review` when not tag-only).

### Snapshot source preference (Tendermint / Cosmos SDK)

Same product goal as Geth: **full history** (blocks → logs / receipts), **not** full **state** history by default. On Tendermint / CosmoseVM chains, retaining full blocks (with a working tx indexer) is enough for historical logs/receipts; pruning old app state is fine.

When researching snapshots (incl. CosmoseVM / Ethermint-style EVM, e.g. Tac):

1. **Prefer official `full` first** — full block history (and indexer where applicable); state may be pruned. Example for Tac: Ankr `tac-*-full-latest` in [`NETWORKS.md`](https://github.com/TacBuild/tacchain/blob/main/NETWORKS.md) (`snapshot.tac.ankr.com`).
2. **Archive next** — full state history (`pruning = "nothing"` / official `archive` snapshots). Use when historical `eth_call` / state at old heights is required, or when no viable `full` snapshot exists.
3. Treat other community snapshots (NodeStake, etc.) as usable only after checking block retention and whether the tx **indexer** is retained (not `indexer = "null"`).
4. **[Polkachu Tendermint snapshots](https://www.polkachu.com/tendermint_snapshots)** — useful catalog for many Cosmos/Tendermint chains, but **always pruned** for operator/validator bootstrap (`pruning-keep-recent` ~100, often `indexer = "null"`, sometimes state-synced so size stays tiny). **Last resort** for this repo’s historical receipts/logs RPC goal — document as pruned tip-only and only after `full` / `archive` sources are unavailable or broken.

When documenting a chain, list the preferred **`full`** URL in `CHAIN_LINKS.md` / README first (then archive if needed); mention Polkachu only as a pruned fallback if needed.

## First-start permissions

Do not fight container UID/permission issues with compose **init containers** (one-shot `chown`, config copy, genesis init). Prefer **`configure.sh` + `init-database.sh` + one `sudo chown`** — document the UID/GID and exact command in `<chain>/README.md` **Start**. This matches `opbnb/`, `neox/`, and `hemi/`. Keep `docker-compose.yml` to runtime services only.

When the client runs as a fixed non-root UID, bind-mounted repo files must be world-readable and datadirs must be owned by that UID before first start (`configure.sh` can `mkdir` datadirs and print the `chown` step).

## Geth forks (Docker build)

For geth-fork clients (e.g. BSC, Neo X, Bitlayer) built with:

```bash
go run build/ci.go install -static ./cmd/geth
```

prefer a **glibc** image pair:

- **Builder**: `golang:*-bookworm`
- **Runtime**: `ubuntu` or `debian`

Alpine (`golang:*-alpine` + musl) static builds often fail linking the bundled `libgmp`, with linker errors such as `undefined reference to __fprintf_chk`. Before using Alpine, check the upstream repo for `Dockerfile.debian` or another glibc-based Dockerfile.



## Environment variables



### op-node L1 (required)

op-node does **not** read generic names. Use the `OP_NODE_`* prefix:


| Wrong (ignored) | Correct              |
| --------------- | -------------------- |
| `L1_RPC`        | `OP_NODE_L1_ETH_RPC` |
| `L1_BEACON`     | `OP_NODE_L1_BEACON`  |


If L1 vars are missing, op-node fails at startup with: `flag l1 is required`.

### op-node network preset

Prefer built-in network names when available:

```
OP_NODE_NETWORK=mode-mainnet   # or bob-mainnet
OP_NODE_ROLLUP_CONFIG=         # empty = use built-in preset
```

Bootnodes and static peers: [Conduit bootnodes (OP Stack)](#conduit-bootnodes-op-stack) when not using a built-in preset.

### op-reth chain configuration

Two valid approaches — **do not mix on an existing datadir**:


| Approach        | op-reth flag                   | When to use                                       |
| --------------- | ------------------------------ | ------------------------------------------------- |
| Built-in preset | `--chain=mode` / `--chain=bob` | Fresh sync; image embeds current chain spec       |
| Genesis file    | `--chain=/data/genesis.json`   | Existing datadir already synced with that genesis |


**Critical:** Switching from `--chain=/data/genesis.json` to `--chain=bob` (or vice versa) on a populated datadir causes sync to stall. op-node keeps pushing blocks; op-reth returns `updated forkchoice, but node is syncing` and the head stops moving.

If the chain spec must change, either:

- revert to the original genesis path/spec, or
- wipe datadir and resync from scratch.

Genesis in the datadir (`$HOME/op-reth-data/genesis.json`) is what op-reth reads with the file-based approach. Files under `config/` are not used unless explicitly mounted and referenced.

### op-reth historical RPC (`--rollup.historicalrpc`)

op-reth has **no data** below the chain's migration boundary. Stock op-reth uses `bedrockBlock` in genesis. conduit-op-reth v2.3.0+ uses `--rollup.historicalrpc.block`, then genesis `config.conduit.migrationBlock`, then that Bedrock behavior. The cutoff block is served locally; blocks below it are forwarded. With `--rollup.historicalrpc`, it forwards only **some** requests for older blocks to a legacy node. This is op-reth behavior ([`historical.rs`](https://github.com/ethereum-optimism/optimism/blob/develop/rust/op-reth/crates/rpc/src/historical.rs)), so it applies to every op-reth fork that uses it (e.g. celo-reth, Zircuit). Stock L1 reth has no such layer.

| Request | Forwarded below the boundary |
| --- | --- |
| By tx hash: `eth_getTransactionByHash`, `eth_getTransactionReceipt`, `eth_getRawTransactionByHash`, `debug_traceTransaction` | Yes |
| By one block id: `eth_getBlockBy*`, `eth_getBalance`, `eth_getCode`, `eth_call`, `eth_estimateGas`, `eth_getStorageAt`, `eth_getProof`, `debug_trace*` | Yes |
| `eth_getBlockReceipts`, `eth_getHeaderBy*`, `eth_getBlockTransactionCountBy*`, `eth_getTransactionByBlock*AndIndex` | Only on builds with [optimism#21955](https://github.com/ethereum-optimism/optimism/pull/21955). Older builds answer locally with `null` |
| **`eth_getLogs`** (block range) | **Never.** It is answered locally and returns `[]` with no error |

- On stock op-reth, `bedrockBlock` must be the real boundary. If it is `0` or missing, nothing is forwarded. conduit-op-reth v2.3.0+ can leave `bedrockBlock` at `0` and set the cutoff with `--rollup.historicalrpc.block` or `config.conduit.migrationBlock` (see [`zircuit/README.md`](zircuit/README.md)).
- An empty `eth_getLogs` result does not mean "no events". Log indexers and backfills that read pre-boundary ranges through op-reth silently miss data. Send those ranges straight to the legacy node, or put a JSON-RPC-aware router in front that splits ranges at the boundary. A plain `proxy_pass` cannot do this.
- op-geth keeps a **migrated** datadir that stores pre-boundary blocks and receipts locally and forwards only state calls, so `eth_getLogs` works there. op-reth cannot reuse that datadir.
- Verify with one pre-boundary block: `eth_getBlockReceipts` and a single-block `eth_getLogs` against the legacy node and against op-reth. Results that are non-empty on the legacy node and `null` / `[]` on op-reth confirm the gap.
- Chain README (**Pre-L2 history** or equivalent): state that pre-boundary logs come from the legacy node, not op-reth.

## JWT (Engine API)

Generate once per deployment:

```bash
./create-jwt.sh   # writes config/jwt.hex
```

Both services mount the same `config/jwt.hex` (op-reth: `--authrpc.jwtsecret`; op-node: `OP_NODE_L2_ENGINE_AUTH`). Regenerating JWT requires restarting **both** containers. Do not use a custom entrypoint to write JWT at runtime unless necessary.

`create-jwt.sh` must make the bind-mounted secret readable by container UIDs (often non-root): **`chmod a+rX config`** (traverse) and **`chmod 644 config/jwt.hex`**. Without this, op-reth/op-node fail to open the JWT on first start. See also [First-start permissions](#first-start-permissions).

## Conduit config files

Download authoritative config from Conduit and verify with checksums before committing:

```
https://api.conduit.xyz/file/v1/optimism/genesis/<network-slug>
https://api.conduit.xyz/file/v1/optimism/rollup/<network-slug>
https://api.conduit.xyz/file/v1/optimism/forkTimestamps/<network-slug>
```

Local copies drift quickly (missing fork timestamps). An outdated genesis causes subtle sync failures near fork boundaries.

## Conduit OP Stack upstream sample

[conduitxyz/conduit-optimism-external-node](https://github.com/conduitxyz/conduit-optimism-external-node) is Conduit’s sample for any Conduit OP Stack rollup (`make setup NETWORK=<network-slug>`). It is not a Zircuit guide, and this repo does not run that Makefile or `./data` layout. Our deployment stays `<chain>/docker-compose.yml`.

When a **conduit-op-reth** node stalls, loses peers, fails a snapshot restore, or historical RPC stops matching the chain, diff our flags against that repo and [Run an OP Stack node](https://docs.conduit.xyz/chains/getting-started/run-a-node/op-stack-nodes). Check image tags, `OP_NODE_SYNCMODE`, static peer vs bootnodes, a trusted execution-layer peer in `config/reth.toml`, snapshot layout, and `--rollup.historicalrpc` / `--rollup.historicalrpc.block`. Do not replace our compose with theirs.

Applies to chains pinned to `ghcr.io/conduitxyz/conduit-op-reth` (Katana, Ronin, Zircuit). Plume is Nitro. Tempo uses its own client. Bob and Mode pin OP Labs `op-reth`, so this sample is not their runtime.

## op-node persistence (SafeDB)

```
OP_NODE_SAFEDB_PATH=/data
```

Mount `$HOME/op-node-data:/data` so op-node retains safe-head state across restarts. Without it, the node works but may lose sync progress on container recreate.

## Sync troubleshooting



### Normal catch-up (temporary)

During `OP_NODE_SYNCMODE=execution-layer`, op-node may ahead of op-reth:

```
failed to insert unsafe payload ... err: updated forkchoice, but node is syncing
requesting engine missing unsafe L2 block range ... size=N
```

This is expected while op-reth imports the gap. Errors should stop once reth catches up.

### Real stall (investigate)

Head block unchanged for >1–2 hours while L1 origin advances:

1. **Chain spec mismatch** — genesis/built-in preset changed but datadir was not wiped.
2. **Datadir path change** — `$HOME/op-reth-data` vs `./op-reth-data` pointing at different data.
3. **Missing L1 env** — `OP_NODE_L1_ETH_RPC` / `OP_NODE_L1_BEACON` not loaded into container.
4. **JWT mismatch** — Engine API auth failure (usually total failure, not partial stall).
5. **Outdated fork overrides** — manual op-node fork flags out of sync with the network.
6. **Conduit OP Stack drift** — for `conduit-op-reth` chains, compare peers, sync mode, snapshot, and historical RPC with [Conduit OP Stack upstream sample](#conduit-op-stack-upstream-sample).

Diagnostic commands:

```bash
# L1 vars present?
docker compose exec <op-node> env | grep OP_NODE_L1

# reth syncing?
curl -s http://127.0.0.1:<rpc-port> -X POST -H 'Content-Type: application/json' \
  -d '{"jsonrpc":"2.0","method":"eth_syncing","params":[],"id":1}'

# rollup config
curl -s http://127.0.0.1:<op-node-rpc> -H 'Content-Type: application/json' \
  -d '{"jsonrpc":"2.0","method":"optimism_rollupConfig","params":[],"id":1}' | jq
```



## Version pins

Pin client images in `env.template` (op-reth, op-node, etc.) and bump them together when upgrading. When the user asks to check or bump client versions, read [`CLIENT_UPDATES.md`](CLIENT_UPDATES.md) first. Tag-only automation: [`AUTO_UPGRADES.md`](AUTO_UPGRADES.md). **Land pin bumps as a GitHub PR from a branch — never push them to `main`.** The same goes for YAML allowlist changes and companion README / `CHAIN_LINKS.md` edits. Wait for the operator to pick the bump; do not merge unless asked. Host apply (`apply-tag-only.sh` or copying a pin line into `.env`) happens after merge, never from an unmerged branch.

## Checklist for new chain

Apply every item that fits the chain type. Skip sections that do not apply (e.g. JWT for a single-client L1).

### All chains

1. Create `<chain>/` with `docker-compose.yml`, `env.template`, and any needed setup scripts.
2. **Pick client + retention mode** using [Client selection (historical receipts & logs)](#client-selection-historical-receipts--logs). Present viable Reth A–B / Geth A–E options (receipts/logs vs state, snapshots, HW); **prefer Reth when both families work, but wait for the user to choose** before scaffolding. Avoid reth `--full` and short-pruned geth snapshots for historical log RPC.
3. Pin client versions in `env.template` (image tags, release versions, etc.). Add a lookup row to [`CLIENT_UPDATES.md`](CLIENT_UPDATES.md) (source of truth for *where* to check — not a “latest” snapshot). If the pin is a same-series image swap with no compose/datadir work, also add a `tag-only` row to [`scripts/config/auto-upgrade.yaml`](scripts/config/auto-upgrade.yaml).
4. Store datadirs under `$HOME`.
5. Set RPC **`GAS_CAP=600000000`** (env + client flag) unless the chain requires a different value — see [RPC gas cap](#rpc-gas-cap). Wire **`RPC_BIND_ADDR`** (default `127.0.0.1`) and **`HTTP_PORT`** in `env.template` / compose — see [RPC host bind and HTTP port](#rpc-host-bind-and-http-port). Published metrics use **`METRICS_BIND_ADDR`**. On `network_mode: host`, add `RPC_BIND_ADDR` only when a listen flag reads it. Public IP placeholders are `EXT_IP="<YOUR_PUBLIC_IP>"` (and `OP_NODE_P2P_ADVERTISE_IP="<YOUR_PUBLIC_IP>"` when that var exists). Replace them before `source`. Do not hardcode host RPC IP or port.
6. **Research snapshot sources** — check official docs, client repos, and node-operator guides for mainnet (and testnet, if supported) snapshots. Prefer documenting a restore path over full genesis sync when a reliable source exists. Match snapshot scheme (path vs hash) to the chosen mode. For Tendermint/Cosmos chains, prefer official **`full`** (block/log/receipt history) first, then **archive** (full state); use [Polkachu](https://www.polkachu.com/tendermint_snapshots) only as a **pruned last resort** — see [Snapshot source preference (Tendermint / Cosmos SDK)](#snapshot-source-preference-tendermint--cosmos-sdk). Download/extract staging must follow [Snapshot downloads (temp space)](#snapshot-downloads-temp-space) — never default large tarballs to `/tmp`.
7. **Add** `<chain>/README.md` — minimal start/snapshot/testnet steps (see Chain README above); include **Pruning Mode** / **State retention** when applicable (receipts/logs vs state).
8. **Update** root `README.md` — **Ready** and **Planned** tables (type, execution client); remove from Planned when the chain is ready. Keep both tables sorted alphabetically by **Chain** (case-insensitive).
9. **Update** `CHAIN_LINKS.md` — official explorer (if any), docs, network specs, and client repo/release links.
10. Check `.gitignore` for secrets and generated files (`.env`, JWT, downloaded binaries).

### Prometheus / Grafana (when included in compose)

11. Document host datadir paths and first-start `chown` for Prometheus (`65534:65534`) and Grafana (`472:0`) in `<chain>/README.md` (see [Prometheus and Grafana](#prometheus-and-grafana-optional-monitoring)).

### OP Stack (op-node + execution client)

12. `create-jwt.sh` and mount shared JWT for Engine API auth.
13. Use `OP_NODE_L1_*` env vars in a single `.env`.
14. Set `OP_NODE_SAFEDB_PATH` and persist op-node datadir under `$HOME`.
15. Choose chain spec strategy (built-in `--chain=<name>` vs datadir genesis) and **do not mix** on an existing datadir. With `--rollup.historicalrpc`, document which pre-boundary calls are forwarded — see [op-reth historical RPC](#op-reth-historical-rpc---rolluphistoricalrpc).
16. Follow [RPC host bind and HTTP port](#rpc-host-bind-and-http-port) and [Ports, connectivity, and P2P (L2)](#ports-connectivity-and-p2p-l2): `RPC_BIND_ADDR` + `HTTP_PORT` / `WS_PORT`, public P2P (TCP + UDP), op-node admin RPC on localhost, `configure.sh` for `EXT_IP` / `OP_NODE_P2P_ADVERTISE_IP`. Wire `OP_NODE_P2P_LISTEN_TCP_PORT` / `OP_NODE_P2P_LISTEN_UDP_PORT` from `${OP_NODE_P2P_PORT}` in compose — do not duplicate listen ports in `env.template`.

### Conduit OP Stack (additional)

17. Fetch bootnodes/static peers — [Conduit bootnodes (OP Stack)](#conduit-bootnodes-op-stack).
18. Fetch genesis/rollup from Conduit API; verify before committing. On a later stall, diff against [Conduit OP Stack upstream sample](#conduit-op-stack-upstream-sample). Keep this repo’s compose.

### ZK Stack (external node, when applicable)

19. Follow [ZK Stack / ZKsync external nodes](#zk-stack--zksync-external-nodes) — `matterlabs/external-node`, PostgreSQL, `EN_*` env vars, snapshot bucket, `ulimits.nofile`, and **`stop_signal: SIGINT`** (the EN ignores SIGTERM as PID 1).

### Nitro (PathDB / PBSS)

20. Use `STATE_SCHEME=path`, `STATE_HISTORY=0`, and `--execution.caching.archive` for archive defaults (see [Arbitrum Nitro (PathDB / PBSS)](#arbitrum-nitro-pathdb--pbss)).
21. Add a **State retention** section to the chain README — warn that non-zero `state-history` prunes on change or snapshot restore.
22. Wire **`FORWARDING_TARGET`** + `--execution.forwarding-target=${FORWARDING_TARGET}` for non-sequencer RPC nodes (see [Transaction forwarding (writes)](#transaction-forwarding-writes)). Do not use `null` unless the chain is intentionally read-only. Document in the chain README that writes are forwarded to the sequencer.

### Tendermint / CometBFT (Cosmos SDK, Ethermint EVM)

23. **`init-database.sh`**: binary `init` only; **do not** overwrite generated `config.toml` / `app.toml` with a vendored full config — [Tendermint / CometBFT-style setup](#tendermint--cometbft-style-setup).
24. **`patch-config.sh`**: idempotent operator patches from `.env`; genesis download + checksum when init’s genesis is not the public chain.
25. **`indexer = "kv"`** (or chain-required equivalent) for historical tx/log RPC unless documented otherwise; pruning in `app.toml` / CLI aligned with user choice — warn that pruning cannot change after first start when the client enforces it.
26. **Official links only** in README and `CHAIN_LINKS.md`; genesis download URLs stay in scripts. Never commit genesis with operator IPs in gentx memos.

