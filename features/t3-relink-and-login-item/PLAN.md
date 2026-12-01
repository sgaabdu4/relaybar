# Notify and Re-link Expired T3 Code Links, and Auto-Enable Login Item

Status: Complete

## Outcome + scope

Detect expired T3 Code links on added Linux computers, alert the user with a least-clicks Relaybar floating note and menu actions (`Re-link T3 Code for <host>` at top of menu and `Re-link T3 Code` under `All accounts › Computers › <host>`) that re-pair in place and update `pool.json` safely, and automatically register Relaybar in macOS Login Items on first launch from `/Applications` or `~/Applications` while respecting later opt-out.

Non-goals: silent background token injection into T3 Code's encrypted connection catalog (not supported by T3 Code), macOS Notification Center (`UNUserNotificationCenter`) banners, or registering dev builds / mounted DMG bundles in Login Items.

## Sources + coverage

Sources: N/A — the user requests, user answers on notification style, least clicks, task mode and delivery target, existing Relaybar code, and observed T3 Code session behavior are the only sources.

## Repository context

Owners: `Sources/RelaybarCore/PoolClientInstall.swift`, `Sources/RelaybarCore/PoolState.swift`, `Sources/RelaybarCore/PoolSetup.swift`, `Sources/RelaybarCore/PoolConfirmation.swift`, `Sources/RelaybarCore/LoginItem.swift`, `Sources/Relaybar/App.swift`, `Sources/Relaybar/PoolController.swift`, `Sources/Relaybar/PoolFlows.swift`, `Sources/Relaybar/PoolAddPanel.swift`, `Tests/RelaybarCoreTests/PoolJoinInstallTests.swift`, `Tests/RelaybarCoreTests/PoolConfirmationTests.swift`, `Tests/RelaybarCoreTests/LoginItemTests.swift`, `DESIGN.md`, `PRODUCT.md`, `README.md`.
Same cause: N/A — new expired-link monitoring, re-link entry points, and first-launch Login Item registration; audited all T3 Code remote pairing/revocation paths (`PoolClient.swift`, `PoolClientInstall.swift`, `PoolSetup.swift`) so they share one safe remote `t3` binary path helper and one `PoolJoin.pair` flow.
Single source: `PoolJoin.t3Path(for:)` in `Sources/RelaybarCore/PoolClientInstall.swift` owns resolving and validating the remote `t3` binary path for session checks, pairing, re-linking, and revocation; `PoolJoin.t3LinkStatus(_:client:)` in `Sources/RelaybarCore/PoolClientInstall.swift` owns active/expired/unknown session classification; `PoolSetup.relinkT3(host:hooks:)` in `Sources/RelaybarCore/PoolSetup.swift` owns re-pairing and reloading/updating `pool.json`; `PoolConfirmation.t3Relink(host:)` in `Sources/RelaybarCore/PoolConfirmation.swift` owns the expired-link floating note copy and buttons; `LoginItem.onLaunch(bundleURL:home:alreadyApplied:status:)` in `Sources/RelaybarCore/LoginItem.swift` owns the first-launch Login Item decision.

## Decisions + authorization

Blockers: None.
Handoff: Approval
Authority: Autonomous mode approved by user on 2026-12-01 with explicit choices: Relaybar menu bar note + menu actions (no macOS Notification Center permission prompt), least-clicks flow, automatic Login Item registration on first launch from Applications, autonomous execution through plan/preview/build/verification, and delivery via PR, merge to `main`, and local install (`./build.sh --install`).

## Acceptance + steps

