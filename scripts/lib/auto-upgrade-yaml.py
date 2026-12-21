#!/usr/bin/env python3
"""Parse scripts/config/auto-upgrade.yaml (restricted mapping-list schema)."""

from __future__ import annotations

import argparse
import json
import re
import shlex
import sys
from pathlib import Path

ALLOWED_KEYS = {
    "id",
    "class",
    "env_file",
    "var",
    "image_prefix",
    "compose_dir",
    "compose_file",
    "apply_group",
    "chain_links",
    "source_type",
    "source_repo",
    "source_path",
    "tag_prefix",
    "strip_git_prefix",
    "exclude",
    "health_path",
    "health_port_var",
    "health_bind_var",
    "health_mode",
    "health_log",
    "health_max_age",
    "image_tag_from",
    "image_tag_suffix",
    "compose_build",
    "pin_tag_prefix",
    "allow_series_jump",
}

# Keys only the release check (check-auto-upgrades.sh / CI) reads. Host apply
# never uses them, so the auto-apply merge gate lets them change without review.
# Every other key, including any key added later, counts as apply-relevant.
CHECK_ONLY_KEYS = {
    "chain_links",
    "source_type",
    "source_repo",
    "source_path",
    "tag_prefix",
    "strip_git_prefix",
    "pin_tag_prefix",
    "image_tag_from",
}

COMPOSE_DIR_RE = re.compile(r"^[A-Za-z0-9_-][A-Za-z0-9._-]*$")
# One file name inside compose_dir (no "/", no leading "." or "-").
COMPOSE_FILE_RE = re.compile(r"^[A-Za-z0-9_][A-Za-z0-9._-]*\.ya?ml$")
DEFAULT_COMPOSE_FILE = "docker-compose.yml"
HEALTH_MODES = {"http_get", "block_time", "tcp", "docker_log"}

REQUIRED_KEYS = {
    "id",
    "class",
    "env_file",
    "var",
    "image_prefix",
    "compose_dir",
    "source_type",
    "source_repo",
}
# github_releases rows also need tag_prefix; compose_file rows need source_path.
SOURCE_TYPES = {
    "github_releases": {"tag_prefix"},
    "compose_file": {"source_path"},
}
SOURCE_PATH_RE = re.compile(r"^[A-Za-z0-9_][A-Za-z0-9._/-]*$")


def coerce(value: str):
    value = value.strip()
    if value in ("true", "True"):
        return True
    if value in ("false", "False"):
        return False
    if len(value) >= 2 and value[0] == value[-1] and value[0] in "\"'":
        return value[1:-1]
    return value


