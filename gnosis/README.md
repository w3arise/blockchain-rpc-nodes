# Gnosis Chain (reth_gnosis + lighthouse)

Mainnet full node. Chain data: `$HOME/gnosis-reth-data`, `$HOME/gnosis-lighthouse-data`.

## Start

```bash
./configure.sh          # create .env, set EXT_IP
./create-jwt.sh
docker compose up -d
```

## Upgrade

After a merged pin PR (tag-only): `./scripts/apply-tag-only.sh gnosis` from the repo root (syncs both image pins, pull, up, block_time health on execution RPC).

Manual: copy `GNOSIS_RETH_IMAGE` and `LIGHTHOUSE_IMAGE` from `env.template` into `.env`, then `docker compose pull && docker compose up -d`.

`reth_gnosis` and Lighthouse bumps are image swaps unless the release notes call for a DB migration; existing storage-v1 datadirs keep working on reth 2.x.

## RPC options

`HTTP_API` and `WS_API` set the reth namespaces for HTTP and WebSocket (default `admin,net,eth,web3`). Add `debug,trace` for tracing. Drop `admin` when the RPC is reachable by others.

## Host ports

When running a public replica, allow inbound P2P: `P2P_PORT` (reth execution, default `25025`, TCP + UDP) and `BEACON_P2P_PORT` (lighthouse, default `9001`, TCP + UDP). RPC stays localhost-only by default (`RPC_BIND_ADDR=127.0.0.1`).

Docs: [Gnosis node manual](https://docs.gnosischain.com/node/manual) · [gnosischain/reth_gnosis](https://github.com/gnosischain/reth_gnosis)
