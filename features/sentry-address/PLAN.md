# Sentry address for release builds

Status: Complete

## Outcome + scope

The repo holds Relaybar's Sentry address for release builds, tagged `production`, and `null` for local builds, as HE-ENV-CONFIG requires for a notarized app. Non-goals: the app code that sends crash reports, its privacy filters and the user switch (next step, on the task branch).
Journeys: N/A — setting files only; no screen or user step changes.

## Sources + coverage

Sources: N/A — the owner's chat requests are the only source.
Deliverables: None

## Repository context

Owners: `environments/` (Sentry address per environment, HE-ENV-CONFIG). `release.yml` notarizes the app, which turns the rule on.
Same cause: N/A — first Sentry address in this repo.
Single source: Sentry address → `environments/production.json` only; `local.json` holds `null` so local builds send nothing.

## Decisions + authorization

Blockers: None
Handoff: Approval
Authority: Owner chat 2026-12-15: "okay add sentry but make sure secure etc and clear for users"; "no my pii data aboit sentry pls"; DSN location answered "Repo file (Recommended)".

## Acceptance + steps

- [x] `environments/production.json` holds the Relaybar Sentry address tagged `production`, and `environments/local.json` holds `null` tagged `local` → N/A — a setting file has no unit test; `python3 .hooks/hard-eng.py env-config` shows no Sentry or environments finding

## Baseline + execution

Result: Passed
Evidence: `python3 .hooks/hard-eng.py update-pr` on `0f2bb02` reported only the missing Sentry address (HE-ENV-CONFIG) beside the Hard Eng update.
Execution: This session: setting files on the Hard Eng update branch, as Hard Eng allows for a first record.

## Risks + recovery

The address is public by design and ships inside the app; it can only send events, not read them. Junk events → rotate the key in Sentry and update `production.json`. The Sentry project has server-side scrubbing on (data scrubber, default fields, IP addresses, extra fields email, username, user, host, hostname, path, account). Recovery: revert the commit.

## ux_reference

N/A — setting files only; no screen changes.

## Verification

Result: Passed
Evidence: `python3 .hooks/hard-eng.py env-config` lists no Sentry or environments finding; the three findings left are older ones that the update records as debt.
E2E: N/A — setting files only; no journey runs them until the app step.
Real service: N/A — no code calls Sentry in this step.
AI calls: N/A — no AI calls.
Retro: The first push refused the plan at Draft → None — the step plan is now Complete and scoped to the setting files.

Delivery target: Merge
Delivery: Pending — required remote proof.
