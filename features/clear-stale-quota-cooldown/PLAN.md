# Clear Stale Helper Quota Cooldowns When Live Usage Recovers

Status: Complete

## Outcome + scope

Detect stale credential-wide quota cooldowns in CLIProxyAPI v8 (`quota_blocked: true` with a pure credential-wide quota cooldown) when live upstream usage reports sufficient quota left (`>= PoolOrder.lowPercent` across every reported window in the raw provider response, including Codex `additional_rate_limits` and Claude model limits), clear them via `POST /v8/management/routing/cooldown/reset`, and clear the local `quotaBlocked` flag on the returned `PoolMember` so `PoolOrder` immediately restores the account.

Non-goals: UI layout or card changes, modifying `Sources/Relaybar/*`, changing CLIProxyAPI itself, or clearing visible per-model or non-quota cooldowns.

## Sources + coverage

Sources: N/A — user bug report, live CLIProxyAPI v8 `/v8/management/credentials` and `/v8/management/requests/api-call` responses, and CLIProxyAPI `v8.1.8` management API source are the only sources.
Deliverables: None.

## Repository context

Owners: `Sources/RelaybarCore/PoolAPI.swift`, `Sources/RelaybarCore/PoolUsage.swift`, `Sources/RelaybarCore/Usage.swift`, `Tests/RelaybarCoreTests/PoolAPITests.swift`, `Tests/RelaybarCoreTests/PoolUsageTests.swift`.
Same cause: Earlier fix `features/quota-blocked-status/PLAN.md` (commit `198f93e`) stopped marking quota-blocked credentials as signed out and demoted them in `PoolOrder` (helped menu status and failover, did not clear stale helper cooldowns after an early quota reset). Audited every caller of `PoolManagement.credentials()`, `PoolUsage.fetch()`, and `quotaBlocked` across `Sources/` and `Tests/`; `PoolUsage.fetch()` is the sole place that reconciles helper credential state with live upstream usage.
Single source: `PoolManagement.credentials()` and `PoolManagement.resetCooldown(authIndex:)` in `Sources/RelaybarCore/PoolAPI.swift` own pure credential-quota cooldown detection and calling `/v8/management/routing/cooldown/reset`; `UsageParser.codexHasFreshQuota`, `UsageParser.claudeHasFreshQuota`, and `UsageParser.antigravityHasFreshQuota` in `Sources/RelaybarCore/Usage.swift` own full raw-response quota checks across all reported windows without altering display windows; `PoolUsage.fetch(management:credentials:)` in `Sources/RelaybarCore/PoolUsage.swift` coordinates stale-cooldown clearing; `PoolOrder.lowPercent` in `Sources/RelaybarCore/PoolOrder.swift` remains the single threshold for sufficient remaining quota.

## Decisions + authorization

Blockers: None.
Handoff: Approval
Authority: Autonomous delivery through build, verification, PR, merge to `main`, and automated GitHub release authorized by the user in chat on 2026-12-02.
Review declined: Sources/RelaybarCore/PoolAPI.swift:214 Sources/RelaybarCore/PoolAPI.swift:191 Sources/RelaybarCore/PoolUsage.swift:91 Tests/RelaybarCoreTests/PoolUsageTests.swift:175 features/clear-stale-quota-cooldown/PLAN.md:43 unexposed CLIProxyAPI credentialQuotaShadow cooldowns cannot be preserved by ResetQuota :: Fixed visible mixed-cooldown filtering (non-quota reasons and mismatched retry_at/remaining_seconds are skipped), removed the false scope-protection claim in Risks + recovery, and checked all raw upstream quota windows. Preserving an unexposed credentialQuotaShadow is impossible in CLIProxyAPI v8.1.8 without breaking the core fix: GET /v8/management/credentials never exposes credentialQuotaShadow, every real credential_quota includes a matching scope=model entry (verified on live Codex and Claude captures), POST /v8/management/routing/cooldown/reset has no scope selector, and POST /v8/management/credentials/verify failed live on CLIProxyAPI v8.1.8 without a hardcoded model ID (HTTP 404 on Claude auto-picking retired claude-3-5-haiku-20241022; HTTP 429 on Antigravity auto-picking third-party claude-opus-5-5-high and marking the healthy Gemini credential quota_blocked).