def load_chains(path: Path) -> list[dict]:
    chains: list[dict] = []
    current: dict | None = None
    for raw in path.read_text().splitlines():
        stripped = raw.split("#", 1)[0].rstrip()
        if not stripped.strip():
            continue
        if stripped.strip() == "chains:":
            continue
        item = re.match(r"^  - (\w+):\s*(.*)$", stripped)
        if item:
            if current is not None:
                chains.append(current)
            current = {item.group(1): coerce(item.group(2))}
            continue
        field = re.match(r"^    (\w+):\s*(.*)$", stripped)
        if field and current is not None:
            current[field.group(1)] = coerce(field.group(2))
            continue
        raise SystemExit(f"unparsed yaml line: {raw}")
    if current is not None:
        chains.append(current)

    ids = set()
    groups: dict[str, list[dict]] = {}
    for chain in chains:
        unknown = set(chain) - ALLOWED_KEYS
        if unknown:
            raise SystemExit(f"{chain.get('id', '?')}: unknown keys: {sorted(unknown)}")
        source_type = chain.get("source_type")
        if source_type not in SOURCE_TYPES:
            raise SystemExit(
                f"{chain.get('id', '?')}: source_type must be one of {sorted(SOURCE_TYPES)} (got {source_type!r})"
            )
        missing = (REQUIRED_KEYS | SOURCE_TYPES[source_type]) - set(chain)
        if missing:
            raise SystemExit(f"{chain.get('id', '?')}: missing keys: {sorted(missing)}")
        if chain["class"] != "tag-only":
            raise SystemExit(f"{chain['id']}: class must be tag-only (got {chain['class']})")
        if chain["id"] in ids:
            raise SystemExit(f"duplicate chain id: {chain['id']}")
        ids.add(chain["id"])
        tag_from = chain.get("image_tag_from")
        if tag_from is not None and tag_from != "release_body":
            raise SystemExit(
                f"{chain['id']}: image_tag_from must be release_body (got {tag_from})"
            )
        source_path = chain.get("source_path")
        if source_path is not None and (
            not isinstance(source_path, str)
            or not SOURCE_PATH_RE.match(source_path)
            or ".." in source_path.split("/")
        ):
            raise SystemExit(f"{chain['id']}: source_path must be a plain repo-relative path (got {source_path!r})")
        suffix = chain.get("image_tag_suffix")
        if suffix and tag_from != "release_body":
            raise SystemExit(
                f"{chain['id']}: image_tag_suffix requires image_tag_from: release_body"
            )
        jump = chain.get("allow_series_jump")
        if jump is not None and not isinstance(jump, bool):
            raise SystemExit(
                f"{chain['id']}: allow_series_jump must be true or false (got {jump!r})"
            )
        # One plain directory name, so bash ("$REPO_ROOT/$dir") and Python
        # (root / dir) resolve it to the same place; no "/x", "..", "x/y".
        if not COMPOSE_DIR_RE.match(chain["compose_dir"]) or chain["compose_dir"] in (".", ".."):
            raise SystemExit(
                f"{chain['id']}: compose_dir must be a single directory name (got {chain['compose_dir']!r})"
            )
        compose_file = chain.get("compose_file", DEFAULT_COMPOSE_FILE)
        if not isinstance(compose_file, str) or not COMPOSE_FILE_RE.fullmatch(compose_file):
            raise SystemExit(
                f"{chain['id']}: compose_file must be a plain .yml/.yaml file name (got {compose_file!r})"
            )
        mode = chain.get("health_mode")
        if mode is not None and mode not in HEALTH_MODES:
            raise SystemExit(
                f"{chain['id']}: health_mode must be one of {sorted(HEALTH_MODES)} (got {mode!r})"
            )
        log_line = chain.get("health_log")
        if mode == "docker_log":
            if not isinstance(log_line, str) or not log_line.strip():
                raise SystemExit(
                    f"{chain['id']}: health_mode docker_log requires a non-empty health_log"
                )
        elif log_line is not None:
            raise SystemExit(
                f"{chain['id']}: health_log is only valid with health_mode docker_log"
            )
        if chain["env_file"] != f"{chain['compose_dir']}/env.template":
            raise SystemExit(
                f"{chain['id']}: env_file must be {chain['compose_dir']}/env.template (got {chain['env_file']!r})"
            )
        group = chain.get("apply_group")
        if group:
            groups.setdefault(group, []).append(chain)

    # An exact id wins over a group name in resolve_apply_ids, so a row named
    # like a group would take that apply target over.
    clash = sorted(ids & set(groups))
    if clash:
        raise SystemExit(f"chain id equals an apply_group name: {clash}")

    for group, rows in groups.items():
        compose_dirs = {row["compose_dir"] for row in rows}
        if len(compose_dirs) != 1:
            raise SystemExit(
                f"apply_group {group}: compose_dir must be shared, got {sorted(compose_dirs)}"
            )
        env_files = {row["env_file"] for row in rows}
        if len(env_files) != 1:
            raise SystemExit(
                f"apply_group {group}: env_file must be shared, got {sorted(env_files)}"
            )
        compose_files = {row.get("compose_file", DEFAULT_COMPOSE_FILE) for row in rows}
        if len(compose_files) != 1:
            raise SystemExit(
                f"apply_group {group}: compose_file must be shared, got {sorted(compose_files)}"
            )
    return chains


def series_parts(tag: str) -> tuple[str, int, int]:
    """Lead text plus major.minor ints from a pin/git tag (same shape as pin_problem)."""
    match = re.search(r"^(.*?)(\d+)\.(\d+)", tag)
    if not match:
        raise SystemExit(f"cannot derive major.minor series from tag: {tag}")
    return match.group(1), int(match.group(2)), int(match.group(3))


def series_from_tag(tag: str) -> str:
    lead, major, minor = series_parts(tag)
    return f"{lead}{major}.{minor}"


