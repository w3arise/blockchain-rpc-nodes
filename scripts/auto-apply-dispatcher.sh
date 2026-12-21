#!/usr/bin/env bash
#
# Root cron / systemd timer alternative to one crontab per user. Runs
# auto-apply-if-merged.sh once per listed checkout, as the user that owns it.
# Each run fetches its own checkout; nothing runs git as root.
#
# Config (default /etc/blockchain-nodes.conf), one checkout per line:
#
#   # user
#   # user:repo_path
#   <user>
#   <user>:/other/path/blockchain-rpc-nodes
#
# A bare <user> (or <user>:) uses that account's home from the passwd
# database plus /blockchain-rpc-nodes. An explicit repo_path still wins.
# Root's $HOME is not used.
#
# The per-checkout script finds the chains itself (<compose_dir>/.env present
# and containers running from that checkout), so no chain list is needed.
#
# Install a root-owned copy and run that, never the copy inside a user's
# checkout (that user could edit it and get root):
#
#   sudo install -o root -g root -m 0755 scripts/auto-apply-dispatcher.sh \
#     /usr/local/sbin/auto-apply-dispatcher
#
# Usage:
#   sudo auto-apply-dispatcher
#   sudo auto-apply-dispatcher --dry-run   # passed to each checkout
#   sudo auto-apply-dispatcher --force     # by hand: asks per checkout before
#                                          # merging past the file gate
#   sudo auto-apply-dispatcher --pull      # by hand: ff each checkout here,
#                                          # then run auto-apply (no --force)
#
# --dry-run and --force may be combined. --dry-run and --pull may be combined
# (show what would merge; do not merge or apply). Do not combine --pull with
# --force. --force and --pull need an interactive terminal (refused from cron);
# see auto-apply-if-merged.sh for --force. --pull lives in this script so it
# works when a checkout's auto-apply-if-merged.sh is too old to know --force.
#
# Refuses (DENY, exit 1) when this script, its directory, or the config file is
# not root-owned or is group/world-writable, and skips lines whose user is
# uid 0. Refusals also go to syslog (logger -t auto-apply-dispatcher).
#
# Optional:
#   CONFIG_FILE=/etc/blockchain-nodes.conf
#   REMOTE=origin  BRANCH=main   # for --pull only
#
set -euo pipefail

CONFIG_FILE="${CONFIG_FILE:-/etc/blockchain-nodes.conf}"
REMOTE="${REMOTE:-origin}"
BRANCH="${BRANCH:-main}"
APPLY_ARGS=""
DRY_RUN=0
FORCE=0
PULL=0
for arg in "$@"; do
  case "${arg}" in
    --dry-run)
      DRY_RUN=1
      APPLY_ARGS+=" --dry-run"
      ;;
    --force)
      FORCE=1
      APPLY_ARGS+=" --force"
      ;;
    --pull)
      PULL=1
      ;;
    *)
      echo "Usage: $0 [--dry-run] [--force | --pull]" >&2
      exit 2
      ;;
  esac
done

if [[ "${FORCE}" == "1" && "${PULL}" == "1" ]]; then
  echo "Usage: $0 [--dry-run] [--force | --pull]  (# do not combine --force and --pull)" >&2
  exit 2
fi

log() {
  echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*"
}

deny() {
  log "DENY $*" >&2
  if command -v logger >/dev/null 2>&1; then
    logger -t auto-apply-dispatcher -p user.warning -- "DENY $*" || true
  fi
}

