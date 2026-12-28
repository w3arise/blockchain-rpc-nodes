# Blockchain RPC Nodes

Self-hosted RPC and archive nodes for EVM chains, packaged as Docker Compose setups.

Pick a chain below, open its README, and follow the steps there — setup varies by client and network.

## Structure

```
chain/
├── docker-compose.yml   # service definition (ports, volumes, command flags)
├── env.template         # configuration variables (copy to .env before use)
├── README.md            # minimal start steps for this chain
├── configure.sh         # optional: create .env, set EXT_IP
├── init-database.sh     # optional: genesis / datadir init
├── Dockerfile           # optional: local image build
├── create-jwt.sh        # OP Stack only: shared Engine API JWT
└── config/              # genesis, rollup, JWT, chain params
```

Not every chain uses every file. Chain data is stored under `$HOME` on the host, not inside the repo.

- [CHAIN_LINKS.md](CHAIN_LINKS.md) — official documentation and client repositories

## Ready


| Chain               | Directory      | Type                                | Execution Client                          | Setup                           |
| ------------------- | -------------- | ----------------------------------- | ----------------------------------------- | ------------------------------- |
| AB Core             | `ab/`          | L1 (EVM-compatible)                 | abcore geth                               | [README](ab/README.md)          |
| Abstract            | `abstract/`    | L2 (ZK Stack)                       | external-node + postgres                  | [README](abstract/README.md)    |
| ApeChain            | `apechain/`    | L3 (Arbitrum Orbit)                 | Caldera nitro                             | [README](apechain/README.md)    |
| Aptos               | `aptos/`       | L1 (Move)                           | aptos-node                                | [README](aptos/README.md)       |
| Arbitrum            | `arbitrum/`    | L2 (Nitro)                          | nitro                                     | [README](arbitrum/README.md)    |
| Base                | `base/`        | L2 (OP Stack lineage)               | base-reth-node + base-consensus (archive) | [README](base/README.md)        |
| Berachain           | `berachain/`   | L1                                  | bera-reth + beacon-kit                    | [README](berachain/README.md)   |
| Bitlayer            | `bitlayer/`    | L2 (Bitcoin)                        | bitlayer-l2 geth                          | [README](bitlayer/README.md)    |
| B² Network          | `b2/`          | L2 (OP Stack / Bitcoin)             | op-geth + op-node                         | [README](b2/README.md)          |
| Bob                 | `bob/`         | L2 (OP Stack)                       | op-reth + op-node                         | [README](bob/README.md)         |
| BSC                 | `bsc/`         | L1                                  | bsc-geth                                  | [README](bsc/README.md)         |
| Celo                | `celo/`        | L2 (OP Stack / EigenDA)             | celo-op-reth + op-node + eigenda-proxy    | [README](celo/README.md)        |
| Celo (op-geth)      | `celo-geth/`   | L2 (historical, frozen)             | op-geth (mainnet, read-only)              | [README](celo-geth/README.md)   |
| Core                | `core/`        | L1                                  | core-chain geth (hash-full)               | [README](core/README.md)        |
| Cronos              | `cronos/`      | L1 (Ethermint)                      | cronosd                                   | [README](cronos/README.md)      |
| Etherlink           | `etherlink/`   | L2 (Tezos Smart Rollup)             | octez-evm-node (full)                     | [README](etherlink/README.md)   |
| Fantom (FTM)        | `ftm/`         | L1                                  | go-opera (Sonic)                          | [README](ftm/README.md)         |
| Gnosis Chain (xDai) | `gnosis/`      | L1                                  | reth_gnosis + lighthouse                  | [README](gnosis/README.md)      |
| Gravity             | `gravity/`     | L1 (AptosBFT)                       | gravity-reth (archive, state-pruned)      | [README](gravity/README.md)     |
| HashKey Chain       | `hashkey/`     | L2 (OP Stack / CGT)                 | op-reth + op-node                         | [README](hashkey/README.md)     |
| Hedera              | `hedera/`      | L1 (Hashgraph / EVM)                | JSON-RPC Relay + Mirror Node              | [README](hedera/README.md)      |
| Hemi                | `hemi/`        | L2 (OP Stack / Bitcoin)             | hemi op-geth + op-node + bssd             | [README](hemi/README.md)        |
| Hyperliquid         | `hyperliquid/` | L1                                  | hl-visor (non-validator)                  | [README](hyperliquid/README.md) |
| Ink                 | `ink/`         | L2 (OP Stack / Superchain)          | op-reth + op-node                         | [README](ink/README.md)         |
| Kaia                | `kaia/`        | L1                                  | ken (Endpoint Node)                       | [README](kaia/README.md)        |
| Katana              | `katana/`      | L2 (OP Stack / Agglayer CDK)        | conduit-op-reth + op-node                 | [README](katana/README.md)      |
| Lens                | `lens/`        | L2 (ZK Stack)                       | external-node + postgres                  | [README](lens/README.md)        |
| Linea               | `linea/`       | L2 (ZK)                             | Besu / Nethermind + Maru                  | [README](linea/README.md)       |
| Lisk (historical)   | `lisk/`        | L2 (OP Stack, chain shut down)      | op-reth + op-node                         | [README](lisk/README.md)        |
| Mantle              | `mantle/`      | L2 (OP Stack)                       | mantle-op-geth + mantle-op-node (hash-full) | [README](mantle/README.md)    |
| Metis               | `metis/`       | L2 (Andromeda)                      | l1dtl + l2geth (hash-full)                | [README](metis/README.md)       |
| Monad               | `monad/`       | L1                                  | monad-bft + monad-execution + monad-rpc   | [README](monad/README.md)       |
| Mode                | `mode/`        | L2 (OP Stack / Conduit)             | op-reth + op-node                         | [README](mode/README.md)        |
| Morph               | `morph/`       | L2 (Optimistic + ZK)                | morph-geth + morph-node                   | [README](morph/README.md)       |
| Mova                | `mova/`        | L1 (EVM, CometBFT-style)            | movad + movacli (syncable)                | [README](mova/README.md)        |
| Neo X               | `neox/`        | L1 (EVM-compatible)                 | bane-labs geth                            | [README](neox/README.md)        |
| opBNB               | `opbnb/`       | L2 (OP Stack)                       | op-geth + op-node                         | [README](opbnb/README.md)       |
| Optimism            | `optimism/`    | L2 (OP Stack)                       | op-reth + op-node                         | [README](optimism/README.md)    |
| Pharos              | `pharos/`      | L1 (EVM-compatible)                 | pharos_light                              | [README](pharos/README.md)      |
| Plasma              | `plasma/`      | L1 (PlasmaBFT)                      | reth + plasma-consensus                   | [README](plasma/README.md)      |
| Plume               | `plume/`       | L2 (Arbitrum Nitro / Conduit Orbit) | nitro                                     | [README](plume/README.md)       |
| Polygon PoS         | `polygon-bor/` | L2 (PoS)                            | bor (PBSS archive)                        | [README](polygon-bor/README.md) |
| Robinhood Chain     | `robinhood/`   | L2 (Arbitrum Nitro)                 | nitro                                     | [README](robinhood/README.md)   |
| Ronin               | `ronin/`       | L2 (OP Stack / EigenDA)             | conduit-op-reth + op-node + eigenda-proxy | [README](ronin/README.md)       |
| Sei                 | `sei/`         | L1 (Cosmos + EVM)                   | seid (historical RPC)                     | [README](sei/README.md)         |
| Soneium             | `soneium/`     | L2 (OP Stack)                       | op-reth + op-node                         | [README](soneium/README.md)     |
| Sonic               | `sonic/`       | L1                                  | sonic-node                                | [README](sonic/README.md)       |
| Tac                 | `tac/`         | L1 (CosmoseVM / Ethermint)          | tacchaind                                 | [README](tac/README.md)         |
| Tempo               | `tempo/`       | L1                                  | tempo (Reth SDK + Simplex BFT)            | [README](tempo/README.md)       |
| TRON                | `tron/`        | L1 (TVM, EVM-like)                  | java-tron FullNode                        | [README](tron/README.md)        |
| Unichain            | `unichain/`    | L2 (OP Stack)                       | op-reth + op-node                         | [README](unichain/README.md)    |
| Viction             | `viction/`     | L1 (EVM, PoSV)                      | tomo (geth fork, hash-full)               | [README](viction/README.md)     |
| Worldchain          | `worldchain/`  | L2 (OP Stack)                       | op-reth + op-node                         | [README](worldchain/README.md)  |
| XDC                 | `xdc/`         | L1                                  | XDPoSChain (hash-full)                    | [README](xdc/README.md)         |
| XLayer (deprecated) | `xlayer/`      | L2 (OP Stack)                       | op-geth + op-node + cdk-erigon (archival) | [README](xlayer/README.md)      |
| XLayer (op-reth)    | `xlayer-reth/` | L2 (OP Stack)                       | xlayer-reth + op-node                     | [README](xlayer-reth/README.md) |
| Zircuit             | `zircuit/`     | L2 (OP Stack / Conduit)             | conduit-op-reth + op-node                 | [README](zircuit/README.md)     |
| Zircuit (legacy)    | `zircuit-legacy/` | L2 (OP Stack, pre-Conduit)       | zircuit1/l2-geth (historical RPC)         | [README](zircuit-legacy/README.md) |


## Planned


| Chain             | Type                  | Execution Client |
| ----------------- | --------------------- | ---------------- |
| 0G                | L1                    | 0g-reth + 0gchaind |
| Astar (L1)        | L1                    | —                |
| Bittensor         | L1                    | —                |
| Mode              | L2 (OP Stack)         | op-reth + op-node |
| Nexon Henesys     | L2                    | —                |
| Scroll            | L2 (ZK)               | —                |


## Quick Start

```bash
cd <chain>    # e.g. neox, bsc, bob
# follow <chain>/README.md
```

Repo-wide reminders:

- Chain datadirs live under `$HOME` on the host.
- `.env` files are gitignored — never commit secrets or private keys.
- OP Stack and Morph chains need a shared JWT and L1 RPC URLs (Morph: execution RPC only).

## Related docs

- [AGENTS.md](AGENTS.md) — conventions for adding and maintaining chains
- [CLIENT_UPDATES.md](CLIENT_UPDATES.md) — how to audit and bump client version pins
- [AUTO_UPGRADES.md](AUTO_UPGRADES.md) — tag-only auto-upgrade architecture (git PRs + host apply)

