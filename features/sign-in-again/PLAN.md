# Add Sign in again for Pooled Accounts

Status: Complete

## Outcome + scope

Add a `Sign in again ›` submenu inside `All accounts` so users can refresh any pooled Claude, Codex, or Antigravity helper login in place through CLIProxyAPI v8 targeted OAuth without deleting the existing credential or losing paused/order settings, and update signed-out row clicks to use the same targeted re-sign-in flow.

Non-goals: adding local standalone account re-authentication outside CLIProxyAPI pooling, deleting or resetting local `~/.codex` / `~/.claude` / `~/.gemini` files, or changing the 1-click Pause/Resume behavior on account rows in `All accounts`.

## Sources + coverage

Sources: N/A — the user request, user answers on placement and delivery, existing Relaybar pool code, and CLIProxyAPI v8 targeted OAuth behavior are the only sources.

## Repository context

Owners: `Sources/RelaybarCore/PoolAPI.swift`, `Sources/RelaybarCore/PoolSignIn.swift`, `Sources/RelaybarCore/PoolAccounts.swift`, `Sources/Relaybar/PoolProgress.swift`, `Sources/Relaybar/PoolSignInSession.swift`, `Sources/Relaybar/PoolController.swift`, `Sources/Relaybar/PoolFlows.swift`, `Tests/RelaybarCoreTests/PoolAPITests.swift`, `Tests/RelaybarCoreTests/PoolSignInTests.swift`, `Tests/RelaybarCoreTests/PoolAccountsTests.swift`, `DESIGN.md`, `README.md`.
Same cause: N/A — new re-authentication entry point; audited both `All accounts` sign-in paths (`Sign in again ›` submenu and clicking a `.signedOut` account row) so both route through the same targeted OAuth helper and single-account `SignInSession` path.
Single source: `PoolManagement.authLink(for:target:)` in `Sources/RelaybarCore/PoolAPI.swift` owns the `GET /v8/management/oauth/auth-url` query parameters (`provider` and optional `name`); `PoolAccounts.reSignInRows` and `PoolAccounts.reSignIn` in `Sources/RelaybarCore/PoolAccounts.swift` own which rows can re-sign-in and share the missing-email guard with `PoolAccounts.toggle`; `PoolSignIn.signIn(kind:target:)` in `Sources/RelaybarCore/PoolSignIn.swift` owns target presence checking and outcome attribution; `PoolProgressPanel.showSignIn(_:canStop:reSignIn:)` in `Sources/Relaybar/PoolProgress.swift` owns the single-account re-sign-in panel copy.

## Decisions + authorization

Blockers: None.
Handoff: Approval
Authority: Autonomous mode approved by user on 2026-11-29 with three explicit decisions: place the action as a `Sign in again ›` submenu inside `All accounts` (keeping 1-click Pause/Resume on account rows), proceed autonomously through plan/preview/build/verification, and open a PR, merge to `main`, and install the updated app locally (`./build.sh --install`).
Review declined: Disabling Close during the post-callback OAuth token exchange :: Once the user completes approval in the browser and the loopback callback submits the OAuth code, CLIProxyAPI has no server-side rollback for an in-flight provider token exchange, and disabling Close would trap the window if the helper hangs; pre-callback Close now runs `cancelSignIn` in an uncancelled task so pending browser sessions are cancelled on the server.
Review declined: Suppressing wrong-account cleanup on untargeted fallback when another Mac adds an unknown account simultaneously :: CLIProxyAPI's `/v8/management/oauth/status` returns only `{"status":"ok"}` with no authenticated email, so untargeted OAuth inherently diffs credentials; targeted re-sign-in already pins `target`, and untargeted fallback now checks `expectedEmail` first so a concurrent credential from another Mac is never misattributed when the user signs into the expected account.

## Acceptance + steps

- [x] Include optional `name` query parameter in `PoolManagement.authLink(for:target:)` when non-empty and omit it when nil → `Tests/RelaybarCoreTests/PoolAPITests.swift::requestsTargetedAuthLinkWhenTargetIsGiven`
- [x] Pass `target` to `authLink` only when the target credential exists in `before` (avoiding 404 when deleted externally), credit same-modtime targeted overwrites, and leave existing credentials untouched on cancel → `Tests/RelaybarCoreTests/PoolSignInTests.swift::targetedSignInSendsNameHandlesSameModtimeAndFallsBackWhenMissing`
- [x] Reject signing into another pooled account during single-account re-sign-in without deleting that other pooled account's credential → `Tests/RelaybarCoreTests/PoolSignInTests.swift::singleAccountReSignInRejectsOtherPooledAccountWithoutDeletingIt`
- [x] Expose every credential-backed row (`.active`, `.paused`, `.signedOut`) in `PoolAccounts.reSignInRows`, exclude `.notInHelper`, enforce the missing-email guard in `PoolAccounts.reSignIn`, and pass `target` on `.signedOut` `toggle` → `Tests/RelaybarCoreTests/PoolAccountsTests.swift::listsAndStartsTargetedReSignInForPooledAccounts`
- [x] Render `Sign in again ›` submenu in `All accounts` grouped by provider, open the browser immediately on selection, and show the focused `Sign in to <name> again` sheet (single title, equal-width row buttons, primary row action over quiet `Close`, cancel-safe close copy, no `Add an account...` button) while keeping `Combine accounts` unchanged → N/A — verified by direct AppKit Before/After renders inspected in `ux_reference`
- [x] Preserve pool recovery safety: re-sign-in never deletes credentials beforehand, never mutates `pool.json` (`order`, `pausing`, `steps`), preserves paused state through CLIProxyAPI targeted OAuth and `pauseAgain()`, and leaves `Stop combining…` behavior unchanged → `Tests/RelaybarCoreTests/PoolSignInTests.swift::targetedSignInSendsNameHandlesSameModtimeAndFallsBackWhenMissing`
- [x] Pass all unit tests, Swift format lint, release build, efficiency checks, live CLIProxyAPI targeted OAuth probe, security review, visual look review, and Hard Eng checks → N/A — verified by `python3 .hooks/hard-eng.py check --plan-stage Complete --base origin/main`

