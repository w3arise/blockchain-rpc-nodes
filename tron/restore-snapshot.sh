#!/usr/bin/env bash
#
# Download and restore the newest official TRON database snapshot.
# Does nothing when the datadir already holds a database.
#
# Default: download the archive (resumable, kept on disk), then extract it.
# --stream: extract while downloading. Needs no space for the archive, but an
#           interrupted run starts over from zero.
#
# <archive>: extract this finished download, without using the network.
#
# Requires: tar, gzip, curl; aria2c (preferred for the staged download)
#
# Usage: ./restore-snapshot.sh [--stream | /path/to/archive.tgz]

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STREAM=false
LOCAL_ARCHIVE=""
case "${1:-}" in
  "") ;;
  --stream) STREAM=true ;;
  -*) echo "Usage: $0 [--stream | /path/to/archive.tgz]" >&2; exit 1 ;;
  *)
    LOCAL_ARCHIVE="$(realpath -m "$1")"
    if [[ ! -f "${LOCAL_ARCHIVE}" || -e "${LOCAL_ARCHIVE}.aria2" ]]; then
      echo "ERROR: ${LOCAL_ARCHIVE} is missing or an unfinished download." >&2
      exit 1
    fi
    ;;
esac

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

DATA_DIR="${HOST_DATADIR:-${HOME}/tron-data}"
SNAPSHOT_URL="${SNAPSHOT_URL:?SNAPSHOT_URL must be set in .env}"
SNAPSHOT_FILE="${SNAPSHOT_FILE:?SNAPSHOT_FILE must be set in .env}"

# Keep the download off /tmp. The archive may sit on another disk: extraction
# happens inside HOST_DATADIR.
TMP_BASE="${SNAPSHOT_TMPDIR:-${HOME}/tron-snapshot-tmp}"
PARTIAL="${DATA_DIR}/restore.partial"

if [[ -d "${DATA_DIR}/database" ]]; then
  echo "${DATA_DIR} already holds a TRON database; nothing to do."
  echo "To restore again, stop the node and move ${DATA_DIR}/database away first."
  exit 0
fi

for tool in tar gzip curl; do
  command -v "${tool}" >/dev/null 2>&1 || {
    echo "ERROR: '${tool}' is required." >&2
    exit 1
  }
done

mkdir -p "${DATA_DIR}"

# Snapshots live in dated folders and old ones are removed. Resume a download
# from its own server and folder, never from another one.
if [[ -n "${LOCAL_ARCHIVE}" ]]; then
  ARCHIVE="${LOCAL_ARCHIVE}"
  SIZE="$(stat -c '%s' "${ARCHIVE}")"
else
  SOURCE="${SNAPSHOT_URL#*://}"
  SOURCE="${SOURCE//[^A-Za-z0-9.]/_}"
  ARCHIVE=""
  if [[ "${STREAM}" == false ]]; then
    mkdir -p "${TMP_BASE}"
    ARCHIVE="$(find "${TMP_BASE}" -maxdepth 1 -name "${SOURCE}-backup*-${SNAPSHOT_FILE}" | sort | tail -n1)"
  fi
  if [[ -n "${ARCHIVE}" ]]; then
    FOLDER="$(basename "${ARCHIVE}")"
    FOLDER="${FOLDER#"${SOURCE}-"}"
    FOLDER="${FOLDER%%-*}"
  else
    INDEX="$(curl -fsSL "${SNAPSHOT_URL}/")" || {
      echo "ERROR: cannot reach ${SNAPSHOT_URL}" >&2
      exit 1
    }
    FOLDER="$(grep -oE 'backup[0-9]{8}' <<<"${INDEX}" | sort -u | tail -n1 || true)"
    if [[ -z "${FOLDER}" ]]; then
      echo "ERROR: no backup folder listed at ${SNAPSHOT_URL}" >&2
      exit 1
    fi
    ARCHIVE="${TMP_BASE}/${SOURCE}-${FOLDER}-${SNAPSHOT_FILE}"
  fi
  URL="${SNAPSHOT_URL}/${FOLDER}/${SNAPSHOT_FILE}"

  HEADERS="$(curl -fsSIL "${URL}")" || {
    # 22 = the server answered with an HTTP error; anything else is the network.
    if (($? != 22)); then
      echo "ERROR: cannot reach ${SNAPSHOT_URL}. Try again later; a partial download is kept." >&2
      exit 1
    fi
    echo "ERROR: ${URL} is not available." >&2
    if [[ -e "${ARCHIVE}" ]]; then
      echo "       The server may have removed this snapshot. If the download had finished, run:" >&2
      echo "         ./restore-snapshot.sh \"${ARCHIVE}\"" >&2
      echo "       If it had not, remove that file to start with the newest snapshot." >&2
    fi
    exit 1
  }
  SIZE="$(tr -d '\r' <<<"${HEADERS}" | awk 'tolower($1) == "content-length:" {n = $2} END {print n}')"
  if [[ ! "${SIZE}" =~ ^[0-9]+$ ]]; then
    echo "ERROR: ${URL} reports no size." >&2
    exit 1
  fi
