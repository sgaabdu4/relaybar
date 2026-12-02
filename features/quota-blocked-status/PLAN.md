# Stop Marking Quota-Blocked Pool Accounts as Signed Out

Status: Complete

## Outcome + scope

Fix an escaped base-branch bug in `PoolCredential.needsSignIn` where CLIProxyAPI v8 credentials on quota cooldown (`status: "error"`, `requires_sign_in: false`, `quota_blocked: true`) are marked `.signedOut` and skipped during usage polling, and demote quota-blocked credentials behind healthy peers in `PoolOrder.nearlyUsedUp`.

Non-goals: UI layout or card badge changes, modifying `Sources/Relaybar/*`, or changing CLIProxyAPI cooldown rules.

## Sources + coverage

Sources: N/A — user bug report and live CLIProxyAPI v8 `/v8/management/credentials` response are the only sources.

## Repository context

Owners: `Sources/RelaybarCore/PoolAPI.swift`, `Sources/RelaybarCore/PoolOrder.swift`, `Tests/RelaybarCoreTests/PoolAPITests.swift`, `Tests/RelaybarCoreTests/PoolUsageTests.swift`, `Tests/RelaybarCoreTests/PoolOrderTests.swift`, `Tests/RelaybarCoreTests/PoolAccountsTests.swift`.
Same cause: Audited every `.status`, `needsSignIn`, `.signedOut`, and `PoolCredential` reference across `Sources/` and `Tests/`; no earlier fix existed for this cause, and `PoolCredential.needsSignIn` in `Sources/RelaybarCore/PoolAPI.swift` is the sole place classifying helper credential status into sign-in state (fed into `PoolUsage.member`, `PoolUsage.fetch`, `PoolAccounts.rows`, `PoolAccounts.canPause`, `PoolOrder`, and `PoolController`), while `PoolOrder.nearlyUsedUp` in `Sources/RelaybarCore/PoolOrder.swift` is the sole place demoting exhausted accounts behind healthy peers.
Single source: `PoolCredential.needsSignIn` in `Sources/RelaybarCore/PoolAPI.swift` owns sign-in-required detection for helper credentials; `PoolManagement.credentials()` in `Sources/RelaybarCore/PoolAPI.swift` owns parsing `requires_sign_in` and `quota_blocked`; `PoolOrder.nearlyUsedUp` in `Sources/RelaybarCore/PoolOrder.swift` owns demoting low-quota and quota-blocked serving accounts.

## Decisions + authorization

Blockers: None.
Handoff: Approval
Authority: Autonomous delivery through fix, verification, PR, merge to `main`, and new GitHub release authorized by the user in chat on 2026-12-02.

## Acceptance + steps

- [x] Decode `requires_sign_in` and `quota_blocked` in `PoolManagement.credentials()` and classify `PoolCredential.needsSignIn` so `requires_sign_in: false` with `status: "error"` (including `quota_blocked: true`) returns `false`, `requires_sign_in: true` or explicit auth-failure statuses (`expired`, `unauthorized`, `invalid`) return `true`, and legacy helpers omitting `requires_sign_in` still treat `status: "error"` as `true` → `Tests/RelaybarCoreTests/PoolAPITests.swift::decodesSignInAndQuotaFlagsFromCredentials`
- [x] Keep polling usage and report `.active` for quota-blocked credentials (`status: "error"`, `requires_sign_in: false`, `quota_blocked: true`), while still flagging `requires_sign_in: true` or HTTP 401/403 `.expired` usage responses as `.signedOut` → `Tests/RelaybarCoreTests/PoolUsageTests.swift::keepsPollingQuotaBlockedMembersAndFlagsExpiredOnes`
- [x] Keep quota-blocked accounts `.active` in `PoolAccounts.rows` and eligible in `PoolAccounts.canPause` so healthy peers remain pausable → `Tests/RelaybarCoreTests/PoolAccountsTests.swift::treatsQuotaBlockedAccountsAsActiveAndPausable`
- [x] Demote serving `quotaBlocked` members behind healthy peers in `PoolOrder.plan` (manual and automatic modes) while keeping a lone quota-blocked account `inUse` → `Tests/RelaybarCoreTests/PoolOrderTests.swift::demotesQuotaBlockedAccountsBehindHealthyPeers`
- [x] Verify live against the running CLIProxyAPI v8 helper and pass all Hard Eng build checks → N/A — verified by live `PoolManagement` call under Real service and `python3 .hooks/hard-eng.py check --plan-stage Complete --base origin/main`

## Baseline + execution

Result: Passed
Evidence: Base commit `7db21c1` passed `python3 .hooks/hard-eng.py check --plan-stage Draft --base origin/main` (secrets-history and secrets-files 0 leaks) and `scripts/test.sh` (313 tests in 30 suites in 2.181s, 95% `RelaybarCore` line coverage, minimum 85%). Running the new regression test `keepsPollingQuotaBlockedMembersAndFlagsExpiredOnes` on `7db21c1` before the fix failed as expected (both quota-blocked Claude and Codex members returned `.signedOut` and 0 usage API calls were sent).
Execution: Single builder session on branch `feature/154aa2ea` from `origin/main` (`7db21c1`): verified baseline, confirmed failing regression test on base behavior, implemented `PoolAPI` and `PoolOrder` fixes, ran focused tests, live CLIProxyAPI v8 probe, security review, `hard-eng.py check --plan-stage Complete`, and `hard-eng.py challenge`, then open PR with `## What's New`, merge to `main`, and verify the automated GitHub release.

