#!/usr/bin/env bash
#
# Configure HashKey Chain: create .env from env.template and set EXT_IP.
# Rerun on a live node is safe: it does not download chain data.
#
# Usage: ./configure.sh
#
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "${SCRIPT_DIR}"

ENV_FILE="${SCRIPT_DIR}/.env"
ENV_TEMPLATE="${SCRIPT_DIR}/env.template"
OLD_GETH_DATADIR="${HOME}/hashkey-op-geth-data"
OLD_NODE_IMAGE="public.ecr.aws/x7e7q5l8/op-node:v1.16.5"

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
  val="${val%\'}"
  val="${val#\'}"
  printf '%s' "${val}"
}

env_get() {
  local key="$1"
  local default="$2"
  if [[ -f "${ENV_FILE}" ]] && grep -qE "^${key}=" "${ENV_FILE}"; then
    local val
    val="$(grep -E "^${key}=" "${ENV_FILE}" | tail -1 | cut -d= -f2-)"
    val="$(strip_quotes "${val}")"
    val="${val/\$HOME/$HOME}"
    printf '%s' "${val}"
    return
  fi
  printf '%s' "${default}"
}

template_value() {
  local key="$1"
  grep -E "^${key}=" "${ENV_TEMPLATE}" | tail -1 | cut -d= -f2-
}

ensure_key() {
  local key="$1"
  if grep -qE "^${key}=" "${ENV_FILE}"; then
    return
  fi
  local val
  val="$(template_value "${key}")"
  if [[ -z "${val}" ]]; then
    echo "ERROR: ${key} missing from env.template" >&2
    exit 1
  fi
  printf '%s=%s\n' "${key}" "${val}" >> "${ENV_FILE}"
  echo "added ${key} to .env"
}

drop_key() {
  local key="$1"
  if grep -qE "^${key}=" "${ENV_FILE}"; then
    sed_inplace "/^${key}=/d" "${ENV_FILE}"
    echo "removed ${key} from .env"
  fi
}

if [[ ! -f "${ENV_TEMPLATE}" ]]; then
  echo "ERROR: missing ${ENV_TEMPLATE}" >&2
  exit 1
fi

if [[ ! -f "${ENV_FILE}" ]]; then
  cp "${ENV_TEMPLATE}" "${ENV_FILE}"
  echo "created .env from env.template"
fi

# An existing op-geth .env is missing the reth keys. Fill those in; do not
# overwrite a value the operator already set, except the known retired pins.
ensure_key OP_RETH_IMAGE
ensure_key RETH_MODE
ensure_key OP_RETH_TRUSTED_PEERS
ensure_key GENESIS_URL
ensure_key ROLLUP_CONFIG_URL
ensure_key HTTP_API
ensure_key WS_API

if ! grep -qE '^OP_NODE_P2P_PORT=' "${ENV_FILE}"; then
  if grep -qE '^HOST_OP_NODE_P2P_PORT=' "${ENV_FILE}"; then
    old_port="$(grep -E '^HOST_OP_NODE_P2P_PORT=' "${ENV_FILE}" | tail -1 | cut -d= -f2-)"
    printf 'OP_NODE_P2P_PORT=%s\n' "${old_port}" >> "${ENV_FILE}"
    echo "set OP_NODE_P2P_PORT from HOST_OP_NODE_P2P_PORT"
  else
    ensure_key OP_NODE_P2P_PORT
  fi
fi
drop_key HOST_OP_NODE_P2P_PORT
drop_key OP_NODE_P2P_LISTEN_TCP
drop_key OP_NODE_P2P_LISTEN_UDP
drop_key OP_GETH_IMAGE
drop_key GETH_SYNC_MODE
drop_key GC_MODE
drop_key OP_GETH_OVERRIDE_HOLOCENE
drop_key OP_GETH_OVERRIDE_ISTHMUS
drop_key OP_GETH_OVERRIDE_JOVIAN

