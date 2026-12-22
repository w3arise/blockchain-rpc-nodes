# Agent guide

Conventions for adding and maintaining chain nodes in this repo (L1, L2, OP Stack, ZK Stack, and others). Stack-specific deep sections live in [`docs/`](docs/) — see [Stack-specific guides](#stack-specific-guides).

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

**Operator preference (reth):** start from **archive**, then bound **account/storage history** only if the admin wants Geth-style “full receipts/logs, pruned state.” Do not use Reth **`--full`** for that — it prunes receipts/logs too. See [Reth / op-reth state pruning](docs/reth-state-pruning.md#reth--op-reth-state-pruning).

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
- **Start** — numbered shell commands from a fresh setup (configure, build, init, compose up). CometBFT-style chains: init → patch → compose (see [Tendermint / CometBFT-style setup](docs/tendermint.md#tendermint--cometbft-style-setup)).
- **Snapshot** — restore path and which init steps to skip. When adding a chain, **prefer finding an official or community snapshot source** (chain docs, client repo, explorer/provider pages). Document the source URL and restore steps in the README; if none exists, state that explicitly and sync from genesis/P2P. Note whether recovery uses a tarball, genesis prime file, or both.
- **Pruning Mode** or **State retention** — when the client has archive/pruning flags or init-time choices; see [Archive and state retention (general)](#archive-and-state-retention-general).
- **Testnet** — only if the setup supports it
- **Host ports** — document RPC (`RPC_BIND_ADDR`, `HTTP_PORT`) and inbound P2P ports; see [RPC host bind and HTTP port](#rpc-host-bind-and-http-port) and [Ports, connectivity, and P2P (L2)](#ports-connectivity-and-p2p-l2)
- **Upgrade** (when the chain has a pin or package version) — the **durable** host procedure only: stop services, copy the pin from `env.template` into `.env`, pull/build/install, recreate or start, verify. Link to the chain’s official upgrade docs. Do not copy release-specific migration steps into the README.
- Link to **official** run docs only — no third-party operator repos or hoster guides in README prose (see [Official documentation in git](#official-documentation-in-git))

Do not duplicate `env.template` comments or long troubleshooting guides.

Do not put **transient upgrade or time-bound content** in chain READMEs. That includes upcoming fork activations, upgrade deadlines, "as of YYYY-MM-DD" version notes, "upgrade from X to Y" checklists, testnet-only build warnings, and one-off datadir migrations tied to a single release. Those details belong in the **pin PR body** (Summary / Test plan / operator notes) and in upstream release or upgrade instructions — not in git after the bump merges. Pin image tags and package versions in **`env.template`**; pin fork timestamps and overrides in **`env.template`**, **`config/`**, or helper scripts (e.g. `check-genesis.sh` printing `OP_NODE_OVERRIDE_*` from Conduit). READMEs may describe *how* to refresh (run the script, check the API) without calendar dates. On a pin PR, edit `<chain>/README.md` only for **lasting** setup changes (new script, env var, or compose flag that stays).

If the compose setup includes **Prometheus and/or Grafana**, add a **first-start ownership** step in **Start** (see [docs/prometheus-grafana.md](docs/prometheus-grafana.md)).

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


### Other L2 stacks

Apply the same split: [RPC host bind and HTTP port](#rpc-host-bind-and-http-port) for JSON-RPC/admin APIs; **public + configurable host port** for P2P (TCP + UDP). Nitro uses `HTTP_PORT` / `WS_PORT` with fixed in-container ports; ZK Stack external nodes use `EN_HTTP_PORT` / `EN_WS_PORT` with `RPC_BIND_ADDR`. Name vars per chain, keep the pattern.

## Stack-specific guides

These files are binding like this one; each ends with its own new-chain checklist items.

- When adding or changing an OP Stack or Conduit chain (architecture, op-node env, ports/P2P, bootnodes, JWT, SafeDB, historical RPC, sync troubleshooting), read [`docs/op-stack.md`](docs/op-stack.md).
- When adding or changing an Arbitrum Nitro chain (PathDB, `state-history`, forwarding), read [`docs/nitro.md`](docs/nitro.md).
- When adding or changing a ZK Stack external node (`nofile`, `SIGINT`), read [`docs/zk-stack.md`](docs/zk-stack.md).
- When adding or changing a Tendermint / CometBFT chain (init, `patch-config.sh`, genesis, snapshots), read [`docs/tendermint.md`](docs/tendermint.md).
- When adding or changing reth / op-reth state pruning, read [`docs/reth-state-pruning.md`](docs/reth-state-pruning.md).
- When adding or changing a setup with Prometheus / Grafana, read [`docs/prometheus-grafana.md`](docs/prometheus-grafana.md).

## Standard layout per chain directory

```
chain/
├── docker-compose.yml
├── env.template          # copy to .env; never commit .env
├── README.md             # minimal start steps
├── configure.sh          # optional: create .env, set public IP (see Ports section)
├── init-database.sh      # optional: genesis / datadir init
├── Dockerfile            # optional: local image build
├── create-jwt.sh         # chains with an Engine API / JWT: writes config/jwt.hex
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

Some clients prune history at **startup flags**, **init/priming time**, or **both**. Nitro uses `state-history` / `archive` — see [Arbitrum Nitro (PathDB / PBSS)](docs/nitro.md#arbitrum-nitro-pathdb--pbss). Others (e.g. Sonic/Fantom `sonicd`) use **`--mode validator`** for live pruning vs default **`rpc`** mode for RPC/archive nodes, and may offer **pruned vs archive genesis files** when priming the DB.

For any chain with non-obvious retention behavior:

- Add a **Pruning Mode** or **State retention** section to `<chain>/README.md` — which flags/modes keep **receipts/logs**, which only affect **state**, and what triggers pruning. **Reth / op-reth:** follow [Reth / op-reth state pruning](docs/reth-state-pruning.md#reth--op-reth-state-pruning).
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


## First-start permissions

Do not fight container UID/permission issues with compose **init containers** (one-shot `chown`, config copy, genesis init). Prefer **`configure.sh` + `init-database.sh` + one `sudo chown`** — document the UID/GID and exact command in `<chain>/README.md` **Start**. This matches `opbnb/`, `neox/`, and `hemi/`. Keep `docker-compose.yml` to runtime services only.

When the client runs as a fixed non-root UID, bind-mounted repo files must be world-readable and datadirs must be owned by that UID before first start (`configure.sh` can `mkdir` datadirs and print the `chown` step).

**JWT (Engine API):** chains with an Engine API (OP Stack, Nethermind + Lighthouse, beacon-kit, …) generate it once with `./create-jwt.sh` (writes `config/jwt.hex`). The script must make the bind-mounted secret readable by the container UIDs: **`chmod a+rX config`** (traverse) and **`chmod 644 config/jwt.hex`**. Regenerating the JWT requires restarting **both** clients. OP Stack detail: [`docs/op-stack.md`](docs/op-stack.md#jwt-engine-api).

## Geth forks (Docker build)

For geth-fork clients (e.g. BSC, Neo X, Bitlayer) built with:

```bash
go run build/ci.go install -static ./cmd/geth
```

prefer a **glibc** image pair:

- **Builder**: `golang:*-bookworm`
- **Runtime**: `ubuntu` or `debian`

Alpine (`golang:*-alpine` + musl) static builds often fail linking the bundled `libgmp`, with linker errors such as `undefined reference to __fprintf_chk`. Before using Alpine, check the upstream repo for `Dockerfile.debian` or another glibc-based Dockerfile.



## Version pins

Pin client images in `env.template` (op-reth, op-node, etc.) and bump them together when upgrading. When the user asks to check or bump client versions, read [`CLIENT_UPDATES.md`](CLIENT_UPDATES.md) first. Tag-only automation: [`AUTO_UPGRADES.md`](AUTO_UPGRADES.md). **Land pin bumps as a GitHub PR from a branch — never push them to `main`.** The same goes for YAML allowlist changes and companion README / `CHAIN_LINKS.md` edits. Wait for the operator to pick the bump; do not merge unless asked. Host apply (`apply-tag-only.sh` or copying a pin line into `.env`) happens after merge, never from an unmerged branch.

### Genesis binary pin

Genesis sync must use the **binary the chain was created with** (image tag + commit in release notes or `web3_clientVersion`). Do not point a **fresh** datadir at a newer client tag unless upstream release notes say it can sync from height 0. Document the pin in `env.template` and [`CLIENT_UPDATES.md`](CLIENT_UPDATES.md) (`needs-review` when not tag-only).

## Checklist for new chain

Apply every item that fits the chain type. Skip sections that do not apply (e.g. JWT for a single-client L1).

### All chains

1. Create `<chain>/` with `docker-compose.yml`, `env.template`, and any needed setup scripts.
2. **Pick client + retention mode** using [Client selection (historical receipts & logs)](#client-selection-historical-receipts--logs). Present viable Reth A–B / Geth A–E options (receipts/logs vs state, snapshots, HW); **prefer Reth when both families work, but wait for the user to choose** before scaffolding. Avoid reth `--full` and short-pruned geth snapshots for historical log RPC.
3. Pin client versions in `env.template` (image tags, release versions, etc.). Add a lookup row to [`CLIENT_UPDATES.md`](CLIENT_UPDATES.md) (source of truth for *where* to check — not a “latest” snapshot). Also add a row to [`scripts/config/auto-upgrade.yaml`](scripts/config/auto-upgrade.yaml), with `allow_series_jump: true`: auto-upgrades are the default. Leave a pin out only for one of the [reasons to stay out](AUTO_UPGRADES.md#reasons-to-stay-out), and write that reason in its `CLIENT_UPDATES.md` row.
4. Store datadirs under `$HOME`.
5. Set RPC **`GAS_CAP=600000000`** (env + client flag) unless the chain requires a different value — see [RPC gas cap](#rpc-gas-cap). Wire **`RPC_BIND_ADDR`** (default `127.0.0.1`) and **`HTTP_PORT`** in `env.template` / compose — see [RPC host bind and HTTP port](#rpc-host-bind-and-http-port). Published metrics use **`METRICS_BIND_ADDR`**. On `network_mode: host`, add `RPC_BIND_ADDR` only when a listen flag reads it. Public IP placeholders are `EXT_IP="<YOUR_PUBLIC_IP>"` (and `OP_NODE_P2P_ADVERTISE_IP="<YOUR_PUBLIC_IP>"` when that var exists). Replace them before `source`. Do not hardcode host RPC IP or port.
6. **Research snapshot sources** — check official docs, client repos, and node-operator guides for mainnet (and testnet, if supported) snapshots. Prefer documenting a restore path over full genesis sync when a reliable source exists. Match snapshot scheme (path vs hash) to the chosen mode. For Tendermint/Cosmos chains, prefer official **`full`** (block/log/receipt history) first, then **archive** (full state); use [Polkachu](https://www.polkachu.com/tendermint_snapshots) only as a **pruned last resort** — see [Snapshot source preference (Tendermint / Cosmos SDK)](docs/tendermint.md#snapshot-source-preference-tendermint--cosmos-sdk). Download/extract staging must follow [Snapshot downloads (temp space)](#snapshot-downloads-temp-space) — never default large tarballs to `/tmp`.
7. **Add** `<chain>/README.md` — minimal start/snapshot/testnet steps (see Chain README above); include **Pruning Mode** / **State retention** when applicable (receipts/logs vs state).
8. **Update** root `README.md` — **Ready** and **Planned** tables (type, execution client); remove from Planned when the chain is ready. Keep both tables sorted alphabetically by **Chain** (case-insensitive).
9. **Update** `CHAIN_LINKS.md` — official explorer (if any), docs, network specs, and client repo/release links.
10. Check `.gitignore` for secrets and generated files (`.env`, JWT, downloaded binaries).

### Stack-specific items

Each guide in [Stack-specific guides](#stack-specific-guides) ends with its own **Checklist for new chain** (items 11-26, numbering continues from above): [op-stack](docs/op-stack.md#checklist-for-new-chain), [nitro](docs/nitro.md#checklist-for-new-chain), [zk-stack](docs/zk-stack.md#checklist-for-new-chain), [tendermint](docs/tendermint.md#checklist-for-new-chain), [prometheus-grafana](docs/prometheus-grafana.md#checklist-for-new-chain).
