# Tag-only auto-upgrades

Architecture for bumping client **image tags** when nothing else has to change: no compose flags, genesis, JWT, or datadir work.

Lookup rules for *where* to find upstream versions stay in [CLIENT_UPDATES.md](CLIENT_UPDATES.md). This file is *how* the automated path works.

## Current status (v1)

| Chain | Git pin | Upgrade class | Allowlist (`auto-upgrade.yaml`) | Host apply |
| --- | --- | --- | --- | --- |
| AB Core | `GETH_VERSION` | tag-only | **yes** — same-series and series jumps. Host apply **builds** the local image | `./scripts/apply-tag-only.sh ab` |
| Aptos | `aptos-node-v1.50.2-hotfix` | tag-only | **yes** — same-series `v1.50.*` | `./scripts/apply-tag-only.sh aptos` |
| Arbitrum | `nitro-node:v3.12.*` | tag-only | **yes** — same-series `v3.12.*` (docker tag from the GitHub release body, not the bare git tag) | `./scripts/apply-tag-only.sh arbitrum` |
| Base | `ghcr.io/base/node:v1.7.*` (both clients) | tag-only | **yes** — same-series and series jumps. Minor releases can remove flags or change defaults: read the notes | `./scripts/apply-tag-only.sh base` |
| Berachain | `bera-reth` + `beacon-kit` | tag-only | **yes** — same-series and series jumps. Two targets; either can carry a hard fork at a set time | `./scripts/apply-tag-only.sh berachain` / `./scripts/apply-tag-only.sh berachain-beacon` |
| Bitlayer | `GETH_VERSION` | tag-only | **yes** — same-series and series jumps. Host apply **builds** the local image | `./scripts/apply-tag-only.sh bitlayer` |
| BSC | `BSC_IMAGE` | tag-only | **yes** — same-series and series jumps. Some releases are testnet-only | `./scripts/apply-tag-only.sh bsc` |
| Celo | `op-reth` + `op-node` + `eigenda-proxy` | tag-only | **yes** — same-series and series jumps. `apply_group: celo`. op-node and eigenda-proxy follow the official compose file. eigenda-proxy: the first move to 2.7+ is by hand, since those image tags have no `v` and the jump is not proposed; apply it with `apply-tag-only.sh`, auto-apply refuses it | `./scripts/apply-tag-only.sh celo` |
| Bob | OP Labs `op-reth` + `op-node` | tag-only | **yes** — same-series Superchain tags (`apply_group: bob`) | `./scripts/apply-tag-only.sh bob` |
| Core | `GETH_VERSION=v1.0.27` | tag-only | **yes** — same-series `v1.0.*`; host apply **builds** the local image | `./scripts/apply-tag-only.sh core` |
| Cronos | `CRONOS_VERSION` | tag-only | **yes** — same-series and series jumps. Host apply **builds** the local image. A halt upgrade installed early stops the node: revert this pin in the PR until the halt | `./scripts/apply-tag-only.sh cronos` |
| Gnosis Chain | `reth_gnosis` + `lighthouse` | tag-only | **yes** — same-series (`apply_group: gnosis`) | `./scripts/apply-tag-only.sh gnosis` |
| Gravity | `GRAVITY_IMAGE` | tag-only | **yes** — same-series and series jumps. Some tags are testnet-only | `./scripts/apply-tag-only.sh gravity` |
| Ink | OP Labs `op-reth` + `op-node` | tag-only | **yes** — same-series Superchain tags (`apply_group: ink`) | `./scripts/apply-tag-only.sh ink` |
| Kaia | `KAIA_IMAGE` | tag-only | **yes** — same-series and series jumps. Merge only when the notes give a mainnet block or say mainnet needs it | `./scripts/apply-tag-only.sh kaia` |
| Katana | `conduit-op-reth` + OP Labs `op-node` | tag-only | **yes** — same-series (`apply_group: katana`) | `./scripts/apply-tag-only.sh katana` |
| Linea | `BESU_IMAGE` + `MARU_IMAGE` | tag-only | **yes** — same-series and series jumps. `apply_group: linea`, `besu-compose.yml`, pins from the official compose file. Nethermind is not included | `./scripts/apply-tag-only.sh linea` |
| Lisk | OP Labs `op-reth` + `op-node` | historical (chain shut down) | **no** — `lisk/` kept for archive only | — |
| Mantle | `mantle-op-geth` + `mantle-op-node` `v1.6.*` | tag-only | **yes** — same-series `v1.6.*` (`apply_group: mantle`). Git tags, not the networks compose pin | `./scripts/apply-tag-only.sh mantle` |
| Metis | `metis-l2geth` `v0.3.*` + `metis-dtl` `v0.2.*` | tag-only | **yes** — independent pins, like op-reth and op-node (`apply_group: metis` only shares the restart), same-series and series jumps. dtl has no git tags and ships on its own, so both rows read the pin the official `metis-ansible` compose recommends (`source_type: compose_file`). A bump PR links that file's history, not release notes: dtl-only bumps usually have none, so treat them as needs-config until the notes check or Metis says image-only. Metis releases are often hard forks; merge promptly | `./scripts/apply-tag-only.sh metis` (moves whichever pin changed) or `metis-dtl` / `metis-l2geth` for one |
| Mode | OP Labs `op-reth` + `op-node` | tag-only | **yes** — same-series Superchain tags (`apply_group: mode`) | `./scripts/apply-tag-only.sh mode` |
| Morph | geth `2.2.*` + node `0.6.*` | tag-only | **yes** — paired `apply_group: morph` (post–L1 cutover series) | `./scripts/apply-tag-only.sh morph` |
| Neo X | `GETH_VERSION=v0.6.2` | tag-only | **yes** — same-series `v0.6.*`; host apply **builds** the local image | `./scripts/apply-tag-only.sh neox` |
| opBNB | `op-geth` + `op-node` | tag-only | **yes** — same-series and series jumps. `apply_group: opbnb`. The script does not see GitHub pre-release flags | `./scripts/apply-tag-only.sh opbnb` |
| Optimism | OP Labs `op-reth` + `op-node` | tag-only | **yes** — same-series Superchain tags (`apply_group: optimism`) | `./scripts/apply-tag-only.sh optimism` |
| Optimism Kona | `KONA_NODE_IMAGE` | tag-only | **yes** — same-series and series jumps. Own target. `.env` needs the `KONA_NODE_IMAGE` line even without Kona. On hosts that run op-node, a Kona bump briefly restarts op-node, because op-node loads `.env` | `./scripts/apply-tag-only.sh optimism-kona-node` |
| Plume | `nitro-node:v3.12.*` | tag-only | **yes** — same-series `v3.12.*` (release body, like Arbitrum) | `./scripts/apply-tag-only.sh plume` |
| Polygon PoS | `bor:v2.13.*` | tag-only | **yes** — same-series and series jumps. One pin in `polygon-bor/env.template` for mainnet and Amoy. Minor releases often carry hard forks: read the notes and merge before the fork block | `./scripts/apply-tag-only.sh polygon-bor` |
| Robinhood | `nitro-node:v3.12.*` | tag-only | **yes** — same-series `v3.12.*` (release body, like Arbitrum) | `./scripts/apply-tag-only.sh robinhood` |
| Robinhood feed relay | `FEED_RELAY_IMAGE=nitro-node:v3.12.*` | tag-only | **yes** — same-series `v3.12.*` (release body, like Arbitrum). Own target and compose file, no `apply_group` with the node | `./scripts/apply-tag-only.sh robinhood-feed-relay` |
| Ronin | `conduit-op-reth` + OP Labs `op-node` + `eigenda-proxy` | tag-only | **yes** — same-series and series jumps (`apply_group: ronin`) | `./scripts/apply-tag-only.sh ronin` |
| Sei | `SEID_VERSION=v6.8.0` | tag-only | **yes** — same-series and series jumps. A halt upgrade installed early stops the node: revert this pin in the PR until the halt | `./scripts/apply-tag-only.sh sei` |
| Sonic | `SONIC_VERSION=v2.2.*` | tag-only | **yes** — same-series; host apply **builds** the local image | `./scripts/apply-tag-only.sh sonic` |
| TAC | `TACCHAIN_VERSION` | tag-only | **yes** — same-series and series jumps. Host apply **builds** the local image. A halt upgrade (patches too) installed early stops the node: revert this pin in the PR until the halt | `./scripts/apply-tag-only.sh tac` |
| Tempo | `tempo:1.19.*` | tag-only | **yes** — same-series `1.19.*` (git tag `tempo/v*` → GHCR tag without `tempo/v`) | `./scripts/apply-tag-only.sh tempo` |
| TRON | `java-tron:GreatVoyage-v4.8.*` | tag-only | **yes** — same-series and series jumps. Releases can be mandatory by a date: read the notes | `./scripts/apply-tag-only.sh tron` |
| Unichain | OP Labs `op-reth` + `op-node` | tag-only | **yes** — same-series Superchain tags (`apply_group: unichain`) | `./scripts/apply-tag-only.sh unichain` |
| Unichain Kona | `KONA_NODE_IMAGE` | tag-only | **yes** — same-series and series jumps. Own target. `.env` needs the `KONA_NODE_IMAGE` line even without Kona. On hosts that run op-node, a Kona bump briefly restarts op-node, because op-node loads `.env` | `./scripts/apply-tag-only.sh unichain-kona-node` |
| Viction | `buildonviction/node:v2.6.*` | tag-only | **yes** — same-series and series jumps. Minor releases can carry a hard fork: read the notes and merge before the fork block | `./scripts/apply-tag-only.sh viction` |
| Worldchain | `world-chain` + OP Labs `op-node` | tag-only | **yes** — same-series and series jumps. `apply_group: worldchain` | `./scripts/apply-tag-only.sh worldchain` |
| XLayer | `xlayer-reth` `v0.0.*` + `xlayer/op-node` `v0.1.*` (`xlayer-reth/`; the old `xlayer/` op-geth dir stays out) | tag-only | **yes** — independent pins, like op-reth and op-node (`apply_group: xlayer-reth` only shares the restart), same-series and series jumps. Git tags are the Docker Hub tags (op-node: `xlayer/v0.1.7` → `v0.1.7`). `v0.0.*` spans every xlayer-reth release, hard forks included, and GitHub marks recent releases pre-release, which the script cannot see. Before merge read the notes for the **mainnet** activation (a release can be testnet-only) and whether op-node must move with it, and confirm the image exists on Docker Hub | `./scripts/apply-tag-only.sh xlayer-reth` (moves whichever pin changed) or `xlayer-reth-op-reth` / `xlayer-reth-op-node` for one |
| Zircuit | `conduit-op-reth` + OP Labs `op-node` | tag-only | **yes** — same-series (`apply_group: zircuit`) | `./scripts/apply-tag-only.sh zircuit` |
| Abstract | `EN_VERSION` + `EN_DIGEST` | `needs-review` | no — the scripts cannot read its version source yet | `<chain>/README.md` |
| Linea feecap / other config | not a client pin | out of this workflow | no | — |