## Baseline + execution

Result: Passed
Evidence: Baseline on `origin/main` (`fc7997e`): `scripts/test.sh` passed with 304 tests in 29 suites (2.058s, 95% `RelaybarCore` line coverage, minimum 85%). Rendered `features/sign-in-again/ui-before.png` directly from `origin/main` AppKit code.
Execution: Single builder session on branch `feature/5a0d7649`: update `PoolAPI`, `PoolSignIn`, `PoolAccounts`, `PoolProgress`, `PoolSignInSession`, `PoolController`, `PoolFlows`, unit tests, and docs; re-render `ui-after.png` directly from updated production code; run focused checks, live hub targeted OAuth check, security review, visual look review, and full Hard Eng verification; open PR, merge to `main`, and install locally.

## Risks + recovery

Calling `GET /v8/management/oauth/auth-url?provider=<kind>&name=<file>` for a credential deleted externally returns HTTP 404 → `PoolSignIn.signIn(kind:target:)` checks `before` first and omits `name` if the credential is no longer present. Signing into a different pooled account during single-account re-sign-in could either credit an off-screen row or delete another real credential if `settle` sees only the single row → `SignInSession` keeps all pooled accounts in `inputs` and marks non-target rows as `done`, so `settle` returns `.wrong(email:)` without deleting other pooled credentials. Reviewing against `REQ-POOL-RECOVERY` (`docs/requirements.md#req-pool-recovery`): re-sign-in never removes credentials before login, never alters `pool.json`, and keeps paused accounts paused because CLIProxyAPI targeted OAuth preserves `disabled: true` and `PoolController.fetch()` continues to apply `pauseAgain()`. Recovery: cancel the sign-in panel to keep the current credential untouched, or revert the branch commits.

## ux_reference

Result: Passed
Evidence: Compiled real `Theme.swift`, `Render.swift`, `PoolProgress.swift`, and `RelaybarCore` into 2x dark-mode AppKit previews (`features/sign-in-again/ui-before.png` from `origin/main` and `features/sign-in-again/ui-after.png`, SHA-256 `8f582691d84c`, directly from updated production `PoolProgress.swift` with zero overrides). Inspected both images directly: `All accounts` adds `Sign in again ›` directly below `Add an account...`, opening a provider-grouped submenu (`Claude`, `Codex`, `Antigravity`). Picking an account launches targeted browser sign-in immediately and opens the `Sign in to Codex again` sheet (Relaybar app icon, `"Closing this window keeps your current login."`, waiting row with equal-width outlined `Copy Link` on left and filled primary `Open Again` on right, quiet `Close`, and `Add an account...` hidden). Existing account rows keep 1-click Pause/Resume unchanged.
Surface: Existing — macOS menu bar `All accounts` submenu and `PoolProgressPanel` sign-in sheet; no browser serves them; owners `Sources/Relaybar/PoolController.swift`, `Sources/Relaybar/PoolProgress.swift`, `Sources/Relaybar/Render.swift`, and `Sources/Relaybar/Theme.swift`
Before: ![Before](ui-before.png)
Proposed: ![Proposed](ui-after.png)
Controls: `Sign in again ›` submenu — reuses `Sources/Relaybar/PoolController.swift`; `Sign in again` sheet — reuses `Sources/Relaybar/PoolProgress.swift`
Capture: Direct 2x AppKit dark-mode render showing `All accounts` submenu on the left and the single-account sign-in sheet on the right for Before (`ui-before.png`, 930x400, from `origin/main`) and After (`ui-after.png`, 1108x424, compiled directly from updated `PoolProgress.swift`).
Review: Inspected `ui-before.png` and `ui-after.png`. Resolved every finding from `codex` look reviews: auto-started targeted browser sign-in on account pick, deduplicated the sheet title into the window title bar, added the Relaybar app icon, shortened the note to `"Closing this window keeps your current login."`, removed the redundant row `Cancel` button in single-account mode, moved primary `Open Again` to the right of its equal-width group beside outlined `Copy Link`, and kept `Close` quiet until done.
Rules:

