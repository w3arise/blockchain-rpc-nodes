#!/usr/bin/env bash
#
# Compare tag-only allowlisted pins (scripts/config/auto-upgrade.yaml) to upstream
# and optionally write image bumps.
#
# Usage:
#   ./scripts/check-auto-upgrades.sh                    # same-series report
#   ./scripts/check-auto-upgrades.sh --write            # write same-series bumps
#   ./scripts/check-auto-upgrades.sh --series-jump      # series-jump report
#   ./scripts/check-auto-upgrades.sh --write --series-jump
#
# Default mode: latest stable tag on the currently pinned major.minor.
# --series-jump: latest stable tag on a newer major.minor (same lead text),
# only for rows with allow_series_jump: true. Exit 1 when bumps exist and
# --write was not passed (CI uses that to decide whether to open a PR), and
# also when a row's upstream check failed and nothing bumped (a row failure
# otherwise only skips that row and is listed in the PR body).
#
# When AUTO_UPGRADE_PR_BODY is set and upgrades exist, write a markdown PR
# body (table of chain / from / to / release notes) to that path. The GitHub
# workflow uses this for the weekly PR description. The file is not committed.
#
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
YAML_PY="${SCRIPT_DIR}/lib/auto-upgrade-yaml.py"
YAML_FILE="${SCRIPT_DIR}/config/auto-upgrade.yaml"
CHAIN_LINKS="${REPO_ROOT}/CHAIN_LINKS.md"

WRITE=0
SERIES_JUMP=0
for arg in "$@"; do
  case "${arg}" in
    --write) WRITE=1 ;;
    --series-jump) SERIES_JUMP=1 ;;
    *)
      echo "Usage: $0 [--write] [--series-jump]" >&2
      exit 2
      ;;
  esac
done

if [[ "${SERIES_JUMP}" -eq 1 ]]; then
  FILTER_CMD=filter-series-jump
  MODE_LABEL="series-jump"
else
  FILTER_CMD=filter-series
  MODE_LABEL="same-series"
fi

cd "${REPO_ROOT}"

require_command() {
  if ! command -v "$1" >/dev/null 2>&1; then
    echo "ERROR: required command not found: $1" >&2
    exit 1
  fi
}

read_env_value() {
  local file="$1"
  local name="$2"
  local value
  value="$(grep -E "^${name}=" "${file}" | tail -n1 | cut -d= -f2- || true)"
  if [[ -z "${value}" ]]; then
    echo "ERROR: ${name} not set in ${file}" >&2
    return 1
  fi
  printf '%s' "${value}"
}

set_env_value() {
  local file="$1"
  local name="$2"
  local value="$3"
  local tmp
  tmp="$(mktemp)"
  awk -v name="${name}" -v value="${value}" '
    BEGIN { done = 0 }
    $0 ~ "^" name "=" { print name "=" value; done = 1; next }
    { print }
    END { if (!done) print name "=" value }
  ' "${file}" > "${tmp}"
  mv "${tmp}" "${file}"
}

image_tag() {
  local image="$1"
  local prefix="$2"
  if [[ "${image}" != "${prefix}"* ]]; then
    echo "ERROR: image ${image} does not start with ${prefix}" >&2
    return 1
  fi
  printf '%s' "${image#"${prefix}"}"
}

fetch_tags() {
  local repo="$1"
  local prefix="$2"
  git ls-remote --tags "https://github.com/${repo}.git" "refs/tags/${prefix}*" \
    | awk '{ print $2 }' \
    | sed 's#^refs/tags/##' \
    | grep -v '\^{}$' \
    | sed 's/\^{}$//'
}

fetch_release_body() {
  local repo="$1"
  local tag="$2"
  local url="https://api.github.com/repos/${repo}/releases/tags/${tag}"
  local -a curl_opts=(-fsSL --max-time 30 -H "Accept: application/vnd.github+json")
  if [[ -n "${GITHUB_TOKEN:-}" ]]; then
    curl_opts+=(-H "Authorization: Bearer ${GITHUB_TOKEN}")
  fi
  local json
  json="$(curl "${curl_opts[@]}" "${url}")" || {
    echo "ERROR: failed to fetch ${url}" >&2
    return 1
  }
  python3 -c 'import json,sys; print(json.load(sys.stdin).get("body") or "")' <<<"${json}"
}