A new agent picking up “upgrade X”: read this file + CLIENT_UPDATES, run the notes check, **wait for the user to pick** before bumping `needs-review` / needs-config. After they pick, **open a GitHub PR** from a branch — never push pin bumps to `main`/`master`, and do not merge unless asked. `apply-tag-only.sh` only works for YAML ids.

## Two layers

Pins live in git (`env.template`). Running nodes read `.env` on the host. Automation has to move a new tag through **both**.

```mermaid
flowchart LR
  upstream[Upstream releases]
  ci[Weekly GitHub Action]
  pr[Pin PR]
  merge[Human merge]
  host[apply-tag-only.sh]
  node[compose pull and up]

  upstream --> ci --> pr --> merge --> host --> node
```

| Layer | What it does | What it does not do |
| --- | --- | --- |
| **Git** | Detect a newer same-series and/or forward series-jump tag, write the pin, open up to two PRs | Merge, restart nodes, rewrite compose |
| **Host** | After merge: pull the image for that pin, copy the pin into existing `.env`, recreate the container | Bump git, change secrets or L1 URLs |

v1 does **not** auto-merge. Merge (and host apply) should follow a [release-notes check](#agent-release-notes-check) that the bump is still pin-only. Series-jump PRs especially need that check (and often `AUTO_APPLY_HOLD=1` until a halt height / datadir backup).

## What “tag-only” means

`tag-only` describes the **PR**, not a promise about the release: the PR changes the pin and nothing else. Whoever merges it reads the release notes and decides whether this bump needs more.

A single **bump** is pin-only, and can merge as it is, when all of these hold:

- The only repo edits are the pin in `env.template` (and the matching version URL in [CHAIN_LINKS.md](CHAIN_LINKS.md) if it names that tag).
- Compose flags, genesis/waypoint, JWT, and datadir layout stay the same.
- For the **same-series** PR: the new tag is still on the **currently pinned major.minor series**.
- For the **series-jump** PR: the new tag is a forward `major.minor` with the same lead text (gated by `allow_series_jump`). Still pin-line-only in git; compose/datadir safety is the notes check, not CI.

**Who decides that compose/genesis would not change for a given tag?**

- **Series allowlist** ([`scripts/config/auto-upgrade.yaml`](scripts/config/auto-upgrade.yaml)) — a human, once: “this chain has a reliable version source,” with `allow_series_jump` for proposing/applying forward series bumps. CI uses the allowlist + tag filters + fail-closed. It never reads notes.
- **Per bump** — a **manual agent check** (check-client-updates skill): fetch release notes / git compare from the pinned tag to latest, and infer **pin-only** vs **needs-config**. That is what answers “would anything besides the pin change?” for *this* release. Ambiguous notes → needs-config.

Weekly CI can open up to two pin PRs for allowlisted rows. Merge (or a host apply) should wait until that notes check says pin-only — or a human has read the notes themselves.

What *is* automated vs inferred:

| Check | Who | What it actually proves |
| --- | --- | --- |
| Allowlist row in [`scripts/config/auto-upgrade.yaml`](scripts/config/auto-upgrade.yaml) | Human (once per chain) | “This source gives the right version for this network.” It says nothing about what a release needs. |
| Same major.minor as the current pin | [`scripts/check-auto-upgrades.sh`](scripts/check-auto-upgrades.sh) (default) | Same-series PR only (`auto-upgrade/tag-only`). |
| Newer major.minor, same lead | Same script with `--series-jump` | Series-jump PR only when `allow_series_jump: true` (`auto-upgrade/series-jump`). |
| Fail closed after `--write` | Same script | **Our write** only touched the pin line + CHAIN_LINKS URL. It does not inspect upstream. |
| Release notes pin → latest | Agent (manual check-client-updates) | **This** bump is pin-only or needs-config, with quoted evidence. |
| Merge the PR | Human | Confirms the agent (or their own reading). If needs-config, close the auto-PR and open a full one (flags/compose + pin). The YAML row stays. |

```mermaid
flowchart TD
  newTag[New upstream tag]
  listed{Chain in auto-upgrade.yaml?}
  series{Same major.minor as the current pin?}
  jumpOk{allow_series_jump and newer series?}
  writeSame[Write same-series pin PR]
  writeJump[Write series-jump pin PR]
  closed{git diff only those allowed paths?}
  pr[Open PR]
  agent[Manual agent: read release notes pin to latest]
  class{Inferred class?}
  auto[Host apply]
  review[needs-review playbook]
  abort[Fail closed: restore, no PR]
  full[Close PR; open a full PR with pin + config]

  newTag --> listed
  listed -->|no| review
  listed -->|yes| series
  series -->|yes| writeSame --> closed
  series -->|no| jumpOk
  jumpOk -->|yes| writeJump --> closed
  jumpOk -->|no| review
  closed -->|unexpected files| abort
  closed -->|yes| pr --> agent
  agent --> class
  class -->|pin-only| auto
  class -->|needs-config or ambiguous| full
```

Examples:

- Aptos `v1.50.1` → `v1.50.3` — same-series PR (`auto-upgrade/tag-only`).
- Aptos `v1.50.1` → `v1.51.0` — series-jump PR (`auto-upgrade/series-jump`) when `allow_series_jump` is set; merge only after notes check. Both PRs can be open at once; pick one per chain (or merge same-series first and let the next weekly run refresh the jump).
- Abstract EN bumps — never auto (not allowlisted: the scripts cannot read its version source yet).
- Arbitrum Nitro series jumps (e.g. `3.11` → `3.12`) — CI may open a series-jump PR; treat as needs-review until notes say pin-only. Cold-copy the datadir only when Offchain Labs notes/docs say one-way / cannot downgrade.

## Agent release-notes check

The weekly script only compares tags. A **manual** check-client-updates run is what reads notes.

For each pin that is behind latest:

1. Open the GitHub compare (or the chain’s upgrade doc / official compose) from **pinned tag → latest**.
2. Classify **pin-only** (image/binary only) vs **needs-config** (flags, genesis, snapshot wipe, migrations, paired bumps with non-pin work, “operator action required”). A **major.minor series jump** can be **pin-only** when notes show an image/binary-only swap for this repo’s setups — crossing series alone does not force needs-config.
3. If notes are missing or unclear → **needs-config**. Quote the bullets that decided it.

**Parallel notes reviewers:** for majors / series jumps (new `major.minor`, or a hardfork / migration / “operator action” release), spawn **one parallel notes reviewer (subagent) per release family** — shared upstream client release, not one agent per chain. Each returns class, quoted evidence, any concrete compose/env edits, and exact host upgrade commands when the bump is **needs-config** (or otherwise easy to mis-apply). Merge those verdicts before rewriting a series-jump pin PR or opening a dedicated change PR. Same-series patches can stay inline unless the notes look heavy. Detail: [check-client-updates skill](.agents/skills/check-client-updates/SKILL.md) step 3.

#### Release family, not stack

A **release family** is one upstream release stream: the same repo and tag series, read through the same release notes. A **stack** (OP Stack, Nitro, ZK Stack, Cosmos SDK) is the architecture. One stack usually has several families: forks and vendor builds ship their own releases, often lag upstream, and can add their own migration steps. Group notes reviewers by the image a chain actually pins (its [Sources](CLIENT_UPDATES.md#sources) row), never by stack.

| Stack | Separate release families (examples) |
| --- | --- |
| OP Stack | OP Labs `op-reth` / `op-node` (`ethereum-optimism/optimism`) · Conduit `conduit-op-reth` · Celo `celo-v*` images · HashKey `*-h20-derivation` · Mantle `mantle-op-*` · opBNB · XLayer · B² (frozen OP Labs tags from its own docs) · Worldchain `world-chain` |
| Nitro | Mainline `OffchainLabs/nitro` · Orbit vendor tags (e.g. `apechain-v*`) |
| ZK Stack EN | Abstract helm tag + digest · Lens compose (each pins its own `matterlabs/external-node` tag) |
| Sidecars | EigenDA proxy (`Layr-Labs/eigenda`) is its own family, even when an OP Stack chain runs it |

One chain can span several families. Katana, Ronin and Zircuit run Conduit op-reth **and** OP Labs op-node, so a Conduit jump goes to the Conduit reviewer and an op-node jump goes to the OP Labs reviewer. Two chains share a reviewer only when they pin the **same upstream release**.

**PR body (host apply):** every upgrade PR — especially **needs-config** — should include a copy-pasteable **Host upgrade** section with exact shell commands (stop → which `.env` keys → backup/`chown`/migrate if needed → pull/up or `apply-tag-only.sh` → verify). Keep that in the PR description, not in `<chain>/README.md` (durable README only). Placeholders only; no operator IPs/hostnames.

Allowlisted + pin-only: merge the auto-PR (or open a human PR on a branch — never push the pin to `main`) and hosts can `apply-tag-only.sh` **after merge**. Allowlisted + needs-config: close or skip that PR as pin-only; open a dedicated change PR (flags/compose + pin). The YAML row stays: the next weekly run follows the new pin.

This does not run in GitHub Actions v1. Trigger it in your coding agent (“check client updates” / “check Aptos notes for the open pin PR”).

### What “inferred class” actually is

A label the agent assigns **this bump** (pinned tag → latest), with quoted evidence. It is not a git write and not the YAML allowlist.

**Inputs** (Aptos example: pin `aptos-node-v1.48.7-hotfix`, latest `aptos-node-v1.48.8-hotfix`):

- GitHub compare: `https://github.com/aptos-labs/aptos-core/compare/aptos-node-v1.48.7-hotfix...aptos-node-v1.48.8-hotfix`
- Release body for each tag in between (changelog bullets)
- Official upgrade/compose docs if that is the [CLIENT_UPDATES.md](CLIENT_UPDATES.md) source (not Aptos’s usual case)

**Output** — one of:

| Class | Means | Typical evidence | Then what (if the chain is allowlisted) |
| --- | --- | --- | --- |
| **pin-only** | Operators can swap the image/tag and restart. No new flags, genesis/waypoint, JWT, snapshot wipe, DB migration, or paired-client bump that needs compose/env work. Includes a series jump when notes are image/binary-only. | “Bugfix / hotfix”; Docker image bump; no “breaking”, “migration”, “re-bootstrap”, “new flag”. | Human merges the pin PR; hosts run `apply-tag-only.sh`. |
| **needs-config** | This repo or the live node needs more than `APTOS_IMAGE=…`. | New/removed CLI flags, genesis/waypoint refresh, snapshot recovery, schema/Flyway, “operator action required”, paired bump that needs more than pins. Crossing `major.minor` alone is not enough. | Do **not** merge the auto-PR as pin-only; open a dedicated change PR (flags/compose + pin) when implementable, with **exact host upgrade commands in the PR body**. The YAML row stays. |
| **ambiguous** | Notes missing, empty, or unclear. | Compare 404, “see commit list”, no operator section. | Same as **needs-config** — never guess pin-only. |

The diagram’s `Inferred class?` block is that table: **pin-only** vs **needs-config or ambiguous**. CI has already opened (or would open) a pin-only-looking PR; this step decides whether that PR is actually safe.

The agent still does not merge or restart nodes. You confirm, then merge / apply or close.

## Why `.env` is a separate step

`configure.sh` copies `env.template` → `.env` **only if `.env` is missing** (exception: `polygon-bor/configure.sh` rewrites `.env` on every run). Live hosts keep passwords, L1 URLs, and the old image pin after `git pull`.

```mermaid
flowchart TB
  subgraph gitRepo [Git]
    template[chain/env.template]
    yaml[scripts/config/auto-upgrade.yaml]
  end

  subgraph hostDisk [Host]
    dotenv[chain/.env gitignored]
    datadir["$HOME/chain-data"]
  end

  template -->|"first start: configure.sh copies once"| dotenv
  template -->|"later: apply-tag-only.sh copies only the pin var"| dotenv
  dotenv --> compose[docker compose]
  compose --> datadir
```

`apply-tag-only.sh` never re-runs `configure.sh` and never rewrites other `.env` keys.

### Needs-review host apply (no YAML row)

`apply-tag-only.sh` will refuse unknown chain ids. After a human pin bump is merged:

1. Notes check already said needs-config (or needs-review + user picked). Follow the merged pin PR and upstream upgrade docs; `<chain>/README.md` has durable apply mechanics only.
2. On the host: `git pull --ff-only`. Copy **only** the pin var from `env.template` into existing `.env` (do not `cp env.template .env` — that wipes L1 URLs). Chains without `configure.sh` are the same: edit one line.
3. Cold-copy the datadir **only** when upstream release notes or official upgrade docs say one-way DB / cannot downgrade (do not invent a backup step for every series jump).
4. `docker compose pull && docker compose up -d` in the chain directory.

## Allowlist

Machine-readable source of truth: [`scripts/config/auto-upgrade.yaml`](scripts/config/auto-upgrade.yaml). Do not parse the markdown tables.

[`CLIENT_UPDATES.md`](CLIENT_UPDATES.md) **Upgrade class** must stay in sync:

- `tag-only` — the default: also a YAML row; CI may open a pin PR. Host apply after a [notes check](#agent-release-notes-check) says pin-only.
- `needs-review` — no YAML row, with the reason in the same row; do not bump until a human picks.

### Reasons to stay out

A chain or pin stays out of the YAML only for one of these:

- **No reliable version source:** upstream has no tags, compose file or similar that a script can read.
- **Frozen pin:** a genesis binary, a chain that is shut down, a read-only archive.
- **Not our version:** the client updates itself.
- **Wrong target:** a script would propose a version that looks right but is not for this network, such as a generic image for a chain that ships its own.
- **Most releases need other edits here**, so a pin-only PR would nearly always be closed.
- **Not ready yet:** the scripts or the chain folder need a change first. Say which.

These are **not** reasons: a release may carry a hard fork, a release may sometimes need config, or it crosses `major.minor`. The person who merges the PR handles those.

Adding a chain is one YAML object (id, pin file/var, image prefix, GitHub repo, tag prefix (`github_releases` rows), compose dir, optional health URL, optional `image_tag_from: release_body` when the docker tag is not the git tag, optional `strip_git_prefix` when git tags include a component prefix, optional `source_type: compose_file` with `source_path` when the chain's official compose file is the version source and the image has no git tags (Metis: the one `image:` line for the row's `image_prefix` in `MetisProtocol/metis-ansible`), optional `apply_group` when two pins share a compose dir, optional `compose_file` when the pin's service lives in another compose file in that dir (a plain `.yml`/`.yaml` name, default `docker-compose.yml`, the same for every row of an `apply_group`), optional `allow_series_jump: true` when CI may open a series-jump PR and host apply may cross major.minor). Default CI follows tags that share major.minor with **whatever is currently pinned**. With `allow_series_jump`, a second CI job also proposes the latest stable tag on a newer `major.minor` (same lead text).

v1 allowlist: **Aptos**, **Arbitrum**, **Robinhood** (node and the optional feed relay), Superchain OP Stack (**Bob**, **Ink**, **Mode**, **Optimism**, **Unichain**, **Worldchain**), Conduit (**Katana**, **Plume**, **Ronin**, **Zircuit**), plus **AB Core**, **Base** (one image, both clients), **Berachain** (bera-reth and beacon-kit), **Bitlayer**, **BSC**, **Celo**, **Core**, **Cronos**, **Gnosis Chain** (reth_gnosis + lighthouse), **Gravity**, **Kaia**, **Linea** (Besu + Maru), **Mantle** (mantle-op-geth + mantle-op-node), **Metis** (l2geth and dtl, independent), **Neo X**, **opBNB**, **Polygon PoS** (bor), **Sei**, **TAC**, **Tempo**, **Viction**, and **XLayer** (`xlayer-reth/`: `xlayer-reth` and `op-node`, independent). Kona (**Optimism**, **Unichain**) has its own target, outside the op-node apply group. (**Lisk** is historical / not allowlisted.) OP Stack rows are one pin each (`*-op-reth` / `*-op-node`) with a shared `apply_group` so hosts run `./scripts/apply-tag-only.sh katana` once. OP Labs git tags are `op-reth/v*` / `op-node/v*`; `strip_git_prefix` maps those to docker tags `v*`. Tempo strips the git `tempo/v` (`tempo/v1.17.0` → GHCR `1.17.0`). Conduit execution uses `conduitxyz/conduit-op-reth` tags `v*`. Arbitrum, Plume and Robinhood are Nitro `image_tag_from: release_body` without a suffix: the body names the plain tag (`v3.12.1-<hash>`); when the notes name only the `-stripped` image (v3.12.0 did, and no plain image exists for it), the check pins that `-stripped` tag. The Robinhood feed relay has no `image_tag_suffix`, like the node rows: CI pins whatever image the release body names (plain, else `-stripped`; same contents, `-stripped` lacks debug symbols), and uses `compose_file: docker-compose.relay.yml`, so its apply never touches the node. Core and Neo X set `compose_build: true` (version-only `GETH_VERSION`; apply rebuilds the local image). Every allowlisted row currently sets `allow_series_jump: true`.

## Git layer (detect + PR)

```mermaid
flowchart TD
  trigger[Monday 08:00 UTC or workflow_dispatch]
  checkout1[checkout main]
  checkout2[checkout main]
  writeSame["check-auto-upgrades.sh --write"]
  writeJump["check-auto-upgrades.sh --write --series-jump"]
  prSame[PR auto-upgrade/tag-only]
  prJump[PR auto-upgrade/series-jump]
  skip[No PR]
  abort[Fail closed: restore, no PR]

  trigger --> checkout1 --> writeSame
  trigger --> checkout2 --> writeJump
  writeSame -->|pin + CHAIN_LINKS only| prSame
  writeJump -->|pin + CHAIN_LINKS only| prJump
  writeSame -->|no bumps| skip
  writeJump -->|no bumps| skip
  writeSame -->|unexpected files| abort
  writeJump -->|unexpected files| abort
```

Pieces:

- [`scripts/check-auto-upgrades.sh`](scripts/check-auto-upgrades.sh) — reads each YAML row, lists GitHub tags, drops `-rc` / `-alpha` / …, writes the pin if upstream is newer. Default: same-series only. `--series-jump`: newest stable tag on a higher `major.minor` for rows with `allow_series_jump: true`. When `image_tag_from: release_body` (Arbitrum), the pin is the docker tag named in that git tag’s release body. A row whose upstream check fails (tag listing, compose parse, release-body parse) is skipped and the run continues: the PR body lists it under **Rows skipped** and CI emits a `::warning::`. With no bump to put in a PR, the run exits 1 instead, so the failure is not lost. The check keeps no state: a row that stays broken is reported again every run.
- [`.github/workflows/auto-upgrade.yml`](.github/workflows/auto-upgrade.yml) — weekly + manual; **two jobs**, **no auto-merge**. Each job writes its bump table (`Chain` / `From` / `To` / `Release notes`) into the PR body. **Release notes** links to the GitHub release for the new tag. Before merge, run the [agent notes check](#agent-release-notes-check) (or read the notes yourself).
- Fail closed: if `--write` touches anything other than the pin line and the CHAIN_LINKS version URL, it restores and exits.

### What `--write` actually edits

For Aptos today, the YAML says `var: APTOS_IMAGE`, `image_prefix: aptoslabs/validator:`, `chain_links: true`. Suppose the pin is `aptos-node-v1.48.7-hotfix` and same-series latest is `aptos-node-v1.48.8-hotfix`.

**1. The pin** — one assignment in [`aptos/env.template`](aptos/env.template):

```
APTOS_IMAGE=aptoslabs/validator:aptos-node-v1.48.7-hotfix
```

becomes

```
APTOS_IMAGE=aptoslabs/validator:aptos-node-v1.48.8-hotfix
```

Comments, ports, and every other key are left alone. Compose is not touched. `.env` on hosts is not touched (that is `apply-tag-only.sh` after merge).

**2. The docs link** — only if `chain_links: true` and the old git tag already appears in [`CHAIN_LINKS.md`](CHAIN_LINKS.md). Aptos currently has:

```
[Node release v1.48.7-hotfix](https://github.com/aptos-labs/aptos-core/releases/tag/aptos-node-v1.48.7-hotfix)
```

`--write` does two `replace`s on that file:

| Find | Replace with |
| --- | --- |
| `aptos-node-v1.48.7-hotfix` (full git tag) | `aptos-node-v1.48.8-hotfix` |
| `v1.48.7-hotfix` (label after stripping `tag_prefix` `aptos-node-v`, then adding a leading `v`) | `v1.48.8-hotfix` |

Result:

```
[Node release v1.48.8-hotfix](https://github.com/aptos-labs/aptos-core/releases/tag/aptos-node-v1.48.8-hotfix)
```

If the old tag is not in `CHAIN_LINKS.md`, that file is skipped. No other rows or URLs are *intended* to change; fail-closed aborts if any file besides that chain’s `env.template` and `CHAIN_LINKS.md` became dirty, or if `env.template` changed more than the allowlisted pin line(s) for that file (one var, or both `OP_RETH_IMAGE` / `OP_NODE_IMAGE` on a Conduit OP Stack chain).

Arbitrum is the same pin-line write, with `chain_links: false`. GitHub’s latest same-series tag might be `v3.11.4`; the pin written is `offchainlabs/nitro-node:v3.11.4-<hash>` from that release body (not `nitro-node:v3.11.4`).

Local check without writing:

```bash
./scripts/check-auto-upgrades.sh                 # same-series
./scripts/check-auto-upgrades.sh --series-jump   # forward major.minor only
```

### GitHub Actions and pull requests

The workflow uses the default `GITHUB_TOKEN`. That token can push the `auto-upgrade/tag-only` and `auto-upgrade/series-jump` branches, but **it cannot open a pull request** unless the repo allows it.

If the job is green (or only warns) and **no PR appears**:

**Settings → Actions → General → Workflow permissions → “Allow GitHub Actions to create and approve pull requests”**

That checkbox does **not** auto-merge and does not replace review. It only lets the Actions bot *create* the PR. Merge stays a human click.

If you leave it off, run `./scripts/check-auto-upgrades.sh --write` and/or `--write --series-jump` locally and open the PR(s) yourself.

## Host layer (apply)

After the PR is merged, a host with a clean `<chain>/` checkout:

```bash
./scripts/apply-tag-only.sh aptos
./scripts/apply-tag-only.sh arbitrum
./scripts/apply-tag-only.sh katana
```

```mermaid
flowchart TD
  clean{Tracked files in compose_dir clean?}
  owner{Compose project only from this dir?}
  pull[git pull --ff-only]
  fetch{docker compose pull, or build, with the new pin from env.template?}
  sync[Copy allowlisted pin var from env.template into .env]
  up[docker compose up -d]
  health[Wait for health URL]
  done[Node running new tag]
  stop[Refuse: stash or commit local edits]
  clash[Refuse: project also runs from another dir]
  nopull[Exit 1: .env and containers unchanged]

  clean -->|no| stop
  clean -->|yes| owner
  owner -->|no| clash
  owner -->|yes| pull --> fetch
  fetch -->|fails| nopull
  fetch -->|ok| sync --> up --> health --> done
```

- Requires an existing `.env` (first start is still `./configure.sh`, or `cp env.template .env` when the chain has no `configure.sh`).
- Syncs **only** the YAML pin var (e.g. `APTOS_IMAGE`, `NITRO_IMAGE`).
- Pulls (or, with `compose_build: true`, builds) the new image **before** `.env` changes: the new pin is passed through the environment, which compose interpolation prefers over `.env`. A tag with no published image (some upstreams tag git releases that never get one) fails the pull; the script exits 1 naming the tag and leaves `.env` and the running containers as they were. `.env` is written only after a successful pull, then `compose up -d` recreates from it. There is no rollback after that: if the health check fails, `.env` keeps the new pin.
- Refuses, before touching `.env`, when the compose project name also has containers from another directory (e.g. another user's checkout of the same chain). `compose up` there would recreate those containers. Give one checkout a distinct `COMPOSE_PROJECT_NAME` in `.env`.
- After compose up, wait **10s** before the first RPC or TCP health probe. A fast recreate can still answer from the previous process and look healthy. `docker_log` skips that wait and only reads logs since the container's current start.
- `compose_file` (default `docker-compose.yml`) is passed as `-f` to compose config, pull and up, so only that file's services are pulled and recreated.
- Aptos health: GET `http://127.0.0.1:${HTTP_PORT}/v1`. Every EVM execution pin uses `health_mode: block_time` (`eth_getBlockByNumber`, latest block ≤10s old) on `HTTP_PORT` (Ronin: `RONIN_RETH_HTTP_PORT`, Morph geth: `HTTP_HOST_PORT`). op-node and Lighthouse pins usually have no check of their own; an apply group uses the execution pin. Applying only one of those pins skips the probe. **Worldchain** is the exception: there is no execution pin in the YAML (`world-chain` is hand-bumped), so `worldchain-op-node` carries `health_mode: block_time` on `HTTP_PORT` itself. `health_mode: docker_log` (Robinhood feed relay, no JSON-RPC) waits until a container of that compose file, started by this apply, logs `health_log` (`Feed connected`). A TCP listen alone is not enough: the relay can bind its output port before the upstream feed connects.
- OP Stack: pass the **apply group** (`katana`, `zircuit`, `ronin`, `bob`, `mode`, `optimism`, `unichain`, `worldchain`, `xlayer-reth`) to sync both execution and op-node pins in one compose up. Pin ids (`katana-op-reth`) still work for a single var.
- Core / Neo X / Sonic: `compose_build: true` — apply runs `docker compose build` instead of `pull` (the binary is baked from `GETH_VERSION` / `SONIC_VERSION`, not pulled), then `up -d`.
- Optional: `SKIP_PULL=1`, `SKIP_COMPOSE=1`, `HEALTH_TIMEOUT=180`.

### Apply on merge (cron)

[`scripts/auto-apply-if-merged.sh`](scripts/auto-apply-if-merged.sh) runs the apply step after a merge. Flowcharts: [docs/auto-apply.md](docs/auto-apply.md). Run it from cron as the user that owns the checkout and its chains:

```cron
*/5 * * * * $HOME/blockchain-rpc-nodes/scripts/auto-apply-if-merged.sh >> $HOME/auto-apply.log 2>&1
```

Each run fetches `origin/main`, fast-forwards only if the new commits are pin-safe, compares each allowlisted pin var (the YAML `var`) in `env.template` with `.env`, validates the new pin, and runs `apply-tag-only.sh` (with `SKIP_PULL=1`) for targets that differ.

**Merge gate.** The checkout fast-forwards only when every changed file is one of:

- `*.md`
- the repo-root `.gitignore` (a regular file, not a symlink)
- `<dir>/env.template` (a regular file, not a symlink)
- a file in a chain dir (has `docker-compose.yml` at the current HEAD) with no `.env` in this checkout
- `scripts/config/auto-upgrade.yaml` (a regular file), when no row whose `compose_dir` has a `.env` here changes an apply key. Check-only keys (`chain_links`, `source_type`, `source_repo`, `tag_prefix`, `strip_git_prefix`, `pin_tag_prefix`, `image_tag_from`) and rows for chains not set up here may change. Any other key, including keys added later, counts as an apply key; so does adding, removing or moving a row into a set-up dir. The comparison uses the parser at the current HEAD, and a YAML it cannot parse blocks. The parser requires `compose_dir` to be one plain directory name, `env_file` to be `<compose_dir>/env.template`, `compose_file` (when set) to be a plain `.yml`/`.yaml` name, and no chain `id` equal to an `apply_group` name. A row for a chain that is not set up arrives unreviewed; review it before you set that chain up on the host, as you would its compose files.

Anything else blocks the merge: the rest of `scripts/` (including `scripts/lib/auto-upgrade-yaml.py`), other repo root files, and any other file in a chain dir set up here. Chain dirs come from the current HEAD, so a new commit cannot turn `scripts/` into a chain dir. Nothing is merged until a human reviews and runs `git pull --ff-only`. Pins already on disk still apply. After a manual pull, the next run applies pending pins together with what you pulled; restart that chain yourself or set `AUTO_APPLY_HOLD=1` first.

**`--force` (by hand only).** Instead of a manual pull, run the script with `--force` in a terminal. It lists the files that block the merge, shows the full diff to be merged (`cat -v`, so escape sequences show as text) and asks `[y/N]`. On `y` it logs the approval (syslog, info), fast-forwards and re-runs the updated script without `--force`, so the new code does the apply. Any other answer blocks as before. `--force` only overrides the file gate: a wrong branch, a non-fast-forward or a gate check that cannot run still block, and pin validation and every rule below still apply. Without a terminal on stdin (cron) it refuses and exits 1. With `--dry-run` it shows the files and the diff without asking.

**Pin validation.** Each new pin is checked against `auto-upgrade.yaml` (apply keys of set-up chains only change through a manual pull) and the pin applied in `.env`:

- starts with the pin's `image_prefix`
- the tag is a plain image tag (`[A-Za-z0-9_][A-Za-z0-9_.-]*`, no digest, quotes, `$` or spaces)
- same `major.minor` series as the applied pin, unless that row sets `allow_series_jump: true`; then the tag must still have the applied pin's shape (same leading text, then `major.minor`) and a series no lower than the applied one. `latest` and a lower `major.minor` are denied (a patch downgrade within the series still passes); roll back by hand with `apply-tag-only.sh`
- not in `exclude`; ends with `image_tag_suffix` when set

`allow_series_jump` gates both CI series-jump PRs and host `validate-pin` across major.minor. Same-series PRs still open without it. After a series-jump PR is merged, a host that has the flag applies the new pin without a same-series deny. Set the flag on every row of an `apply_group`. `allow_series_jump` is an apply key, so on a host where that chain is set up the YAML change blocks the fast-forward; pull that commit by hand once.

Every row sets the flag, so a merged series-jump PR reaches running nodes on the next cron run. Merge it when the upgrade is due (halt height, fork time), or set `AUTO_APPLY_HOLD=1` in that chain's `.env` first. When the release notes say the database cannot be downgraded, hold the chain, cold-copy the datadir, then remove the hold. Remove the flag from a row to keep that chain on same-series tags (and PRs) only.

| Rule | Why |
| --- | --- |
| Only targets with `<compose_dir>/.env` in this checkout | Chains set up elsewhere are not this checkout's job |
| Only when containers run from this checkout: compose `working_dir` label, the project the row's `compose_file` resolves to, and a service from that file | A stopped node is never started; it stays pending and applies once it runs. A second compose file in the same dir (Robinhood feed relay) does not count as the node running, or the reverse |
| `.env` is the record of what is applied | A pin skipped while the node was down is not lost when HEAD moves on |
| A `.env` pin that never appeared in `env.template` history is left alone | Manual overrides survive |
| A pin var missing from `.env` is not added | First setup stays manual (`configure.sh`). With no containers for that target it is skipped quietly (an optional service such as the feed relay that is not set up); with containers it is a DENY |
| `AUTO_APPLY_HOLD=1` in `<compose_dir>/.env` skips the target | Hold one chain without editing cron |
| `apply-tag-only.sh` refuses (exit 3) when the compose project name also has containers from another directory | Another user's checkout of the same chain would be recreated |
| A failed or refused apply writes `.git/auto-apply/failed/<target>` and holds it | No restart loop. Remove the marker once fixed |
| Checkout must be on `main`, fast-forward only; `flock` blocks overlapping runs | Diverged or hand-edited checkouts need a human |

**Logging.** Every refusal is one line, `DENY <merge|target>: <reason>`, on stderr and in syslog (`logger -t auto-apply`, `journalctl -t auto-apply`). Blocked merges, rejected pins, a pin var missing from `.env`, project collisions and held failures exit 1 on every run until fixed. A manual override and `AUTO_APPLY_HOLD=1` are logged and exit 0.

Commands:

```bash
./scripts/auto-apply-if-merged.sh --dry-run     # fetch, report every target, change nothing
./scripts/auto-apply-if-merged.sh aptos katana  # limit to these targets
./scripts/auto-apply-if-merged.sh --force       # by hand: review and approve a blocked merge
journalctl -t auto-apply --since today          # denies and errors
```

Start compose from the checkout path itself (not a symlinked path) so the `working_dir` label matches.

Several users on one host: one crontab per user, or [`scripts/auto-apply-dispatcher.sh`](scripts/auto-apply-dispatcher.sh) from root cron or by hand. The dispatcher reads `/etc/blockchain-nodes.conf`, one checkout per line. A bare `user` (or `user:`) uses that account’s home from the passwd database plus `/blockchain-rpc-nodes`. `user:repo_path` overrides the path when the checkout is elsewhere. It checks that the user owns `.git`, and runs the script once per checkout via `runuser -l`. Each checkout fetches as its own user. Nothing runs git as root.

Root must never run the copy inside a user's checkout: that user could edit it and get root. Install a root-owned copy and run that:

```bash
sudo install -o root -g root -m 0755 scripts/auto-apply-dispatcher.sh /usr/local/sbin/auto-apply-dispatcher
sudo auto-apply-dispatcher --dry-run   # by hand: report only
sudo auto-apply-dispatcher             # by hand: apply
sudo auto-apply-dispatcher --force     # by hand: asks per checkout when the merge is blocked
sudo auto-apply-dispatcher --pull      # by hand: ff each checkout here, then apply
sudo auto-apply-dispatcher --dry-run --pull  # show what would merge; do not merge or apply
```

```cron
*/5 * * * * /usr/local/sbin/auto-apply-dispatcher >> /var/log/auto-apply-dispatcher.log 2>&1
```

The dispatcher refuses (`DENY`, exit 1, syslog tag `auto-apply-dispatcher`) when its own file, its directory, or the config file is not root-owned or is group/world-writable, and skips config lines whose user is uid 0. Re-run the `install` line after you review and pull a dispatcher change (the installed copy does not update itself). `--force` and `--dry-run` are passed to each checkout; `runuser -l` keeps the terminal on stdin, so each blocked checkout asks in turn. For one chain, run the per-checkout script as its user: `sudo -iu <user> sh -c 'cd ~/blockchain-rpc-nodes && ./scripts/auto-apply-if-merged.sh --dry-run aptos'`.

**`--pull` (dispatcher only, by hand).** Use this when a checkout’s `auto-apply-if-merged.sh` is too old to accept `--force` (chicken-and-egg: the flag lives in the checkout copy). The root-owned dispatcher fetches as the checkout user, shows commits and the diff **only under set-up chain dirs** (`*/.env` in that checkout; `cat -v`), asks `[y/N]`, fast-forwards the **whole** checkout with `git merge --ff-only`, then runs `./scripts/auto-apply-if-merged.sh` with no `--force` so the updated script applies pins. Wrong branch and non-fast-forward still DENY. Needs an interactive terminal (refused from cron). Do not combine with `--force`. With `--dry-run` it only shows what would merge. Optional `REMOTE` / `BRANCH` (defaults `origin` / `main`) apply to `--pull` only.

Script and YAML changes reach a host only through a human `git pull`. Pin bumps still need the [release-notes check](#agent-release-notes-check) before merge, and `main` needs branch protection and required review: validation limits *which* tag can land, not whether the upstream image is trustworthy.

Durable apply mechanics stay in `<chain>/README.md` (see [aptos/README.md](aptos/README.md)); release-specific notes stay in the pin PR.

## Non-goals (v1)

- No auto-merge, and no config-only changes (e.g. Linea feecap)
- No rewriting per-chain `configure.sh` to merge all template keys
- The check-client-updates agent skill still handles `needs-review` chains

Auto-merge is not planned: with this many chains and series jumps, the merge is where a person reads the notes. Before ever enabling it, make sure changes to the YAML's check-only keys (`source_repo`, `source_type`, `tag_prefix`, `strip_git_prefix`, `pin_tag_prefix`, `image_tag_from`) still need a human merge. The host merge gate lets them through because host apply never reads them, but CI uses them to pick the next pin, so an auto-merged edit there would steer later pin PRs. Auto-merge only PRs that change nothing but allowlisted pin lines in `env.template` (and the matching `CHAIN_LINKS.md` tag).
