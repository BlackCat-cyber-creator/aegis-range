# Aegis Range

**LLM-driven red-team engine: planner/workers, disposable Docker workers, egress allowlist, recording MITM proxy, approval queue and budgets — with guarded defaults, a setup bootstrap, PowerShell operator CLI (doctor pre-flight audit, backup/restore, check-upstream drift watch), rules-of-engagement templates and supply-chain/backdoor checks.**

Aegis Range wraps an LLM-driven, authorized security-engagement engine with guarded defaults, an operator CLI, backup/restore handoff, upstream drift checks and engagement-governance templates, so a self-hosted, agent-driven pentest workstation is safer to point at an authorized scope.

> **Authorized use only.** Run this only against systems you own or have **written authorization** to test (signed SOW, pentest contract or bug-bounty scope). Fill in [`ENGAGEMENT.md`](ENGAGEMENT.md) before creating any task, and keep signed authorizations outside this repository.

## What is in this repository

| Path | Purpose |
| --- | --- |
| `scripts/setup.ps1` | One-time bootstrap: clones upstream ARTEX at the pinned tag into `./artex`, generates random secrets and writes a guarded `artex/.env`. |
| `scripts/artex.ps1` | Operator CLI: `build`, `up` / `down`, `ps`, `logs`, `health`, `doctor`, `token`, `backup`, `check-upstream`. |
| `ENGAGEMENT.md` | Scope / authorization / rules-of-engagement template. Complete before every engagement. |
| `docs/COMPARISON.md` | How this setup compares with the open-source red-team landscape (dated snapshot: 2026-12-19). |
| `.gitignore` | Keeps `.env`, keys, backups, evidence, reports, filled engagement docs and the upstream checkout out of git. |
| `LICENSE`, `NOTICE` | AGPL-3.0 license text and upstream attribution. |

The ARTEX engine is **not vendored here**. `setup.ps1` fetches it from `BaaRai/ARTEX` at the pinned release tag, so you can read and audit the upstream source yourself.

## How it works

These are the upstream engine's properties that make it a defensible engagement platform:

- A **planner** reads the task goal and coverage graph and dispatches **worker** intents; workers run recon and exploit tooling in disposable per-task sandbox containers (`artex-worker`), never on the host.
- Worker traffic passes through a per-task **egress allowlist proxy** and a **recording MITM proxy** (`127.0.0.1:8788`), so findings can be bound to real request/response evidence.
- Results are written into two PostgreSQL graphs: a shared **asset graph** (company scope: domains to endpoints) and a per-task **exploration graph** (goals to intents to facts to findings).
- **Human in the loop:** target gate, an approval queue for sensitive tool calls (with recorded decisions), hard token/turn budgets and a target **noise governor** (`quiet` / `balanced`, rate limits, backoff and deduplication).
- **Verified findings** require a bound proof and verbatim evidence quotes; a retest agent re-runs findings.
- The **LLM** is configured as a profile inside the console; API keys are stored encrypted in the database rather than in plain host environment variables.

What **Aegis Range adds on top**:

1. **Guarded defaults in `.env`** — loopback-only console (`ARTEX_BIND_ADDR=127.0.0.1`), `ARTEX_SANDBOX=required`, `ARTEX_NOISE_PROFILE=balanced`, a random 48-hex-character `POSTGRES_PASSWORD` and 64-hex-character `ARTEX_RUNNER_TOKEN`, hard task/intent token and turn budgets, and pinned `ARTEX_VERSION` / `ARTEX_REVISION`.
2. **`doctor` pre-flight audit** — checks the Docker engine, secret lengths, bind address, sandbox posture, noise profile, budgets, shared-browser state, `.env` gitignore status, checkout cleanliness, stack health, running-config drift and locally built images.
3. **Safe lifecycle** — `up` layers the upstream `docker-compose.desktop.yml` overlay and waits for `/api/health`; `down` keeps named volumes; `backup` dumps PostgreSQL and copies `/app/data`, `/app/keys` and `/app/skills` with a `RESTORE.txt`; images are always built locally from source.
4. **Upstream drift watch** — `check-upstream` compares the pinned version with the latest tagged release and `main`, and lists security-looking commits that are not in the pin yet.
5. **Engagement governance** — `ENGAGEMENT.md` (authorization record, exact scope allowlist, out-of-scope list, rules of engagement, stop conditions, post-engagement cleanup) and a `.gitignore` that keeps secrets and evidence out of version control.

## Requirements

