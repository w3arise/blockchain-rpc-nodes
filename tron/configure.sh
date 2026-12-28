#!/usr/bin/env bash
#
# Configure TRON deployment: create .env from env.template and set public IP.
#
# Usage: ./configure.sh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "${SCRIPT_DIR}"

ENV_FILE="${SCRIPT_DIR}/.env"
ENV_TEMPLATE="${SCRIPT_DIR}/env.template"

sed_inplace() {
  local expr="$1"
  local file="$2"
  local tmp
  tmp="$(mktemp)"
  sed -e "$expr" "$file" > "${tmp}"
  mv "${tmp}" "${file}"
}

strip_quotes() {
  local val="$1"
  val="${val%\"}"
  val="${val#\"}"
  printf '%s' "${val}"
}

env_get() {
  local key="$1"
  local default="$2"
  if [[ -f "${ENV_FILE}" ]] && grep -qE "^${key}=" "${ENV_FILE}"; then
    local val
    val="$(grep -E "^${key}=" "${ENV_FILE}" | cut -d= -f2-)"
    val="$(strip_quotes "${val}")"
    val="${val/\$HOME/$HOME}"
    printf '%s' "${val}"
    return
  fi
  printf '%s' "${default}"
}

if [[ ! -f "${ENV_TEMPLATE}" ]]; then
  echo "ERROR: missing ${ENV_TEMPLATE}" >&2
  exit 1
fi

if [[ ! -f "${ENV_FILE}" ]]; then
  cp "${ENV_TEMPLATE}" "${ENV_FILE}"
  echo "created .env from env.template"
fi

PUBLIC_IP="$(curl -4 -sf ip.me | tr -d '[:space:]' || true)"
if [[ -z "${PUBLIC_IP}" ]]; then
  echo "ERROR: failed to fetch public IP from ip.me" >&2
  exit 1
fi

CURRENT_EXT_IP="$(strip_quotes "$(grep -E '^EXT_IP=' "${ENV_FILE}" | cut -d= -f2- || true)")"
if [[ "${CURRENT_EXT_IP}" != "${PUBLIC_IP}" ]]; then
  sed_inplace "s|^EXT_IP=.*|EXT_IP=${PUBLIC_IP}|" "${ENV_FILE}"
  echo "set EXT_IP=${PUBLIC_IP} in .env"
else
  echo "EXT_IP already set to ${PUBLIC_IP}"
fi

HOST_DATADIR="$(env_get HOST_DATADIR "${HOME}/tron-data")"
mkdir -p "${HOST_DATADIR}/logs"

echo ""
echo "Next:"
echo "  ./restore-snapshot.sh     # preferred; skip it to sync from genesis (very slow)"
echo "  docker compose up -d"
