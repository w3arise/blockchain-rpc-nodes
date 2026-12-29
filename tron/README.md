# TRON (java-tron)

Mainnet FullNode for RPC (chain ID `728126428`). Chain data: `$HOME/tron-data`.

Hardware (official recommendation): 16+ cores, 32 GB+ RAM, 4 TB SSD. The full snapshot archive alone is about 3.8 TB, so plan for more disk than that. x86_64 only. Needs Docker Compose 2.23.1 or newer.

## Start

```bash
./configure.sh
./restore-snapshot.sh
docker compose up -d
```

Check sync (the block number should rise):

```bash
curl -s -X POST http://127.0.0.1:8961/jsonrpc -H 'Content-Type: application/json' \
  -d '{"jsonrpc":"2.0","id":1,"method":"eth_blockNumber","params":[]}'
```

The default Java heap (`-Xmx12G` in `JAVA_OPTS`) fits a 32 GB host. For RPC nodes with 64 GB RAM or more, set `-Xmx24G`.

## RPC

| API | URL | Use |
| --- | --- | --- |
| JSON-RPC | `http://127.0.0.1:8961/jsonrpc` | Ethereum-style reads and logs. The path is required |
| HTTP API | `http://127.0.0.1:8090/wallet/...` | Native API, sends transactions |
| HTTP API (solidified) | `http://127.0.0.1:8091/walletsolidity/...` | Native API, final data only |
| gRPC (`protocol.Wallet`) | `127.0.0.1:50051` | Native API, sends transactions |
| gRPC (solidified, `protocol.WalletSolidity`) | `127.0.0.1:50061` | Native API, final data only |

TRON is not fully EVM-compatible:

- **No `eth_sendRawTransaction` or `eth_getTransactionCount`.** Send signed transactions with `/wallet/broadcasttransaction`, `/wallet/broadcasthex` or gRPC.
- No WebSocket.
- State reads (`eth_call`, `eth_getBalance`, ...) accept `latest` only.
- `eth_getLogs` covers up to `LOGS_MAX_BLOCK_RANGE` blocks per query (default 5000).

## Snapshot

`./restore-snapshot.sh` restores the newest official RocksDB snapshot. The archive stays in `$HOME/tron-snapshot-tmp` (or `SNAPSHOT_TMPDIR`, which can be on another disk); remove it when you no longer need it.

- **Default:** download, then extract. Resumes after an interruption, but needs space for the archive and the database.
- **`./restore-snapshot.sh --stream`:** extracts while downloading, so it needs no space for the archive. An interruption starts over from zero.
- **`./restore-snapshot.sh /path/to/archive.tgz`:** extracts a finished download without the network, for example when the server no longer has that snapshot.

The server offers plain HTTP only, so the transfer is checked for damage but not for tampering.

**Lite FullNode:** the same source has a small database (about 65 GB compressed) with the current state and the last 65,536 blocks. Receipts and logs start at the snapshot, and JSON-RPC returns error `4444` for missing history. Native history calls answer only for the data that is there. To use it, set `SNAPSHOT_FILE=LiteFullNode_output-directory.tgz` in `.env` before the restore.

Other regions and variants (LevelDB, internal transactions, historical balances): [Data snapshots](https://tronprotocol.github.io/documentation-en/using_javatron/backup_restore/). `DB_ENGINE` must match the snapshot.

## Logs

Logs are in `$HOME/tron-data/logs` (`tron.log`, `db/db.log`, `grpc/grpc.log`). `config/logback.xml` keeps warnings and errors only, for 7 days and up to 2 GB of rotated files per log. To see normal sync progress, change `WARN` to `INFO` there, on the root and on the loggers you need, then run `docker compose restart`.

## State retention

| Database | Blocks | Receipts and logs | State |
| --- | --- | --- | --- |
| FullNode (default) | All | All | Latest only |
| Lite FullNode | Last 65,536 before the snapshot, then all new ones | From the snapshot onwards | Latest only |

There is no archive mode for historical state.

## Upgrade

Copy `TRON_IMAGE` from `env.template` into `.env`, then `docker compose pull && docker compose up -d`. Read the [release notes](https://github.com/tronprotocol/java-tron/releases) first: some releases are mandatory.

## Host ports

Allow inbound P2P (TCP + UDP): `P2P_PORT` (default `18888`). All RPC ports stay localhost-only by default (`RPC_BIND_ADDR=127.0.0.1`).

Docs: [Deploy a node](https://tronprotocol.github.io/documentation-en/using_javatron/installing_javatron/) · [JSON-RPC](https://tronprotocol.github.io/documentation-en/api/json-rpc/) · [HTTP API](https://tronprotocol.github.io/documentation-en/api/http/)