def same_series(tag: str, series: str) -> bool:
    return re.match(re.escape(series) + r"($|[.\-])", tag) is not None


def newer_series(tag: str, current: str) -> bool:
    """True when TAG shares CURRENT's lead text and has a higher major.minor.

    Rejects unrelated majors that share a short lead (e.g. Nitro ``v2025.01.21``
    next to ``v3.12.x``): calendar-style majors (>=1000) when the pin is below
    1000, or a jump of more than 100 major versions.
    """
    lead, major, minor = series_parts(current)
    match = re.match(re.escape(lead) + r"(\d+)\.(\d+)($|[.\-])", tag)
    if not match:
        return False
    new_maj, new_min = int(match.group(1)), int(match.group(2))
    if (new_maj, new_min) <= (major, minor):
        return False
    if new_maj >= 1000 and major < 1000:
        return False
    if new_maj > major + 100:
        return False
    return True


def excluded(tag: str, exclude: str) -> bool:
    parts = [p for p in exclude.split(",") if p]
    return any(part in tag for part in parts)


def pin_form(tag: str, strip_prefix: str, pin_tag_prefix: str = "") -> str:
    body = tag
    if strip_prefix and tag.startswith(strip_prefix):
        body = tag[len(strip_prefix) :]
    if pin_tag_prefix:
        return f"{pin_tag_prefix}{body}"
    return body


# Docker tag grammar. Also keeps quotes, $, spaces and @digest out of .env.
TAG_RE = re.compile(r"^[A-Za-z0-9_][A-Za-z0-9_.-]{0,127}$")


def pin_problem(chain: dict, current: str, new: str) -> str:
    """Why NEW may not replace CURRENT for this pin, or "" when it may.

    Host apply accepts a tag from the pin's image_prefix. It must stay on the
    applied major.minor series. With allow_series_jump it may move to a later
    major.minor, but must keep the applied pin's version shape (same leading
    text, then major.minor); a rollback stays a manual apply.
    """
    prefix = chain["image_prefix"]
    if not new.startswith(prefix):
        return f"does not start with image_prefix {prefix!r}"
    tag = new[len(prefix) :]
    if not TAG_RE.match(tag):
        return f"tag {tag!r} is not a plain image tag"
    if not current.startswith(prefix):
        return f"applied pin {current!r} does not start with image_prefix {prefix!r}"
    match = re.search(r"^(.*?)(\d+)\.(\d+)", current[len(prefix) :])
    if not match:
        return f"cannot derive major.minor series from applied pin {current!r}"
    lead, applied = match.group(1), (int(match.group(2)), int(match.group(3)))
    series = f"{lead}{applied[0]}.{applied[1]}"
    if not chain.get("allow_series_jump"):
        if not same_series(tag, series):
            return f"tag {tag!r} is outside the applied series {series}.*"
    elif not same_series(tag, series):
        # Forward jump: same lead + higher major.minor, with newer_series sanity.
        new_match = re.match(re.escape(lead) + r"(\d+)\.(\d+)($|[.\-])", tag)
        if not new_match:
            return f"tag {tag!r} is not a {lead}<major>.<minor> version tag"
        new_maj, new_min = int(new_match.group(1)), int(new_match.group(2))
        if (new_maj, new_min) < applied:
            return f"tag {tag!r} is older than the applied series {series}; roll back by hand"
        if new_maj >= 1000 and applied[0] < 1000:
            return f"tag {tag!r} looks like a calendar/unrelated major vs applied {series}"
        if new_maj > applied[0] + 100:
            return f"tag {tag!r} jumps too far from applied series {series}"
        if not newer_series(tag, current[len(prefix) :]):
            return f"tag {tag!r} is outside the applied series {series}.*"
    if excluded(tag, chain.get("exclude", "")):
        return f"tag {tag!r} matches exclude {chain.get('exclude')!r}"
    suffix = chain.get("image_tag_suffix", "")
    if suffix and not tag.endswith(suffix):
        return f"tag {tag!r} lacks image_tag_suffix {suffix!r}"
    return ""