fi

free_bytes() { df --output=avail -B1 "$1" | tail -n1 | tr -d ' '; }
gib() { echo "$(($1 / 1024 ** 3)) GiB"; }

# The extracted database is at least as large as the archive.
check_space() {
  local need="${SIZE}" have remaining=0
  if [[ "${STREAM}" == false && -z "${LOCAL_ARCHIVE}" ]]; then
    remaining="${SIZE}"
    if [[ -e "${ARCHIVE}" ]]; then
      remaining=$((SIZE - $(du -B1 "${ARCHIVE}" | cut -f1)))
      ((remaining > 0)) || remaining=0
    fi
    if [[ "$(stat -c '%d' "${TMP_BASE}")" == "$(stat -c '%d' "${DATA_DIR}")" ]]; then
      need=$((need + remaining))
    elif (($(free_bytes "${TMP_BASE}") < remaining)); then
      echo "ERROR: ${TMP_BASE} needs $(gib "${remaining}") free for the archive." >&2
      exit 1
    fi
  fi
  have="$(free_bytes "${DATA_DIR}")"
  if ((have < need)); then
    echo "ERROR: ${DATA_DIR} has $(gib "${have}") free, needs more than $(gib "${need}")." >&2
    if [[ "${STREAM}" == false ]]; then
      echo "       Put the archive on another disk (SNAPSHOT_TMPDIR) or use --stream." >&2
    fi
    exit 1
  fi
}

alert_kept_snapshot() {
  [[ -e "${ARCHIVE}" ]] || return 0
  echo "WARNING: this script never deletes the snapshot archive. Remove it yourself when done:" >&2
  echo "         ${ARCHIVE} ($(du -sh "${ARCHIVE}" | cut -f1))" >&2
}
trap alert_kept_snapshot EXIT

download() {
  if command -v aria2c >/dev/null 2>&1; then
    # The official servers answer 404 above 3 connections per client.
    aria2c --max-tries=0 --file-allocation=none -x 2 -s 2 -k 100M -c \
      --dir="${TMP_BASE}" --out="$(basename "${ARCHIVE}")" "${URL}"
  elif [[ "$(stat -c '%s' "${ARCHIVE}" 2>/dev/null || echo 0)" != "${SIZE}" ]]; then
    echo "aria2c not found; falling back to curl (install aria2 for faster downloads)" >&2
    curl -fL --retry 10 -C - --progress-bar -o "${ARCHIVE}" "${URL}"
  fi
}

# Left over from an interrupted extraction, which cannot be resumed.
if [[ -d "${PARTIAL}" ]]; then
  echo "==> Removing the incomplete extraction ${PARTIAL}"
  rm -rf "${PARTIAL}"
fi

if [[ -z "${LOCAL_ARCHIVE}" && -e "${ARCHIVE}" ]]; then
  echo "WARNING: reusing the existing archive (an incomplete download resumes)" >&2
  alert_kept_snapshot
fi
check_space

# gzip checks the archive's CRC while extracting, so damage stops the restore.
if [[ "${STREAM}" == true ]]; then
  echo "==> Streaming ${URL} ($(gib "${SIZE}")) into ${PARTIAL}"
  mkdir -p "${PARTIAL}"
  curl -fSL --progress-bar "${URL}" | tar -xzf - -C "${PARTIAL}"
else
  if [[ -z "${LOCAL_ARCHIVE}" ]]; then
    echo "==> Downloading ${URL} ($(gib "${SIZE}"))"
    download
  fi
  echo "==> Extracting into ${PARTIAL}"
  mkdir -p "${PARTIAL}"
  tar -xzf "${ARCHIVE}" -C "${PARTIAL}"
fi

if [[ ! -d "${PARTIAL}/output-directory/database" ]]; then
  echo "ERROR: no output-directory/database in the snapshot. Contents:" >&2
  find "${PARTIAL}" -maxdepth 2 >&2
  exit 1
fi

# Same filesystem, so this is one atomic rename.
if [[ -e "${DATA_DIR}/database" ]]; then
  echo "ERROR: ${DATA_DIR}/database appeared during the restore. Was the node started?" >&2
  echo "       Stop it and move that folder away. The snapshot is extracted in" >&2
  echo "       ${PARTIAL}/output-directory/database: move it to ${DATA_DIR}/database." >&2
  echo "       If its checkpoint folder is not empty, set CHECKPOINT_VERSION=2 in .env." >&2
  echo "       Do not rerun this script: it would delete the extraction and start over." >&2
  exit 1
fi
mv -T "${PARTIAL}/output-directory/database" "${DATA_DIR}/database"
rm -rf "${PARTIAL}"

echo "==> Snapshot restored into ${DATA_DIR}"
if [[ -n "$(find "${DATA_DIR}/database/checkpoint" -mindepth 1 -maxdepth 1 2>/dev/null | head -n1)" ]]; then
  echo "IMPORTANT: this snapshot has checkpoint data. Set CHECKPOINT_VERSION=2 in .env before starting."
fi
echo "Next: docker compose up -d"
