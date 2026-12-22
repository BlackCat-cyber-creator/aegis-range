# Engagement: <Client name> — <date>

> Fill in and confirm **written authorization** before creating any ARTEX task. If a field is
> unknown or out of scope, it is out of scope.

## 1. Authorization

| Field | Value |
| --- | --- |
| Client / legal entity | |
| Signed authorization / SOW reference | |
| Authorization document stored at (encrypted, outside this repo) | |
| Authorization valid from – to | |
| Tester / company | |
| Client technical contact | |
| Client emergency / stop contact | |
| Our emergency contact | |

## 2. In scope (exact allowlist for ARTEX company scope)

List every root domain, subdomain, URL, IP/CIDR, API base URL, and mobile/desktop endpoint that
may be tested. Wildcards are allowed only if the client authorized them explicitly in writing.

| Type | Target | Notes |
| --- | --- | --- |
| domain | | |
| url / api | | |
| ip / cidr | | |

Scope changes need fresh **written** client approval (email/ticket reference) before the ARTEX scope
rows are edited. When in doubt, leave it out.

Test accounts (use only accounts the client provided):

| Role | Username / email | Secret storage reference | Notes |
| --- | --- | --- | --- |
| | | | |

## 3. Explicitly out of scope

- Third-party services (payment processors, email/SMS, SSO providers, analytics, CDNs) unless
  listed above.
- Denial of service, stress/load testing, brute force beyond agreed thresholds.
- Social engineering, phishing, physical access.
- Destructive actions (data deletion, account takeover lockout, config changes) unless separately
  approved in writing.
- Other clients/tenants sharing the same infrastructure.
- Anything not listed in section 2.

## 4. Rules of engagement

| Item | Agreed value |
| --- | --- |
| Testing window | |
| Allowed noise profile (`quiet` / `balanced`) | `quiet` for production |
| Max workers / concurrency | 1–2 |
| Token / turn budgets (task & intent) | |
| Maintenance / freeze windows | |
| Data handling (PII, secrets, screenshots) | Need-to-know; encrypted at rest; delete after report |
| LLM provider approved to process client traffic/evidence (e.g., OpenCode Go → DeepSeek, Regions = Global) | |
| Reporting channel | |
| Emergency stop procedure | Stop task in ARTEX + notify client contact immediately |

## 5. ARTEX task checklist

- [ ] Authorization recorded above and signed document stored securely (not in this repo).
- [ ] Company created in ARTEX with scope rows matching section 2.
- [ ] Task goal written narrowly (e.g., "Assess the client's customer portal at https://app.example.com
      for OWASP Top 10 issues and auth/session flaws; prove findings with captured traffic").
- [ ] Target gate ON; scope/deny rules active.
- [ ] Turbo mode OFF; interception approvals require a human.
- [ ] Sandbox required; console bound to `127.0.0.1`.
- [ ] Noise profile `quiet`/`balanced`; workers 1–2; budgets set in `artex/.env` if needed.
- [ ] Shared browser off unless a client-approved manual login/2FA hand-off is required.
- [ ] LLM profile verified (OpenCode Go `deepseek-v4.1-flash`, session header Automatic).

## 6. Stop conditions

Stop the task and contact the client if: a request leaves scope, the site becomes slow or
unavailable, a real destructive effect is possible, third-party systems are touched, or
sensitive personal data beyond a minimal proof is encountered.

## 7. Post-engagement cleanup

- [ ] Export findings + evidence; store report with agreed encryption/access controls.
- [ ] Stop stack and remove engagement data if required
      (`docker compose -f docker-compose.yml -f docker-compose.desktop.yml down -v` after backup).
- [ ] Rotate any credentials/API keys shared during the test.
- [ ] Remove local backup copies (`backups/`, which hold `keys/secret.key`, the DB and captured traffic)
      once the encrypted report is safely stored.
- [ ] Retain only the evidence the client agreed to, per retention policy.
