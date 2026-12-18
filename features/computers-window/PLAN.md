# Computers Window

Status: Ready

## Outcome + scope

One **Computers…** item in the "All accounts" menu opens a window. The computer that runs the helper sits in a cloud in the middle with the account counts. Each added computer is a card around it, joined by dotted lines: cyan for Tailscale, grey for the home network. Right-click a card, the cloud or the empty space to run the flows that already exist: link or remove a computer, add a computer, add an account, change the order, move the helper, set up Tailscale, connect to a moved helper.

Non-goals: no new flow, no new setup step and no change to `pool.json`. No card for another Mac, because the helper keeps no record of Macs. No "cannot reach" state for one computer, because Relaybar stores no per-computer reachability. The window is only for a helper that already exists; "Combine accounts…" stays in the menu until then.

## Sources + coverage

Sources: N/A — every request came from the owner in chat on 2026-12-17.
- DESIGN.md Computers window: Proposal — the Pages line names the new window: fixed 600 pt width, 172 pt cards in two columns, a cloud outline in the middle, dotted lines, system colours only with the combined cyan; yes — user, chat 2026-12-17 ("yes this is the one, build it", then "Calmer and native")

## Repository context

Owners: `Sources/RelaybarCore/PoolComputers.swift` (the window model), `Sources/Relaybar/ComputersWindow.swift` (window, cloud, cards, lines, menus), `Sources/Relaybar/PoolController.swift` (menu item, model input, refresh), `README.md`, `DESIGN.md`.
Reused: `PoolController.addComputer`, `relinkT3Computer`, `removeComputer`, `addAnAccount`, `changeOrder`, `moveHelper`, `setUpTailscale`, `connectToNewComputer`; `PoolState.onTailscale`, `needsTailscale`, `canMoveHelper`; `PoolStatus.color` (the combined cyan).
Removed from the menu and moved into the window: the "Computers" section, "Add a computer…" and "Move the helper…". "Use it away from home…" and "Connect to the new computer…" stay in the menu as prompts for a problem state.

## Decisions + authorization

Blockers: None.
Handoff: Approval
Authority: Owner in chat on 2026-12-17: "yes this is the one, build it" after the cloud picture; "always need to be a hub in the middle"; "it should be where I add accounts too within the hub"; and "Calmer and native" when asked about the look. That choice dropped the glow, the haze and the pills; counts are plain text.

## Acceptance + steps

- [x] The cloud counts accounts by kind and skips empty kinds → `Tests/RelaybarCoreTests/PoolComputersTests.swift::theCloudCountsAccountsByKindAndSkipsEmptyKinds`
- [x] The hub and each computer show Tailscale or home network from real state → `routesFollowTailscaleOnTheHubAndOnEachComputer`
- [x] A computer shows its most urgent T3 Code status → `aComputerShowsItsMostUrgentT3Status`
- [x] Linking T3 Code needs T3 Code on this Mac → `linkingT3NeedsT3OnThisMac`
- [x] The hub menu shows moved-helper and Tailscale items only when they apply → `theHubMenuShowsMovedHelperAndTailscaleOnlyWhenTheyApply`
- [x] "This Mac" is a card only when the helper runs elsewhere → `thisMacIsACardOnlyWhenTheHelperRunsElsewhere`
- [x] The window draws the cloud, cards, dotted lines and legend in dark and light → `ux_reference` below
- [ ] README and DESIGN describe the window → checked by reading the edited lines.

## Baseline + execution

Result: Pending
Evidence: Pending
Execution: One builder in this session on branch `computers-window` from `main` (`3b23cce`).

## Risks + recovery

Moving three menu items into a window hides them from the menu. Reviewed against REQ-POOL-RECOVERY: no move, Stop, sign-in or `pool.json` path changes; the window calls the same flows. The dotted lines animate only while the window is visible and Reduce Motion is off, so idle CPU stays as measured. Recovery: revert the commit.

## ux_reference

Result: Passed
Evidence: Rendered the real window (`ComputersWindow`) from the built app in a fixture home with sample names, in dark and light, and looked at both; the first version had a cyan glow, a haze and pills, and the owner chose the calmer look.
Surface: New — macOS window opened from the menu bar dropdown; owner `Sources/Relaybar/ComputersWindow.swift`
Before: ![Before](../../docs/plan/menu-before.jpg)
Proposed: ![Proposed](.hard-eng/mock/computers-cloud.png)
After: ![After](ui-after.png)
Light: ![Light](ui-after-light.png)
Mock approval: Human-loop — "yes this is the one, build it" (chat 2026-12-17, after the owner saw the cloud picture)

## Verification

Result: Pending
Evidence: Pending
E2E: Pending
Real service: Pending
Delivery target: Merge
Delivery: Pending
Retro: Pending
