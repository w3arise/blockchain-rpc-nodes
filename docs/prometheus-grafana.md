# Prometheus and Grafana (optional monitoring)

Read when a chain's compose setup includes Prometheus and/or Grafana.

Some chain setups include Prometheus and Grafana (e.g. `abstract/`). These use the **official** images; the internal users are fixed by the image tag, not the chain.

| Image | Internal user | UID | GID |
| --- | --- | --- | --- |
| `prom/prometheus` (e.g. `v2.35.0`) | `nobody` | 65534 | 65534 |
| `grafana/grafana` (e.g. `9.3.6`) | `grafana` | 472 | 0 |

When compose bind-mounts host datadirs for these services, the operator must **`chown` the directories on the host after creating them and before first start**. Docker creates empty mount paths as root; the containers cannot write TSDB or Grafana state without correct ownership.

Example (adjust paths to the chain):

```bash
mkdir -p "$HOME/<chain>-prometheus-data" "$HOME/<chain>-grafana-data"
sudo chown -R 65534:65534 "$HOME/<chain>-prometheus-data"
sudo chown -R 472:0 "$HOME/<chain>-grafana-data"
```

For chains that ship Grafana/Prometheus in compose:

- Document datadir paths and the `chown` commands in `<chain>/README.md` **Start** steps (first start only).
- Pin the image tag in `docker-compose.yml` or `env.template`. If the tag changes, re-check the user: `docker run --rm --entrypoint id <image>`.


## Checklist for new chain

Applies in addition to the **All chains** items in [AGENTS.md](../AGENTS.md#checklist-for-new-chain); the numbering continues from there.

### Prometheus / Grafana (when included in compose)

11. Document host datadir paths and first-start `chown` for Prometheus (`65534:65534`) and Grafana (`472:0`) in `<chain>/README.md` (see [Prometheus and Grafana](#prometheus-and-grafana-optional-monitoring)).