def docker_tag_from_release_body(
    body: str, image_prefix: str, git_tag: str, suffix: str = ""
) -> str:
    """Nitro-style pin: git tag v3.11.3, docker tag v3.11.3-<hash> (optional -validator).

    Without a suffix: the plain tag, else the -stripped tag when the notes name only that.
    """
    hash_tag = r"(v\d+\.\d+\.\d+-[0-9a-f]+)"

    def named(sfx: str) -> list[str]:
        pattern = re.compile(re.escape(image_prefix) + hash_tag + re.escape(sfx) + r"(?![\w-])")
        return sorted(
            {t + sfx for t in pattern.findall(body) if t.startswith(git_tag + "-")}
        )

    # An explicit suffix is taken as is. Otherwise prefer the plain tag; some
    # releases (v3.12.0) publish and name only the -stripped image.
    found = named(suffix) if suffix else (named("") or named("-stripped"))
    if len(found) != 1:
        raise SystemExit(
            f"expected one docker tag for {git_tag} in release body, found {found!r}"
        )
    return found[0]


def compose_image_tag(text: str, image_prefix: str) -> str:
    """The one tag a compose file pins for IMAGE_PREFIX (``image: <prefix><tag>``)."""
    pattern = re.compile(
        r"^\s*image:\s*[\"']?" + re.escape(image_prefix)
        + r"([A-Za-z0-9_][A-Za-z0-9_.-]{0,127})[\"']?\s*(?:#.*)?$",
        re.MULTILINE,
    )
    found = sorted(set(pattern.findall(text)))
    if len(found) != 1:
        raise SystemExit(f"expected one {image_prefix} image line in compose file, found {found!r}")
    return found[0]


def dump_export(chain: dict) -> None:
    # Defaults are filled here only, so callers never repeat them.
    chain = {"compose_file": DEFAULT_COMPOSE_FILE, **chain}
    for key in sorted(chain):
        value = chain[key]
        if isinstance(value, bool):
            rendered = "true" if value else "false"
        else:
            rendered = str(value)
        print(f"AUTO_{key.upper()}={shlex.quote(rendered)}")


def apply_targets(chains: list[dict]) -> dict[str, list[str]]:
    targets: dict[str, list[str]] = {}
    for chain in chains:
        key = chain.get("apply_group") or chain["id"]
        targets.setdefault(key, []).append(chain["id"])
    return targets


def resolve_apply_ids(chains: list[dict], arg: str) -> list[str]:
    exact = next((c for c in chains if c["id"] == arg), None)
    if exact is not None:
        return [exact["id"]]
    grouped = [c["id"] for c in chains if c.get("apply_group") == arg]
    if grouped:
        return grouped
    raise SystemExit(f"unknown chain id or apply_group: {arg}")


def pin_vars_for_env(chains: list[dict], env_file: str) -> list[str]:
    vars_: list[str] = []
    for chain in chains:
        if chain["env_file"] == env_file and chain["var"] not in vars_:
            vars_.append(chain["var"])
    return vars_


