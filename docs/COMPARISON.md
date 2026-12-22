# Where this project stands in the redteam niche

Snapshot taken **2026-12-19** from the GitHub API / public READMEs of the upstream repo and its peer
projects. Star counts and commit counts move daily; treat them as relative signal, not gospel.

Two levels matter:

1. **Our base platform** — ARTEX v0.7.2 (upstream `BaaRai/ARTEX`) versus the rest of the niche.
2. **Our wrapper** — this repository (pinning, `.env` guardrails, `scripts/artex.ps1`, `ENGAGEMENT.md`)
   versus just cloning upstream.

---

## 1. The landscape at a glance

| Project | Stars | License | Shape | Last push | Notes (from its README) |
| --- | ---: | --- | --- | --- | --- |
| **Strix** (`usestrix/strix`) | ~81k | Apache-2.0 | Open-source AI pentest agents + hosted cloud | 2026-12-18 | Graph of agents, PoC validation, CI/CD + GitHub Actions, auto-fix PRs, "use from your coding agent". |
| **Shannon** (`KeygraphHQ/shannon`) | ~55k | AGPL-3.0 | White-box AI pentester for web apps/APIs | 2026-12-18 | Source-code analysis → real exploits, "No exploit, no report", `npx @keygraph/shannon`, GitHub Actions. |
| **ARTEX** (`BaaRai/ARTEX`) — **our base** | ~46k | AGPL-3.0 | Self-hosted engagement platform (Go + Next.js + Postgres) | 2026-12-18 | Dual graph (assets + exploration), sandboxed workers, recording proxy, verified findings, approval gate, budgets, noise governor, reports. |
| **PentAGI** (`vxcontrol/pentagi`) | ~37k | MIT | Autonomous multi-agent pentest system (Docker sandbox, web UI) | 2026-12-08 | Named agent team (planner, pentester, coder, searcher, reporter…), 20+ tools, wide model support. |
| **Decepticon** (`BitterSecurity/Decepticon`) | ~20k | Apache-2.0 | Autonomous red-team agent (Python CLI + Compose, Rust port in progress) | 2026-12-18 | Self-reported 102/104 on the XBOW set (with challenge tags given as hints). |
| **PentestGPT** (`GreyDGL/PentestGPT`) | ~17k | MIT | Research-backed pentest agent framework | 2026-07-14 | Historical XBOW experiment 90/104; less active lately. |
| **HexStrike AI** (`0x4m4/hexstrike-ai`) | ~15k | MIT | MCP server exposing 150+ security tools to any LLM | 2026-08-03 | Tool bridge, not a full engagement platform; stale since August. |
| **CAI** (`aliasrobotics/cai`) | ~10k | custom | Cybersecurity AI framework | 2026-08-22 | Research framework; also used for AI/agent security. |
| **RedAmon** (`samugit83/redamon`) | ~3.8k | MIT | Self-hosted graph-native pentest platform | 2026-12-18 | Attack-surface graph, Kali sandbox, human approval gates, fix PRs, MCP both ways; self-reported 101/104 XBOW black-box with full transcripts. |
| **Pentest-Swarm-AI** (`Armur-Ai/Pentest-Swarm-AI`) | ~3.7k | AGPL-3.0 | Go swarm of recon/exploit/report agents | 2026-12-16 | Non-LLM verification oracles (OOB/diff/timing), "open-source XBOW alternative", alpha. |
| **PentestAgent** (`GH05TCREW/pentestagent`) | ~3.4k | MIT | Python agent framework (TUI, playbooks) | 2026-12-07 | Black-box bug bounty / red-team workflows. |
| **Xalgorix** (`xalgorix/xalgorix`) | ~1.6k | Apache-2.0 | Go CLI agent, 22-phase pentests | 2026-12-18 | Exploit-verifies findings, CVSS PDF reports, self-hosted or cloud. |
| **XBOW** | — | closed | Commercial SaaS pentester (benchmark author) | — | Publishes the 104-challenge web benchmark, now largely saturated/deprecated; pricing per engagement. |

ARTEX is the **#3 most-starred open-source project** in this niche and one of the most active: the
upstream repo shows ~1,000 PRs and ~300 issues touched in the last 30 days, 1,700 commits by the lead
maintainer, and 27 security advisories published on 2026-12-14 (all affecting `<= 0.7.1`, so fixed in
v0.7.2; 58 advisories total across releases).

---

## 2. Where we gain

**Evidence and verification depth.** ARTEX is built around provable findings, not chat output:
findings carry a POE level and a `verified` status that requires a bound proof/verification response and
verbatim evidence quotes from a recorded body; a retest agent re-runs findings. Few peers bind findings
to captured request/response traffic this tightly (RedAmon and Pentest-Swarm advertise oracle-based
verification, Strix validates PoCs; ARTEX does it inside a recording proxy + graph ledger).