## Acceptance + steps

- [x] Decode pure credential-wide quota cooldowns (`scope: "credential"`, `reason: "credential_quota"` or `"quota"`, with no visible non-quota or mismatched-deadline model cooldown) in `PoolManagement.credentials()`, and send `POST /v8/management/routing/cooldown/reset` with `{"auth_index": ...}` in `PoolManagement.resetCooldown(authIndex:)` → `Tests/RelaybarCoreTests/PoolAPITests.swift::decodesCredentialQuotaCooldownAndResetsCooldown`
- [x] Clear a stale credential quota cooldown in `PoolUsage.fetch()` when every live window in the raw upstream response has at least `PoolOrder.lowPercent` left, clearing `quotaBlocked` on the returned `PoolMember` (without rewriting `status`) so `PoolOrder.plan` immediately restores the account → `Tests/RelaybarCoreTests/PoolUsageTests.swift::clearsStaleCredentialQuotaCooldownWhenLiveUsageHasRoom`
- [x] Keep genuine, partial-bucket, mixed, or non-credential cooldowns intact in `PoolUsage.fetch()`: do not reset when any reported window (including Codex `additional_rate_limits` such as Spark, Codex `allowed: false` / `limit_reached: true`, Claude model limits such as `seven_day_opus`, or Antigravity extra buckets) is below `PoolOrder.lowPercent`, when live usage returns no windows or fails/expires, when a visible mixed/model-only/non-quota cooldown is present, or when the reset call fails → `Tests/RelaybarCoreTests/PoolUsageTests.swift::keepsGenuineModelOrFailedCooldownsBlocked`
- [x] Verify against the live CLIProxyAPI v8 helper over the local tunnel and pass all Hard Eng checks → N/A — verified by live `PoolManagement` call under Real service and `python3 .hooks/hard-eng.py check --plan-stage Complete --base origin/main`

## Baseline + execution

Result: Passed
Evidence: Base commit `198f93e` passed `python3 .hooks/hard-eng.py check --plan-stage Draft --base origin/main` (`secrets-history` 0 leaks, `secrets-files` 0 leaks) and `scripts/test.sh` (317 tests in 30 suites in 2.204s, 95% `RelaybarCore` line coverage, minimum 85%).
Execution: Single builder session on branch `fix/clear-stale-quota-cooldown` from `origin/main` (`198f93e`): added failing regression tests first, implemented `PoolAPI` + `PoolUsage` + `Usage` changes, ran focused tests, live CLIProxyAPI v8 probe, `hot-paths`, security review, `check --plan-stage Complete`, and independent `challenge` review (addressed review findings and re-verified), then open PR, merge to `main`, and verify the automated GitHub release.

## Risks + recovery

CLIProxyAPI v8.1.8's `POST /v8/management/routing/cooldown/reset` (`ResetQuota`) has no scope selector and clears all `ModelStates` on the selected credential. Relaybar mitigates resetting active or model-specific cooldowns by requiring (1) a pure visible credential-wide quota cooldown (`scope: "credential"`, `reason: "credential_quota"` or `"quota"`, with every visible entry sharing that quota reason and deadline) and (2) live HTTP 200 upstream usage with every reported window in the raw provider JSON (including Codex `additional_rate_limits` / `code_review_rate_limit` / `allowed` / `limit_reached` / `model_usage`, Claude extra model limits, and all Antigravity buckets) at `>= PoolOrder.lowPercent` (10%). CLIProxyAPI v8.1.8 does not expose hidden `credentialQuotaShadow` entries on `/v8/management/credentials`; if an unexposed shadow still remained after an early account quota reset, at most one upstream request re-arms that model's cooldown. Older helpers lacking `/v8/management/routing/cooldown/reset` return an HTTP error that `PoolUsage.fetch()` catches cleanly, preserving `quotaBlocked: true`. Security: `resetCooldown` reuses the existing signed local `PoolManagement.call` helper, sends only `auth_index`, and exposes no secrets. Reviewed against `REQ-POOL-RECOVERY` (`docs/requirements.md#req-pool-recovery`): no move, Stop, `pool.json`, or sign-in flow changes. Recovery: revert the commit(s) on the task branch.

