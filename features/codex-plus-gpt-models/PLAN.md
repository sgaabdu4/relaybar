# Codex+ lists only GPT models

Status: Complete

## Outcome + scope

On the Mac, `codex+` (terminal and T3 Code's Codex+ entry) lists only the helper's OpenAI models instead of every Claude, Gemini and Antigravity model the helper serves. Non-goals: blocking a non-GPT model name typed by hand (Codex still sends unlisted names; CLIProxyAPI 8.1.20 has no per-client model limit), the Linux client's `codex+` and `~/.codex/config.toml` (plain `codex` there reads a fixed `model_catalog_json` key that stops Codex when the file is missing, and no JSON tool is sure to exist on every Linux client; the owner's client has `python3` and `jq`, so this is a follow-up, not done here), any helper config change.
Journeys: N/A — no screen or step changes; T3 Code's Codex+ model menu shows fewer entries (77 → 11 visible on the owner's helper).

## Sources + coverage

Sources: N/A — the owner's chat request is the only source.
Deliverables: None

## Repository context

Owners: `Sources/RelaybarCore/PoolConfig.swift` (`codexPlus` launcher text), `Sources/RelaybarCore/PoolPaths.swift` (file locations), `Sources/RelaybarCore/PoolSetup.swift` (`finishLocal`, `ensureAgyPlus`), `Sources/Relaybar/PoolController.swift:64` (start-up refresh), `Sources/RelaybarCore/PoolTeardown.swift:157` (Stop removes terminal commands). Evidence: helper `GET /v1/models` returns 74 models (21 openai, 20 anthropic, 33 antigravity) to every client; CLIProxyAPI v8.1.20 `internal/api/server_routes.go` `unifiedModelsHandler` and `internal/client/codex/models` build one mixed Codex catalog with no provider filter; Codex `model_catalog_json` replaces the remote catalog (`codex-rs/core/src/config/mod.rs`), fails on a missing or empty file, and falls back for unlisted slugs (`codex-rs/core/src/session/turn_context.rs`).
Same cause: First fix of this cause. Other places the mixed list reaches: Claude+ (T3 Code uses its bundled Claude catalog — not affected), `agy+` (Antigravity CLI — not checked), Linux client Codex (excluded above).
Single source: Catalog path → `PoolPaths.codexModels` only; launcher text → `PoolSetup.launchers` (used by setup and by the start-up refresh); default Keychain key command for Codex → `PoolConfig.keychainKeyCommand` (used by the provider settings and the list refresh). Searched `Sources` for `ensureAgyPlus`, `codexPlus(` and `find-generic-password`: the `claude+` and `agy+` launchers keep their own shell form of the key command, unchanged by this branch.

## Decisions + authorization

Blockers: None
Handoff: Approval
Authority: Owner chat 2026-12-14: "yes" to building the suggested Codex+ GPT-only model list fix. Delivery up to a PR; merge needs the owner's word.

## Acceptance + steps

- [x] Mac `codex+` passes `-c model_catalog_json="<Application Support>/Relaybar/codex-models.json"` only when that file is non-empty; without it, Codex starts as before → `Tests/RelaybarCoreTests/PoolConfigTests.swift::codexPlusUsesTheGPTListOnlyWhenPresent`
- [x] Refresh runs in the background, detached from the caller's pipes, when the file is missing, older than 6 hours or older than the `codex` binary; it keeps only `owned_by: openai` entries of `/v1/models?client_version=<codex version>`, never writes a list with zero models and keeps the last good file when the helper fails → `Tests/RelaybarCoreTests/PoolConfigTests.swift::codexPlusRefreshKeepsOnlyGPTModels`
- [x] Existing combined setups get the new `codex+` at app start, and a missing `agy+` is made as before; a `codex+` without the Relaybar mark and a deleted `claude+` are left alone → `Tests/RelaybarCoreTests/PoolSetupTests.swift::refreshLaunchersUpdatesOnlyRelaybarsCodexPlus`
- [x] Stop removes the GPT-only list with the terminal commands, so nothing is left behind → `Tests/RelaybarCoreTests/PoolSetupTests.swift::stopsWhatItCombined`
- [x] Linux client `codex+` text is unchanged → `Tests/RelaybarCoreTests/PoolConfigTests.swift::launchersSetTheProviderOnlyAtStart`

## Baseline + execution

Result: Passed
Evidence: `python3 .hooks/hard-eng.py check --plan-stage Draft --base origin/main` on `0f2bb02` exited 0 (secrets-history and secrets-files passed; no package changed, so no other gate applied).
Execution: One builder (this session): failing tests first, then `PoolConfig`/`PoolPaths`/`PoolSetup`/`PoolTeardown`, then the real launcher against the owner's helper and T3 Code's `model/list` path, then gates and `challenge` review.

## Risks + recovery

A bad catalog file stops Codex+ entirely, and Codex+ is also T3 Code's text-generation model → the launcher only passes the file when non-empty, and the filter writes atomically and refuses zero models. A hung helper would delay launches → refresh runs in the background with `curl --max-time`, and the file's time is touched first so a failing helper is retried at most every 6 hours. A new GPT model appears up to 6 hours late. Reviewed against REQ-POOL-RECOVERY: Stop removes the file; no move, sign-in or state-file change. Recovery: revert the commits.

## ux_reference