**Sandbox and network control.** Per-task disposable worker containers with read-only root, no keys,
no DB, an operator-owned **egress allowlist proxy**, a never-list for metadata/loopback/other tasks' nets,
and the recording proxy chained behind it. On top: a target gate, an interception/approval queue that
records *who* decided (`human`/`rule`/`model`/`system`/`turbo`), hard task/intent token & turn budgets,
and a target **noise governor** (token bucket, per-host in-flight caps, 429/503 backoff, GET dedupe, low-
and-slow flags for nmap/nuclei/ffuf/sqlmap/…). This is the strongest *operator-control* story in the
open-source field and the main reason to run ARTEX for client work rather than a developer-oriented
agent.

**Engagement platform, not just a scanner.** Companies with frozen scope, a shared asset graph reused
across tasks (domain → subdomain → service → endpoint), a coverage ledger and graph, task templates and
archives, reports/exports, HAR import/export, browser extension for authenticated sessions, opt-in
shared browser with human take-over, MCP servers, skills, workspace, encrypted S3 archives, optional
Ghidra static analysis, multi-LLM profiles with failover, per-call token accounting. Competitors have
pieces; none has the whole set.

**Source-only supply chain and an operator wrapper.** We never pull prebuilt ARTEX images (a look-alike
fork shipped a backdoor only inside its image), pin bases by digest, pin the app to a tagged source
release, audit `.env` with `artex.ps1 doctor`, enforce budgets, keep secrets gitignored, test backups,
and ship `ENGAGEMENT.md` for authorization/scope/stop conditions. Upstream alone gives none of this.

**Security process.** Twenty-seven advisories published together on 2026-12-14, all fixed in v0.7.2 —
from sandbox egress bypasses and SSRF to world-readable traffic index and archive symlink leaks. That
is a real disclosure pipeline, which is more than most peers publish.

---

## 3. Where we lose

**1. We are pinned to v0.7.2 and 98 commits behind upstream `main`.**
`check-upstream` (run 2026-12-19) shows `main` ahead by 98 commits with no newer tag yet. Missing on
v0.7.2, among others:

- security hardening: sandbox egress on `target_fingerprint` + scope/workspace checks (`1044606`),
  shared-browser / credential-probe / scope-attribution / Docker task-bridge hardening (`64b5e5d`),
  runner-token validation (`f30b1c2`), key file modes and sealed-value verification (`de53ad8`,
  `c64a958`), Landlock filesystem policies in workers (`3dcf05d`, `e800bf4`, `ee276d0`), sandbox exec
  stream isolation (`96b7b5d`), retest verdict no longer self-upgrades a finding to `verified`
  (`2157269`);
