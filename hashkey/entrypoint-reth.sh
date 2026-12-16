#!/bin/sh
# op-reth start. RETH_MODE=archive keeps receipts and logs; full passes --full.
set -eu

if [ ! -f /config/genesis.json ]; then
  echo "error: /config/genesis.json missing. Run ./fetch-config.sh on the host first." >&2
  exit 1
fi

MODE="${RETH_MODE:-archive}"
case "$MODE" in
  archive | full) ;;
  *)
    echo "error: RETH_MODE must be archive or full, got: $MODE" >&2
    exit 1
    ;;
esac

if [ -z "${SEQUENCER_HTTP:-}" ] || [ -z "${EXT_IP:-}" ] || [ -z "${P2P_PORT:-}" ]; then
  echo "error: SEQUENCER_HTTP, EXT_IP, and P2P_PORT are required" >&2
  exit 1
fi

set -- \
  node \
  --chain=/config/genesis.json \
  --datadir=/data \
  --http \
  --http.addr=0.0.0.0 \
  --http.port=8545 \
  --http.api="${HTTP_API:-web3,eth,net,txpool}" \
  --http.corsdomain='*' \
  --ws \
  --ws.addr=0.0.0.0 \
  --ws.port=8546 \
  --ws.api="${WS_API:-web3,eth,net,txpool}" \
  --ws.origins='*' \
  --authrpc.addr=0.0.0.0 \
  --authrpc.port=8551 \
  --authrpc.jwtsecret=/config/jwt.hex \
  --rpc.gascap="${GAS_CAP:-600000000}" \
  --rollup.disable-tx-pool-gossip \
  --rollup.sequencer-http="${SEQUENCER_HTTP}" \
  --nat="extip:${EXT_IP}" \
  --port="${P2P_PORT}" \
  --discovery.addr=0.0.0.0 \
  --discovery.port="${P2P_PORT}" \
  --discovery.v5.port="${P2P_PORT}" \
  --metrics=127.0.0.1:9001

if [ "$MODE" = "full" ]; then
  echo "RETH_MODE=full (pruned receipts and logs)"
  set -- "$@" --full
else
  echo "RETH_MODE=archive"
fi

if [ -n "${OP_RETH_TRUSTED_PEERS:-}" ]; then
  set -- "$@" "--trusted-peers=${OP_RETH_TRUSTED_PEERS}"
fi

exec /usr/local/bin/op-reth "$@"
