# Viction (tomo)

Mainnet L1 RPC node (chain ID 88, formerly TomoChain), **hash-full**: full blocks/receipts/logs, recent state. Chain data: `$HOME/viction-data`. The image is linux/amd64 only.

## Start

```bash
./configure.sh            # create .env, set EXT_IP
./restore-snapshot.sh     # preferred; skip it to sync from genesis (slow)
docker compose up -d
```

RPC: `http://127.0.0.1:8951` · WS: `ws://127.0.0.1:8952`

On an empty datadir the image creates the genesis block itself, so there is no init script.

## Snapshot

`./restore-snapshot.sh` downloads the full-node snapshot (`SNAPSHOT_URL`), listed in the official [chain data snapshots](https://docs.viction.xyz/masternode/chain-data-snapshots) page, and moves it into `$HOME/viction-data`. The archive is about 1.6 TB and stays in `$HOME/viction-snapshot-tmp`, so plan space for the archive plus the extracted database. Set `SNAPSHOT_TMPDIR` to stage elsewhere on the same volume.

An archive snapshot is listed on the same page. Use it only with `GC_MODE=archive`.

## Pruning Mode

| Mode | Flag | Receipts / logs | State |
| --- | --- | --- | --- |
| **Hash full (default)** | `GC_MODE=full` | Full | Recent blocks only |
| Hash archive | `GC_MODE=archive` | Full | Every block processed in this mode (much more disk) |

`GC_MODE=archive` does not bring back older state. On a datadir from the full snapshot, state starts near the snapshot block. State from genesis needs the archive snapshot or a sync from genesis in archive mode. This client is a legacy geth fork with no PBSS (`--state.scheme`).

## RPC

`HTTP_API` and `WS_API` set the namespaces. Add `debug` for tracing. The client has no RPC gas cap flag, so `eth_call` gas is not limited by this setup.

## Host ports

RPC stays localhost-only by default (`RPC_BIND_ADDR=127.0.0.1`). Inbound P2P (TCP + UDP): `P2P_PORT` (default `30311`).

## Upgrade

Copy `VICTION_IMAGE` from `env.template` into `.env`, then `docker compose pull && docker compose up -d`. Check the [release notes](https://github.com/BuildOnViction/victionchain/releases) first: minor versions can carry a hard fork.

## Testnet

For the testnet (chain ID 89), set the values at the end of `env.template` and use a separate `HOST_DATADIR`. `BOOTNODES` is required ([official list](https://docs.viction.xyz/general/network-information/viction-testnet)): without it the client uses the mainnet bootnodes.

Docs: [Run a full node](https://docs.viction.xyz/masternode/run-a-full-node) · [Mainnet information](https://docs.viction.xyz/general/network-information/viction-mainnet) · [BuildOnViction/victionchain](https://github.com/BuildOnViction/victionchain)
