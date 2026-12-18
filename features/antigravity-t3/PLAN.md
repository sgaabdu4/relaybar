# Antigravity+ in T3 Code and on added Linux computers

Status: Ready

## Outcome + scope

Combined Antigravity accounts work in T3 Code and in `agy+`, on this Mac and on Linux computers added in **Computers**. Relaybar adds an **Antigravity+** entry to T3 Code next to Claude+ and Codex+, rewrites `agy+` so it reaches the helper in a way `agy acp` honours and so only Antigravity models are offered, and installs `agy` on an added Linux computer that lacks it. Non-goals: changing the helper's config or version (the nightly update already brings CLIProxyAPI 8.1.26+, which resolves bare Gemini family names), refreshing `agy+` on Linux computers added before this change, and any new screen.
Journeys: Add a Linux computer (owner) — proposed: same taps, typed fields, screens and 0 messages as today; the add now also installs `agy` when missing and adds Antigravity+ in T3 Code. Pick Antigravity+ in T3 Code's model picker (owner) — new entry, 1 tap, 0 typed fields, 0 screens, 0 messages.

## Sources + coverage

Sources: N/A — the user's request ("fix relaybar", so Antigravity works through combined accounts in T3 Code on the owner's Linux computer) is the only source.

## Repository context

Owners: `Sources/RelaybarCore/PoolConfig.swift` (`agyPlus`), `Sources/RelaybarCore/T3Settings.swift` (pool entries), `Sources/RelaybarCore/PoolSetup.swift` (`finishLocal`, `refreshLaunchers`), `Sources/RelaybarCore/PoolClient.swift` + `PoolClientInstall.swift` (Linux add, install, remove), `Sources/RelaybarCore/PoolState.swift` (`PoolLinuxClient`), `Sources/RelaybarCore/Pool*.swift` names (`Pool.claudeName`), `scripts/pool-e2e-installs.sh`, `README.md`.
Evidence: today `agy+` fails on this Mac with `unknown provider for model gemini-4-neon`; `agy acp` ignores `--settings`, so T3 Code cannot use the current `agy+`; `agy acp` with `AGY_LLM_GATEWAY_URL`, `AGY_LLM_GATEWAY_API_KEY` and `AGY_ACP_ENABLE_GATEWAY_AUTH` answered a prompt through the helper; without `AGY_LLM_GATEWAY_MODELS` it lists every helper model and picks `claude-fable-5` (a Claude plan), with it the list is limited; the helper's `/v1/models` marks each model `owned_by`.
Same cause: N/A — new behavior; the old `agy+` form (`--settings` + `GOOGLE_GEMINI_BASE_URL`) exists only in `PoolConfig.agyPlus`, searched with `rg -n 'GOOGLE_GEMINI_BASE_URL|modelProvider' Sources Tests scripts`.
Single source: Antigravity+ entry id and name → `T3Settings.antigravityPoolID` + `Pool.antigravityName`; the launcher text → `PoolConfig.agyPlus`; the install address → `PoolInstallSite.antigravity`; searched `rg -n 'claudePoolID|codexPoolID|claudeName|codexName|agy\+' Sources Tests scripts`.

## Decisions + authorization

Blockers: None.
Handoff: Approval
Authority: Autonomous — "(Recommended) Autonomous: I plan, build, test and open one PR, and only stop for real decisions" (chat 2026-12-18); scope "fix relaybar" (chat 2026-12-18).
Decision: `agy+` uses agy's `AGY_LLM_GATEWAY_*` variables, because `agy acp` honours them and the documented Gemini API key route needs a settings file inside T3 Code's own per-entry folder.
Decision: only models the helper marks `owned_by: antigravity` are offered, so Claude and ChatGPT plans never run inside agy (README rule 2).

## Acceptance + steps

- [ ] Logic: `agy+` sets the gateway URL, key, ACP gateway sign-in and an Antigravity-only model list read from the helper, and stops with a plain message when the helper lists none → `Tests/RelaybarCoreTests/PoolConfigTests.swift::agyPlusOffersOnlyAntigravityModels` runs the real script against a fake `curl` and `agy`.
- [ ] Logic: T3 Code gets an Antigravity+ entry that runs `agy+`, and removing the entries removes it → `Tests/RelaybarCoreTests/T3SettingsTests.swift::poolEntriesIncludeAntigravityPlus`.
- [ ] Logic: an already-combined Mac gets the new `agy+` and the Antigravity+ entry on refresh, and a launcher the owner replaced stays → `Tests/RelaybarCoreTests/PoolSetupTests.swift::refreshUpdatesAgyPlusAndAddsAntigravityEntry`.
- [ ] Adding a Linux computer without `agy` installs it, writes `agy+` in both Keep and Replace, adds Antigravity+ to T3 Code there, and Remove takes all of it away → `Tests/RelaybarCoreTests/PoolClientE2ETests.swift::e2eAddsTheClientWithInstalls` + `e2eRemovesTheClient`, driven by `clientInstalls` in `scripts/pool-e2e-installs.sh` (`scripts/pool-e2e.sh --remote`) with a fake `agy` install site.

## Baseline + execution

Result: Passed
Evidence: `python3 .hooks/hard-eng.py check --plan-stage Draft` on `9675b3c` (2026-12-18): base commit passed the required CI checks; secrets-files and secrets-history passed.
Execution: One builder (this session), first slice = `agy+` + Antigravity+ entry on the Mac, then the Linux add; code review through `python3 .hooks/hard-eng.py challenge`.

## Risks + recovery

- `AGY_LLM_GATEWAY_*` is not in agy's public docs → a future agy can drop it; recovery: `agy+` and Antigravity+ fail with agy's own error, Claude+ and Codex+ are untouched, and the entry can be removed in T3 Code.
- Gemini 4 family names need CLIProxyAPI 8.1.26 or later → the helper's nightly update installs it (8.1.27 is 3 days old on 2026-12-18).

## ux_reference

N/A — no screen changes; the new T3 Code entry is T3 Code's own picker.

## Verification

Result: Pending
Evidence: Pending
E2E: Required — `scripts/pool-e2e.sh --remote` with the install case: a Linux client without `agy` gets `agy`, `agy+` and the Antigravity+ entry, and Remove deletes them.
Real service: Required — the owner's helper on their Linux helper computer: `agy+ -p` and one `agy+ acp` prompt answered through the helper with an Antigravity model.
AI calls: N/A — Relaybar makes no AI calls; it only writes launchers and settings.
Retro: Pending

Delivery target: PR
Delivery: Pending — required remote proof.
