# Register Login Item When macOS Reports notFound on First Launch

Status: Complete

## Outcome + scope

Fix an escaped base-branch bug in `LoginItem.onLaunch` where macOS returns `SMAppService.Status.notFound` (`3`) on first launch before an installed app has a Background Task Management record, causing Relaybar to skip automatic Login Item registration. Treat `.notFound` the same as `.notRegistered` for installed bundles in `/Applications` or `~/Applications` while preserving opt-out (`alreadyApplied: true`) and skipping non-installed bundles.

Non-goals: UI changes, Notification Center alerts, or changing how `App.swift` toggles Login Items manually.

## Sources + coverage

Sources: N/A — observed live on macOS after installing base commit `d4e8c83` (`backgroundtaskmanagementd` logged `effectiveItemDisposition: record not found` and `SMAppService.mainApp.status` returned `3` / `.notFound`).

## Repository context

Owners: `Sources/RelaybarCore/LoginItem.swift`, `Tests/RelaybarCoreTests/LoginItemTests.swift`.
Same cause: Audited all `SMAppService`, `LoginItem`, `notFound`, and `notRegistered` references across `Sources/` and `Tests/`; `Sources/Relaybar/App.swift` (`toggleLogin` and `loginStatus`) already treats non-enabled states as registerable, so `LoginItem.onLaunch` in `Sources/RelaybarCore/LoginItem.swift` is the sole owner of the bug.
Single source: `LoginItem.onLaunch(bundleURL:home:alreadyApplied:status:)` in `Sources/RelaybarCore/LoginItem.swift` owns the first-launch Login Item registration decision.

## Decisions + authorization

Blockers: None.
Handoff: Approval
Authority: Autonomous delivery through PR, merge to `main`, and local install (`./build.sh --install`) authorized by the user on 2026-12-01 for automatic Login Item registration.

## Acceptance + steps

- [x] Return `.register` from `LoginItem.onLaunch` for installed apps when `status` is `.notFound` and `alreadyApplied` is `false`, while continuing to return `.skip` when `alreadyApplied` is `true` or the bundle is outside `/Applications` and `~/Applications` (replaces the mistaken `.notFound == .skip` assertion that blocked first-launch registration with assertions covering `.notFound` registration, opt-out, and non-app paths) → `Tests/RelaybarCoreTests/LoginItemTests.swift::registersInstalledAppOnceAndRespectsOptOutAndNonAppPaths`
- [x] Verify live macOS Login Item registration on `/Applications/Relaybar.app` and pass all Hard Eng build checks → N/A — verified by `defaults read`, `sfltool dumpbtm`, and `python3 .hooks/hard-eng.py check --plan-stage Complete --base origin/main`

## Baseline + execution

Result: Passed
Evidence: Base commit `d4e8c83` passed CI on PR #43; running the new regression assertion in `Tests/RelaybarCoreTests/LoginItemTests.swift` against `d4e8c83` failed as expected (`LoginItem.onLaunch(... status: .notFound) -> .skip` instead of `.register`).
Execution: Single builder session on branch `fix/login-item-not-found` from `origin/main` (`d4e8c83`): add failing regression test, fix `LoginItem.onLaunch`, verify live registration via `./build.sh --install` + `sfltool dumpbtm`, run `hard-eng.py check` and `hard-eng.py challenge`, open PR, and merge to `main`.

## Risks + recovery

Calling `SMAppService.mainApp.register()` when `status == .notFound` for an invalid bundle could throw; `LoginItem.isInstalledApp` already blocks mounted DMGs, Downloads, dev builds, nested bundles, and AppTranslocation paths before inspecting `status`, and `App.swift` guards `service.register()` with `try?` so registration failures do not crash or mark `loginItemDefaultApplied`. Recovery: untick `Open at login` in Relaybar or revert the commit on `main`.

## ux_reference

N/A — no UI files or user-facing appearance changed; only `Sources/RelaybarCore/LoginItem.swift` and `Tests/RelaybarCoreTests/LoginItemTests.swift` changed.

## Verification

Result: Passed
Evidence: Failing regression test confirmed on `d4e8c83` (`swift test --filter LoginItemTests` failed at `LoginItemTests.swift:24` returning `.skip`); passed after fix in `0.001s`; before/after live launch verified via `./build.sh --install`, `defaults read`, `sfltool dumpbtm`, and `/usr/bin/log`; full `python3 .hooks/hard-eng.py check --plan-stage Complete --base origin/main` passed (`14 MB` footprint, `0.01 s` idle CPU, `0` Semgrep findings); independent `hard-eng.py challenge` runs on the final branch HEAD before push and merge.
E2E: N/A — macOS `SMAppService.mainApp` registration applies to an installed `.app` bundle in Applications; verified by `LoginItemTests` and live `/Applications/Relaybar.app` launch under Real service.
Real service: Passed — Before fix on `d4e8c83`: launching `/Applications/Relaybar.app` logged `backgroundtaskmanagementd` `effectiveItemDisposition: record not found` and `SMAppService` `status: 3` (`.notFound`), `defaults read com.afenso.relaybar loginItemDefaultApplied` returned key-not-found, and `sfltool dumpbtm` contained no `com.afenso.relaybar` app entry. After fix on `4f797c8` (from that exact unset state): launching `/Applications/Relaybar.app` registered `com.afenso.relaybar` in `sfltool dumpbtm` (`Type: app`, `Disposition: [enabled, allowed, notified]`, `URL: /Applications/Relaybar.app`) and set `loginItemDefaultApplied = 1`.
Retro: Escaped base-branch bug on `d4e8c83` (unit tests assumed macOS returns `.notRegistered` before first registration instead of `.notFound`; gate that should have caught it: `Tests/RelaybarCoreTests/LoginItemTests.swift::registersInstalledAppOnceAndRespectsOptOutAndNonAppPaths` and live post-install launch check) → prevented via `Tests/RelaybarCoreTests/LoginItemTests.swift::registersInstalledAppOnceAndRespectsOptOutAndNonAppPaths` (verified failing on `d4e8c83` before repair and passing after) and live macOS BTM verification.

Delivery target: Merge
Delivery: Pending — PR, remote CI checks, and merge to `main`.
