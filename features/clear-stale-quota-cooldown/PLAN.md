# Clear Stale Helper Quota Cooldowns When Live Usage Recovers

Status: Complete

## Outcome + scope

Detect stale credential-wide quota cooldowns in CLIProxyAPI v8 (`quota_blocked: true` with an active `scope: "credential"` quota cooldown) when live upstream usage reports sufficient quota left (`>= PoolOrder.lowPercent` across every reported window), clear them via `POST /v8/management/routing/cooldown/reset`, and update the returned `PoolMember` so `PoolOrder` immediately restores the account.

Non-goals: UI layout or card changes, modifying `Sources/Relaybar/*`, changing CLIProxyAPI itself, or clearing per-model or non-quota cooldowns.

## Sources + coverage

Sources: N/A — user bug report, live CLIProxyAPI v8 `/v8/management/credentials` and `/v8/management/requests/api-call` responses, and CLIProxyAPI `v8.1.8` management API source are the only sources.
Deliverables: None.

## Repository context

Owners: `Sources/RelaybarCore/PoolAPI.swift`, `Sources/RelaybarCore/PoolUsage.swift`, `Tests/RelaybarCoreTests/PoolAPITests.swift`, `Tests/RelaybarCoreTests/PoolUsageTests.swift`.
Same cause: Earlier fix `features/quota-blocked-status/PLAN.md` (commit `198f93e`) stopped marking quota-blocked credentials as signed out and demoted them in `PoolOrder` (helped menu status and failover, did not clear stale helper cooldowns after an early quota reset). Audited every caller of `PoolManagement.credentials()`, `PoolUsage.fetch()`, and `quotaBlocked` across `Sources/` and `Tests/`; `PoolUsage.fetch()` is the sole place that reconciles helper credential state with live upstream usage.
Single source: `PoolManagement.credentials()` and `PoolManagement.resetCooldown(authIndex:)` in `Sources/RelaybarCore/PoolAPI.swift` own decoding credential-scoped quota cooldowns and calling `/v8/management/routing/cooldown/reset`; `PoolUsage.hasFreshQuota(_:)` and `PoolUsage.fetch(management:credentials:)` in `Sources/RelaybarCore/PoolUsage.swift` own stale-cooldown detection and clearing; `PoolOrder.lowPercent` in `Sources/RelaybarCore/PoolOrder.swift` remains the single threshold for sufficient remaining quota.

## Decisions + authorization

Blockers: None.
Handoff: Approval
Authority: Autonomous delivery through build, verification, PR, merge to `main`, and automated GitHub release authorized by the user in chat on 2026-12-02.

## Acceptance + steps

- [x] Decode credential-scoped quota cooldowns (`scope: "credential"`, `reason: "credential_quota"` or `"quota"`) in `PoolManagement.credentials()`, ignore model-only or non-quota cooldowns, and send `POST /v8/management/routing/cooldown/reset` with `{"auth_index": ...}` in `PoolManagement.resetCooldown(authIndex:)` → `Tests/RelaybarCoreTests/PoolAPITests.swift::decodesCredentialQuotaCooldownAndResetsCooldown`
- [x] Clear a stale credential quota cooldown in `PoolUsage.fetch()` when every live window (session, weekly, and extras) has at least `PoolOrder.lowPercent` left, updating the returned `PoolMember` so `PoolOrder.plan` immediately treats it as healthy rather than demoted → `Tests/RelaybarCoreTests/PoolUsageTests.swift::clearsStaleCredentialQuotaCooldownWhenLiveUsageHasRoom`
- [x] Keep genuine or non-credential cooldowns intact in `PoolUsage.fetch()`: do not reset when any window (session, weekly, or extra bucket) is below `PoolOrder.lowPercent`, when live usage returns no windows or fails/expires, when only a model-scoped cooldown is present, or when the reset call fails → `Tests/RelaybarCoreTests/PoolUsageTests.swift::keepsGenuineModelOrFailedCooldownsBlocked`
- [x] Verify against the live CLIProxyAPI v8 helper over the local tunnel and pass all Hard Eng checks → N/A — verified by live `PoolManagement` call under Real service and `python3 .hooks/hard-eng.py check --plan-stage Complete --base origin/main`

## Baseline + execution

