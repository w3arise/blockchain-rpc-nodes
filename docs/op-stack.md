# OP Stack (op-reth + op-node) and Conduit

Read when adding or changing an OP Stack chain (op-reth / op-geth + op-node), including Conduit-hosted rollups. General port and public-IP rules stay in [AGENTS.md](../AGENTS.md#ports-connectivity-and-p2p-l2). Related: [op-reth-storage-v2.md](op-reth-storage-v2.md).

## Architecture (OP Stack)

```
L1 (Ethereum) ──► op-node ──► Engine API (JWT) ──► op-reth ──► JSON-RPC
                      │
                      └── P2P (bootnodes / static peers)
```

- **op-reth**: stores chain data, serves HTTP/WS RPC, exposes Engine API to op-node (Docker-internal only — see [Ports](../AGENTS.md#ports-connectivity-and-p2p-l2)).
- **op-node**: derives L2 from L1, drives op-reth via Engine API, syncs unsafe blocks from P2P peers.
- Both must share the **same JWT** for Engine API auth — see [JWT (Engine API)](#jwt-engine-api).


## OP Stack (op-reth + op-node)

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

Do not put discovery v5 on a separate port unless chain docs explicitly require it. See [`katana/docker-compose.yml`](../katana/docker-compose.yml).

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

Reference: [`zircuit/docker-compose.yml`](../zircuit/docker-compose.yml).

Set in `env.template` for op-node listen/advertise (ports defined once under `### Ports ###` above — do not duplicate `OP_NODE_RPC_PORT` or `OP_NODE_P2P_PORT` in the op-node section):

```
OP_NODE_RPC_ADDR=0.0.0.0
OP_NODE_P2P_LISTEN_IP=0.0.0.0
OP_NODE_P2P_ADVERTISE_IP=<YOUR_PUBLIC_IP>
```

op-node runtime config (sync mode, rollup, P2P bootnodes, fork overrides) belongs in **`env.template`** as `OP_NODE_*` vars loaded via `env_file: .env` — not duplicated as CLI flags in compose unless a flag cannot be set via env.


## Conduit bootnodes (OP Stack)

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

- On stock op-reth, `bedrockBlock` must be the real boundary. If it is `0` or missing, nothing is forwarded. conduit-op-reth v2.3.0+ can leave `bedrockBlock` at `0` and set the cutoff with `--rollup.historicalrpc.block` or `config.conduit.migrationBlock` (see [`zircuit/README.md`](../zircuit/README.md)).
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

`create-jwt.sh` must make the bind-mounted secret readable by container UIDs (often non-root): **`chmod a+rX config`** (traverse) and **`chmod 644 config/jwt.hex`**. Without this, op-reth/op-node fail to open the JWT on first start. See also [First-start permissions](../AGENTS.md#first-start-permissions).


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




## Checklist for new chain

Applies in addition to the **All chains** items in [AGENTS.md](../AGENTS.md#checklist-for-new-chain); the numbering continues from there.

### OP Stack (op-node + execution client)

12. `create-jwt.sh` and mount shared JWT for Engine API auth.
13. Use `OP_NODE_L1_*` env vars in a single `.env`.
14. Set `OP_NODE_SAFEDB_PATH` and persist op-node datadir under `$HOME`.
15. Choose chain spec strategy (built-in `--chain=<name>` vs datadir genesis) and **do not mix** on an existing datadir. With `--rollup.historicalrpc`, document which pre-boundary calls are forwarded — see [op-reth historical RPC](#op-reth-historical-rpc---rolluphistoricalrpc).
16. Follow [RPC host bind and HTTP port](../AGENTS.md#rpc-host-bind-and-http-port) and [Ports, connectivity, and P2P (L2)](../AGENTS.md#ports-connectivity-and-p2p-l2): `RPC_BIND_ADDR` + `HTTP_PORT` / `WS_PORT`, public P2P (TCP + UDP), op-node admin RPC on localhost, `configure.sh` for `EXT_IP` / `OP_NODE_P2P_ADVERTISE_IP`. Wire `OP_NODE_P2P_LISTEN_TCP_PORT` / `OP_NODE_P2P_LISTEN_UDP_PORT` from `${OP_NODE_P2P_PORT}` in compose — do not duplicate listen ports in `env.template`.


### Conduit OP Stack (additional)

17. Fetch bootnodes/static peers — [Conduit bootnodes (OP Stack)](#conduit-bootnodes-op-stack).
18. Fetch genesis/rollup from Conduit API; verify before committing. On a later stall, diff against [Conduit OP Stack upstream sample](#conduit-op-stack-upstream-sample). Keep this repo’s compose.
