#!/usr/bin/env bash
#
# Download and restore the Viction full-node snapshot (hash-full: all receipts/logs, recent state).
# Does nothing when the datadir already holds a database.
#
# Requires: tar, zstd, curl; aria2c (preferred for the download)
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

if [[ -d "${DATA_DIR}/tomo/chaindata" ]]; then
  echo "${DATA_DIR} already holds a Viction database; nothing to do."
  echo "To restore again, stop the node and move ${DATA_DIR} away first."
  exit 0
fi

mkdir -p "${TMP_BASE}" "${DATA_DIR}"
if [[ -n "$(find "${DATA_DIR}" -mindepth 1 -maxdepth 1 ! -name lost+found)" ]]; then
  echo "ERROR: ${DATA_DIR} is not empty and holds no complete database." >&2
  echo "       If an earlier restore was interrupted, empty it and run this again." >&2
  exit 1
fi

for tool in tar zstd curl; do
  command -v "${tool}" >/dev/null 2>&1 || {
    echo "ERROR: '${tool}' is required." >&2
    exit 1
  }
done

# SNAPSHOT_URL redirects to a dated file and moves on with each new snapshot.
# Resolve it first, so a resumed download never mixes two snapshots.
RESOLVED_URL="$(curl -fsSIL -o /dev/null -w '%{url_effective}' "${SNAPSHOT_URL}")" || {
  echo "ERROR: cannot reach ${SNAPSHOT_URL}" >&2
  exit 1
}
ARCHIVE="${TMP_BASE}/$(basename "${RESOLVED_URL%%\?*}")"
EXTRACT="${ARCHIVE}.extract"

download() {
  if command -v aria2c >/dev/null 2>&1; then
    aria2c --max-tries=0 -x 16 -s 16 -k 100M -c \
      --dir="${TMP_BASE}" --out="$(basename "${ARCHIVE}")" "${RESOLVED_URL}"
  else
    echo "aria2c not found; falling back to curl (install aria2 for faster downloads)" >&2
    curl -fL --retry 3 -C - --progress-bar -o "${ARCHIVE}" "${RESOLVED_URL}"
  fi
}

alert_kept_snapshot() {
  [[ -e "${ARCHIVE}" ]] || return 0
  echo "WARNING: this script never deletes the snapshot archive. Remove it yourself when done:" >&2
  echo "         ${ARCHIVE} ($(du -sh "${ARCHIVE}" | cut -f1))" >&2
}
trap alert_kept_snapshot EXIT

if [[ "$(stat -c '%d' "${TMP_BASE}")" != "$(stat -c '%d' "${DATA_DIR}")" ]]; then
  echo "WARNING: ${TMP_BASE} and ${DATA_DIR} are on different filesystems; the final move" >&2
  echo "         copies the database. Set SNAPSHOT_TMPDIR to a path next to HOST_DATADIR." >&2
fi

if [[ -e "${ARCHIVE}" ]]; then
  echo "WARNING: reusing the existing archive (an incomplete download resumes)" >&2
  alert_kept_snapshot
fi

echo "==> Downloading ${RESOLVED_URL} (about 1.6 TB)"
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
# tomo goes last and under a temporary name, so an interrupted move is never
# taken for a complete database.
find "${EXTRACT}" -mindepth 1 -maxdepth 1 ! -name tomo -exec mv -t "${DATA_DIR}" {} +
mv "${EXTRACT}/tomo" "${DATA_DIR}/tomo.partial"
mv "${DATA_DIR}/tomo.partial" "${DATA_DIR}/tomo"
rmdir "${EXTRACT}"

echo "==> Snapshot restored into ${DATA_DIR}"
echo "Next: docker compose up -d"
