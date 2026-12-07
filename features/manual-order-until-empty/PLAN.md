# Use My Order Until an Account Runs Out

Status: Complete

## Outcome + scope

In "Use my order", each account stays in use until it runs out. Only then does the next account in the saved order take over. Today an account with less than 10% left in its 5-hour or weekly limit moves to the back, so a later account is used too early.

"Runs out" means the helper reports it blocked by quota, or its 5-hour or weekly limit shows 0% left.

Non-goals: "Automatic" mode keeps its 10% reserve. The helper's quota cooldown checks (`PoolOrder.lowPercent` in `PoolAPI.swift` and `Usage.swift`) stay as they are. No dialog or menu changes.

## Sources + coverage

Sources: N/A — user request in chat on 2026-12-07 and the live helper state on the owner's Mac.

## Repository context

Owners: `Sources/RelaybarCore/PoolOrder.swift` (`PoolOrder.plan` owns the effective order for both modes), `Tests/RelaybarCoreTests/PoolOrderTests.swift`, `README.md` (Order bullet).
Live cause: the first account in the saved manual order had 7% of its weekly limit left, so `nearlyUsedUp` moved it behind the third account, and the helper got the third account as the highest priority.
Same cause: Searched `Sources/` for `nearlyUsedUp` and `lowPercent`. Only the manual branch of `PoolOrder.plan` reorders the saved order by the 10% rule; the other `lowPercent` uses decide when a quota cooldown can be cleared, not the order.
Single source: `PoolOrder.plan` in `Sources/RelaybarCore/PoolOrder.swift` owns the effective order; `PoolSetup.updateOrder` sends it to the helper and `PoolController.rebuildStatuses` shows it.

## Decisions + authorization

Blockers: None.
Handoff: Approval
Authority: User in chat on 2026-12-07: "when using my order, it should exhaust to 0% pls and then move to next only when in order".

## Acceptance + steps

- [x] Manual mode keeps an account with little left (7% weekly, 1% session) in its saved place and in use; an account at 0% left moves behind the others → `Tests/RelaybarCoreTests/PoolOrderTests.swift::myOrderUsesEachAccountUntilItRunsOut`
- [x] Quota-blocked accounts still move down in manual mode, and a lone blocked account stays in use → `Tests/RelaybarCoreTests/PoolOrderTests.swift::demotesQuotaBlockedAccountsBehindHealthyPeers`
- [x] Automatic mode keeps the 10% reserve → `Tests/RelaybarCoreTests/PoolOrderTests.swift::movesANearlyUsedAccountDown`, `keepsMyOrderWhenAsked`
- [x] README Order bullet says how "Use my order" works → N/A — documentation text, checked by reading the rendered bullet.

## Baseline + execution

Result: Passed
Evidence: `scripts/test.sh` on unchanged `main` (`7c5ea39`) passed 320 tests in 30 suites, 95% `RelaybarCore` line coverage. Before the fix, `swift test --filter PoolOrderTests` failed only the new `myOrderUsesEachAccountUntilItRunsOut` (the 7% account was moved down and not in use).
Execution: Single builder in this session on branch `manual-order-until-empty` from `main` (`7c5ea39`).

## Risks + recovery

An account kept in use down to 0% may hit its limit mid-chat. The helper then puts it on quota cooldown and moves to the next priority by itself, and Relaybar moves it down on the next refresh. This is what the user asked for. Reviewed against REQ-POOL-RECOVERY: no move, Stop, sign-in or `pool.json` path changes. Recovery: revert the commit.

## ux_reference

N/A — no UI files or appearance change; only `Sources/RelaybarCore/`, tests and README text change.

## Verification

Result: Passed
Evidence: `swift test --filter PoolOrderTests` passed 17 tests, including the new `myOrderUsesEachAccountUntilItRunsOut`; `swift format lint --strict` on both changed Swift files passed; `python3 .hooks/hard-eng.py hot-paths Sources/RelaybarCore/PoolOrder.swift` reported 0 findings; the README bullet was read after the edit.
E2E: N/A — no screen or flow changes; the order is plain logic, proved by the unit tests and the live helper read below. A local ad-hoc build was not installed, because it can set off Keychain prompts for the notarised app's items.
Real service: Passed — owner's CLIProxyAPI helper, read only: a scratch build of this branch's `RelaybarCore` called `credentials()` and `PoolUsage.fetch()`, then `PoolOrder.plan` with the saved order. Manual: the first saved account (6% weekly left) stayed first and in use, a healthy account second, a quota-blocked account last; changes gave the first account priority 3. Automatic still moves the low account down. No priorities were written.
Delivery target: Merge
Delivery: Pending — PR, remote CI, merge to `main`, the automatic release and Sparkle update; then the helper must give the first saved account the highest Claude priority.
Retro: Requested behavior change, not an escaped bug → None — the old rule matched its own tests; one long test line → None — caught by the focused `swift format lint` before any commit.
