#!/usr/bin/env bash
#
# Apply a merged tag-only pin on a live host: pull (or build) the new image(s)
# with the allowlisted var(s) from env.template, then write them into the
# existing .env and compose up. A failed pull leaves .env unchanged.
#
# Usage:
#   ./scripts/apply-tag-only.sh aptos
#   ./scripts/apply-tag-only.sh arbitrum
#   ./scripts/apply-tag-only.sh katana          # apply_group: both op-reth + op-node
#   ./scripts/apply-tag-only.sh katana-op-reth  # one pin only
#
# Does not rewrite other .env keys (L1 URLs, passwords). First-start still
# uses <chain>/configure.sh. Does not run configure.sh.
#
# Exit 3: refused because the compose project name also has containers from
# another directory. Other failures exit 1.
#
# Optional:
#   SKIP_PULL=1       do not git pull --ff-only
#   SKIP_COMPOSE=1    write .env only (no pull, no up)
#   HEALTH_TIMEOUT=180
#
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
YAML_PY="${SCRIPT_DIR}/lib/auto-upgrade-yaml.py"
YAML_FILE="${SCRIPT_DIR}/config/auto-upgrade.yaml"
# shellcheck source=SCRIPTDIR/lib/compose-project.sh
source "${SCRIPT_DIR}/lib/compose-project.sh"

CHAIN_ID="${1:-}"
if [[ -z "${CHAIN_ID}" || -n "${2:-}" ]]; then
  echo "Usage: $0 <chain-id|apply-group>" >&2
  echo "Allowlist:" >&2
  python3 "${YAML_PY}" --file "${YAML_FILE}" list-apply >&2
  exit 2
fi

SKIP_PULL="${SKIP_PULL:-0}"
SKIP_COMPOSE="${SKIP_COMPOSE:-0}"
HEALTH_TIMEOUT="${HEALTH_TIMEOUT:-180}"
HEALTH_MAX_AGE="${HEALTH_MAX_AGE:-10}"

cd "${REPO_ROOT}"

if ! command -v python3 >/dev/null 2>&1; then
  echo "ERROR: required command not found: python3" >&2
  exit 1
fi
if ! command -v git >/dev/null 2>&1; then
  echo "ERROR: required command not found: git" >&2
  exit 1
fi

