# Auto-apply on merge — flow

Decision flow of [`scripts/auto-apply-if-merged.sh`](../scripts/auto-apply-if-merged.sh) and [`scripts/auto-apply-dispatcher.sh`](../scripts/auto-apply-dispatcher.sh). Setup, rules and commands: [AUTO_UPGRADES.md — Apply on merge (cron)](../AUTO_UPGRADES.md#apply-on-merge-cron).

Every refusal is logged as `DENY <subject>: <reason>` on stderr and in syslog (`journalctl -t auto-apply`, `journalctl -t auto-apply-dispatcher`).

## auto-apply-if-merged.sh

One run, as the user that owns the checkout.

```mermaid
flowchart TD
  start(["cron every 5 min or by hand<br/>optional --dry-run, --force (terminal only)"]) --> deps{"git, python3, docker, flock on PATH?"}
  deps -->|no| err1["ERROR, exit 1"]
  deps -->|yes| lock{"take .git/auto-apply/lock"}
  lock -->|held| quit0["another run, exit 0"]
  lock -->|ok| dockerok{"docker daemon reachable?"}
  dockerok -->|no| err1

  subgraph update ["Update checkout"]
    branch{"on branch main?"}
    fetch["git fetch"]
    same{"HEAD equals origin/main?"}
    anc{"HEAD ancestor of origin/main?"}
    guard{"any changed file other than *.md, root .gitignore,<br/>dir/env.template, files in chain dirs without .env here,<br/>or auto-upgrade.yaml with check-only changes for set-up chains?"}
    force{"--force: list blocking files, show full diff,<br/>answer y?"}
    blocked["DENY merge per file, BLOCKED<br/>compare against HEAD"]
    reexec["git merge --ff-only, re-run updated script<br/>without --force"]
    drymerge{"--dry-run?"}
    ff["git merge --ff-only"]
    branch -->|yes| fetch --> same
    same -->|no| anc
    anc -->|yes| guard
    guard -->|no| drymerge
    guard -->|yes| force
    force -->|"no --force, not y, or --dry-run (no prompt)"| blocked
    force -->|yes| reexec
    drymerge -->|no| ff
  end

  dockerok -->|yes| branch
  branch -->|"no, DENY"| err1
  anc -->|"no, DENY"| err1
  same -->|yes| loop
  drymerge -->|"yes, compare against origin/main"| loop
  ff --> loop
  blocked --> loop

  loop[["for each apply target<br/>filtered by CLI args"]]

  subgraph check ["check_target (read-only)"]
    envx{"compose_dir/.env exists?"}
    diff{"any pin var: env.template differs from .env?"}
    unset{"pin var set in .env?"}
    hist{".env value ever a repo pin?"}
    valid{"new pin valid?<br/>image_prefix, series, exclude, plain tag"}
    hold{"AUTO_APPLY_HOLD=1?"}
    marker{"failed marker exists?"}
    running{"containers of this compose file running here?<br/>working_dir, project, service"}
    envx -->|yes| diff
    diff -->|yes| unset
    unset -->|yes| hist
    hist -->|yes| valid
    valid -->|yes| hold
    hold -->|no| marker
    marker -->|no| running
  end

  loop --> envx
  envx -->|no| next
  diff -->|"no (--dry-run logs up to date)"| next
  unset -->|"no, DENY, exit 1<br/>(no containers: skip quietly)"| next
  hist -->|"no, DENY manual override"| next
  valid -->|"no, DENY, exit 1"| next
  hold -->|"yes, DENY hold"| next
  marker -->|"yes, reported at end"| next
  running -->|"no, apply once it runs"| next

  running -->|yes| dryapply{"--dry-run?"}
  dryapply -->|"yes, would apply"| next

  subgraph apply ["apply-tag-only.sh with SKIP_PULL=1"]
    clean{"compose_dir tracked files clean?"}
    owner{"compose project only from this dir?"}
    fetch{"docker compose pull (or build)<br/>with new pins from the environment ok?"}
    sync["copy pin vars env.template to .env"]
    up["docker compose up -d"]
    health{"health check ok?"}
    clean -->|yes| owner
    owner -->|yes| fetch
    fetch -->|yes| sync --> up --> health
  end

  dryapply -->|no| clean
  clean -->|no| fail
  owner -->|"no, exit 3, .env untouched"| fail
  fetch -->|"no, exit 1, .env untouched"| fail
  health -->|no| fail
  health -->|yes| ok["done, applied++"]
  fail["write .git/auto-apply/failed/target<br/>DENY, failed++"]

  ok --> next
  fail --> next
  next(["next target"]) --> loop
  next -->|all done| report["log applied count<br/>DENY for every failed marker"]
  report --> exitq{"failures, markers, security denies<br/>or BLOCKED?"}
  exitq -->|yes| err1b["exit 1"]
  exitq -->|no| exit0["exit 0"]
```

### Retry after a failed apply

| Failed at | `.env` | After the marker is removed |
| --- | --- | --- |
| Dirty compose dir, project collision (exit 3) | unchanged, still pending | next run retries |
| Image pull or build (e.g. tag not published) | unchanged, still pending; containers untouched | next run retries; once the image exists, or after a newer pin is merged |
| Compose up or health check | already has the new pin | no retry; fix the node by hand |

## auto-apply-dispatcher.sh

Root cron or by hand, from a root-owned installed copy.

```mermaid
flowchart TD
  start(["sudo auto-apply-dispatcher<br/>optional --dry-run, --force or --pull<br/>terminal only for --force/--pull"]) --> rootq{"running as root?"}
  rootq -->|no| err["ERROR, exit 1"]
  rootq -->|yes| self{"own file and dir root-owned,<br/>not group/world-writable?"}
  self -->|"no, DENY"| err
  self -->|yes| conf{"config exists, root-owned,<br/>not group/world-writable?"}
  conf -->|"no, DENY / ERROR"| err
  conf -->|yes| loop[["for each checkout line<br/>user, or user:repo_path"]]

  loop --> user{"user exists, uid not 0?"}
  user -->|"no, DENY"| failed["record failure"]
  user -->|yes| script{"repo script executable?"}
  script -->|"no, DENY"| failed
  script -->|yes| own{".git owned by user?"}
  own -->|"no, DENY"| failed
  own -->|yes| pullq{"--pull?"}
  pullq -->|yes| pull["runuser: git fetch;<br/>show log+diff for */.env dirs only;<br/>ask y/N; ff-only whole tree"]
  pull -->|deny or declined| failed
  pull -->|ok, and not dry-run| applyAfter["runuser: auto-apply-if-merged.sh<br/>no --force"]
  pull -->|ok, dry-run| next["next line"]
  applyAfter -->|non-zero| failed
  applyAfter -->|ok| next
  pullq -->|no| run["runuser -l user:<br/>auto-apply-if-merged.sh<br/>optional --dry-run/--force"]
  run -->|non-zero| failed
  run -->|ok| next
  failed --> next
  next --> loop
  next -->|all done| exitq{"any failures?"}
  exitq -->|yes| exit1["exit 1"]
  exitq -->|no| exit0["exit 0"]
```