# The one tag the chain's official compose file pins for IMAGE_PREFIX.
fetch_compose_tag() {
  local repo="$1"
  local path="$2"
  local prefix="$3"
  curl -fsSL --max-time 30 "https://raw.githubusercontent.com/${repo}/HEAD/${path}" \
    | python3 "${YAML_PY}" compose-image-tag --image-prefix "${prefix}"
}

resolve_pin_tag() {
  local git_tag="$1"
  if [[ "${AUTO_IMAGE_TAG_FROM:-}" == "release_body" ]]; then
    require_command curl
    local body
    body="$(fetch_release_body "${AUTO_SOURCE_REPO}" "${git_tag}")" || return 1
    printf '%s' "${body}" | python3 "${YAML_PY}" docker-tag-from-body \
      --image-prefix "${AUTO_IMAGE_PREFIX}" --git-tag "${git_tag}" \
      --suffix="${AUTO_IMAGE_TAG_SUFFIX:-}" || return 1
    return 0
  fi
  python3 "${YAML_PY}" pin-form "${git_tag}" --strip-prefix "${AUTO_STRIP_GIT_PREFIX:-}" \
    --pin-tag-prefix "${AUTO_PIN_TAG_PREFIX:-}"
}

version_lt() {
  local left="$1"
  local right="$2"
  [[ "${left}" != "${right}" && "${left}" == "$(printf '%s\n' "${left}" "${right}" | sort -V | head -n1)" ]]
}

update_chain_links() {
  local old_tag="$1"
  local new_tag="$2"
  local tag_prefix="$3"
  python3 - "${CHAIN_LINKS}" "${old_tag}" "${new_tag}" "${tag_prefix}" <<'PY'
from pathlib import Path
import sys

path, old_tag, new_tag, tag_prefix = Path(sys.argv[1]), sys.argv[2], sys.argv[3], sys.argv[4]
text = path.read_text()
if old_tag not in text:
    sys.exit(0)
text = text.replace(old_tag, new_tag)
old_pretty = None
if tag_prefix and old_tag.startswith(tag_prefix):
    old_pretty = "v" + old_tag[len(tag_prefix):]
    new_pretty = "v" + new_tag[len(tag_prefix):]
    if old_pretty != new_pretty:
        text = text.replace(old_pretty, new_pretty)
path.write_text(text)
PY
}

restore_write() {
  local env_file="$1"
  local chain_links_enabled="$2"
  git checkout -- "${env_file}"
  if [[ "${chain_links_enabled}" == "true" ]]; then
    git checkout -- CHAIN_LINKS.md 2>/dev/null || true
  fi
}

release_notes_url() {
  local repo="$1"
  local tag="$2"
  local compose_path="${3:-}"
  local encoded
  # compose_file rows have no release: link the file's history.
  if [[ -n "${compose_path}" ]]; then
    printf 'https://github.com/%s/commits/HEAD/%s' "${repo}" "${compose_path}"
    return 0
  fi
  encoded="$(python3 -c 'import urllib.parse, sys; print(urllib.parse.quote(sys.argv[1], safe=""))' "${tag}")"
  printf 'https://github.com/%s/releases/tag/%s' "${repo}" "${encoded}"
}

bump_table_md() {
  echo "| Chain | From | To | Release notes |"
  echo "| --- | --- | --- | --- |"
  local row bump_id bump_from bump_to bump_notes
  for row in "${SUMMARY[@]}"; do
    IFS=$'\t' read -r bump_id bump_from bump_to bump_notes <<< "${row}"
    echo "| ${bump_id} | \`${bump_from}\` | \`${bump_to}\` | [notes](${bump_notes}) |"
  done
}