def apply_view_changes(old: list[dict], new: list[dict], root: Path) -> list[str]:
    """IDs whose apply-relevant keys differ between OLD and NEW, limited to rows
    whose compose_dir (in either version) has a .env under ROOT."""
    def views(chains: list[dict]) -> dict[str, dict]:
        return {
            c["id"]: {k: v for k, v in c.items() if k not in CHECK_ONLY_KEYS}
            for c in chains
        }

    old_v, new_v = views(old), views(new)
    changed: list[str] = []
    for chain_id in sorted(set(old_v) | set(new_v)):
        a, b = old_v.get(chain_id), new_v.get(chain_id)
        if a == b:
            continue
        dirs = {v["compose_dir"] for v in (a, b) if v is not None}
        if any((root / d / ".env").is_file() for d in dirs):
            changed.append(chain_id)
    return changed


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--file",
        default=str(Path(__file__).resolve().parents[1] / "config" / "auto-upgrade.yaml"),
    )
    sub = parser.add_subparsers(dest="cmd", required=True)

    sub.add_parser("list")
    sub.add_parser("list-apply")
    export_p = sub.add_parser("export")
    export_p.add_argument("id")
    json_p = sub.add_parser("json")
    json_p.add_argument("id")
    apply_p = sub.add_parser("apply-ids")
    apply_p.add_argument("id")
    pin_vars_p = sub.add_parser("pin-vars")
    pin_vars_p.add_argument("--env-file", required=True)
    series_p = sub.add_parser("series")
    series_p.add_argument("tag")
    pin_form_p = sub.add_parser("pin-form")
    pin_form_p.add_argument("tag")
    pin_form_p.add_argument("--strip-prefix", default="")
    pin_form_p.add_argument("--pin-tag-prefix", default="")
    filter_p = sub.add_parser("filter-series")
    filter_p.add_argument("--current", required=True)
    filter_p.add_argument("--exclude", default="")
    filter_p.add_argument("--strip-prefix", default="")
    filter_p.add_argument("--pin-tag-prefix", default="")
    jump_p = sub.add_parser("filter-series-jump")
    jump_p.add_argument("--current", required=True)
    jump_p.add_argument("--exclude", default="")
    jump_p.add_argument("--strip-prefix", default="")
    jump_p.add_argument("--pin-tag-prefix", default="")
    validate_p = sub.add_parser("validate-pin")
    validate_p.add_argument("id")
    validate_p.add_argument("--current", required=True)
    validate_p.add_argument("--new", required=True)
    view_p = sub.add_parser("apply-view-diff")
    view_p.add_argument("--old", required=True)
    view_p.add_argument("--new", required=True)
    view_p.add_argument("--root", required=True)
    body_p = sub.add_parser("docker-tag-from-body")
    body_p.add_argument("--image-prefix", required=True)
    body_p.add_argument("--git-tag", required=True)
    body_p.add_argument("--suffix", default="")
    compose_p = sub.add_parser("compose-image-tag")
    compose_p.add_argument("--image-prefix", required=True)

    args = parser.parse_args()
    path = Path(args.file)
    if args.cmd == "series":
        print(series_from_tag(args.tag))
        return 0
    if args.cmd == "pin-form":
        print(pin_form(args.tag, args.strip_prefix, args.pin_tag_prefix))
        return 0
    if args.cmd == "docker-tag-from-body":
        print(
            docker_tag_from_release_body(
                sys.stdin.read(), args.image_prefix, args.git_tag, args.suffix
            )
        )
        return 0
    if args.cmd == "compose-image-tag":
        print(compose_image_tag(sys.stdin.read(), args.image_prefix))
        return 0
    if args.cmd in ("filter-series", "filter-series-jump"):
        for line in sys.stdin:
            tag = line.strip()
            if not tag:
                continue
            comparable = pin_form(tag, args.strip_prefix, args.pin_tag_prefix)
            if excluded(tag, args.exclude) or excluded(comparable, args.exclude):
                continue
            if args.cmd == "filter-series":
                if same_series(comparable, series_from_tag(args.current)):
                    print(tag)
            elif newer_series(comparable, args.current):
                print(tag)
        return 0

    if args.cmd == "apply-view-diff":
        changed = apply_view_changes(
            load_chains(Path(args.old)), load_chains(Path(args.new)), Path(args.root)
        )
        for chain_id in changed:
            print(chain_id)
        return 1 if changed else 0

    chains = load_chains(path)
    if args.cmd == "list":
        for chain in chains:
            print(chain["id"])
        return 0
    if args.cmd == "list-apply":
        targets = apply_targets(chains)
        for key in sorted(targets):
            ids = targets[key]
            if len(ids) == 1 and ids[0] == key:
                print(key)
            else:
                print(f"{key} ({', '.join(ids)})")
        return 0
    if args.cmd == "apply-ids":
        for chain_id in resolve_apply_ids(chains, args.id):
            print(chain_id)
        return 0
    if args.cmd == "pin-vars":
        vars_ = pin_vars_for_env(chains, args.env_file)
        if not vars_:
            raise SystemExit(f"no pin vars for env_file: {args.env_file}")
        for name in vars_:
            print(name)
        return 0

    match = next((c for c in chains if c["id"] == args.id), None)
    if match is None:
        raise SystemExit(f"unknown chain id: {args.id}")
    if args.cmd == "export":
        dump_export(match)
        return 0
    if args.cmd == "validate-pin":
        problem = pin_problem(match, args.current, args.new)
        if problem:
            print(problem)
            return 1
        return 0
    print(json.dumps(match, sort_keys=True))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
