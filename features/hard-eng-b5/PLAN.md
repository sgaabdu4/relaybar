# Update Hard Eng to bdfea97b and declare ui_library

Status: Complete

## Outcome + scope

Land the verified Hard Eng update (`bdfea97b086ae96ba786f67bb4b43fb90c681191`) and add `"ui_library": ["Sources/Relaybar/AccountCard.swift"]` to `shipping` in `hard-eng.gates.json`, completing the follow-up noted in `features/ui-single-source/PLAN.md`.

Non-goals: any application code, UI, or runtime behavior change.

## Sources + coverage

Sources: N/A — the verified Hard Eng release and `features/ui-single-source/PLAN.md` are the only sources.

## Repository context

Owners: `hard-eng.gates.json`, `.hooks/*`, `.agents/*`, `AGENTS.md`.
Same cause: N/A — scheduled Hard Eng update declaring the new required `shipping.ui_library` key.
Single source: `hard-eng.gates.json` is the single owner for `shipping.ui_library`, matching `UI-LIBRARY.md` and `DESIGN.md`.

## Decisions + authorization

Blockers: None.
Authority: Automatic Hard Eng update PR per `AGENTS.md` (with user confirmation on 2026-11-29).

## Acceptance + steps

- [x] Declare `"ui_library": ["Sources/Relaybar/AccountCard.swift"]` in `hard-eng.gates.json` and pass `hard-eng.py check` under `bdfea97b` → N/A — verified by `hard-eng.py update-pr` pre-push and CI checks.

## Baseline + execution

Result: Passed
Evidence: Hard Eng `bdfea97b` rejected `hard-eng.gates.json` without `shipping.ui_library`; `UI-LIBRARY.md` and `Theme.swift` were prepared beforehand on `main` (`d7bdfdd`).
Execution: Add `shipping.ui_library` to `hard-eng.gates.json` on `hard-eng/update` and run `python3 .hooks/hard-eng.py update-pr`.

## Risks + recovery

Misdeclared `ui_library` would fail `HE-UI-SOURCE` in CI → matches `UI-LIBRARY.md` (`Sources/Relaybar/AccountCard.swift`) and runs full pre-push and CI checks before merge. Recovery: revert the update commits on `main`.

## ux_reference

N/A — configuration and tooling update only; no UI files change.

## Verification

Result: Passed
Evidence: Full Hard Eng `bdfea97b` pre-push checks run by `python3 .hooks/hard-eng.py update-pr` before pushing and verified by GitHub Actions CI before merge.
E2E: N/A — no runtime or UI files changed.
Real service: N/A — no external service calls changed.
Retro: Adding `shipping.ui_library` in the update PR requires running `update-pr` from the `hard-eng/update` worktree so pre-push uses the new schema validator.