write_pr_body() {
  local dest="${AUTO_UPGRADE_PR_BODY:-}"
  if [[ -z "${dest}" ]]; then
    return 0
  fi
  {
    if [[ "${SERIES_JUMP}" -eq 1 ]]; then
      echo "Series-jump tag-only pin bump from \`scripts/config/auto-upgrade.yaml\`."
      echo
      echo "Each row moves to the latest stable tag on a **newer** \`major.minor\` (same lead text)."
      echo "Same-series patches, when any, are a separate PR on \`auto-upgrade/tag-only\`."
      echo
      bump_table_md
      echo
      echo "Treat this as needs-review until release notes say the bump is still pin-only."
      echo "Before merge on a live host: set \`AUTO_APPLY_HOLD=1\` when the upgrade has a"
      echo "halt height / fork time, or when notes say the DB cannot be downgraded (cold-copy first)."
      echo "This workflow does not auto-merge."
    else
      echo "Same-series tag-only pin bump from \`scripts/config/auto-upgrade.yaml\`."
      echo
      bump_table_md
      echo
      echo "Merge is the human gate that the series is still tag-only. This workflow does not auto-merge."
      echo "Series jumps (newer major.minor), when any, are a separate PR on \`auto-upgrade/series-jump\`."
    fi
    echo
    echo "Before merging, read each chain's row in \`AUTO_UPGRADES.md\` and check that every proposed image exists (some projects tag releases without publishing an image). cronos, tac and sei stop if a new version is installed before a pending upgrade height: if a halt is pending, revert that chain's pin line on this branch and merge the rest."
    if [[ "${#ROW_ERRORS[@]}" -gt 0 ]]; then
      echo
      row_errors_md
    fi
    echo
    echo "After merge, hosts apply with \`./scripts/apply-tag-only.sh <id>\`"
    echo "for each bumped chain (\`scripts/config/auto-upgrade.yaml\`)."
  } > "${dest}"
  echo
  echo "Wrote PR body to ${dest}"
}

