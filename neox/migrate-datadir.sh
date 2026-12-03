#!/usr/bin/env bash
#
# Offline Neo X datadir migration for releases that require pebble-upgrade +
# genesis re-init without wiping chain data (e.g. v0.6.x → v0.7.0).
#
# Stop the node first. Do not use ./init-database.sh for this path — it offers
# to wipe an existing geth database.
#
# Usage:
#   ./migrate-datadir.sh            # mainnet (default)
#   ./migrate-datadir.sh testnet    # testnet T4
#
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "${SCRIPT_DIR}"

NETWORK="${1:-mainnet}"
case "${NETWORK}" in
  mainnet)
    GENESIS_FILE="${SCRIPT_DIR}/config/genesis_mainnet.json"
    EXPECTED_CHAIN_ID="47763"
    ;;
  testnet)
    GENESIS_FILE="${SCRIPT_DIR}/config/genesis_testnet.json"
    EXPECTED_CHAIN_ID="12227332"
    ;;
  *)
    echo "ERROR: unknown network: ${NETWORK} (use mainnet|testnet)" >&2
    exit 1
    ;;
esac

ENV_FILE="${SCRIPT_DIR}/.env"
if [[ -f "${ENV_FILE}" ]]; then
  # shellcheck disable=SC1090
  set -a
  # shellcheck source=/dev/null
  source "${ENV_FILE}"
  set +a
fi

DATA_DIR="${HOST_DATADIR:-${HOME}/neox-data}"

if [[ ! -f "${GENESIS_FILE}" ]]; then
  echo "ERROR: missing ${GENESIS_FILE}" >&2
  exit 1
fi

if [[ ! -d "${DATA_DIR}/geth" ]]; then
  echo "ERROR: no existing geth database under ${DATA_DIR}" >&2
  echo "       For a fresh datadir use ./init-database.sh instead." >&2
  exit 1
fi

if command -v jq >/dev/null 2>&1; then
  CID="$(jq -r '.config.chainId // .chainId' "${GENESIS_FILE}" 2>/dev/null || echo "")"
  if [[ -n "${CID}" && "${CID}" != "${EXPECTED_CHAIN_ID}" ]]; then
    echo "ERROR: genesis chainId ${CID} != expected ${EXPECTED_CHAIN_ID}" >&2
    exit 1
  fi
fi

command -v docker >/dev/null 2>&1 || {
  echo "ERROR: 'docker' is required." >&2
  exit 1
}

echo "==> Building Neo X image (GETH_VERSION=${GETH_VERSION:-unset})"
docker compose build neox-node

echo "==> Offline PebbleDB upgrade on ${DATA_DIR}"
docker compose run --rm \
  --entrypoint geth \
  -v "${DATA_DIR}:/data" \
  neox-node db pebble-upgrade --datadir /data

echo "==> Re-init genesis (keeping existing DB) from ${GENESIS_FILE}"
docker compose run --rm \
  --entrypoint geth \
  -v "${DATA_DIR}:/data" \
  -v "${GENESIS_FILE}:/config/genesis.json:ro" \
  neox-node init --datadir /data /config/genesis.json

echo ""
echo "==> Migration complete"
echo "    datadir: ${DATA_DIR}"
echo "Next: docker compose up -d"