- Mistake-proof: Pass — `Sign in again ›` sits in a dedicated submenu so normal 1-click Pause/Resume rows cannot accidentally trigger re-auth; closing the window keeps the existing login intact without deleting credentials.
- Least effort: Pass — 2 clicks (open `All accounts`, then pick the account under `Sign in again ›`) start targeted browser sign-in immediately while keeping the sheet open to copy or reopen the link.
- Observe: Pass — submenu shows each pooled account's current status (`Paused`, `Signed out` in red) automatically from helper credentials without manual lookup.
- Undo: Pass — closing the `Sign in to <name> again` sheet cancels the OAuth session and keeps the current helper credential untouched.
- No clutter: Pass — 5 kept, 2 removed (existing `All accounts` footer actions stay intact, 1 submenu `Sign in again ›` appears only when pooled credentials exist, the duplicate sheet heading and redundant single-row `Cancel` button are removed, and `Add an account...` is hidden).
- Hierarchy: Pass — provider section headers group accounts cleanly inside `Sign in again ›`; `Sign in to <name> again` and the app icon anchor the sheet, `Open Again` / `Sign In` is the only filled primary button in the row, `Copy Link` is outlined, and `Close` stays quiet until done.
- Alignment: Pass — menu icons, account labels, and sheet content share consistent left and right 20 pt insets.
- Spacing: Pass — reuses standard macOS menu row metrics and symmetric 20 pt panel margins and 12 pt card insets with zero cramped or clipped text.
- Design system: Pass — reuses `Theme`, `Render.tintedLogo`, `PoolController`, and `PoolProgressPanel` with the Relaybar app icon, account-tinted logos, equal-width buttons with default on the right, and zero new raw colour literals outside `Theme.swift`.
- Messages: Pass — short plain English (`Sign in again`, `Sign in to Codex again`, `"Closing this window keeps your current login."`).
- States: Pass — shows `Paused` and red `Signed out` subtitles in the submenu, supports `Copy Link` / `Sign In` / `Signing in…` / `Cancel` / wrong-account retry / `Done` states in the sheet, and omits `Sign in again ›` when no pooled credentials exist.
- Time: N/A — flow shows no timestamps or relative durations.
- Audit: N/A — single-user local macOS menu bar app with no staff or admin roles.
- Accessibility: Pass — native macOS menu items and `PoolProgressPanel` controls using standard system label colours and font sizes (11–16 pt).
- Widths: N/A — fixed-width native macOS menu and 470 pt `PoolProgressPanel` with no responsive breakpoints.
- Performance: Pass — reuses in-memory `PoolState` / `PoolCredential` list with zero extra network calls until the user clicks `Sign In` or `Copy Link`.

## Verification

Result: Passed
Evidence: `swift format lint --strict --recursive Package.swift Sources Tests`, `scripts/test.sh` (308 tests in 29 suites, 95% `RelaybarCore` line coverage), `swift build`, `hard-eng.py hot-paths` (0 findings), live CLIProxyAPI v8 targeted OAuth probe, security review, `hard-eng.py look` by `codex` (clean, image SHA-256 `8f582691d84c`), and `python3 .hooks/hard-eng.py check --plan-stage Complete --base origin/main`.
E2E: N/A — full interactive browser OAuth sign-in requires a live third-party IdP login (e.g. hardware-key passkey) against the hub; every protocol and state step (`auth-url` query parameters, target pre-check, same-modtime overwrite, wrong-account isolation, menu row selection, and AppKit UI layout) is covered by unit tests, direct AppKit renders, and the live hub probe under Real service.
Real service: Passed — Home hub running CLIProxyAPI v8.1.4: `GET /v8/management/credentials` returned `200`; targeted `GET /v8/management/oauth/auth-url?provider=codex&name=<active>` returned `200` with matching `target_auth_id`, `auth.openai.com` authorize URL containing `prompt=login`, and cleanly cancelled via `DELETE /v8/management/oauth/session?state=<state>` (`200`, `cancelled: true`); unknown target `GET /v8/management/oauth/auth-url?provider=codex&name=codex-nonexistent-probe.json` returned `404` (`auth file not found`), confirming `PoolSignIn.signIn`'s pre-check against `before`.
Retro: Probing CLIProxyAPI v8.1.4 directly confirmed that targeted `auth-url` returns HTTP 404 when a credential vanished externally, which steered `PoolSignIn.signIn` to verify target existence in `before` first; the `codex` visual look review caught 6 real UX improvements (auto-starting browser sign-in on submenu pick, removing the duplicate sheet heading, demoting `Close` below the active row button, equalizing `SignInRow` button widths, matching close-window copy to `Close`, and preserving right-edge spacing and account-tinted logos in the preview), all resolved cleanly on the second pass.

Delivery target: Merge
Delivery: Pending — required remote proof.