- [x] Validate remote `t3` binary path via one shared `PoolJoin.t3Path(for:)` helper and classify each linked computer's session as `.active`, `.expired`, or `.unknown` without false positives on SSH/command failure → `Tests/RelaybarCoreTests/PoolJoinInstallTests.swift::checksWhetherAT3CodeLinkExpiredWithoutFalsePositives`
- [x] Re-link a computer's T3 Code session via `PoolSetup.relinkT3(host:hooks:)`, opening only valid `t3code://pair` links, saving the new `t3Session` by reloading the latest `pool.json` (preserving concurrent `order`/`pausing`/`steps` and never recreating removed state), revoking a superseded active session best-effort, and leaving `pool.json` untouched on cancel or failure → `Tests/RelaybarCoreTests/PoolJoinInstallTests.swift::relinksAnExpiredT3CodeSessionAndUpdatesPoolStateSafely`
- [x] Build the expired T3 Code link floating note (`PoolConfirmation.t3Relink(host:)`) with `"T3 Code link expired for <host>"`, one concise detail line, quiet `Not Now` on the left, filled `Re-link` on the right, and no auto-close (`closesAfter == nil`) → `Tests/RelaybarCoreTests/PoolConfirmationTests.swift::t3RelinkOfferStaysOpenWithRelinkAndNotNow`
- [x] Decide first-launch Login Item registration via `LoginItem.onLaunch` so installed apps in `/Applications` or `~/Applications` with `.notRegistered` return `.register`, mounted DMG / dev-build / AppTranslocation paths return `.skip` without marking handled, already-enabled installs return `.markHandled`, and previously handled installs return `.skip` so later opt-out sticks → `Tests/RelaybarCoreTests/LoginItemTests.swift::registersInstalledAppOnceAndRespectsOptOutAndNonAppPaths`
- [x] Wire `PoolController`, `PoolFlows`, `PoolAddPanel`, and `App` for least-clicks re-linking (1 click on `Re-link` note or top-of-menu `Re-link T3 Code for <host>`, or `All accounts › Computers › <host> › Re-link T3 Code`, immediate `t3 pair` + T3 Code open, single-step `Re-linking <host>` panel with outlined `Cancel` and filled `Open Again`, self-closing confirmation toast with zero OK clicks) and automatic `SMAppService.mainApp.register()` on first launch from Applications → N/A — verified by direct AppKit Before/After renders inspected in `ux_reference`, `scripts/efficiency.sh`, and live T3 Code server probe
- [x] Pass all unit tests, Swift format lint, release build, efficiency checks, live T3 Code probe, security review, visual look review, independent challenge review, and Hard Eng checks → N/A — verified by `python3 .hooks/hard-eng.py check --plan-stage Complete --base origin/main`

## Baseline + execution

Result: Passed
Evidence: Base commit `562a415` passed required CI checks; `scripts/test.sh` passed 309 tests in 29 suites (2.088s, 95% `RelaybarCore` line coverage, minimum 85%); `python3 .hooks/hard-eng.py check --plan-stage Draft` exited 0 (`secrets-history`, `secrets-files` passed).
Execution: Single builder session on branch `feature/minipc-invalid-credential`: implement `LoginItem`, T3 link status/re-link logic in `RelaybarCore`, UI wiring in `Relaybar`, unit tests, and docs; re-render `ui-after.png` directly from updated production code; run live T3 Code server check, security review, `hard-eng.py look`, `hard-eng.py challenge`, and full `hard-eng.py check --plan-stage Complete`; open PR, merge to `main`, and install locally via `./build.sh --install`.

## Risks + recovery

Unreachable or sleeping Linux computers could trigger false "link expired" alerts → `PoolJoin.t3LinkStatus` returns `.unknown` whenever SSH or `t3 auth session list --json` fails or returns non-JSON, and only `.expired` triggers UI alerts. Tampered `t3Binary` values in `pool.json` could inject shell commands → `PoolJoin.t3Path(for:)` enforces strict safe path characters before quoting and falls back to `"$HOME/.local/bin/t3"`. Concurrent `pool.json` changes or Stop combining during a slow T3 Code confirmation could be clobbered → `PoolSetup.relinkT3` reloads the latest `PoolState` right before updating only that client's `t3Session` and skips saving if state is gone (`REQ-POOL-RECOVERY`). Auto-registering `SMAppService.mainApp` from a mounted DMG (`/Volumes/...`), AppTranslocation, or local dev `build/Relaybar.app` would register a broken path → `LoginItem.isInstalledApp` restricts auto-registration to `/Applications/` and `~/Applications/` and never sets `loginItemDefaultApplied` when skipped; manual toggle also marks the flag so user opt-out is permanent. Recovery: cancel the re-link panel to leave `pool.json` untouched, untick `Open at login` in the menu to disable login launch, or revert the branch commits.

## ux_reference

