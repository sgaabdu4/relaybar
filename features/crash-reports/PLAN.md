# Private crash reports

Status: Ready

## Outcome + scope

Release builds of Relaybar send crash reports to Sentry with no personal data, and users can see what is sent and turn it off from the menu. Non-goals: usage analytics, performance tracing, session tracking, breadcrumbs, screenshots, crash reports from local or debug builds.
Journeys: Turn off crash reports — proposed 2 clicks (open the menu, untick **Send crash reports**), 0 typed fields, 1 screen (the dropdown), 0 messages; the journey is new.

## Sources + coverage

Sources: N/A — the owner's chat requests are the only source.
Deliverables: None

## Repository context

Owners: `Sources/RelaybarCore/CrashPrivacy.swift` (text scrubbing), `Sources/Relaybar/CrashReports.swift` (Sentry start, options, event cleaning, switch), `Sources/Relaybar/App.swift` (start-up and menu), `build.sh` (reads the Sentry address from `environments/<name>.json` into `Info.plist`), `.github/workflows/release.yml` (builds with `RELAYBAR_ENVIRONMENT=production`), `README.md` (privacy text). Parent step: `features/sentry-address/PLAN.md` put the address in `environments/production.json`.
Same cause: N/A — first crash reporting in this app.
Single source: Sentry address → `environments/production.json`, copied into the built `Info.plist` by `build.sh` only; scrub rules → `CrashPrivacy` only; "on" default → `CrashReports.enabled` only.

## Decisions + authorization

Blockers: None
Handoff: Approval
Authority: Owner chat 2026-12-15: "okay add sentry but make sure secure etc and clear for users"; "no my pii data aboit sentry pls"; DSN in the repo file; design answered "Approved (on by default)".

## Acceptance + steps

- [ ] Logic: scrubbing replaces emails, the home folder, any `/Users/<name>` or `/home/<name>` path, and the user's name, full name, computer name and helper computer names; code text and short words stay → `Tests/RelaybarCoreTests/CrashPrivacyTests.swift::removesEmailsPathsAndNames`, `Tests/RelaybarCoreTests/CrashPrivacyTests.swift::keepsCodeAndShortWordsAsTheyAre`, `Tests/RelaybarCoreTests/CrashPrivacyTests.swift::replacesTheLongestNameFirst`
- [ ] Release build with `RELAYBAR_ENVIRONMENT=production` holds `SentryDSN` and `SentryEnvironment` in `Info.plist`; a local build holds neither and starts no Sentry → N/A — build script; proven by building both and reading `Info.plist` (Verification)
- [ ] A real crash of the release build reaches Sentry with no user, server name, email, name or home path, and the switch stops sending → N/A — needs the real app and Sentry; proven under Real service

## Baseline + execution

Result: Passed
Evidence: Branch head `08e8e0b` passed `python3 .hooks/hard-eng.py check --plan-stage Complete --base origin/main` (tests, build, efficiency, format, shellcheck, secrets).
Execution: This session: plan and approved picture first, then code, then a release build crash test against Sentry, then gates and review.

## Risks + recovery

Sentry adds size and memory → `scripts/efficiency.sh` keeps its 30 MB budget. A crash text could hold data the scrubber misses → Sentry's server-side scrubbing is also on (data scrubber, default fields, IP addresses, extra fields email, username, user, host, hostname, path, account), and only crashes are sent. The address is public by design. Recovery: untick the switch, or revert the commits.

## ux_reference

Result: Passed
Evidence: Rendered the real dropdown (`App.menuNeedsUpdate`) off-screen with the new item and inspected it; shown to the owner with the README text.
Surface: Existing — macOS menu bar dropdown; no browser serves it; owner `Sources/Relaybar/App.swift`
Before: ![Before](../codex-plus-gpt-models/ui-after.png)
Proposed: ![Proposed](../../.hard-eng/mock/crash-menu.png)
After: ![After](ui-after.png)
Mock approval: Human-loop — "Approved (on by default)" (chat 2026-12-15, after the owner saw the proposed menu and README text)
Controls: Send crash reports switch, a checkmark item like `Open at login` — reuses `Sources/Relaybar/App.swift`
Capture: Offscreen AppKit render of the real dropdown with a stand-in `CrashReports` (address present, switch on) and a fixture home with no accounts.
Review: Inspected the dropdown with the switch ticked: one new row under `Open at login`, same left edge and spacing as the rows around it.
Rules:

- Mistake-proof: Pass — one checkmark item; it never deletes data, and it shows only in release builds where it does something.
- Least effort: Pass — 2 clicks to turn crash reports off; 0 clicks to keep the default.
- Observe: Pass — crashes are sent on their own; the user records nothing.
- Undo: Pass — 1 click ticks it back on.
- No clutter: Pass — 9 kept, 0 removed; one row added beside the other app settings.
- Hierarchy: Pass — a plain menu row, quieter than the account cards above it.
- Alignment: Pass — shares the left edge of `Open at login`; the checkmark sits in the native mark column.
- Spacing: Pass — native menu row spacing.
- Design system: Pass — native `NSMenuItem` with `state`, like `Open at login`; no new colour or size.
- Craft: Pass — reads as a standard macOS menu setting.
- Messages: Pass — "Send crash reports" says what it does; the tooltip says what is and is not sent.
- States: Pass — ticked (default), unticked, and hidden when the build has no Sentry address.
- Time: N/A — no times shown.
- Audit: N/A — single-user local menu bar app with no staff or admin roles.
- Accessibility: Pass — a native menu item read by VoiceOver with its checked state.
- Widths: Pass — the native macOS menu sizes itself to the longest row; the new row is about as long as `Check for updates…`, so the menu does not grow.
- Performance: Pass — Sentry starts once at launch with tracing, sessions and breadcrumbs off; checked by `scripts/efficiency.sh`.
Decision: Crash reports are on by default and the user turns them off in the menu — owner chat 2026-12-15, "Approved (on by default)"

## Verification

Result: Pending
Evidence: Pending
E2E: Required — release build crash on the owner's Mac, event read back from Sentry.
Real service: Required — Sentry: one crash event from the release build is read back through the Sentry API and checked for personal data.
AI calls: N/A — no AI calls.
Retro: Pending

Delivery target: PR
Delivery: Pending — required remote proof.
