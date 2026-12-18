# Computers Window

Status: Complete

## Outcome + scope

One **Computers…** item in the "All accounts" menu opens a window. The computer that runs the helper sits in a cloud in the middle with the account counts. Each added computer is a card around it, joined by dotted lines: cyan for Tailscale, grey for the home network. Click or right-click a card or the cloud to run the flows that already exist: link or remove a computer, add a computer, add an account, change the order, move the helper, set up Tailscale, connect to a moved helper.

Non-goals: no new flow, no new setup step and no change to `pool.json`. No card for another Mac, because the helper keeps no record of Macs. No "cannot reach" state for one computer, because Relaybar stores no per-computer reachability. The window is only for a helper that already exists; "Combine accounts…" stays in the menu until then.

## Sources + coverage

Sources: owner chat on 2026-12-17, read in full
Reviewer: N/A — one small source, the owner's chat messages.
Deliverables: None
- DESIGN.md Computers window: Proposal — the Pages line names the new window: fixed 600 pt width, 172 pt cards in two columns, a cloud outline in the middle, dotted lines, system colours only with the combined cyan; yes — user, chat 2026-12-17 ("yes this is the one, build it", then "Calmer and native")

## Repository context

Owners: `Sources/RelaybarCore/PoolComputers.swift` (the window model), `Sources/Relaybar/ComputersWindow.swift` (window, cloud, cards, lines, menus), `Sources/Relaybar/PoolController.swift` (menu item, model input, refresh), `README.md`, `DESIGN.md`.
Same cause: N/A — this adds a feature and fixes no bug.
Single source: `PoolComputers.model` owns what each card and the hub menu show; `ComputersWindow` only draws it and `PoolController` supplies the state.
Reused: `PoolController.addComputer`, `relinkT3Computer`, `removeComputer`, `addAnAccount`, `changeOrder`, `moveHelper`, `setUpTailscale`, `connectToNewComputer`; `PoolState.onTailscale`, `needsTailscale`, `canMoveHelper`; `PoolStatus.color` (the combined cyan).
Removed from the menu and moved into the window: the "Computers" section, "Add a computer…" and "Move the helper…". "Use it away from home…" and "Connect to the new computer…" stay in the menu as prompts for a problem state.

## Decisions + authorization

Blockers: None.
Handoff: Approval
Authority: Owner in chat on 2026-12-17: "yes this is the one, build it" after the cloud picture; "always need to be a hub in the middle"; "it should be where I add accounts too within the hub"; and "Calmer and native" when asked about the look. That choice dropped the glow, the haze and the pills; counts are plain text.

## Acceptance + steps

- [x] The cloud counts accounts by kind and skips empty kinds → `Tests/RelaybarCoreTests/PoolComputersTests.swift::theCloudCountsAccountsByKindAndSkipsEmptyKinds`
- [x] The hub and each computer show Tailscale or home network from real state → `Tests/RelaybarCoreTests/PoolComputersTests.swift::routesFollowTailscaleOnTheHubAndOnEachComputer`
- [x] A computer shows its most urgent T3 Code status → `Tests/RelaybarCoreTests/PoolComputersTests.swift::aComputerShowsItsMostUrgentT3Status`
- [x] Linking T3 Code needs T3 Code on this Mac → `Tests/RelaybarCoreTests/PoolComputersTests.swift::linkingT3NeedsT3OnThisMac`
- [x] The hub menu shows moved-helper and Tailscale items only when they apply → `Tests/RelaybarCoreTests/PoolComputersTests.swift::theHubMenuShowsMovedHelperAndTailscaleOnlyWhenTheyApply`
- [x] "This Mac" is a card only when the helper runs elsewhere → `Tests/RelaybarCoreTests/PoolComputersTests.swift::thisMacIsACardOnlyWhenTheHelperRunsElsewhere`
- [x] The window draws the cloud, cards, dotted lines and legend in dark and light → N/A — drawing; proved by the `ux_reference` renders of the real window
- [x] README and DESIGN describe the window → N/A — documentation text, checked by reading the edited lines

## Baseline + execution