# Root-owned and not writable by group or others.
root_only() {
  local uid mode
  read -r uid mode < <(stat -L -c '%u %a' "$1")
  [[ "${uid}" == "0" ]] && (( (8#${mode} & 8#022) == 0 ))
}

# Passwd home for user. Empty when the account has no absolute home.
user_home() {
  local user="$1" entry home
  entry="$(getent passwd "${user}")" || return 1
  IFS=: read -r _ _ _ _ _ home _ <<<"${entry}"
  [[ -n "${home}" && "${home}" == /* ]] || return 1
  printf '%s\n' "${home}"
}

# Fast-forward one checkout as its owner (dispatcher-owned; does not need a
# current auto-apply-if-merged.sh). Returns 0 when up to date, after a declined
# dry-run preview, or after an approved merge. Returns 1 on deny / declined merge.
pull_checkout() {
  local user="$1" repo="$2"
  local qrepo qremote qbranch
  qrepo="$(printf '%q' "${repo}")"
  qremote="$(printf '%q' "${REMOTE}")"
  qbranch="$(printf '%q' "${BRANCH}")"

  # Status codes from the inner script (printed as the last line):
  #   UP_TO_DATE | NEED_REVIEW | DENY
  # Review material (log + diff) is printed before the status line on stdout.
  # The ask and merge stay in this process so stdin stays the operator TTY.
  # 'set +e; exit 0': exit in a login shell runs ~/.bash_logout, where the
  # stock clear_console fails silently without a tty; under set -e that turns
  # exit 0 into exit 1.
  local out status local_rev remote_rev
  set +e
  out="$(
    runuser -l "${user}" -c "
      set -euo pipefail
      cd ${qrepo}
      REMOTE=${qremote}
      BRANCH=${qbranch}
      git fetch --quiet \"\${REMOTE}\" \"\${BRANCH}\"
      cur=\"\$(git rev-parse --abbrev-ref HEAD)\"
      if [[ \"\${cur}\" != \"\${BRANCH}\" ]]; then
        echo \"DENY wrong branch: on \${cur}, need \${BRANCH}\" >&2
        echo DENY
        set +e; exit 0
      fi
      local_rev=\"\$(git rev-parse HEAD)\"
      remote_rev=\"\$(git rev-parse \"\${REMOTE}/\${BRANCH}\")\"
      if [[ \"\${local_rev}\" == \"\${remote_rev}\" ]]; then
        echo \"\${local_rev}\"
        echo \"\${remote_rev}\"
        echo UP_TO_DATE
        set +e; exit 0
      fi
      if ! git merge-base --is-ancestor \"\${local_rev}\" \"\${remote_rev}\"; then
        echo \"DENY HEAD \${local_rev:0:8} is not an ancestor of \${REMOTE}/\${BRANCH} \${remote_rev:0:8}\" >&2
        echo DENY
        set +e; exit 0
      fi
      echo \"\${local_rev}\"
      echo \"\${remote_rev}\"
      # Review only set-up chain dirs (*/.env). The ff still updates the whole tree.
      dirs=()
      for envf in */.env; do
        [[ -f \"\${envf}\" ]] || continue
        dirs+=(\"\${envf%/.env}\")
      done
      echo \"Commits \${local_rev:0:8} -> \${remote_rev:0:8} touching set-up dirs:\"
      if [[ \${#dirs[@]} -eq 0 ]]; then
        echo \"(no */.env in this checkout; nothing to show under a chain folder)\"
      else
        echo \"Folders: \${dirs[*]}\"
        echo \"(fast-forward still merges the whole checkout; diff is scoped to these dirs)\"
        echo
        git log --oneline \"\${local_rev}..\${remote_rev}\" -- \"\${dirs[@]}\"
        echo
        if git diff --quiet --no-renames \"\${local_rev}\" \"\${remote_rev}\" -- \"\${dirs[@]}\"; then
          echo \"No file changes under: \${dirs[*]}\"
        else
          git diff --stat --no-renames \"\${local_rev}\" \"\${remote_rev}\" -- \"\${dirs[@]}\"
          echo
          git diff --no-renames --no-color \"\${local_rev}\" \"\${remote_rev}\" -- \"\${dirs[@]}\"
        fi
      fi
      echo NEED_REVIEW
    "
  )"
  local rc=$?
  set -e
  if [[ "${rc}" -ne 0 ]]; then
    deny "${user}: --pull fetch/review failed (exit ${rc})"
    return 1
  fi

  status="$(printf '%s\n' "${out}" | tail -n1)"
  case "${status}" in
    UP_TO_DATE)
      local_rev="$(printf '%s\n' "${out}" | sed -n '1p')"
      log "${user}: already at ${REMOTE}/${BRANCH} (${local_rev:0:8})"
      return 0
      ;;
    DENY)
      deny "${user}: --pull refused (wrong branch or non-fast-forward)"
      return 1
      ;;
    NEED_REVIEW)
      ;;
    *)
      deny "${user}: --pull: unexpected status from checkout"
      return 1
      ;;
  esac

  local_rev="$(printf '%s\n' "${out}" | sed -n '1p')"
  remote_rev="$(printf '%s\n' "${out}" | sed -n '2p')"
  # Drop the two rev lines and the trailing status; page the rest.
  local review
  review="$(printf '%s\n' "${out}" | sed '1,2d;$d')"
  local -a pager=(cat)
  if [[ -t 1 ]] && command -v less >/dev/null 2>&1; then
    pager=(less)
  fi
  {
    echo "Dispatcher --pull for ${user}:${repo}"
    echo "${review}"
  } | cat -v | "${pager[@]}" || true

  if [[ "${DRY_RUN}" == "1" ]]; then
    log "${user}: ${REMOTE}/${BRANCH} is ahead (${local_rev:0:8} → ${remote_rev:0:8}); not merging (--dry-run --pull)"
    return 0
  fi

  local answer
  read -r -p "Fast-forward ${user} ${local_rev:0:8} → ${remote_rev:0:8}? [y/N] " answer || answer=""
  case "${answer,,}" in
    y | yes) ;;
    *)
      deny "${user}: --pull declined"
      return 1
      ;;
  esac

  if ! runuser -l "${user}" -c "
    set -euo pipefail
    cd ${qrepo}
    git merge --ff-only --quiet $(printf '%q' "${remote_rev}")
  "; then
    deny "${user}: --pull merge --ff-only failed"
    return 1
  fi

  local msg
  msg="--pull: approved by $(id -un): fast-forward ${user} ${local_rev:0:8} → ${remote_rev:0:8}"
  log "${msg}"
  if command -v logger >/dev/null 2>&1; then
    logger -t auto-apply-dispatcher -p user.info -- "${msg} (${repo})" || true
  fi
  return 0
}

if [[ "${FORCE}" == "1" && ! -t 0 ]]; then
  deny "dispatcher: --force needs an interactive terminal on stdin; never use it from cron"
  exit 1
fi
if [[ "${PULL}" == "1" && ! -t 0 ]]; then
  deny "dispatcher: --pull needs an interactive terminal on stdin; never use it from cron"
  exit 1
fi

if [[ "${EUID}" -ne 0 ]]; then
  log "ERROR: run as root (runuser switches to each checkout owner)" >&2
  exit 1
fi

self="$(readlink -f "${BASH_SOURCE[0]}")"
for path in "${self}" "$(dirname "${self}")"; do
  if ! root_only "${path}"; then
    deny "dispatcher: ${path} is not root-owned or is group/world-writable; install a root-owned copy (see header)"
    exit 1
  fi
done

if [[ ! -f "${CONFIG_FILE}" ]]; then
  log "ERROR: missing ${CONFIG_FILE}" >&2
  exit 1
fi
if ! root_only "${CONFIG_FILE}"; then
  deny "dispatcher: ${CONFIG_FILE} is not root-owned or is group/world-writable"
  exit 1
fi

failed=()
# Config on fd 3 so each checkout keeps this script's stdin (the terminal that
# --force / --pull prompts on), and cannot read the config by accident.
while IFS=: read -r -u 3 user repo || [[ -n "${user}" ]]; do
  user="${user//[[:space:]]/}"
  repo="${repo//[[:space:]]/}"
  [[ -z "${user}" || "${user}" == \#* ]] && continue

  if ! id -u "${user}" >/dev/null 2>&1; then
    deny "${user}: no such user"
    failed+=("${user}:${repo}")
    continue
  fi
  if [[ "$(id -u "${user}")" == "0" ]]; then
    deny "${user}: uid 0; checkouts never run as root"
    failed+=("${user}:${repo}")
    continue
  fi
  if [[ -z "${repo}" ]]; then
    if ! home="$(user_home "${user}")"; then
      deny "${user}: no absolute home directory for default checkout"
      failed+=("${user}")
      continue
    fi
    repo="${home}/blockchain-rpc-nodes"
  fi
  script="${repo}/scripts/auto-apply-if-merged.sh"
  if [[ ! -x "${script}" ]]; then
    deny "${user}: ${script} missing or not executable"
    failed+=("${user}:${repo}")
    continue
  fi
  owner="$(stat -c '%U' "${repo}/.git")"
  if [[ "${owner}" != "${user}" ]]; then
    deny "${user}: ${repo}/.git is owned by ${owner}, not ${user}"
    failed+=("${user}:${repo}")
    continue
  fi

  log "${user}: ${repo}"
  if [[ "${PULL}" == "1" ]]; then
    if ! pull_checkout "${user}" "${repo}"; then
      failed+=("${user}:${repo}")
      continue
    fi
    # --dry-run --pull: preview only; do not apply.
    if [[ "${DRY_RUN}" == "1" ]]; then
      continue
    fi
    # Apply with the (possibly just updated) checkout script; no --force.
    if ! runuser -l "${user}" -c "cd $(printf '%q' "${repo}") && ./scripts/auto-apply-if-merged.sh"; then
      failed+=("${user}:${repo}")
    fi
    continue
  fi

  if ! runuser -l "${user}" -c "cd $(printf '%q' "${repo}") && ./scripts/auto-apply-if-merged.sh${APPLY_ARGS}"; then
    failed+=("${user}:${repo}")
  fi
done 3< "${CONFIG_FILE}"

if [[ ${#failed[@]} -gt 0 ]]; then
  log "ERROR: failed: ${failed[*]}" >&2
  exit 1
fi
