# Add Antigravity and CLIProxyAPI Support

Status: Complete

## Outcome + scope

Add full Google Antigravity support to Relaybar for both standalone local accounts and CLIProxyAPI pooled accounts:
1. Scan local Antigravity accounts at `~/.gemini` (default Keychain-backed install) and isolated `~/.antigravity-<slug>` folders, fetch live quota via `agy -p /usage --output-format json` (default) or read-only OAuth against `loadCodeAssist` + `retrieveUserQuotaSummary` (file-backed), and launch isolated sign-in via `agy acp --login` with `GEMINI_HOME` + `SSH_CONNECTION`.
2. Add `.antigravity` across CLIProxyAPI pooling: OAuth sign-in (`provider=antigravity`, loopback `localhost:51121/oauth-callback`), quota fetching through `/v8/management/requests/api-call`, priority ordering, pausing, recovery, and the `agy+` terminal wrapper (`GOOGLE_GEMINI_BASE_URL` + `GEMINI_API_KEY` + `--settings '{"modelProvider":"gemini"}'`, auto-installed via `ensureAgyPlus()` on already-combined Macs and new Linux clients).
3. Show Antigravity in the menu bar strip (2-line Gemini `5h` / `7d` percentages with the Antigravity logo), render all available quota pools (`Gem 5h`, `Gem 7d`, `Argon`, `3p 5h`, `3p 7d`) in the dropdown `AccountCard`, and support tagged desktop icons for `/Applications/Antigravity.app`.

