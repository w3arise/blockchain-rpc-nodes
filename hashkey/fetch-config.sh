#!/usr/bin/env bash
#
# Refresh config/genesis.json and config/rollup.json from the official URLs in .env.
# Safe to rerun. Does not touch the chain datadir.
#
# Usage: ./fetch-config.sh
#
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "${SCRIPT_DIR}"

ENV_FILE="${SCRIPT_DIR}/.env"
if [[ ! -f "${ENV_FILE}" ]]; then
  echo "ERROR: .env not found. Run ./configure.sh first." >&2
  exit 1
fi

env_get() {
  local key="$1"
  local val
  val="$(grep -E "^${key}=" "${ENV_FILE}" | tail -1 | cut -d= -f2- || true)"
  val="${val%\"}"
  val="${val#\"}"
  val="${val%\'}"
  val="${val#\'}"
  printf '%s' "${val}"
}

GENESIS_URL="$(env_get GENESIS_URL)"
ROLLUP_CONFIG_URL="$(env_get ROLLUP_CONFIG_URL)"
if [[ -z "${GENESIS_URL}" || -z "${ROLLUP_CONFIG_URL}" ]]; then
  echo "ERROR: GENESIS_URL and ROLLUP_CONFIG_URL must be set in .env" >&2
  exit 1
fi

if ! command -v python3 >/dev/null 2>&1; then
  echo "ERROR: python3 is required to verify genesis and rollup" >&2
  exit 1
fi

mkdir -p "${SCRIPT_DIR}/config"
TMP_DIR="$(mktemp -d)"
cleanup() {
  rm -rf "${TMP_DIR}"
}
trap cleanup EXIT

download_to() {
  local url="$1"
  local dest="$2"
  echo "Downloading $(basename "${dest}")"
  curl -fL --retry 3 --retry-delay 2 --connect-timeout 30 -o "${dest}" "${url}"
}

download_to "${GENESIS_URL}" "${TMP_DIR}/genesis.json"
download_to "${ROLLUP_CONFIG_URL}" "${TMP_DIR}/rollup.json"

python3 - "${TMP_DIR}/genesis.json" "${TMP_DIR}/rollup.json" <<'PY'
import json
import sys

genesis = json.load(open(sys.argv[1]))
rollup = json.load(open(sys.argv[2]))
config = genesis.get("config") or {}
chain_id = config.get("chainId")
rollup_id = rollup.get("l2_chain_id")
h20_time = config.get("h20Time")
rollup_h20 = rollup.get("h20_time")
if chain_id != rollup_id:
    sys.exit(f"chain id mismatch: genesis {chain_id} rollup {rollup_id}")
if h20_time is None or rollup_h20 is None:
    sys.exit("published genesis/rollup is missing h20Time / h20_time")
if h20_time != rollup_h20:
    sys.exit(f"h20 time mismatch: genesis {h20_time} rollup {rollup_h20}")
print(f"chain id {chain_id}; h20_time {h20_time}")
PY

mv -f "${TMP_DIR}/genesis.json" "${SCRIPT_DIR}/config/genesis.json"
mv -f "${TMP_DIR}/rollup.json" "${SCRIPT_DIR}/config/rollup.json"
chmod a+rX "${SCRIPT_DIR}/config"
echo "Wrote config/genesis.json and config/rollup.json"