CURRENT_NODE_IMAGE="$(strip_quotes "$(grep -E '^OP_NODE_IMAGE=' "${ENV_FILE}" | tail -1 | cut -d= -f2- || true)")"
if [[ "${CURRENT_NODE_IMAGE}" == "${OLD_NODE_IMAGE}" ]]; then
  sed_inplace "s|^OP_NODE_IMAGE=.*|OP_NODE_IMAGE=$(template_value OP_NODE_IMAGE)|" "${ENV_FILE}"
  echo "set OP_NODE_IMAGE to the h20-derivation pin"
elif [[ -z "${CURRENT_NODE_IMAGE}" ]]; then
  ensure_key OP_NODE_IMAGE
fi

CURRENT_KIND="$(strip_quotes "$(grep -E '^OP_NODE_L2_ENGINE_KIND=' "${ENV_FILE}" | tail -1 | cut -d= -f2- || true)")"
if [[ "${CURRENT_KIND}" == "geth" ]]; then
  sed_inplace 's|^OP_NODE_L2_ENGINE_KIND=.*|OP_NODE_L2_ENGINE_KIND=reth|' "${ENV_FILE}"
  echo "set OP_NODE_L2_ENGINE_KIND=reth"
fi

if grep -q 'hashkey-op-geth' "${ENV_FILE}"; then
  sed_inplace 's|hashkey-op-geth|hashkey-op-reth|g' "${ENV_FILE}"
  echo "pointed engine RPC at hashkey-op-reth"
fi

CURRENT_DATADIR="$(env_get HOST_DATADIR "${OLD_GETH_DATADIR}")"
if [[ "${CURRENT_DATADIR}" == "${OLD_GETH_DATADIR}" ]]; then
  sed_inplace 's|^HOST_DATADIR=.*|HOST_DATADIR=$HOME/hashkey-op-reth-data|' "${ENV_FILE}"
  echo "set HOST_DATADIR=\$HOME/hashkey-op-reth-data (op-geth datadir is not compatible)"
  CURRENT_DATADIR="${HOME}/hashkey-op-reth-data"
fi

PUBLIC_IP="$(curl -4 -sf ip.me | tr -d '[:space:]')"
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

CURRENT_ADVERTISE_IP="$(strip_quotes "$(grep -E '^OP_NODE_P2P_ADVERTISE_IP=' "${ENV_FILE}" | cut -d= -f2- || true)")"
if [[ "${CURRENT_ADVERTISE_IP}" != "${PUBLIC_IP}" ]]; then
  sed_inplace "s|^OP_NODE_P2P_ADVERTISE_IP=.*|OP_NODE_P2P_ADVERTISE_IP=${PUBLIC_IP}|" "${ENV_FILE}"
  echo "set OP_NODE_P2P_ADVERTISE_IP=${PUBLIC_IP} in .env"
fi

HOST_DATADIR="$(env_get HOST_DATADIR "${HOME}/hashkey-op-reth-data")"
HOST_OP_NODE_DATADIR="$(env_get HOST_OP_NODE_DATADIR "${HOME}/hashkey-op-node-data")"
if [[ -d "${HOST_DATADIR}/geth" ]]; then
  echo "ERROR: ${HOST_DATADIR}/geth is an op-geth datadir. op-reth cannot open it." >&2
  echo "Point HOST_DATADIR at a new directory (default \$HOME/hashkey-op-reth-data)." >&2
  exit 1
fi

mkdir -p "${HOST_DATADIR}" "${HOST_OP_NODE_DATADIR}"
chmod -R a+rX "${SCRIPT_DIR}/config"

echo ""
echo "Next:"
echo "  # set OP_NODE_L1_ETH_RPC and OP_NODE_L1_BEACON in .env"
echo "  ./create-jwt.sh"
echo "  ./fetch-config.sh    # refresh genesis and rollup when upstream publishes them"
echo "  # or restore an op-reth archive snapshot into ${HOST_DATADIR} (see README)"
echo "  docker compose up -d"