mapfile -t TARGET_IDS < <(python3 "${YAML_PY}" --file "${YAML_FILE}" apply-ids "${CHAIN_ID}")
if [[ ${#TARGET_IDS[@]} -eq 0 ]]; then
  echo "ERROR: unknown chain id or apply_group: ${CHAIN_ID}" >&2
  exit 1
fi

# shellcheck disable=SC1090
eval "$(python3 "${YAML_PY}" --file "${YAML_FILE}" export "${TARGET_IDS[0]}")"

COMPOSE_DIR="${REPO_ROOT}/${AUTO_COMPOSE_DIR}"
ENV_TEMPLATE="${REPO_ROOT}/${AUTO_ENV_FILE}"
ENV_FILE="${COMPOSE_DIR}/.env"
# Same for every pin of an apply_group (the YAML parser enforces it).
COMPOSE_FILE_NAME="${AUTO_COMPOSE_FILE}"

if [[ ! -d "${COMPOSE_DIR}" ]]; then
  echo "ERROR: missing compose dir ${COMPOSE_DIR}" >&2
  exit 1
fi
if [[ ! -f "${COMPOSE_DIR}/${COMPOSE_FILE_NAME}" ]]; then
  echo "ERROR: missing compose file ${COMPOSE_DIR}/${COMPOSE_FILE_NAME}" >&2
  exit 1
fi
if [[ ! -f "${ENV_TEMPLATE}" ]]; then
  echo "ERROR: missing ${ENV_TEMPLATE}" >&2
  exit 1
fi
if [[ ! -f "${ENV_FILE}" ]]; then
  echo "ERROR: ${ENV_FILE} does not exist — copy env.template to .env first" >&2
  exit 1
fi

dirty="$(git status --porcelain -- "${AUTO_COMPOSE_DIR}" | grep -vE '^\?\?' || true)"
if [[ -n "${dirty}" ]]; then
  echo "ERROR: ${AUTO_COMPOSE_DIR}/ has local tracked changes; commit or stash before apply" >&2
  echo "${dirty}" >&2
  exit 1
fi

if [[ "${SKIP_COMPOSE}" != "1" ]]; then
  for cmd in docker curl timeout; do
    if ! command -v "${cmd}" >/dev/null 2>&1; then
      echo "ERROR: required command not found: ${cmd}" >&2
      exit 1
    fi
  done

  # compose up acts on every container of the project name, wherever it was
  # started. Refuse when another directory (e.g. another user's checkout of
  # the same chain) owns containers under that name. Check before .env changes.
  compose_path="$(cd "${COMPOSE_DIR}" && pwd -P)"
  project="$(compose_project_name "${COMPOSE_DIR}" "${COMPOSE_FILE_NAME}")"
  other_dirs="$(docker ps -a \
    --filter "label=com.docker.compose.project=${project}" \
    --format '{{.Label "com.docker.compose.project.working_dir"}}' \
    | sort -u | grep -vxF -- "${compose_path}" | grep -v '^$' || true)"
  if [[ -n "${other_dirs}" ]]; then
    echo "ERROR: compose project '${project}' has containers from another directory:" >&2
    while IFS= read -r dir; do echo "  ${dir}"; done <<<"${other_dirs}" >&2
    echo "Applying here would recreate them. Set a distinct COMPOSE_PROJECT_NAME in .env or apply from that checkout." >&2
    exit 3
  fi
fi

if [[ "${SKIP_PULL}" != "1" ]]; then
  git pull --ff-only
fi

read_env_value() {
  local file="$1"
  local name="$2"
  local value
  value="$(read_env_value_optional "${file}" "${name}")"
  if [[ -z "${value}" ]]; then
    echo "ERROR: ${name} not set in ${file}" >&2
    return 1
  fi
  printf '%s' "${value}"
}

read_env_value_optional() {
  local file="$1"
  local name="$2"
  grep -E "^${name}=" "${file}" | tail -n1 | cut -d= -f2- || true
}

sync_pin() {
  local file="$1"
  local name="$2"
  local value="$3"
  # Same dir as .env, so the mv below is an atomic rename. The EXIT trap
  # removes the temp copy (it holds .env secrets) if we fail or are killed.
  SYNC_TMP="$(mktemp "${file}.XXXXXX")"
  if ! awk -v name="${name}" -v value="${value}" '
    BEGIN { done = 0 }
    $0 ~ "^" name "=" { print name "=" value; done = 1; next }
    { print }
    END { if (!done) print name "=" value }
  ' "${file}" > "${SYNC_TMP}" || ! mv "${SYNC_TMP}" "${file}"; then
    echo "ERROR: could not write ${name} to ${file}" >&2
    exit 1
  fi
  SYNC_TMP=""
}
SYNC_TMP=""
trap 'if [[ -n "${SYNC_TMP}" ]]; then rm -f -- "${SYNC_TMP}"; fi' EXIT

HEALTH_MODE=""
HEALTH_BIND_VAR=""
HEALTH_PORT_VAR=""
HEALTH_PATH=""
HEALTH_LOG=""
HEALTH_MAX_AGE_PIN=""

COMPOSE_BUILD=0
PIN_VARS=()
PIN_VALUES=()
for pin_id in "${TARGET_IDS[@]}"; do
  unset AUTO_IMAGE_TAG_FROM AUTO_CHAIN_LINKS AUTO_EXCLUDE \
    AUTO_HEALTH_PATH AUTO_HEALTH_PORT_VAR AUTO_HEALTH_BIND_VAR \
    AUTO_HEALTH_MODE AUTO_HEALTH_LOG AUTO_HEALTH_MAX_AGE \
    AUTO_STRIP_GIT_PREFIX AUTO_APPLY_GROUP AUTO_IMAGE_TAG_SUFFIX \
    AUTO_COMPOSE_BUILD AUTO_COMPOSE_FILE
  # shellcheck disable=SC1090
  eval "$(python3 "${YAML_PY}" --file "${YAML_FILE}" export "${pin_id}")"
  if [[ "${AUTO_COMPOSE_BUILD:-}" == "true" ]]; then
    COMPOSE_BUILD=1
  fi

  NEW_PIN="$(read_env_value "${ENV_TEMPLATE}" "${AUTO_VAR}")"
  OLD_PIN="$(grep -E "^${AUTO_VAR}=" "${ENV_FILE}" | tail -n1 | cut -d= -f2- || true)"
  PIN_VARS+=("${AUTO_VAR}")
  PIN_VALUES+=("${NEW_PIN}")

  echo "${pin_id}: ${AUTO_VAR}"
  echo "  was: ${OLD_PIN:-<unset>}"
  echo "  new: ${NEW_PIN}"

  if [[ -n "${AUTO_HEALTH_MODE:-}${AUTO_HEALTH_PATH:-}" && -z "${HEALTH_MODE}${HEALTH_PATH}" ]]; then
    HEALTH_MODE="${AUTO_HEALTH_MODE:-http_get}"
    HEALTH_PORT_VAR="${AUTO_HEALTH_PORT_VAR:-}"
    HEALTH_BIND_VAR="${AUTO_HEALTH_BIND_VAR:-RPC_BIND_ADDR}"
    HEALTH_PATH="${AUTO_HEALTH_PATH:-}"
    HEALTH_LOG="${AUTO_HEALTH_LOG:-}"
    HEALTH_MAX_AGE_PIN="${AUTO_HEALTH_MAX_AGE:-}"
  fi
done

# Writes every new pin into .env (one atomic mv per var).
write_pins() {
  local i
  for i in "${!PIN_VARS[@]}"; do
    sync_pin "${ENV_FILE}" "${PIN_VARS[i]}" "${PIN_VALUES[i]}"
  done
}

if [[ "${SKIP_COMPOSE}" == "1" ]]; then
  write_pins
  echo "SKIP_COMPOSE=1 — .env updated, not running docker compose"
  exit 0
fi

# Pull (or build) the new image(s) before .env changes. The new pins go in
# through the environment, which compose interpolation prefers over .env, so a
# tag that cannot be pulled leaves .env and the running containers untouched.
fetch_step=pull
if [[ "${COMPOSE_BUILD}" -eq 1 ]]; then
  fetch_step=build
fi
if ! (
  for i in "${!PIN_VARS[@]}"; do
    export "${PIN_VARS[i]}=${PIN_VALUES[i]}"
  done
  compose_cmd "${COMPOSE_DIR}" "${COMPOSE_FILE_NAME}" "${fetch_step}"
); then
  echo "ERROR: docker compose ${fetch_step} failed for ${CHAIN_ID}:" >&2
  for i in "${!PIN_VARS[@]}"; do
    echo "  ${PIN_VARS[i]}=${PIN_VALUES[i]}" >&2
  done
  echo ".env and running containers left unchanged (is the tag published?)" >&2
  exit 1
fi

write_pins
echo ".env updated"
compose_cmd "${COMPOSE_DIR}" "${COMPOSE_FILE_NAME}" up -d

# docker_log: no RPC. Healthy when a container of this compose file, started
# by this apply, has logged health_log (Nitro relay: "Feed connected").
if [[ "${HEALTH_MODE}" == "docker_log" ]]; then
  if [[ -z "${HEALTH_LOG}" ]]; then
    echo "ERROR: ${CHAIN_ID} health_mode docker_log needs health_log" >&2
    exit 1
  fi
  compose_path="$(cd "${COMPOSE_DIR}" && pwd -P)"
  echo "Waiting for log line '${HEALTH_LOG}' from ${CHAIN_ID} (timeout ${HEALTH_TIMEOUT}s)"
  deadline=$((SECONDS + HEALTH_TIMEOUT))
  while (( SECONDS < deadline )); do
    local_found=0
    while IFS= read -r cid; do
      [[ -n "${cid}" ]] || continue
      started="$(docker inspect -f '{{.State.StartedAt}}' "${cid}" 2>/dev/null || true)"
      [[ -n "${started}" ]] || continue
      logs="$(docker logs --since "${started}" "${cid}" 2>&1 || true)"
      if [[ "${logs}" == *"${HEALTH_LOG}"* ]]; then
        local_found=1
        break
      fi
    done < <(compose_container_ids "${compose_path}" "${COMPOSE_FILE_NAME}")
    if [[ "${local_found}" -eq 1 ]]; then
      echo "Healthy: ${CHAIN_ID} logged '${HEALTH_LOG}'"
      exit 0
    fi
    sleep 5
  done
  echo "ERROR: ${CHAIN_ID} did not log '${HEALTH_LOG}' within ${HEALTH_TIMEOUT}s" >&2
  exit 1
fi

if [[ -z "${HEALTH_MODE}${HEALTH_PATH}" || -z "${HEALTH_PORT_VAR}" ]]; then
  echo "No health check configured for ${CHAIN_ID}."
  exit 0
fi

health_bind="$(read_env_value_optional "${ENV_FILE}" "${HEALTH_BIND_VAR}")"
health_port="$(read_env_value_optional "${ENV_FILE}" "${HEALTH_PORT_VAR}")"

if [[ -z "${health_port}" ]]; then
  echo "No health check configured for ${CHAIN_ID}."
  exit 0
fi

if [[ "${health_bind}" == "0.0.0.0" || -z "${health_bind}" ]]; then
  health_bind="127.0.0.1"
fi

url="http://${health_bind}:${health_port}"

# A fast compose recreate can still be serving the previous process. Wait so
# the first probe cannot pass on that process before the new one is up.
echo "Waiting 10s before health check (avoid a false pass on a fast restart)"
sleep 10

# block_time: healthy when the latest block timestamp is fresh. Catches a node
# that is up but stalled (broken L1 / Engine API / op-node) — its latest block
# time goes stale even though the HTTP port still answers.
if [[ "${HEALTH_MODE}" == "block_time" ]]; then
  max_age="${HEALTH_MAX_AGE_PIN:-${HEALTH_MAX_AGE}}"
  echo "Waiting for a fresh latest block at ${url} (max age ${max_age}s, timeout ${HEALTH_TIMEOUT}s)"
  deadline=$((SECONDS + HEALTH_TIMEOUT))
  while (( SECONDS < deadline )); do
    # curl may fail while RPC is still starting; do not fail the pipe (pipefail).
    block_ts="$(
      (curl -fsS --connect-timeout 2 --max-time 5 -X POST \
        -H 'Content-Type: application/json' \
        -d '{"jsonrpc":"2.0","method":"eth_getBlockByNumber","params":["latest",false],"id":1}' \
        "${url}" 2>/dev/null || true) \
      | python3 -c 'import sys,json
try:
    r = json.load(sys.stdin)
    ts = (r.get("result") or {}).get("timestamp")
    if ts:
        print(int(ts, 16))
except Exception:
    pass' 2>/dev/null | head -n1 || true)"
    if [[ "${block_ts}" =~ ^[0-9]+$ ]] && (( block_ts > 0 )); then
      age=$(( $(date +%s) - block_ts ))
      if (( age <= max_age )); then
        echo "Healthy: latest block ${block_ts} (${age}s old) at ${url}"
        exit 0
      fi
      echo "  latest block ${age}s old (need <= ${max_age}s); retrying"
    else
      echo "  latest block not yet available; retrying"
    fi
    sleep 5
  done
  echo "ERROR: ${CHAIN_ID} latest block not fresh (<= ${max_age}s) at ${url} within ${HEALTH_TIMEOUT}s" >&2
  exit 1
fi

# tcp: healthy once the port accepts a connection (services without an HTTP
# API, e.g. the Nitro feed relay). bash /dev/tcp, bounded by timeout(1).
if [[ "${HEALTH_MODE}" == "tcp" ]]; then
  echo "Waiting for TCP ${health_bind}:${health_port} (timeout ${HEALTH_TIMEOUT}s)"
  deadline=$((SECONDS + HEALTH_TIMEOUT))
  while (( SECONDS < deadline )); do
    # shellcheck disable=SC2016  # $1/$2 expand in the child bash
    if timeout 3 bash -c 'exec 3<>"/dev/tcp/$1/$2"' _ "${health_bind}" "${health_port}" 2>/dev/null; then
      echo "Healthy: ${health_bind}:${health_port} accepts TCP"
      exit 0
    fi
    sleep 5
  done
  echo "ERROR: ${CHAIN_ID} ${health_bind}:${health_port} did not accept TCP within ${HEALTH_TIMEOUT}s" >&2
  exit 1
fi

url="${url}${HEALTH_PATH}"
echo "Waiting for ${url} (timeout ${HEALTH_TIMEOUT}s)"

deadline=$((SECONDS + HEALTH_TIMEOUT))
while (( SECONDS < deadline )); do
  if curl -fsS --connect-timeout 2 --max-time 5 "${url}" >/dev/null 2>&1; then
    echo "Healthy: ${url}"
    exit 0
  fi
  sleep 5
done

echo "ERROR: ${CHAIN_ID} did not become healthy at ${url} within ${HEALTH_TIMEOUT}s" >&2
exit 1
