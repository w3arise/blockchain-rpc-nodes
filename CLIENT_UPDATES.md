# Client version updates

Playbook for auditing and bumping pinned client versions. **Lookup rules only** — do not store “latest as of …” tags here; re-check upstream each run.

When adding a chain, add a row to [Sources](#sources). Pin values live in `env.template` (or the path in that row). Tag-only auto-upgrades (same-series image swap, no config/datadir work) also need a row in [`scripts/config/auto-upgrade.yaml`](scripts/config/auto-upgrade.yaml) — architecture: [AUTO_UPGRADES.md](AUTO_UPGRADES.md).

## Procedure

1. Extract pins from `**/env.template*` (`*_IMAGE`, `*_VERSION`, `*_IMAGE_TAG`) and from compose when a chain has no env pin.
2. Compare each pin using the [policy](#comparison-policy) and the [Sources](#sources) row — not a generic GitHub “latest” if the chain publishes its own images.
3. Present findings (chain, client, pinned, latest stable, **inferred class**, notes). For each bump, read release notes / git compare (pin → latest) and class **pin-only** vs **needs-config** — see [AUTO_UPGRADES.md](AUTO_UPGRADES.md#agent-release-notes-check). **Do not bump `needs-review` or needs-config until the user picks.** YAML `tag-only` chains may also get CI pin PRs (`scripts/check-auto-upgrades.sh` same-series and `--series-jump`); that script does not read notes.
4. After the user picks: update `env.template` (and README / `CHAIN_LINKS.md` only for **lasting** setup or doc-link changes) **on a branch and open a GitHub PR**. Never push pin bumps to `main`/`master`; do not merge unless asked. Release-specific steps (migrations, genesis, JWT one-offs) go in the **PR body**, not the chain README — see `AGENTS.md` Chain README. Hosts apply **after merge**: tag-only with [`scripts/apply-tag-only.sh`](scripts/apply-tag-only.sh).

Optional: dump the audit table to a **local** audit sheet (not git; e.g. a gitignored `*.canvas.tsx`). Reuse `host-vs-repo-pins.canvas.tsx` for host sheet vs pins, and `client-release-audit.canvas.tsx` for pin vs upstream — both stay in a local, gitignored workspace folder. Do not commit those sheets, host evidence, or a living “pinned vs latest” markdown. This repo is public.

Local cache (gitignored): [`scripts/.client-audit-cache.json`](scripts/.client-audit-cache.json). It stores the last notes-check table plus `checked_at`. Agents may reuse it for the overview table when it is within `fresh_hours` (default 24) **and** each row’s `pinned` still matches `env.template`. Re-read pins from git every time (cheap). Re-fetch GitHub/compose only for stale/drifted rows, or when the user asks for a fresh audit. YAML tags can still be checked with `./scripts/check-auto-upgrades.sh` / `--series-jump` (no notes). After a full audit, rewrite the cache and bump `checked_at`.

## Comparison policy

- **Chain-official wins.** If the project publishes its own compose, image tags, or required `NODE_IMAGE`, that is the comparison target — even when generic OP Labs / Nitro / Matter Labs is newer.
- **Stable only.** Ignore prereleases (`alpha`, `rc`, `beta`, `-unsafe`, `-testnet`) unless that is all the chain ships.
- **Bump related components together** when the chain requires it (op-reth + op-node; mirror + relay; bera-reth + beacon-kit).
- **Shared Superchain images** (stock `us-docker.pkg.dev/oplabs-tools-artifacts/images/op-*`): compare to `ethereum-optimism/optimism` tags `op-reth/v*` and `op-node/v*` (and `ethereum-optimism/op-geth` when still used). Do not apply that latest to HashKey, B², Celo, Hemi, Mantle, or XLayer — those use chain images.

### Shared stacks

| Stack | Where to look |
| --- | --- |
| OP Labs op-reth / op-node | `ethereum-optimism/optimism` git tags `op-reth/v*` / `op-node/v*`; images `us-docker.pkg.dev/oplabs-tools-artifacts/images/{op-reth,op-node}:v*` |
| OP Labs op-geth (legacy Superchain) | `ethereum-optimism/op-geth` releases. End of support for Superchain Karst — prefer op-reth unless the chain still requires op-geth. |
| Conduit op-reth | `conduitxyz/conduit-op-reth` releases; `ghcr.io/conduitxyz/conduit-op-reth` |
| Nitro | `OffchainLabs/nitro` releases; `offchainlabs/nitro-node`. Orbit/Caldera chains may pin a fork tag — compare to **that** image, not mainline Nitro, unless the chain docs say otherwise. |
| EigenDA proxy | `Layr-Labs/eigenda` (proxy lives in the monorepo; `Layr-Labs/eigenda-proxy` is archived). Image `ghcr.io/layr-labs/eigenda-proxy`. Celo compose may lag the monorepo — Celo-official wins for `celo/`. |
| ZK Stack EN | Docker Hub `matterlabs/external-node`. Abstract: helm `charts/abstract-node/values.yaml` (`image.tag` + `image.digest`). Lens: `lens-protocol/lens-chain-node` compose. Never generic Matter Labs latest. |

Need `gh` / GitHub API (`full_network`). Docker Hub: `https://hub.docker.com/v2/repositories/<ns>/<name>/tags?page_size=20`.

## Tag-only auto-upgrades

Architecture, diagrams, host apply, and the GitHub Actions PR permission: **[AUTO_UPGRADES.md](AUTO_UPGRADES.md)**.

Allowlist: [`scripts/config/auto-upgrade.yaml`](scripts/config/auto-upgrade.yaml). Keep the [Sources](#sources) **Upgrade class** column in sync (`tag-only` vs `needs-review`).

## Sources

| Chain | Pin | Compare against | Upgrade class |
| --- | --- | --- | --- |
| AB Core | `GETH_VERSION` | `ABFoundationGlobal/abcore` releases | needs-review |
| Abstract | `EN_VERSION`, `EN_DIGEST` | `Abstract-Foundation/abstract-node` helm `charts/abstract-node/values.yaml` (`image.tag` + `image.digest`). Same pin in `docker/external-node.yml`. Ignore `.env.mainnet` and generic EN latest. | needs-review |
| ApeChain | `NITRO_IMAGE` | [ApeChain run-node docs](https://docs.apechain.com/run-node) image `apechain-v3.12.4-85c28aa` (Caldera ECR). GitHub replica-guide may lag; prefer the docs-linked v3.12.4 guide. Config uses `node.da.anytrust` + feed `allowed-addresses`. | needs-review |
| Aptos | `APTOS_IMAGE` | `aptos-labs/aptos-core` tags `aptos-node-v*` (ignore `aptos-cli-v*`) | tag-only |
| Arbitrum | `NITRO_IMAGE` | `OffchainLabs/nitro` (mainline) | tag-only |
| Base | `BASE_NODE_IMAGE` | `base/base` releases `v*` (`ghcr.io/base/node`, one image for both clients). `base/node` is archived. Series jumps can remove flags or change defaults, so read the notes | tag-only |
| Berachain | `BERA_RETH_IMAGE`, `BEACON_KIT_IMAGE` | `berachain/bera-reth`, `berachain/beacon-kit` — bera-reth is tag-only; beacon-kit stays needs-review | tag-only |
| Bitlayer | `GETH_VERSION` | `bitlayer-org/bitlayer-l2` | needs-review |
| B² Network | `OP_GETH_IMAGE`, `OP_NODE_IMAGE` | [B² rollup node docs](https://docs.bsquared.network/for-developers/running_rollup_node) / `b2network/docs` — **not** generic OP Labs | needs-review |
| Bob | `OP_RETH_IMAGE`, `OP_NODE_IMAGE` | Shared Superchain (OP Labs) | tag-only |
| BSC | `BSC_IMAGE` | `bnb-chain/bsc` (`ghcr.io/bnb-chain/bsc`) | needs-review |
| Celo | `OP_RETH_IMAGE`, `OP_NODE_IMAGE`, `EIGENDA_PROXY_IMAGE` | `celo-org/celo-l2-node-docker-compose` (`celo-v*` on Celo registry). EigenDA: Celo compose, not monorepo latest | tag-only (op-reth auto; op-node + EigenDA manual) |
| Celo (op-geth) | `OP_GETH_IMAGE` | Deprecated frozen mainnet read-only op-geth — prefer `celo/` | needs-review |
| Core | `GETH_VERSION` | `coredao-org/core-chain` | tag-only |
| Cronos | `CRONOS_VERSION` | `crypto-org-chain/cronos` | needs-review |
| Etherlink | `EVM_IMAGE` | GitLab `tezos/tezos` tags `octez-evm-node-v*`; Docker Hub `tezos/tezos-bare` | needs-review |
| Fantom (FTM) | `SONIC_VERSION` | Legacy Opera. Live chain is `sonic/` | needs-review |
| Gnosis Chain | `GNOSIS_RETH_IMAGE`, `LIGHTHOUSE_IMAGE` | `gnosischain/reth_gnosis`, `sigp/lighthouse` | tag-only |
| Gravity | `GRAVITY_IMAGE` | `Galxe/gravity-sdk` stable `v*` (`ghcr.io/galxe/gravity_node`). Skip pre-releases and `*-testnet`. Not `paradigmxyz/reth`. | needs-review |
| HashKey Chain | `OP_RETH_IMAGE`, `OP_NODE_IMAGE` | [HSKChain/fullnode-sync](https://github.com/HSKChain/fullnode-sync) and [Beryl upgrade](https://docs.hskchain.net/docs/Notices/Beryl-Upgrade) — images `public.ecr.aws/hskchain/op-reth` and `op-node` (`*-h20-derivation`). **Not** generic Superchain | needs-review |
| Hedera | `MIRROR_NODE_VERSION`, `RELAY_VERSION` | `hiero-ledger/hiero-mirror-node`, `hiero-ledger/hiero-json-rpc-relay`. Run `hedera/check-upgrade.sh` when present | needs-review |
| Hemi | `OP_GETH_IMAGE`, `OP_NODE_IMAGE`, `BSSD_IMAGE` | `hemilabs/hemi-node` `mainnet/docker-compose.yml` (SHA tags). `hemilabs/heminetwork` GitHub `v2` may not match compose | needs-review |
| Hyperliquid | `HL_VISOR_URL`, `HL_VISOR_ASC_URL` in `env.template` (Docker build) | [hyperliquid-dex/node](https://github.com/hyperliquid-dex/node) + signed binaries at `binaries.hyperliquid.xyz/Mainnet/`. Rebuild image after URL change; visor auto-upgrades `hl-node` at runtime | needs-review |
| Ink | `OP_RETH_IMAGE`, `OP_NODE_IMAGE` | Shared Superchain (OP Labs) | tag-only |
| Kaia | `KAIA_IMAGE` | `kaiachain/kaia` | needs-review |
| Katana | `OP_RETH_IMAGE`, `OP_NODE_IMAGE` | Conduit op-reth + OP Labs op-node | tag-only |
| Lens | `EN_VERSION` | `lens-protocol/lens-chain-node` `mainnet-external-node.yml` (often older than Matter Labs Docker) | needs-review |
| Linea | `BESU_IMAGE`, `MARU_IMAGE`, `NETHERMIND_VERSION` | `Consensys/linea-monorepo` getting-started compose + `linea-besu-package` releases. Besu tags are `N.N.N-YYYYMMDD-sha`, not the old `beta-v4.4-rc*` scheme. Nethermind: Linea-recommended, not generic `NethermindEth/nethermind` | needs-review |
| Lisk | `OP_RETH_IMAGE`, `OP_NODE_IMAGE` | Lisk Chain shut down ([announcement](https://lisk.com/blog/posts/lisk-chain-has-closed/)). `lisk/` kept for historical archive; not on the auto-upgrade allowlist | historical (no auto) |
| Mantle | `OP_GETH_IMAGE`, `OP_NODE_IMAGE` | `mantlenetworkio/op-geth` + `mantlenetworkio/mantle-v2` git tags `v*` (images `mantlenetworkio/mantle-op-geth`, `mantlenetworkio/mantle-op-node`). Same-series auto (`apply_group: mantle`). Networks compose can lag — **not** generic OP Labs | tag-only |
| Metis | `DTL_IMAGE`, `L2GETH_IMAGE` | [metis-ansible](https://github.com/MetisProtocol/metis-ansible) `playbooks/files/andromeda/` + Docker Hub `metisdao/dtl`, `metisdao/l2geth`. The two images are versioned separately; bump both together only when the notes say so. Auto-upgrade reads each image's pin from the `metis-ansible` Andromeda compose, so Hub-only tags that compose never pinned are ignored | tag-only |
| Mode | `OP_RETH_IMAGE`, `OP_NODE_IMAGE` | Shared Superchain. `op-node` v1.19.3+ required for Mode `--network` Karst gas configs | tag-only |
| Monad | `MONAD_VERSION` | `category-labs/monad` + [upgrade instructions](https://docs.monad.xyz/node-ops/upgrade-instructions). APT pin | needs-review |
| Morph | `GETH_IMAGE`, `NODE_IMAGE` | `morph-l2/go-ethereum` (`morph-v*` tags vs compose `2.2.x`), `morph-l2/morph` | tag-only |
| Mova | `MOVA_VERSION` | Docker Hub `movachain/movan-syncnode`. Genesis sync stays on the creation tag (`v0.0.1`, commit `6f0cc05`) until a newer tag's release notes say it can sync from height 0. Not chain 61900 `mainnet-syncnode`. | needs-review |
| Neo X | `GETH_VERSION` | `bane-labs/go-ethereum`. v0.6 → v0.7 Undulation was needs-config (offline pebble + genesis); later series still need a notes check | tag-only |
| opBNB | `OP_GETH_IMAGE_TAG`, `OP_NODE_IMAGE_TAG` | `bnb-chain/op-geth`, `bnb-chain/opbnb` | needs-review |
| Optimism | `OP_RETH_IMAGE`, `OP_NODE_IMAGE`, `KONA_NODE_IMAGE` | Shared Superchain (`op-reth/v*`, `op-node/v*`, `kona-node/v*`). Kona is optional and not production-ready; do not auto-upgrade it with the op-node apply group. | tag-only (op-reth + op-node; kona needs-review) |
| Pharos | `PHAROS_IMAGE` | `PharosNetwork/resources` + image tag `pharos_community_v*` | needs-review |
| Plasma | `RETH_IMAGE`, `CONSENSUS_IMAGE` | `PlasmaLaboratories/node-templates` (chain-official compose pins). Do not use generic Reth latest. | needs-review |
| Plume | `NITRO_IMAGE` | Conduit/Plume docs first; mainline Nitro otherwise (node runs with the staker off, so no `-validator` image) | tag-only |
| Polygon PoS | `BOR_IMAGE` in `polygon-bor/env.template` (mainnet and Amoy) | `0xPolygon/bor` releases. Image `ghcr.io/0xpolygon/bor:v*` (tag includes `v`). Docker Hub stopped after `2.10.1`. | tag-only |
| Robinhood Chain | `NITRO_IMAGE` | `OffchainLabs/nitro` (mainline) | tag-only |
| Robinhood Chain feed relay | `FEED_RELAY_IMAGE` | `OffchainLabs/nitro` (mainline, image from the release body) | tag-only |
| Ronin | `RONIN_RETH_IMAGE`, `OP_NODE_IMAGE`, `EIGENDA_PROXY_IMAGE` | Conduit op-reth + OP Labs op-node + EigenDA monorepo. Reth/op-node are tag-only; EigenDA stays needs-review | tag-only |
| Sei | `SEID_VERSION` | `sei-protocol/sei-chain` | tag-only |
| Soneium | `OP_RETH_IMAGE`, `OP_NODE_IMAGE` | Shared Superchain | tag-only |
| Sonic | `SONIC_VERSION` | `0xsoniclabs/sonic` | tag-only |
| Tac | `TACCHAIN_VERSION` | `TacBuild/tacchain` (ignore `-beta` / `-manual` unless requested) | needs-review |
| Tempo | `TEMPO_IMAGE` | `tempoxyz/tempo` releases `tempo/v*`; `ghcr.io/tempoxyz/tempo` (image tag omits `tempo/v`) | tag-only |
| Unichain | `OP_RETH_IMAGE`, `OP_NODE_IMAGE`, `KONA_NODE_IMAGE` | Shared Superchain (OP Labs). `Uniswap/unichain-node` compose lags; Karst is active (`keep_karst_upgrade_gas`) so stay on op-node v1.19.3+ with a matching op-reth. Kona (`kona-node/v*`) is optional and not production-ready; do not auto-upgrade it with the op-node apply group | tag-only (op-reth + op-node; kona needs-review) |
| Viction | `VICTION_IMAGE` | `BuildOnViction/victionchain` releases (`buildonviction/node:v*`, linux/amd64). Minor versions can carry a hard fork | needs-review |
| Worldchain | `OP_RETH_IMAGE`, `OP_NODE_IMAGE` | `worldcoin/world-chain` releases (`ghcr.io/worldcoin/world-chain`, tags `v*`); op-node is the stock OP Labs image | op-node tag-only; `world-chain` image manual (not in auto-upgrade) |
| XDC | `XDC_VERSION` | `XinFinOrg/XDPoSChain` (ignore `*-testnet`) | needs-review |
| XLayer (deprecated) | `OP_STACK_IMAGE_TAG`, `OP_GETH_IMAGE_TAG`, `ERIGON_VERSION` | Deprecated: upstream `okx/op-geth` is archived and end-of-support, so no further bumps. Use XLayer (op-reth) | deprecated |
| XLayer (op-reth) | `OP_STACK_IMAGE_TAG`, `OP_RETH_IMAGE_TAG` | Docker Hub `xlayer/op-node`, `xlayer/xlayer-reth`. Git tags: `okx/xlayer-reth` `v*` (same as the image tag) and `okx/optimism` `xlayer/v*` (op-node image tag without `xlayer/`). Same-series auto (`apply_group: xlayer-reth`), no series jump. GitHub marks most releases since `v0.0.7` pre-release, which the script cannot see | tag-only |
| Zircuit | `OP_RETH_IMAGE`, `OP_NODE_IMAGE` | Conduit op-reth + OP Labs op-node | tag-only |
| Zircuit (legacy) | `L2_GETH_IMAGE` | Docker Hub `zircuit1/l2-geth`. Historical only; live chain is `zircuit/` | needs-review |

## Gotchas

- **Linea Besu** tags are `consensys/linea-besu-package:<semver>-<date>-<sha>`. Follow the getting-started compose pin (currently `3.0.0-…` Besu + matching Maru), not an older Hub tag. Start with `--profile=advanced-mainnet`.
- **XLayer** (`xlayer-reth/`) releases are mostly hard forks or mandatory upgrades, and some are testnet-only (`v0.0.7`: mainnet waits for an announcement). `v0.0.*` is one series, so the pin PR is the gate: read the notes for the mainnet activation block or deadline and whether op-node must move with it (`xlayer-reth v0.0.7.3` + op-node `xlayer/v0.1.7`: coordinated; `v0.0.7` and `v0.0.6`: reth only), and check the image exists on Docker Hub (git has tags with no image, e.g. `v0.0.7.2`). Upstream once shipped a mandatory patch as `v0.0.7.3-rc.1`, which `exclude` skips: read upstream announcements too. A merged pin applies on the next auto-apply run; set `AUTO_APPLY_HOLD=1` first when the activation is not due yet. The old `xlayer/` op-geth dir stays out of the allowlist.
- **Worldchain** runs the `world-chain` client image (not stock `op-reth`); `op-node` stays the stock OP Labs image.
- **HashKey** pins `public.ecr.aws/hskchain/op-reth` and `op-node` `*-h20-derivation` tags from HSKChain. Do not substitute OP Labs images. op-geth datadirs are not readable by op-reth.
- **B²** freezes OP Labs tags in its own docs; bumping generic Superchain will desync from its genesis/rollup.
- **Mantle** uses `mantlenetworkio/mantle-op-*` images. Auto-upgrade follows same-series `v*` git tags on `mantlenetworkio/op-geth` and `mantlenetworkio/mantle-v2` (`apply_group: mantle`); the networks compose file can lag those tags. Series jumps need a [notes check](AUTO_UPGRADES.md#agent-release-notes-check) (can be pin-only). Upgrade mantle-op-geth before mantle-op-node; geth must be healthy before op-node starts.
- **Celo** images are `celo-v*` on `us-west1-docker.pkg.dev/devopsre/celo-blockchain-public/`, not OP Labs.
- **Gravity** is `ghcr.io/galxe/gravity_node` from `Galxe/gravity-sdk` stable tags. Hardfork times are compiled into that binary. Do not bump to `paradigmxyz/reth`.
- **Aptos** release feed mixes node, CLI, and `-rc` tags — filter `aptos-node-v*` and skip `-rc` unless asked.
- **Morph geth** GitHub tags are `morph-v2.2.x`; compose/GHCR often `2.2.x` without the prefix.
- **Hemi** pins git SHAs with digests; `heminetwork` GitHub `v2.0.0` is not automatically the compose `bssd` tag.
- **Abstract vs Lens** can pin different `matterlabs/external-node` tags; never copy one onto the other. Abstract `.env.mainnet` `EN_VERSION` can lag helm; follow helm tag+digest.
- **EigenDA v2** releases are on `Layr-Labs/eigenda`, not the archived proxy repo.
- **Nitro Orbit** (ApeChain, Plume) may require a vendor tag (`apechain-v3.12.4-*` / older `apechain-3.9.9`, `*-validator`).
- **Monad** APT `MONAD_VERSION`. Release-specific steps (TrieDB timeline, testnet-only builds) stay in that release’s [upgrade instructions](https://docs.monad.xyz/node-ops/upgrade-instructions) and in the pin PR.
- **op-node v1.19.2** is below the Mode/Metal/Zora Karst gas-config floor (`v1.19.3+`) for built-in `--network` configs. Unichain has the same `keep_karst_upgrade_gas` flag.
- **Unichain** uses stock OP Labs images (`--chain=unichain` / `OP_NODE_NETWORK=unichain-mainnet`). `Uniswap/unichain-node` still documents op-geth and pins older images.
- **Nitro** series jumps need a [notes check](AUTO_UPGRADES.md#agent-release-notes-check); they can be **pin-only** when notes are image/binary-only. Cold-copy / backup the datadir only when Offchain Labs release notes or docs say one-way / cannot downgrade (historically **3.8 / 3.10**). Do not recommend a backup on every minor jump. Arbitrum One replica is allowlisted for **`v3.12.*` patches** (`image_tag_from: release_body`); series-jump PRs use `allow_series_jump`. See `arbitrum/README.md`.
- **Pharos** image and `bin/VERSION` must stay paired (`./configure.sh` refreshes `mainnet.version`). v0.16 monitoring keys are `storage_cetina_*` (was `pamir_cetina_*`); this repo’s `pharos.conf` has no `monitor_config`. See `pharos/README.md`.
- **Mova (61901)** genesis sync stays on `movachain/movan-syncnode:v0.0.1` (commit `6f0cc05`, linux/amd64 only) until a newer tag's release notes say it can sync from height 0. Chain **61900** uses `movachain/mainnet-syncnode` (different network). Vendor supervisord uses `--pruning=nothing`; compose overrides to `syncable`. Config: `movad init` + `patch-config.sh` (no vendored full `config.toml`); genesis downloaded at init (checksum in `init-database.sh`). Gas cap in `noderpc.toml`, not geth-style flags. No separate official node-run doc for 61901 in repo links — image, explorer, and snapshot host only.

## After an upgrade (code)

- Keep `GAS_CAP=600000000` unless the chain requires otherwise.
- OP Stack: bump op-reth and op-node together when release notes require it; refresh Conduit genesis/rollup/bootnodes if the chain is Conduit.
- Nitro: PathDB archive defaults unchanged (`STATE_SCHEME=path`, `STATE_HISTORY=0` + archive flag) unless the user asked for pruned.
- Do not mix `--chain=<preset>` vs genesis file on an existing op-reth datadir ([`docs/op-stack.md`](docs/op-stack.md)).
- Tag-only pins: land the bump as a PR (never push to `main`); after merge, hosts run `./scripts/apply-tag-only.sh <chain>` (do not re-run `configure.sh` to pick up the pin).