Result: Passed
Evidence: Built a render harness from the real `Sources/Relaybar` files (all but `main.swift`) and `RelaybarCore`, made `PoolController` with a fixture `pool.json` (helper on a sample computer), and drew the full dropdown from `App.menuNeedsUpdate` with the `All accounts` submenu beside it, at 2x in dark mode. Before (base `0f2bb02`) and After (this branch) have the same SHA-256 `6e5a10a76812`: the change only adds a background launcher refresh in `PoolController.start()`.
Surface: Existing — macOS menu bar dropdown `All accounts` submenu; no browser serves it; owner `Sources/Relaybar/PoolController.swift`
Before: ![Before](ui-before.png)
Proposed: ![Proposed](../../.hard-eng/mock/combined-menu.png)
Mock approval: Human-loop — "Approved" (chat 2026-12-15, after the owner saw the Before and After menu pictures)
Controls: None — no control is added or changed; the menu items are the same
Capture: Offscreen AppKit render of the real dropdown (`App.menuNeedsUpdate`) and its `All accounts` submenu with a fixture home that has no accounts, so the dropdown starts with its separator; Before and After PNGs are byte-identical. The approved Proposed picture is the earlier flat render of the same items.
Review: Inspected the `All accounts` submenu in the helper-reading state on both commits: same rows, order, subtitles and spacing.
Rules:

- Mistake-proof: N/A — no screen change; the fix runs in the background with no choice to make.
- Least effort: Pass — 0 clicks: existing setups get the new `codex+` at app start with no user step.
- Observe: Pass — `codex+` reads the model list from the helper itself; the user records nothing.
- Undo: N/A — no destructive action is added; Stop already removes the list with the terminal commands.
- No clutter: Pass — 13 kept, 0 removed; no row is added to the dropdown or the submenu.
- Hierarchy: Pass — Before and After renders are byte-identical; the `All accounts` rows keep their order and weight.
- Alignment: Pass — identical renders; rows keep the native menu edge.
- Spacing: Pass — identical renders; native menu row spacing is unchanged.
- Design system: Pass — only native `NSMenu` items; no colour, size or component is added.
- Craft: Pass — identical renders at 2x in dark mode; no clipped or misplaced row.
- Messages: N/A — no new text.
- States: N/A — no new state on screen; the launcher keeps the full list until the GPT-only list exists.
- Time: N/A — no times shown.
- Audit: N/A — single-user local menu bar app with no staff or admin roles.
- Accessibility: Pass — native menu items keep their system labels and keyboard use; no control is added.
- Widths: Pass — the native macOS menu sizes itself; identical renders show no width change.
- Performance: Pass — the refresh runs in the background at most every 6 hours or after a Codex update, with `curl --max-time 20`; launches never wait for it.

## Verification

Result: Passed
Evidence: Focused `swift test --filter 'PoolConfigTests|PoolSetupTests'` passed 30 tests. Planted bugs each failed a named test: no Codex-update trigger and no 6-hour trigger (`codexPlusRefreshKeepsOnlyGPTModels`), no detached background run (`codexPlusUsesTheGPTListOnlyWhenPresent`). Full `check --plan-stage Draft --base origin/main` passed tests (95% `RelaybarCore` coverage), build, efficiency, shellcheck, actionlint, zizmor, vulnerabilities and secrets; format failed once and was fixed with `swift format`. Limit: the Linux client is not covered (see Outcome + scope).
E2E: Passed — on the owner's Mac the generated `codex+` was installed; `codex+ app-server` `model/list` returned 65 visible models before the first refresh and the 11 GPT models after it; T3 Code's own Codex+ entry then returned no `claude-opus` model while Claude+ still did.
Real service: Passed — CLIProxyAPI helper over the owner's tunnel: the launcher's two `GET /v1/models` calls wrote a 964 KB GPT-only list, and one real `codex+ exec -m gpt-6-luna` request answered "ready" with that list in use.
AI calls: N/A — no AI calls are added; the launcher only reads model lists.
Retro: macOS `mktemp -d` ignored `TMPDIR`, so the first refresh test raced → prevented via `Tests/RelaybarCoreTests/PoolConfigTests.swift::codexPlusRefreshKeepsOnlyGPTModels`; the old "no Bearer in launchers" check clashed with the curl header format → sharpened to "no access key in launchers" in `Tests/RelaybarCoreTests/PoolSetupTests.swift::usesYourOwnFolders`; format failed first in the Draft check (Ran too late) → step: run `swift format lint --strict` with the focused tests before the full check; Mock first refused a one-line call rename in `PoolController.swift` → None — the rule worked as written; the plan now records the approved picture before the code; `look` flagged a flat submenu drawn by the render harness → None — harness fault, fixed by drawing the submenu beside the dropdown; review 1 found `refreshLaunchers` rewriting more than `codex+` and an untested Codex-update trigger → prevented via `Tests/RelaybarCoreTests/PoolSetupTests.swift::refreshLaunchersUpdatesOnlyRelaybarsCodexPlus` and `Tests/RelaybarCoreTests/PoolConfigTests.swift::codexPlusRefreshKeepsOnlyGPTModels`; review 2 found the 6-hour and background behaviour untested and the launcher text built twice → prevented via `Tests/RelaybarCoreTests/PoolConfigTests.swift::codexPlusRefreshKeepsOnlyGPTModels` and `Tests/RelaybarCoreTests/PoolConfigTests.swift::codexPlusUsesTheGPTListOnlyWhenPresent`, copy merged into `PoolSetup.launchers`; review 3 found the default key command written twice → merged into `PoolConfig.keychainKeyCommand`; the Hard Eng update PR failed HE-ENV-CONFIG (no Sentry DSN for the release job) → None — needs the owner's Sentry project, reported to the owner.

Delivery target: PR
Delivery: Pending — required remote proof.