Result: Passed
Evidence: `swift test` on unchanged `main` (`3b23cce`) passed 328 tests in 31 suites.
Execution: One builder in this session on branch `computers-window` from `main` (`3b23cce`). The first commit shrinks the old E2E-PORTS findings in `hard-eng.debt.json` that the debt rule asked for; then the plan; then the window.

## Risks + recovery

Moving three menu items into a window hides them from the menu. Reviewed against REQ-POOL-RECOVERY: no move, Stop, sign-in or `pool.json` path changes; the window calls the same flows. The dotted lines animate only while the window is visible and Reduce Motion is off, so idle CPU stays as measured. Recovery: revert the commit.

Review declined: Sources/RelaybarCore/PoolSetup.swift:173 Sources/Relaybar/PoolController.swift:32 A Mac can change order while Add a computer waits for setup :: the window offers the same Change order as the All accounts menu did; the joined-Mac case was fixed, and the wait case is an old flow this feature does not change.
Review declined: Sources/Relaybar/PoolController.swift:448 Tests/RelaybarCoreTests/PoolComputersTests.swift:21 The cloud counts local accounts :: the counts come from the same rows as the All accounts menu, so both show the same numbers; changing the source would change that menu too.
Review declined: Sources/RelaybarCore/PoolComputers.swift:85 Sources/RelaybarCore/PoolClient.swift:453 Sources/RelaybarCore/PoolMove.swift:378 The Linux route uses the Tailscale install flag :: the saved state holds no other per-computer route, and adding one would be a new stored state for a line colour.
Review declined: Sources/Relaybar/ComputersWindow.swift:180 Tests/RelaybarCoreTests/PoolComputersTests.swift:32 The cloud does not show the hub route :: the hub route is the colour of the lines that leave the cloud, and the legend names each route in use.
Review declined: Sources/RelaybarCore/PoolComputers.swift:93 Sources/Relaybar/PoolController.swift:354 The cloud offers no host-specific connect item :: the dropdown banner that names the detected host stays, and the cloud keeps the generic item as before.
Review declined: Sources/RelaybarCore/PoolComputers.swift:27 Sources/RelaybarCore/PoolComputers.swift:100 Tests/RelaybarCoreTests/PoolComputersTests.swift:49 The new-address status hides an expired link :: a computer that cannot reach the helper cannot be re-linked, so the address problem comes first.
Review declined: features/computers-window/PLAN.md:90 AGENTS.md:18 No end-to-end check of the window journey :: the window only calls the same flows that scripts/pool-e2e.sh already runs; the pure model has unit tests and the drawing is covered by the ux_reference renders.
Review declined: Sources/Relaybar/ComputersWindow.swift:78 Sources/Relaybar/ComputersWindow.swift:35 Sources/Relaybar/ComputersWindow.swift:132 Moving dashes are an extra mode :: the owner asked for a lively view with moving dotted lines; it stops when the window is hidden or Reduce Motion is on.
Review declined: Sources/Relaybar/ComputersWindow.swift:103 Sources/RelaybarCore/PoolComputers.swift:85 Blank-name fallback is unreachable :: one short fallback keeps a missing host from crashing the window.

Review declined: Tests/RelaybarCoreTests/PoolComputersTests.swift:61 Sources/Relaybar/ComputersWindow.swift:30 Sources/Relaybar/ComputersWindow.swift:139 Sources/Relaybar/ComputersWindow.swift:282 Sources/Relaybar/ComputersWindow.swift:366 Sources/Relaybar/PoolController.swift:328 No tests for window behaviours :: these are AppKit window, click and animation behaviours with no test harness in this project; the pure model has tests and the window is checked in the renders.
Review declined: Sources/Relaybar/PoolController.swift:188 Sources/Relaybar/PoolController.swift:191 Sources/Relaybar/PoolController.swift:193 Sources/Relaybar/PoolController.swift:117 Extra model builds on a routine poll :: building the small model is cheap, and the window skips the redraw when the model is unchanged.

## ux_reference