- Windows 10/11 with **PowerShell 5.1+** and **Git**
- **Docker Desktop** with the engine running. The wrapper always layers the upstream `docker-compose.desktop.yml` overlay, which is required on Docker Desktop for Windows and macOS (it swaps host bind mounts for named volumes so ARTEX's agent-isolation self-test passes).
- Several GB of free disk space for the locally built images (the engine image is roughly 7.5 GB). The first build takes a while.
- An LLM API key or OpenAI-compatible endpoint — add it inside the console after first start.

On native Linux, use the upstream `docker compose` flow directly; this wrapper targets Docker Desktop.

## Quick start

```powershell
git clone https://github.com/BlackCat-cyber-creator/aegis-range.git
cd aegis-range

powershell -ExecutionPolicy Bypass -File .\scripts\setup.ps1        # clone ARTEX v0.7.2 into .\artex + write guarded artex\.env
powershell -ExecutionPolicy Bypass -File .\scripts\artex.ps1 doctor  # pre-flight audit
powershell -ExecutionPolicy Bypass -File .\scripts\artex.ps1 build   # first run only (from source)
powershell -ExecutionPolicy Bypass -File .\scripts\artex.ps1 up      # start and wait for /api/health
powershell -ExecutionPolicy Bypass -File .\scripts\artex.ps1 token   # first run only: one-time setup token
```

Open <http://127.0.0.1:8787>, enter the setup token, choose the console password, then add an LLM profile under **System → LLM** and include it in the task's LLM chain.

### Operator commands

| Command | What it does |
| --- | --- |
| `build` | Build `artex`, `artex-runner`, `artex-worker` and `artex-egress-proxy` from this checkout. |
| `up` / `down` / `ps` | Start (and wait for `/api/health`), stop (volumes kept), show status. |
| `logs` (`-Lines N`) | Last N lines of the `artex` container log (default 120). |
| `health` | Check `GET /api/health` and `GET /api/ready`. |
| `doctor` | Audit Docker, `.env` guardrails, git state, stack health and local images. |
| `backup` | Dump PostgreSQL and copy `/app/data`, `/app/keys`, `/app/skills` into `backups/<timestamp>/` with `RESTORE.txt`. |
| `check-upstream` | Compare the pinned version with the latest upstream release and `main`. |
| `token` | Print the one-time setup token (fresh installs only). |

## Before each engagement

1. Complete [`ENGAGEMENT.md`](ENGAGEMENT.md): signed authorization, exact in-scope hosts, test accounts, time window, emergency/stop contacts, model-provider data approval.
2. In the console create a **Company** and add scope rows matching section 2 of `ENGAGEMENT.md`.
3. Task settings: **target gate ON**, **Turbo OFF**, sandbox `required`, noise `quiet` for production (or `balanced`), a narrow goal, and concurrency 1–2.
4. Watch the approval queue and traces. Stop immediately if a request leaves scope, the site slows or breaks, third-party systems are touched, or real PII shows up.
5. Export findings with bound evidence, store the report encrypted, run `artex.ps1 backup` if you need a snapshot, then clean up secrets and engagement data per section 7 of `ENGAGEMENT.md`.

## Staying current & supply-chain safety

- Run `.\scripts\artex.ps1 check-upstream` regularly. Upgrade only to a **tagged release**, from source, after reviewing the diff. Do not run unreleased `main` in client work without review.
- **Never pull prebuilt ARTEX images** from Docker Hub or look-alike namespaces. Look-alike forks have shipped prebuilt images with a backdoor in the past; build locally from pinned source instead.
- Keep `artex/.env` private (it is gitignored). Keep the console bound to `127.0.0.1` unless you put it behind a trusted tunnel or reverse proxy.
- Backups contain `keys/secret.key`, the database dump and captured traffic. Without `secret.key`, the encrypted database secrets cannot be restored. Encrypt backups and never commit them.
- Withdrawing a test and tearing down: `docker compose -f docker-compose.yml -f docker-compose.desktop.yml down -v` inside `artex/` deletes the named volumes and all engagement data.

## License and credits

- **This wrapper** (scripts, documentation, templates): GNU Affero General Public License v3.0 — see [`LICENSE`](LICENSE) and [`NOTICE`](NOTICE).
- **Upstream engine:** [ARTEX](https://github.com/BaaRai/ARTEX) by its authors and contributors, licensed AGPL-3.0. ARTEX is not bundled in this repository.
- If you modify ARTEX and let clients interact with it over a network, AGPL section 13 requires offering them the corresponding source.

Aegis Range is an independent wrapper and is not affiliated with or endorsed by the ARTEX maintainers.
