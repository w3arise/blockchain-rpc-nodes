#!/usr/bin/env bash
#
# Download and restore the Viction full-node snapshot (hash-full: all receipts/logs, recent state).
# Does nothing when the datadir already holds a database.
#
# Requires: tar, zstd; aria2c (preferred) or curl
#
# Usage: ./restore-snapshot.sh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "${SCRIPT_DIR}"

ENV_FILE="${SCRIPT_DIR}/.env"
if [[ ! -f "${ENV_FILE}" ]]; then
  echo "ERROR: missing .env — run ./configure.sh first" >&2
  exit 1
fi

set -a
# shellcheck disable=SC1090
source "${ENV_FILE}"
set +a

DATA_DIR="${HOST_DATADIR:-${HOME}/viction-data}"
SNAPSHOT_URL="${SNAPSHOT_URL:?SNAPSHOT_URL must be set in .env}"

# Keep the download off /tmp. Use a path on the same volume as HOST_DATADIR.
TMP_BASE="${SNAPSHOT_TMPDIR:-${HOME}/viction-snapshot-tmp}"
ARCHIVE="${TMP_BASE}/$(basename "${SNAPSHOT_URL}")"
EXTRACT="${TMP_BASE}/extract"

if [[ -d "${DATA_DIR}/tomo/chaindata" ]]; then
  echo "${DATA_DIR} already holds a Viction database; nothing to do."
  echo "To restore again, stop the node and move ${DATA_DIR} away first."
  exit 0
fi

if [[ -d "${DATA_DIR}" && -n "$(ls -A "${DATA_DIR}")" ]]; then
  echo "ERROR: ${DATA_DIR} is not empty; refuse to overwrite" >&2
  exit 1
fi

for tool in tar zstd; do
  command -v "${tool}" >/dev/null 2>&1 || {
    echo "ERROR: '${tool}' is required." >&2
    exit 1
  }
done

download() {
  if command -v aria2c >/dev/null 2>&1; then
    aria2c --max-tries=0 -x 16 -s 16 -k 100M -c \
      --dir="${TMP_BASE}" --out="$(basename "${ARCHIVE}")" "${SNAPSHOT_URL}"
  elif command -v curl >/dev/null 2>&1; then
    echo "aria2c not found; falling back to curl (install aria2 for faster downloads)" >&2
    curl -fL --retry 3 -C - --progress-bar -o "${ARCHIVE}" "${SNAPSHOT_URL}"
  else
    echo "ERROR: neither aria2c nor curl is available." >&2
    exit 1
  fi
}

alert_kept_snapshot() {
  [[ -e "${ARCHIVE}" ]] || return 0
  echo "WARNING: this script never deletes the snapshot archive. Remove it yourself when done:" >&2
  echo "         ${ARCHIVE} ($(du -sh "${ARCHIVE}" | cut -f1))" >&2
}
trap alert_kept_snapshot EXIT

mkdir -p "${TMP_BASE}" "${DATA_DIR}"
if [[ "$(stat -c '%d' "${TMP_BASE}")" != "$(stat -c '%d' "${DATA_DIR}")" ]]; then
  echo "WARNING: ${TMP_BASE} and ${DATA_DIR} are on different filesystems; the final move" >&2
  echo "         copies the database. Set SNAPSHOT_TMPDIR to a path next to HOST_DATADIR." >&2
fi

if [[ -e "${ARCHIVE}" ]]; then
  echo "WARNING: reusing the existing archive (an incomplete download resumes)" >&2
  alert_kept_snapshot
fi

echo "==> Downloading ${SNAPSHOT_URL} (more than 1 TB)"
download

echo "==> Extracting into ${EXTRACT}"
mkdir -p "${EXTRACT}"
tar --zstd -xf "${ARCHIVE}" -C "${EXTRACT}"

if [[ ! -d "${EXTRACT}/tomo/chaindata" ]]; then
  echo "ERROR: no tomo/chaindata in the snapshot. Contents:" >&2
  find "${EXTRACT}" -maxdepth 2 >&2
  exit 1
fi

# A node identity must not be shared between hosts; the client creates a new one.
rm -f "${EXTRACT}/tomo/nodekey" "${EXTRACT}/tomo/transactions.rlp"

echo "==> Moving the database into ${DATA_DIR}"
rmdir "${DATA_DIR}"
mv "${EXTRACT}" "${DATA_DIR}"

echo "==> Snapshot restored into ${DATA_DIR}"
echo "Next: docker compose up -d"