- reliability: bounded LLM headers/idle streams (`921bdf9`, the fix for our open issue #1565);
- capability: Android APK static surface + ADB broker, `RawHTTP`/`RaceHTTP` wire tools, BOLA analyzer
  and blind diff oracle, passive AI/LLM/RAG/MCP surface detector, passive signal analyzer, DNSLog
  OOB attribution, symbolic-chain perceptor + stagnation early stop, opt-in JEPA scoring sidecar,
  headed shared-browser mode, OpenTelemetry spans, new locales.

Root cause: fast-moving upstream (v0.7.2 was cut 5 days before this snapshot) + our rule to run only
tagged releases + no release since. The rule is right for client safety; the gap is that nothing was
watching it.

**2. Mindshare and benchmark visibility.**
Strix (~81k★) and Shannon (~55k★) dominate community attention; ARTEX is third (~46k★). ARTEX has no
published XBOW score (it ships a harness in `docs/XBOW_BENCHMARK.md`, results kept out of the repo).
Public claims around it are thin or mixed: 1st place in Baidu's Agent+ final (Sept 2026) per community
trackers, but single-run vendor/community tests reported fewer issues than compared tools. Everywhere
in this niche benchmarks are weak, self-reported evidence anyway — the XBOW set is considered saturated
and its own maintainers deprecated it — so this is a perception loss more than a proven capability loss.

**3. Workflow fit versus developer/CI-first tools.**
Strix and Shannon are built to run in CI or against a pull request (GitHub Actions, one-line `npx` or
`pipx` install, SARIF output, severity gates). Their strongest extras are partly commercial: Shannon
OSS is **white-box only** (needs the target's source repo; black-box mode, SCA/secrets, finding
management, fix PRs, SSO/RBAC are Pro/Enterprise), and Strix's one-click autofix PRs, SSO and
compliance reports are Cloud/Enterprise — the OSS CLI still ships Caido proxy, Playwright, a Python PoC
runtime, MCP support and quick/diff scan modes. RedAmon opens fix PRs too. Both pull prebuilt worker
images from registries, which our supply-chain rule avoids for ARTEX. ARTEX is an engagement console:
no native PR fixing, heavier to run (7.5 GB image, Docker Desktop + Postgres, named volumes, first-run
setup token), no npx one-liner, and no CI integration. For "scan this PR every push" ARTEX is the wrong
tool; for "run an authorized client engagement with evidence" it is the right one — and for a client
without source code, Shannon OSS is not applicable at all.

**4. Single LLM, coding-plan quota.**
We run one active profile: OpenCode Go `deepseek-v4.1-flash`. OpenCode Go is tuned for coding-agent
traffic and monitors for abuse; a long autonomous pentest loop can hit 5-hour/weekly/monthly limits or
throttling. There is no failover profile configured and no validated local model (upstream issue #1334
is still open on local-model compatibility). Client data/evidence passes through the provider (DeepSeek
zero-retention only stated through 2026-12-31). Peers advertise any model including Ollama/LM Studio
out of the box.

**5. Open upstream bugs that touch us.**
On `main` as of this snapshot, still open: **#1684** (P1) HTTPS egress proxy hop uses
`InsecureSkipVerify`; **#1296** (P1) `WebFetch` bypasses the sandbox egress gate when the recording
proxy is empty; plus feature gaps like finding soft-delete (#1522) and structured finding relations
(#1520). On v0.7.2 we additionally lack the #1565 LLM timeout fix. None is a reason to panic on a
loopback-bound single-operator box, but they matter for client-facing safety claims.

**6. Team/enterprise gaps and reputation drag.**
No SSO/OIDC/SAML/SCIM or roles/groups yet (open upstream issue); multi-user auth only landed as a
foundation in v0.7.2. Single-operator is the assumption. Separately, the original `Autumn-27/ARTEX`
repo was withdrawn in October 2026 after real-world abuse, so some third-party comparison pages still
describe ARTEX as an "attacker framework" or "withdrawn". Our written-authorized-use framing,
source-only pinning and `ENGAGEMENT.md` exist partly to answer that.

**7. Build and network friction.**
Our local build commit points Go modules at third-party mirrors (`proxy.golang.com.cn`, `goproxy.cn`)
because `proxy.golang.org` is ~50 KB/s here. Checksums still verify via `go.sum` +
`sum.golang.google.cn`, but it is an extra trust footnote and a commit we must re-apply on each
upgrade. Docker Desktop data lives in named volumes, so host-side backup/restore is manual (we now
script it). Builds are slow enough that we should not rebuild casually.

---

## 4. What to do about it (in order)

| Priority | Action | Why |
| --- | --- | --- |
| High | Upgrade to the next **tagged** release as soon as it exists (or ask upstream to cut v0.7.3); run `scripts\artex.ps1 check-upstream` weekly. | Closes the 98-commit gap incl. security hardening, Landlock, #1565 fix. |
| High | Add a second LLM profile (different provider or local Ollama) and put it in the task LLM chain as failover; keep `deepseek-v4.1-flash` as primary. | Removes the single quota/provider point of failure; gives a local path for sensitive clients. |
| High | Keep per-engagement settings: target gate ON, Turbo OFF, `quiet` noise for production, workers 1–2, budgets (now enabled in `.env`: 4M tokens / 250 turns per task, 500k / 50 per intent). | Spend, noise and scope safety on client sites. |
| Medium | Keep ARTEX as the engagement platform. Add Strix (any target) or Shannon (only when the client provides source on a staging target) as a second opinion or for PR-level CI gating — not as a replacement. | They are complements for different jobs; nobody else offers ARTEX's scope/evidence/approval stack for black-box client work. |
| Medium | Do not rely on WebFetch in scoped client tasks until #1296 is fixed on our version; keep an eye on #1684 (HTTPS proxies) before configuring a global HTTPS egress proxy. | Open P1 bugs. |
| Medium | When publishing results, use our own evidence-backed report; XBOW scores are saturated and nobody needs another one. | Niche benchmarks no longer rank tools credibly. |
| Low | Revisit SSO/multi-user when the wrapper serves more than one operator; follow upstream roadmap. | Team use is not supported yet. |

---

## Sources

- Upstream repo and API: <https://github.com/BaaRai/ARTEX> (repo metadata, releases, compare
  `v0.7.2...main`, security advisories, issues, contributors — fetched 2026-12-19).
- Peer repos: `usestrix/strix`, `KeygraphHQ/shannon`, `vxcontrol/pentagi`, `BitterSecurity/Decepticon`,
  `GreyDGL/PentestGPT`, `0x4m4/hexstrike-ai`, `aliasrobotics/cai`, `samugit83/redamon`,
  `Armur-Ai/Pentest-Swarm-AI`, `GH05TCREW/pentestagent`, `xalgorix/xalgorix` (GitHub API + READMEs,
  2026-12-19).
- Community tracking: artex.sh guides ("How good is ARTEX?", "Why XBOW scores no longer rank pentest
  agents"), Armur AI and Strix comparison pages (vendor-authored; read with that in mind).
- Local evidence: `git -C artex log`, `scripts\artex.ps1 check-upstream`, `scripts\artex.ps1 doctor`.