fail_closed() {
  local env_file="$1"
  local var="$2"
  local chain_links_enabled="$3"
  local before_files="$4"

  local extra unexpected=""
  extra="$(comm -13 <(printf '%s\n' "${before_files}" | grep -v '^$' | sort -u) <(git diff --name-only | sort -u) || true)"

  local allowed="${env_file}"
  if [[ "${chain_links_enabled}" == "true" ]]; then
    allowed+=$'\n'"CHAIN_LINKS.md"
  fi

  while IFS= read -r f; do
    [[ -z "${f}" ]] && continue
    if ! grep -qxF "${f}" <<< "${allowed}"; then
      unexpected+=" ${f}"
    fi
  done <<< "${extra}"

  if [[ -n "${unexpected}" ]]; then
    echo "ERROR: fail closed — unexpected files changed:${unexpected}" >&2
    restore_write "${env_file}" "${chain_links_enabled}"
    return 1
  fi

  local -a pin_vars=()
  mapfile -t pin_vars < <(python3 "${YAML_PY}" --file "${YAML_FILE}" pin-vars --env-file "${env_file}")
  if [[ ${#pin_vars[@]} -eq 0 ]]; then
    pin_vars=("${var}")
  fi
  local pin_re
  pin_re="$(IFS='|'; printf '%s' "${pin_vars[*]}")"

  if git diff --name-only -- "${env_file}" | grep -q .; then
    local env_diff
    env_diff="$(git diff -U0 -- "${env_file}" | grep -E '^[-+]' | grep -vE '^[-+]{3}' || true)"
    if [[ -z "${env_diff}" ]]; then
      echo "ERROR: fail closed — ${env_file} changed but the pin line is empty" >&2
      restore_write "${env_file}" "${chain_links_enabled}"
      return 1
    fi
    if grep -vE "^[-+](${pin_re})=" <<< "${env_diff}" | grep -q .; then
      echo "ERROR: fail closed — ${env_file} changed more than pin var(s) ${pin_re}" >&2
      echo "${env_diff}" >&2
      restore_write "${env_file}" "${chain_links_enabled}"
      return 1
    fi
  fi
}

require_command git
require_command python3
require_command awk
require_command sort

if [[ ! -f "${YAML_FILE}" ]]; then
  echo "ERROR: missing ${YAML_FILE}" >&2
  exit 1
fi

mapfile -t CHAIN_IDS < <(python3 "${YAML_PY}" --file "${YAML_FILE}" list)
if [[ "${#CHAIN_IDS[@]}" -eq 0 ]]; then
  echo "No tag-only chains in ${YAML_FILE}"
  exit 0
fi

BEFORE_FILES="$(git diff --name-only || true)"
BUMPS=0
SUMMARY=()
ROW_ERRORS=()

# An upstream failure for one row (listing, parsing, resolving) skips that row
# and the run goes on. The PR body lists the skipped rows; with no bump to put
# in a PR the run fails, so the error is not lost.
row_error() {
  local msg="${chain_id}: $1"
  ROW_ERRORS+=("${msg}")
  echo "  ERROR: $1" >&2
  if [[ -n "${GITHUB_ACTIONS:-}" ]]; then
    echo "::warning title=auto-upgrade row skipped::${msg}"
  fi
}

row_errors_md() {
  if [[ "${#ROW_ERRORS[@]}" -eq 0 ]]; then
    return 0
  fi
  echo "### Rows skipped"
  echo
  echo "The upstream check failed for these rows, so they were not checked this run:"
  echo
  printf -- '- %s\n' "${ROW_ERRORS[@]}"
}

echo "Tag-only auto-upgrade check (${MODE_LABEL})"
echo

for chain_id in "${CHAIN_IDS[@]}"; do
  unset AUTO_IMAGE_TAG_FROM AUTO_CHAIN_LINKS AUTO_EXCLUDE \
    AUTO_HEALTH_PATH AUTO_HEALTH_PORT_VAR AUTO_HEALTH_BIND_VAR \
    AUTO_STRIP_GIT_PREFIX AUTO_APPLY_GROUP AUTO_IMAGE_TAG_SUFFIX \
    AUTO_COMPOSE_BUILD AUTO_PIN_TAG_PREFIX AUTO_ALLOW_SERIES_JUMP AUTO_SOURCE_PATH AUTO_TAG_PREFIX
  # shellcheck disable=SC1090
  eval "$(python3 "${YAML_PY}" --file "${YAML_FILE}" export "${chain_id}")"

  env_path="${REPO_ROOT}/${AUTO_ENV_FILE}"
  current_image="$(read_env_value "${env_path}" "${AUTO_VAR}")"
  current_tag="$(image_tag "${current_image}" "${AUTO_IMAGE_PREFIX}")"
  series="$(python3 "${YAML_PY}" series "${current_tag}")"

  echo "${chain_id}:"
  echo "  pin:    ${current_image}"
  echo "  series: ${series}.*"

  if [[ "${SERIES_JUMP}" -eq 1 && "${AUTO_ALLOW_SERIES_JUMP:-false}" != "true" ]]; then
    echo "  skip:   allow_series_jump is not set"
    echo
    continue
  fi

  case "${AUTO_SOURCE_TYPE}" in
    github_releases)
      tags_raw="$(fetch_tags "${AUTO_SOURCE_REPO}" "${AUTO_TAG_PREFIX}")" || {
        row_error "failed to list tags from ${AUTO_SOURCE_REPO}"
        echo
        continue
      }
      ;;
    compose_file)
      tags_raw="$(fetch_compose_tag "${AUTO_SOURCE_REPO}" "${AUTO_SOURCE_PATH}" "${AUTO_IMAGE_PREFIX}")" || {
        row_error "cannot read the ${AUTO_IMAGE_PREFIX} pin from ${AUTO_SOURCE_REPO} ${AUTO_SOURCE_PATH}"
        echo
        continue
      }
      ;;
    *)
      echo "ERROR: unsupported source_type ${AUTO_SOURCE_TYPE} for ${chain_id}" >&2
      exit 1
      ;;
  esac
  mapfile -t tags < <(
    printf '%s\n' "${tags_raw}" \
      | python3 "${YAML_PY}" "${FILTER_CMD}" --current "${current_tag}" \
        --exclude="${AUTO_EXCLUDE:-}" --strip-prefix "${AUTO_STRIP_GIT_PREFIX:-}" \
        --pin-tag-prefix "${AUTO_PIN_TAG_PREFIX:-}" \
      | sort -V
  )
  if [[ "${#tags[@]}" -eq 0 ]]; then
    if [[ "${SERIES_JUMP}" -eq 1 ]]; then
      echo "  latest: (no newer major.minor on this lead)"
      echo
      continue
    fi
    # A compose file pins one tag; outside the series (or excluded) is a manual bump.
    if [[ "${AUTO_SOURCE_TYPE}" == "compose_file" ]]; then
      echo "  latest: (${AUTO_SOURCE_REPO} pins ${tags_raw}, outside ${series}.* or excluded; manual)"
      echo
      continue
    fi
    row_error "no same-series tags from ${AUTO_SOURCE_REPO}"
    echo
    continue
  fi

  latest_git_tag="${tags[-1]}"
  latest_tag="$(resolve_pin_tag "${latest_git_tag}")" || {
    row_error "failed to resolve the pin tag from the latest release"
    echo
    continue
  }
  latest_image="${AUTO_IMAGE_PREFIX}${latest_tag}"
  latest_series="$(python3 "${YAML_PY}" series "${latest_tag}")"

  if [[ "${current_tag}" == "${latest_tag}" ]]; then
    echo "  latest: ${latest_image}  (ok)"
    echo
    continue
  fi

  if ! version_lt "${current_tag}" "${latest_tag}"; then
    echo "  latest: ${latest_image}  (pinned is not older — skipping write)"
    echo
    continue
  fi

  if [[ "${SERIES_JUMP}" -eq 1 ]]; then
    echo "  jump:   ${latest_image}  (${series}.* → ${latest_series}.*)"
  else
    echo "  latest: ${latest_image}  (upgrade available)"
  fi
  echo
  BUMPS=$((BUMPS + 1))
  SUMMARY+=("${chain_id}"$'\t'"${current_tag}"$'\t'"${latest_tag}"$'\t'"$(release_notes_url "${AUTO_SOURCE_REPO}" "${latest_git_tag}" "${AUTO_SOURCE_PATH:-}")")

  if [[ "${WRITE}" -eq 1 ]]; then
    set_env_value "${env_path}" "${AUTO_VAR}" "${latest_image}"
    if [[ "${AUTO_CHAIN_LINKS:-false}" == "true" ]]; then
      update_chain_links "${current_tag}" "${latest_tag}" "${AUTO_TAG_PREFIX}"
    fi
    fail_closed "${AUTO_ENV_FILE}" "${AUTO_VAR}" "${AUTO_CHAIN_LINKS:-false}" "${BEFORE_FILES}"
    BEFORE_FILES="$(git diff --name-only || true)"
  fi
done

if [[ "${BUMPS}" -eq 0 && "${#ROW_ERRORS[@]}" -gt 0 ]]; then
  row_errors_md
  exit 1
fi

if [[ "${BUMPS}" -eq 0 ]]; then
  if [[ "${SERIES_JUMP}" -eq 1 ]]; then
    echo "No forward series jumps for allow_series_jump rows."
  else
    echo "Pinned tag-only versions match the latest same-series upstream tags."
  fi
  exit 0
fi

echo "Upgrades (${MODE_LABEL}):"
bump_table_md
if [[ "${#ROW_ERRORS[@]}" -gt 0 ]]; then
  echo
  row_errors_md
fi
write_pr_body

if [[ "${WRITE}" -eq 0 ]]; then
  echo
  echo "Re-run with --write to bump env.template (and CHAIN_LINKS.md when listed)."
  if [[ "${SERIES_JUMP}" -eq 1 ]]; then
    echo "Series-jump mode: ./scripts/check-auto-upgrades.sh --write --series-jump"
  fi
  exit 1
fi

echo
echo "Wrote ${BUMPS} tag-only ${MODE_LABEL} pin bump(s)."
exit 0