Result: Passed
Evidence: Rendered the real window (`ComputersWindow`) from the built app in a fixture home with sample names, in dark and light, and looked at both. The first version had a cyan glow, a haze and pills; the owner chose the calmer look.
Surface: New — macOS window opened from the menu bar dropdown; owner `Sources/Relaybar/ComputersWindow.swift`
Before: ![Before](../../docs/plan/menu-before.jpg)
Proposed: ![Proposed](.hard-eng/mock/computers-cloud.png)
After: ![After](ui-after.png)
Light: ![Light](ui-after-light.png)
Mock approval: Human-loop — "yes this is the one, build it" (chat 2026-12-17, after the owner saw the cloud picture), then "Calmer and native" (same day, after the owner saw the built window).
Controls: Computers… menu item — reuses `Sources/Relaybar/PoolController.swift`; Computers window with its cards, right-click menus and Add a computer… card — new `Sources/Relaybar/ComputersWindow.swift` — mockup ![After](features/computers-window/ui-after.png)
Capture: The built app run with a fixture home and sample names, the window screenshotted with `screencapture` in dark and light.
Review: Inspected both captures: the cloud sits in the middle with left-aligned text, each card shows one status line and an expired link shows "Expired · click to fix" in red, the two routes use different dot patterns and a legend, and no text is cut off.
Rules:

- Mistake-proof: Pass — every destructive action keeps its old double confirmation; the window only opens the same flows.
- Least effort: Pass — 2 clicks to open Computers…, then 1 click on a card or the cloud and 1 click on the item; before it took 3 clicks through nested menus.
- Observe: Pass — route, status and account counts are read from saved state; the user records nothing.
- Undo: Pass — Remove and Stop keep their existing ask-twice flows; nothing new deletes data.
- No clutter: Pass — 8 kept, 3 removed (glow, haze, pills); counts are one line of text.
- Hierarchy: Pass — the helper in the cloud is the one large shape; cards are quieter; red only for a problem.
- Alignment: Pass — two columns share their left and right edges; text inside each card shares one left edge.
- Spacing: Pass — the same 10 pt window margin and 64 pt card height on every card.
- Design system: Pass — system colours and fonts; the combined cyan from `PoolStatus.color` for Tailscale dots and the in-use dot; recorded in `DESIGN.md`.
- Craft: Pass — thin outline, no glow, native window chrome and SF Symbols.
- Messages: Pass — "T3 Code link expired", "Cannot reach" and "Add a computer…" say what they mean in plain words.
- States: Pass — one computer, many computers (extra rows), the helper off ("Cannot reach"), and the expired T3 Code link in red.
- Time: N/A — no times shown.
- Audit: N/A — single-user local menu bar app with no staff or admin roles.
- Accessibility: Pass — all text is real text in system colours, status is words and not colour alone, icons sit beside text; not checked with VoiceOver.
- Widths: Pass — one fixed 600 pt window width for a desktop utility window; the height grows with the number of computers.
- Performance: Pass — dots animate only while the window is visible and Reduce Motion is off; idle CPU stays 0.01 s over 10 s with no window open.

## Verification

Result: Passed
Evidence: `scripts/test.sh` passed 334 tests in 32 suites (6 new in `PoolComputersTests`), `RelaybarCore` line coverage 95%; `swift format lint --strict` on the four changed Swift files passed; `python3 .hooks/hard-eng.py check` passed its local gates including `efficiency` (15 MB footprint, 0.01 s idle CPU over 10 s) with no window open.
E2E: Passed — `scripts/pool-e2e.sh --remote` (Docker, real helper binary) passed all cases, including `clientConnects` with the key probes that now take their ports from the source and from free ports. The window has no E2E of its own: it adds no flow and calls the existing ones.
Real service: N/A — the window only reads `pool.json` and the helper's account list through code that has not changed, and calls existing flows. Rendered in the built app with a fixture home and sample names in dark and light. Not checked: clicking each right-click item in the live window with the owner's helper.
Delivery target: Merge
Delivery: Pending — PR, remote CI, merge to `main`, the automatic release and Sparkle update; then the owner opens **Computers…** once with the real helper and compares it with the picture.
Retro: Requested feature, not an escaped bug → None — the first render truncated two card lines and let route labels collide in a many-computer layout; both were caught by rendering the real window before any commit, and the labels became one legend.