## Risks + recovery

A credential with `status: "error"` and `requires_sign_in: false` whose token actually became invalid before automatic renewal runs will now issue one usage API call instead of immediately assuming `.signedOut`; if upstream returns HTTP 401/403, `PoolUsage.member` still marks it `.signedOut`. Older CLIProxyAPI helpers that omit `requires_sign_in` and `quota_blocked` retain existing fallback behavior for `status: "error"`. Reviewed against `REQ-POOL-RECOVERY` (`docs/requirements.md#req-pool-recovery`): no move, Stop, `pool.json` persistence, or sign-in session paths change. Security review of `PoolManagement.credentials()`, `PoolCredential.needsSignIn`, and `PoolUsage.fetch()` confirmed `requires_sign_in: true`, explicit auth-failure statuses, and upstream HTTP 401/403 responses still enforce `.signedOut` with zero secret or token exposure. Recovery: revert the commits on `main`.

## ux_reference

N/A — no UI files or user-facing appearance changed; only `Sources/RelaybarCore/` and `Tests/RelaybarCoreTests/` change.

## Verification

Result: Passed
Evidence: Confirmed RED on `7db21c1` (`swift test --filter keepsPollingQuotaBlockedMembersAndFlagsExpiredOnes` failed with both quota-blocked members marked `.signedOut` and 0 usage API calls); after the fix, `swift test --filter "PoolAPITests|PoolUsageTests|PoolAccountsTests|PoolOrderTests"` passed all 44 tests in 4 suites in 0.010s, `swift format lint --strict --recursive Package.swift Sources Tests` passed, `python3 .hooks/hard-eng.py hot-paths Sources/RelaybarCore/PoolAPI.swift Sources/RelaybarCore/PoolOrder.swift` reported 0 findings, and `python3 .hooks/hard-eng.py check --plan-stage Complete --base origin/main` passed all gates (317 tests in 30 suites in 2.368s, 95% `RelaybarCore` line coverage, 21 MB footprint, 0.04 s idle CPU, 0 Semgrep/secret/OSV/shellcheck/actionlint/zizmor findings).
E2E: N/A — no UI files change and pooled card state is driven by CLIProxyAPI v8 JSON responses; unit tests cover every state transition across `PoolAPI`, `PoolUsage`, `PoolAccounts`, and `PoolOrder`, `scripts/efficiency.sh` exercises the built macOS app, and live helper verification ran under Real service.
Real service: Passed — Live CLIProxyAPI v8 helper over local tunnel: compiled `RelaybarCore` `PoolManagement.credentials()` decoded 4 credentials including one quota-blocked Claude (`status=error`, `requiresSignIn=false`, `quotaBlocked=true`, `needsSignIn=false`) and one quota-blocked Codex (`status=error`, `requiresSignIn=false`, `quotaBlocked=true`, `needsSignIn=false`); `PoolUsage.fetch()` polled all 4 and returned `.active` with live HTTP 200 usage (`weekly=0%` for the quota-blocked Claude account, `weekly=42%` for the healthy Claude account, `weekly=88%` for Codex, and `session=91%/weekly=53%` for Antigravity); `PoolOrder.plan()` placed the healthy Claude account in use ahead of the quota-blocked peer and kept the lone Codex account in use.
Retro: Escaped base-branch bug on `7db21c1` (initial pool tests assumed legacy `status: "error"` always meant signed out and omitted CLIProxyAPI v8's `requires_sign_in` and `quota_blocked` fields; gate that should have caught it: `Tests/RelaybarCoreTests/PoolUsageTests.swift::keepsPollingQuotaBlockedMembersAndFlagsExpiredOnes` and `Tests/RelaybarCoreTests/PoolAPITests.swift::decodesSignInAndQuotaFlagsFromCredentials`) → prevented via `Tests/RelaybarCoreTests/PoolUsageTests.swift::keepsPollingQuotaBlockedMembersAndFlagsExpiredOnes` (verified failing on `7db21c1` before repair and passing after), `Tests/RelaybarCoreTests/PoolAPITests.swift::decodesSignInAndQuotaFlagsFromCredentials`, `Tests/RelaybarCoreTests/PoolAccountsTests.swift::treatsQuotaBlockedAccountsAsActiveAndPausable`, and `Tests/RelaybarCoreTests/PoolOrderTests.swift::demotesQuotaBlockedAccountsBehindHealthyPeers`; initial `#expect(rows.allSatisfy(\.canPause))` compile error in test → None — caught immediately by focused Swift test compile before build completion.

Delivery target: Merge
Delivery: Pending — PR, remote CI checks, merge to `main`, and automated release workflow.