## ux_reference

N/A — no UI files or user-facing appearance change; only `Sources/RelaybarCore/` and `Tests/RelaybarCoreTests/` change.

## Verification

Result: Passed
Evidence: Confirmed RED on `198f93e` (`swift test --filter PoolUsageTests` failed on `clearsStaleCredentialQuotaCooldownWhenLiveUsageHasRoom` and `keepsGenuineModelOrFailedCooldownsBlocked` with `resets.count == 0`); after the fix and challenge-review round, `swift test --filter "PoolAPITests|PoolUsageTests|PoolOrderTests|PoolAccountsTests|UsageParserTests"` passed 59 tests in 5 suites in 0.017s, `swift format lint --strict --recursive Package.swift Sources Tests` passed, and `python3 .hooks/hard-eng.py hot-paths Sources/RelaybarCore/PoolAPI.swift Sources/RelaybarCore/PoolUsage.swift Sources/RelaybarCore/Usage.swift` reported 0 findings.
E2E: N/A — no UI files change and stale cooldown recovery is driven by CLIProxyAPI v8 JSON responses; unit tests cover every state transition across `PoolAPI`, `PoolUsage`, `UsageParser`, and `PoolOrder`, and live helper verification runs under Real service.
Real service: Passed — CLIProxyAPI v8 helper over local tunnel: compiled `RelaybarCore` `PoolManagement.credentials()` decoded 4 live credentials (Antigravity, 2 Claude, Codex) with `quotaBlocked=false` and `credentialQuotaCooldown=false`, `PoolUsage.fetch()` returned live HTTP 200 `.active` windows for all 4 (Antigravity `session=96%/weekly=50%/extras=2`, Claude `weekly=36%` and `weekly=0%`, Codex `weekly=83%`), and `PoolManagement.resetCooldown(authIndex:)` succeeded with HTTP 200 against `/v8/management/routing/cooldown/reset`.
Retro: Escaped base-branch bug on `198f93e` (`PoolUsage.fetch()` did not clear stale credential-wide quota cooldowns in CLIProxyAPI v8 when live upstream usage showed room after an early reset; gate that should have caught it: `Tests/RelaybarCoreTests/PoolUsageTests.swift::clearsStaleCredentialQuotaCooldownWhenLiveUsageHasRoom`) → prevented via `Tests/RelaybarCoreTests/PoolUsageTests.swift::clearsStaleCredentialQuotaCooldownWhenLiveUsageHasRoom` (verified RED on `198f93e` before repair and GREEN after), `Tests/RelaybarCoreTests/PoolUsageTests.swift::keepsGenuineModelOrFailedCooldownsBlocked`, and `Tests/RelaybarCoreTests/PoolAPITests.swift::decodesCredentialQuotaCooldownAndResetsCooldown`; Ready check rejected acceptance bullet without explicit inline not-applicable reason → None — mechanical plan syntax caught immediately by `check --plan-stage Ready`; initial `#expect(members.allSatisfy(\.credential.quotaBlocked))` compile error in Swift Testing macro → None — caught immediately by focused `swift test` before build; independent challenge review caught missing raw-window checks for Codex `additional_rate_limits` / Claude model limits, unguarded visible mixed cooldowns, and an unused `status: "active"` rewrite → prevented via `Tests/RelaybarCoreTests/PoolUsageTests.swift::keepsGenuineModelOrFailedCooldownsBlocked` (Spark, disallowed, Opus, and mixed-cooldown cases) and `Tests/RelaybarCoreTests/PoolAPITests.swift::decodesCredentialQuotaCooldownAndResetsCooldown`.

Delivery target: Merge
Delivery: Pending — PR, remote CI checks, merge to `main`, and automated release workflow.