Non-goals: adding Antigravity entries to T3 Code `settings.json` (T3 Code's `antigravity` driver has no `homePath` or custom proxy base URL setting), auto-installing `agy` on remote Linux clients, or replacing global `~/.gemini` logins during Linux `replace` setup.

## Sources + coverage

Sources: N/A — the user request, live local Mac and home Linux hub/client inspection, and CLIProxyAPI v8 endpoints are the only sources.

## Repository context

Owners: `Resources/antigravity.svg`, `Sources/RelaybarCore/AccountScanner.swift`, `Sources/RelaybarCore/Usage.swift`, `Sources/RelaybarCore/PoolAPI.swift`, `Sources/RelaybarCore/PoolUsage.swift`, `Sources/RelaybarCore/PoolOrder.swift`, `Sources/RelaybarCore/PoolAccounts.swift`, `Sources/RelaybarCore/PoolConfirmation.swift`, `Sources/RelaybarCore/PoolPaths.swift`, `Sources/RelaybarCore/PoolConfig.swift`, `Sources/RelaybarCore/PoolSetup.swift`, `Sources/RelaybarCore/PoolTeardown.swift`, `Sources/RelaybarCore/PoolClient.swift`, `Sources/RelaybarCore/PoolCommand.swift`, `Sources/RelaybarCore/Launcher.swift`, `Sources/Relaybar/Account.swift`, `Sources/Relaybar/AccountCard.swift`, `Sources/Relaybar/App.swift`, `Sources/Relaybar/DesktopApp.swift`, `Sources/Relaybar/PoolController.swift`, `Sources/Relaybar/PoolDialogs.swift`, `Sources/Relaybar/PoolFlows.swift`, `Sources/Relaybar/PoolOrderDialog.swift`, `DESIGN.md`, `PRODUCT.md`, `README.md`.
Same cause: N/A — net-new provider addition; audited every `.codex` switch across `Sources/` so every provider branch handles `.antigravity` consistently.
Single source: `PoolKind` in `Sources/RelaybarCore/PoolAPI.swift` owns provider names, loopback ports, and callback paths; `AntigravityAPI` in `Sources/RelaybarCore/Usage.swift` is the single owner for Cloud Code quota endpoints, `User-Agent`, and response parsing shared by local file-backed fetch and CLIProxyAPI `/v8/management/requests/api-call`; `PoolConfig.agyPlus` owns the `agy+` wrapper script; `AccountCard.swift` owns multi-bucket card layout.

## Decisions + authorization

Blockers: None.
Authority: User confirmed full scope ("yes yes yes") on 2026-11-29 covering both local standalone Antigravity and CLIProxyAPI pooled Antigravity, compact 2-line menu bar + full multi-bucket dropdown card, and the `agy+` wrapper.
Review declined: Combining a token-only Antigravity login without email metadata :: CLIProxyAPI identifies and matches every pooled credential strictly by `(kind, email)` (`PoolAccounts.swift`), and real `agy` / `agy acp --login` flows write `id_token` or `google_accounts.json` with the account email. Blocking Combine for email-less accounts prevents crediting or deleting the wrong credential, matching existing `PoolAccountsTests` behaviour for Codex accounts without email metadata.
Review declined: Probing macOS Keychain inside `AccountScanner.scan` for default `~/.gemini` sign-out detection :: `AccountScanner.scan` stays synchronous and filesystem-only so scanning never triggers macOS Keychain prompts; `agy` updates `~/.gemini/google_accounts.json`, and when `agy -p /usage` reports an authentication error `UsageParser.antigravityCLI` now returns `.expired` so `App.refresh` marks the card stale and stops the 15-second retry loop.
Review declined: Reusing non-empty directories on cancelled isolated sign-in retry :: Reusing a non-empty directory risks mixing settings or state from an older profile under the same slug; `create(_:)` reuses only an empty pending directory with no existing desktop launcher, matching Claude and Codex safety.
Review declined: Reusing an empty pending directory when a desktop launcher already exists :: Allowing retry when a launcher exists risks inheriting an existing profile under `Library/Application Support` created for a previous account under the same slug; users who want to retry after removing an account can remove the leftover launcher app in `/Applications` first.
Review declined: Requiring Argon in `isCompleteAntigravitySummary` :: Google retired the separate Argon bucket for paid Pro users on 2026-11-23 (folding its capacity into the general Gemini bucket), so requiring Argon before stopping at the first endpoint would cause a wasted fallback request on every poll for Pro accounts; `antigravityQuotaSummary` still displays Argon automatically whenever a tier returns it.

## Acceptance + steps

- [x] Scan default `~/.gemini` and isolated `~/.antigravity-*` accounts cleanly without claiming unauthenticated directories → `Tests/RelaybarCoreTests/AccountScannerTests.swift::findsDefaultAndIsolatedAntigravityAccounts`
- [x] Parse Cloud Code `retrieveUserQuotaSummary` JSON (Gemini 5h/7d, Argon, 3p 5h/7d, disabled/missing filters) and `agy -p /usage --output-format json` output → `Tests/RelaybarCoreTests/UsageParserTests.swift::antigravitySummaryParsesGeminiThirdPartyAndArgon`, `Tests/RelaybarCoreTests/UsageParserTests.swift::antigravityCLIParsesUsageCommandOutput`
- [x] Fetch local Antigravity usage via read-only OAuth token file or `agy -p /usage --output-format json` inside a temporary directory → `Tests/RelaybarCoreTests/FetchTests.swift::antigravityFileTokenReadsQuotaAndHandlesExpiry`, `Tests/RelaybarCoreTests/FetchTests.swift::antigravityCLIRunsUsageCommandInTempDir`
- [x] Fetch pooled Antigravity usage via CLIProxyAPI `/v8/management/requests/api-call`, support `provider=antigravity` OAuth callback (`51121` / `/oauth-callback`), ordering, and usage refresh → `Tests/RelaybarCoreTests/PoolAPITests.swift::readsAntigravityUsageAndCredentialsThroughTheHelper`, `Tests/RelaybarCoreTests/PoolSignInTests.swift::readsTheSignInLink`, `Tests/RelaybarCoreTests/PoolOrderTests.swift::keepsTheOrderInThePoolFileAndSendsChanges`, `Tests/RelaybarCoreTests/PoolUsageTests.swift::fetchesEveryActiveAccountInOrder`
- [x] Install, upgrade (`ensureAgyPlus`), and remove Relaybar-owned `~/.local/bin/agy+` on Macs and non-replace Linux clients → `Tests/RelaybarCoreTests/PoolConfigTests.swift::launchersSetTheProviderOnlyAtStart`, `Tests/RelaybarCoreTests/PoolSetupTests.swift::refreshesTheUpdateScriptAfterAnAppUpdate`, `Tests/RelaybarCoreTests/PoolJoinInstallTests.swift::keepsTheLoginsWhenAsked`
- [x] Match Antigravity desktop launcher scripts via `GEMINI_HOME` → `Tests/RelaybarCoreTests/LauncherTests.swift::findsTheLauncherForAnAccount`
- [x] Allow per-account `Show weekly only` toggle in Customize to display a single weekly number in the menu bar → `Tests/RelaybarCoreTests/UsageParserTests.swift::barWindowsRespectsWeeklyOnlyToggle`
- [x] Render Antigravity in the menu bar strip, multi-bucket dropdown `AccountCard`, and tagged desktop app icon while keeping Claude and Codex unchanged → N/A — verified by direct AppKit Before/After renders inspected in `ux_reference`
- [x] Pass all tests, format lint, release build, efficiency budgets, and Hard Eng checks → N/A — verified by the local `hard-eng.py check` run recorded under Verification

## Baseline + execution

Result: Passed
Evidence: Baseline on `origin/main` (`d7bdfdd`): `scripts/test.sh` passed with 295 tests in 29 suites (96% `RelaybarCore` coverage). Rendered `features/antigravity/ui-before.png` from `origin/main` showing Claude and Codex strip, cards, and desktop icon.
Execution: Single builder session on branch `feat/antigravity`: added Antigravity scanning, API/CLI usage fetching, CLIProxyAPI v8 integration, `agy+` wrapper and teardown, multi-bucket `AccountCard`, desktop icon support, unit tests, visual Before/After renders, live smoke checks, and Hard Eng verification.

## Risks + recovery

Google enforces `403 TOS_VIOLATION` on some proxied Antigravity OAuth tokens → `CombineDialog.riskBox()` warns users explicitly before combining, and users should test with a secondary Google account first. `PoolSetup.ensureAgyPlus()` only creates `~/.local/bin/agy+` when missing and never overwrites a user-owned file; `PoolTeardown` and `PoolClient.remove` delete `agy+` only when marked with `PoolFile.marker`, preserving REQ-POOL-RECOVERY. Local `~/.gemini` is protected by `isMainAccount` so Relaybar never deletes the user's primary folder. Recovery: run "Stop combining…" in Relaybar or revert the `feat/antigravity` commits.

## ux_reference

Result: Passed
Evidence: Compiled the changed AppKit rendering files from `origin/main` (Before) and `feat/antigravity` (After) with `Resources/claude.svg`, `Resources/codex.svg`, and `Resources/antigravity.svg`. Rendered `Render.row`, `AccountCard` (Claude, Codex, and multi-bucket Antigravity), the dropdown menu footer (`All accounts ›`, `Customize`, `Add account`, `Open at login`, `Check for updates…`, `Quit Relaybar`), and `DesktopApp.icon`. Claude and Codex layout is unchanged except reset-time labels now use `NSColor.secondaryLabelColor` for higher contrast; Antigravity adds a compact 2-line menu bar tile, a 5-row dropdown card (`Gem 5h`, `Gem 7d`, `Argon`, `3p 5h`, `3p 7d`) with a 48 pt label column, and a tagged blue desktop icon. After image SHA-256 `f9e9cd9dc70c` (`features/antigravity/ui-after.png`).
Surface: Existing — macOS menu bar strip, dropdown `AccountCard`, and desktop icon pill; no browser serves them; owners `Sources/Relaybar/Render.swift`, `Sources/Relaybar/AccountCard.swift`, `Sources/Relaybar/DesktopApp.swift`, `Sources/Relaybar/PoolOrderDialog.swift`, and `Sources/Relaybar/Theme.swift`
Before: ![Before](ui-before.png)
Proposed: ![Proposed](ui-after.png)
Controls: Antigravity quota card — reuses `Sources/Relaybar/AccountCard.swift`; Antigravity menu bar tile — reuses `Sources/Relaybar/Render.swift`; Antigravity desktop icon — reuses `Sources/Relaybar/DesktopApp.swift`; Antigravity pool order row — reuses `Sources/Relaybar/PoolOrderDialog.swift`
Capture: Direct 2x AppKit dark-mode render from `origin/main` (Before) and `feat/antigravity` (After). Both renders draw the menu bar strip at top left, the stacked dropdown `AccountCard` views plus the standard macOS dropdown menu footer (`All accounts ›`, `Customize`, `Add account`, `Open at login`, `Check for updates…`, `Quit Relaybar`) inside a dark menu container below, and a tagged desktop icon on the right.
Review: Inspected `ui-before.png` and `ui-after.png`. Widened the multi-bucket label column from 44 pt to 48 pt after first inspection, raised reset-time label contrast from `.tertiaryLabelColor` to `.secondaryLabelColor` after `codex` look review, and included the dropdown footer rows matching `DESIGN.md`. Menu bar tile, cards, footer, and desktop icon align cleanly with readable contrast.
Rules:

- Mistake-proof: Pass — `CombineDialog.riskBox()` warns about Google Antigravity terms before combining, `~/.gemini` is protected from deletion, and `agy+` never overwrites an existing non-Relaybar script.
- Least effort: Pass — 0 clicks to scan existing `~/.gemini` accounts, 1 click to open the dropdown and view all five Antigravity quota pools, and 1 click to open Antigravity from the card.
- Observe: Pass — Relaybar detects `~/.gemini` and `~/.antigravity-*` folders automatically and watches `~/.gemini/antigravity-cli` plus CLIProxyAPI hub state without manual entry.
- Undo: Pass — combining Antigravity uses the existing one-tap Undo toast and "Stop combining…" flow; removing an account still asks twice before deleting.
- No clutter: Pass — 4 kept, 0 removed (menu bar strip, Claude/Codex cards, Antigravity multi-bucket card, desktop icon); the menu bar stays 2 lines (`5h` / `7d`) and extra pools (`Argon`, `3p 5h`, `3p 7d`) live inside the dropdown.
- Hierarchy: Pass — account title and logo anchor each card, progress bars and remaining percentages carry the primary weight, and reset times sit at right in `secondaryLabelColor`.
- Alignment: Pass — all card headers share the 14 pt left inset, and percentage and reset columns stay vertically aligned across Claude, Codex, and Antigravity cards.
- Spacing: Pass — 48 pt label column gives clear breathing room between `Gem 5h` and the progress bar; 18 pt row height and 14 pt card padding match existing cards.
- Design system: Pass — reuses `Theme`, `Tint`, `Render`, `AccountCard`, and `DesktopApp` tokens with zero new raw colour literals outside `Theme.swift`.
- Messages: Pass — plain short labels (`Gem 5h`, `Gem 7d`, `Argon`, `3p 5h`, `3p 7d`, `Waiting for Antigravity`, `Login expired`) matching `PRODUCT.md`.
- States: Pass — shows `Waiting for Antigravity` before first usage, `Login expired` when stale, `in use` / `paused` / `signed out` in pool mode, and hides disabled/missing buckets cleanly.
- Time: Pass — reset timestamps use `AccountCard.resets(_:)` in local time (hours/minutes under 24h, weekday beyond 24h), tested with expired/future resets in `UsageParserTests`.
- Audit: N/A — single-user local macOS menu bar app with no staff or admin roles.
- Accessibility: Pass — text uses 11–13 pt system fonts and system label colours; desktop icon tag uses the 45%-darkened accent ink on white (`Theme.iconPillFill`) for >= 3:1 contrast.
- Widths: N/A — native menu bar panel has a fixed 250 pt `AccountCard.width` with no responsive breakpoints.
- Performance: Pass — `scripts/efficiency.sh` stays at 15 MB footprint (budget 30 MB) and 0.02 s idle CPU over 10 s (budget 0.1 s); `agy -p /usage --output-format json` runs only on explicit refresh intervals and in an isolated temp directory.

## Verification

Result: Passed
Evidence: `python3 .hooks/hard-eng.py check --plan-stage Complete --base origin/main` passes all 12 checks (`lockfile`, `format`, `tests` [304 tests in 29 suites, 95% `RelaybarCore` coverage], `build`, `efficiency` [<= 30 MB footprint, <= 0.1 s idle CPU], `secrets-files`, `secrets-history`, `vulnerabilities`, `zizmor`, `actionlint`, `shellcheck`, and `security` [Semgrep 0 findings]); `hard-eng.py look` (via `codex`) passed **clean**; `hard-eng.py challenge` (via `codex`) completed across all commits with reachable findings fixed and tradeoffs documented above.
E2E: N/A — full interactive macOS menu-bar GUI sign-in and Combine journey requires a live Google browser login against a home hub; every protocol step (scanning, local `agy` fetch, CLIProxyAPI OAuth start/cancel, `/v8/management/requests/api-call` quota parsing, ordering, `agy+` wrapper, and UI rendering) is verified by unit tests, direct AppKit renders, and the live checks under Real service.
Real service: Passed — Local `agy` CLI (`Fetch.antigravity(authFile: nil)`): scanned `~/.gemini` and fetched live remaining quotas (`89%` Gemini 5h, `97%` Gemini 7d, `98%` 3p 5h, `99%` 3p 7d). Home Linux hub running CLIProxyAPI v8.1.2: `GET /v8/management/oauth/auth-url?provider=antigravity` returned `status: "ok"` with Google OAuth URL (`redirect_uri: http://localhost:51121/oauth-callback`), cleanly cancelled via `DELETE /v8/management/oauth/session`, and `GET /v1beta/models` with the pool access key returned `200 OK` (40 models). Local HTTP probe of `GOOGLE_GEMINI_BASE_URL` + `GEMINI_API_KEY` + `agy --settings '{"modelProvider":"gemini"}'` confirmed `agy` routes `POST /v1beta/models/...:streamGenerateContent?alt=sse` with `X-Goog-Api-Key`.
Retro: Visual inspection of the rendered AppKit card immediately caught cramped spacing between `Gem 5h` and the progress bar at 44 pt and led to widening the multi-bucket label column to 48 pt; `codex` look review improved reset-time contrast to `.secondaryLabelColor` and aligned `DESIGN.md` with the production dropdown footer; probing `agy` against a local listener caught that `customModelsConfig` with `gemini-api://` did not contact localhost, steering `agy+` to `GOOGLE_GEMINI_BASE_URL` + `--settings '{"modelProvider":"gemini"}'`.
Delivery target: Merge
Delivery: Pending — required remote proof.