Result: Passed
Evidence: Compiled real `Theme.swift`, `Toast.swift`, `PoolTag.swift`, `PoolAddPanel.swift`, `PoolProgress.swift`, `Render.swift`, and `RelaybarCore` into 2x dark-mode AppKit previews (`features/t3-relink-and-login-item/ui-before.png` from `origin/main` and `features/t3-relink-and-login-item/ui-after.png` directly from updated production code). Inspected both images directly: the dropdown gains a 1-click top action `Re-link T3 Code for workbox` with red subtitle `T3 Code link expired`, `All accounts › Computers › workbox` shows red subtitle `T3 Code link expired` and `Re-link T3 Code` above `Remove workbox…`, `Open at login` starts ticked, the floating note shows `T3 Code link expired for workbox` with quiet `Not Now` on the left and filled `Re-link` on the right, and `Re-linking workbox` reuses `PoolAddPanel` in single-step mode with balanced 20 pt left/right insets, outlined `Cancel` on the left, and filled `Open Again` on the right.
Surface: Existing — macOS menu bar dropdown, `All accounts › Computers` submenu, floating `Toast` note, and `PoolAddPanel` sheet; no browser serves them; owners `Sources/Relaybar/App.swift`, `Sources/Relaybar/PoolController.swift`, `Sources/Relaybar/Toast.swift`, `Sources/Relaybar/PoolAddPanel.swift`, and `Sources/Relaybar/Theme.swift`
Before: ![Before](ui-before.png)
Proposed: ![Proposed](ui-after.png)
Controls: Expired-link floating note — reuses `Sources/Relaybar/Toast.swift`; Top-of-menu and Computers re-link menu items — reuses `Sources/Relaybar/PoolController.swift`; Single-step re-link waiting sheet — reuses `Sources/Relaybar/PoolAddPanel.swift`; Open at login menu item — reuses `Sources/Relaybar/App.swift`
Capture: Direct 2x AppKit dark-mode render of the dropdown menu, `Computers › workbox` submenu, `Toast` floating note, and `PoolAddPanel` sheet (`ui-before.png` 1452x418 from `origin/main`, SHA-256 `0b74f5834648`; `ui-after.png` 2440x562 compiled directly from updated production code, SHA-256 `568a6c794f49`).
Review: Inspected `ui-before.png` and `ui-after.png`. Resolved every finding from `codex` look reviews: removed redundant `"Click to re-link."` and `"Waiting for you in T3 Code"` phrases, fixed `PoolAddPanel` symmetric 20 pt left/right insets (`box.titlePosition = .noTitle`, `box.contentViewMargins = .zero`, `content.widthAnchor = Self.inner + 40`), preserved the red expiry warning subtitle on `Computers › workbox`, and updated `DESIGN.md` with the browser-only `Copy Link` rule and `"Move the helper…"` row. Final `hard-eng.py look` by `codex` returned `clean` (record `5a88e07f1031`).
Rules:

- Mistake-proof: Pass — `Re-link T3 Code` updates only the T3 Code session and keeps `Remove workbox…` separate with its existing two-step confirmation; `Open at login` auto-enables only for installed apps in Applications and never overrides opt-out.
- Least effort: Pass — 2 clicks (click `Re-link` on the floating note or top menu row, then click Confirm in T3 Code) with 0 clicks to dismiss the self-closing success toast, and 0 clicks to enable Login Items on first launch.
- Observe: Pass — Relaybar detects expired sessions automatically via `t3 auth session list --json` and closes the waiting panel automatically once the new session appears.
- Undo: Pass — clicking `Not Now` dismisses the floating note while keeping menu access, clicking `Cancel` during re-link leaves `pool.json` untouched, and `Open at login` remains a 1-click toggle.
- No clutter: Pass — 7 kept, 0 removed (menu items appear only for expired/linkable computers, the floating note shows 1 title, 1 short detail line, and 2 buttons, and the waiting panel shows only the single link step).
- Hierarchy: Pass — `Re-link` is the sole filled primary button beside quiet `Not Now` on the note, and `Open Again` is the sole filled primary button beside outlined `Cancel` in the waiting sheet.
- Alignment: Pass — menu rows share one left text edge, toast buttons align to the text edge under the detail line, and the waiting sheet uses symmetric 20 pt margins and 14 pt inner insets.
- Spacing: Pass — reuses standard macOS menu spacing, `Toast`'s 8 pt button gap and 9 pt padding, and `PoolAddPanel`'s 12 pt card spacing with no cramped or clipped labels.
- Design system: Pass — reuses `Theme.primaryButtonFill`, `Theme.primaryButtonText`, `Toast`, `PoolController.subtitle`, and `PoolAddPanel` with zero raw colour literals outside `Theme.swift`.
- Messages: Pass — short plain English (`T3 Code link expired for workbox`, `Re-link to show its chats in T3 Code on this Mac.`), naming what happened and the next step.
- States: Pass — covers expired notification note, dismissed note (menu entry remains), active re-linking waiting state (`Confirm in T3 Code` / `Open Again` / `Cancel`), unreachable computer (no false alert), and first-launch vs opted-out Login Item states.
- Time: N/A — no timestamps or relative durations are displayed in the UI.
- Audit: N/A — single-user local macOS menu bar app with no staff or admin roles.
- Accessibility: Pass — native macOS menu controls, system label colours, 11–13 pt fonts, and `Theme.primaryButtonFill` / `Theme.primaryButtonText` buttons meeting WCAG AA contrast.
- Widths: N/A — fixed-width native macOS menu, natural-width floating note, and 480 pt `PoolAddPanel` with no responsive breakpoints.
- Performance: Pass — checks added computers in parallel over SSH at most once per hour (and on startup), with zero extra idle CPU or memory overhead (`scripts/efficiency.sh` verified).