Result: Passed
Evidence: Base commit `198f93e` passed `python3 .hooks/hard-eng.py check --plan-stage Draft --base origin/main` (`secrets-history` 0 leaks, `secrets-files` 0 leaks) and `scripts/test.sh` (317 tests in 30 suites in 2.204s, 95% `RelaybarCore` line coverage, minimum 85%).
Execution: Single builder session on branch `fix/clear-stale-quota-cooldown` from `origin/main` (`198f93e`): added failing regression tests first, implemented `PoolAPI` + `PoolUsage` changes, ran focused tests, live CLIProxyAPI v8 probe, `hot-paths`, security review, `check --plan-stage Complete`, and `challenge`, then open PR, merge to `main`, and verify the automated GitHub release.

## Risks + recovery

Resetting a credential cooldown while upstream is still rejecting requests near 100% usage or on a model-specific bucket could cause repeated 429 retries; mitigated by requiring an explicit credential-scoped quota cooldown (`scope: "credential"`, `reason: "credential_quota"` or `"quota"`), non-empty live windows, and `left >= PoolOrder.lowPercent` (10%) on every reported window including Antigravity extras. Older helpers lacking `/v8/management/routing/cooldown/reset` return an HTTP error that `PoolUsage.fetch()` catches cleanly, preserving `quotaBlocked: true`. Security: `resetCooldown` reuses the existing signed local `PoolManagement.call` helper, sends only `auth_index`, and exposes no secrets. Reviewed against `REQ-POOL-RECOVERY` (`docs/requirements.md#req-pool-recovery`): no move, Stop, `pool.json`, or sign-in flow changes. Recovery: revert the commit(s) on the task branch.

## ux_reference

N/A — no UI files or user-facing appearance change; only `Sources/RelaybarCore/` and `Tests/RelaybarCoreTests/` change.

## Verification

Result: Passed
Evidence: Confirmed RED on `198f93e` (`swift test --filter PoolUsageTests` failed on `clearsStaleCredentialQuotaCooldownWhenLiveUsageHasRoom` and `keepsGenuineModelOrFailedCooldownsBlocked` with `resets.count == 0`); after the fix, `swift test --filter "PoolAPITests|PoolUsageTests|PoolOrderTests|PoolAccountsTests"` passed 47 tests in 4 suites in 0.009s, `swift test --filter "PoolAPITests|PoolUsageTests"` passed 21 tests in 2 suites in 0.004s after adding the session-low boundary case, `swift format lint --strict --recursive Package.swift Sources Tests` passed, and `python3 .hooks/hard-eng.py hot-paths Sources/RelaybarCore/PoolAPI.swift Sources/RelaybarCore/PoolUsage.swift` reported 0 findings.
E2E: N/A — no UI files change and stale cooldown recovery is driven by CLIProxyAPI v8 JSON responses; unit tests cover every state transition across `PoolAPI`, `PoolUsage`, and `PoolOrder`, and live helper verification runs under Real service.
Real service: Passed — CLIProxyAPI v8 helper over local tunnel: compiled `RelaybarCore` `PoolManagement.credentials()` decoded 4 live credentials (Antigravity, 2 Claude, Codex) with `quotaBlocked=false` and `credentialQuotaCooldown=false`, `PoolUsage.fetch()` returned live HTTP 200 `.active` windows for all 4 (Antigravity `session=96%/weekly=50%/extras=2`, Claude `weekly=36%` and `weekly=0%`, Codex `weekly=83%`), and `PoolManagement.resetCooldown(authIndex:)` succeeded with HTTP 200 against `/v8/management/routing/cooldown/reset`.
Retro: Escaped base-branch bug on `198f93e` (`PoolUsage.fetch()` did not clear stale credential-wide quota cooldowns in CLIProxyAPI v8 when live upstream usage showed room after an early reset; gate that should have caught it: `Tests/RelaybarCoreTests/PoolUsageTests.swift::clearsStaleCredentialQuotaCooldownWhenLiveUsageHasRoom`) → prevented via `Tests/RelaybarCoreTests/PoolUsageTests.swift::clearsStaleCredentialQuotaCooldownWhenLiveUsageHasRoom` (verified RED on `198f93e` before repair and GREEN after), `Tests/RelaybarCoreTests/PoolUsageTests.swift::keepsGenuineModelOrFailedCooldownsBlocked`, and `Tests/RelaybarCoreTests/PoolAPITests.swift::decodesCredentialQuotaCooldownAndResetsCooldown`; Ready check rejected acceptance bullet without explicit inline not-applicable reason → None — mechanical plan syntax caught immediately by `check --plan-stage Ready`; initial `#expect(members.allSatisfy(\.credential.quotaBlocked))` compile error in Swift Testing macro → None — caught immediately by focused `swift test` before build.

Delivery target: Merge
Delivery: Pending — PR, remote CI checks, merge to `main`, and automated release workflow.