## Verification

Result: Passed
Evidence: `swift format lint --strict --recursive Package.swift Sources Tests` (0 findings), `scripts/test.sh` (313 tests in 30 suites, 95% `RelaybarCore` line coverage), `./build.sh` (release universal build succeeded), `scripts/efficiency.sh` (15 MB footprint vs 30 MB budget, 0.02 s idle CPU vs 0.1 s budget), `hard-eng.py hot-paths` (0 findings), security review (validated stored SSH hosts via `PoolHubPicker.validate` and rejected `..` segments in `PoolJoin.isSafeT3Path` and `LoginItem.isInstalledApp`), `hard-eng.py look` by `codex` (`clean`, `ui-after.png` SHA-256 `568a6c794f49`, record `5a88e07f1031`), and `python3 .hooks/hard-eng.py check --plan-stage Complete --base origin/main` + `hard-eng.py challenge`.
E2E: N/A — confirming a `t3code://pair` link requires an interactive click inside T3 Code Desktop and macOS `SMAppService.mainApp` registration applies only to an installed bundle in Applications; all session-check, re-link, confirmation, state-recovery, and login-item behaviors are verified by unit tests, direct AppKit Before/After renders, `scripts/efficiency.sh`, and the live T3 Code server check under Real service.
Real service: Passed — Linked Linux computer running T3 Code v0.1.14-nightly: ran compiled `PoolSetup.expiredT3Links()` against a temporary copy of real `pool.json`; real SSH call to `t3 auth session list --json` returned `[]` for the expired 30-day session, returning `tracked_clients=1 expired_count=1` and building the non-closing `PoolConfirmation.t3Relink` note; `LoginItem.onLaunch` returned `.register` for `/Applications/Relaybar.app`.
Retro: Security review caught unvalidated `client.host` values from `pool.json` in `PoolSetup.expiredT3Links()` and `..` path components in `PoolJoin.isSafeT3Path` → prevented via `Tests/RelaybarCoreTests/PoolJoinInstallTests.swift::checksWhetherAT3CodeLinkExpiredWithoutFalsePositives` and `Tests/RelaybarCoreTests/LoginItemTests.swift::registersInstalledAppOnceAndRespectsOptOutAndNonAppPaths`. `codex` visual `look` review caught redundant menu/footer phrases, asymmetric `PoolAddPanel` right inset, and two `DESIGN.md` template gaps → fixed at their owners (`PoolController.swift`, `PoolAddPanel.swift`, `DESIGN.md`) and verified `clean` on the rerun. `codex` independent `challenge` review caught 5 edge cases (re-linking without session-list confirmation, mid-poll cancel saving a session, concurrent `pool.json` writes with `updateOrder`, stale scan results flagging a renewed session, and missing `t3Binary` after skipping pairing on an existing T3 install) → fixed at their owners (`PoolState.update`, `PoolClient.swift`, `PoolClientInstall.swift`, `PoolSetup.swift`, `PoolOrder.swift`, `PoolController.swift`, `PoolFlows.swift`) and locked in via `Tests/RelaybarCoreTests/PoolJoinInstallTests.swift::checksWhetherAT3CodeLinkExpiredWithoutFalsePositives` and `relinksAnExpiredT3CodeSessionAndUpdatesPoolStateSafely`.

Delivery target: Merge
Delivery: Pending — PR, CI checks, merge to `main`, and local install (`./build.sh --install`).
