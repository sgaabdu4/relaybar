# Antigravity+ in T3 Code and on added Linux computers

Status: Complete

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
Decision: T3 Code accepts a custom Antigravity executable only when its file name is `agy` or `antigravity`, so the Antigravity+ entry runs an `agy` link to `agy+` (`~/Library/Application Support/Relaybar/Antigravity/agy` on the Mac, `~/.config/relaybar/agy` on Linux).
Review fixed: independent review at `74a6c99` (8 findings): 7 fixed and 1 in part — the model lookup ignores proxies and `~/.curlrc`; Replace stops on a foreign or linked `agy+` like Keep; a Mac that got T3 Code after combining gets Antigravity+ on refresh and records it for Stop; a Linux computer with T3 Code running but no settings file gets the entries; Remove keeps an existing Antigravity cache and an edited PATH line; `addPoolEntries` always writes Antigravity+; a real T3 Code run on this Mac now proves the entry.
Review fixed: second review at `c986b8e` (4 findings), all fixed — refresh adds Antigravity+ for an `agy+` the owner kept; refresh checks the T3 Code settings before it records the step for Stop; Remove deletes a T3 Code settings file and secrets folder that the add made, unless the owner added settings since; the `agy` link is made only with a T3 Code entry.
Review fixed: third review at `8da27b3` (4 findings), all fixed — refresh keeps an `agy+` that is a link the owner made; Stop removes a T3 Code settings file that a refresh created; adding a Linux computer stops before any change when its T3 Code settings file is blank; the add checks the T3 Code settings before it changes the host, also when T3 Code runs but the first check did not find it.
Review declined (in part): a real T3 Code run on an added Linux computer :: the unreleased build cannot add a Linux computer without replacing the installed Relaybar; the Mac run uses the same entry, launcher and link, and `clientInstalls` proves the Linux files; the Linux run is a delivery step (re-add the owner's Linux computer after release).

## Acceptance + steps

- [x] Logic: `agy+` sets the gateway URL, key, ACP gateway sign-in and an Antigravity-only model list read from the helper, and stops with a plain message when the helper lists none → `Tests/RelaybarCoreTests/PoolConfigTests.swift::agyPlusOffersOnlyAntigravityModels` runs the real script against a fake `curl` and `agy`.
- [x] Logic: T3 Code gets an Antigravity+ entry that runs `agy+`, and removing the entries removes it → `Tests/RelaybarCoreTests/T3SettingsTests.swift::poolEntriesIncludeAntigravityPlus`.
- [x] Logic: an already-combined Mac gets the new `agy+` and the Antigravity+ entry on refresh, and a launcher the owner replaced stays → `Tests/RelaybarCoreTests/PoolSetupTests.swift::refreshUpdatesAgyPlusAndAddsAntigravityEntry`.
- [x] Adding a Linux computer without `agy` installs it, writes `agy+` in both Keep and Replace, adds Antigravity+ to T3 Code there, and Remove takes all of it away → `Tests/RelaybarCoreTests/PoolClientE2ETests.swift::e2eAddsTheClientWithInstalls` + `e2eRemovesTheClient`, driven by `clientInstalls` in `scripts/pool-e2e-installs.sh` (`scripts/pool-e2e.sh --remote`) with a fake `agy` install site.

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

Result: Passed
Evidence: `swift test` passed 341 tests in 32 suites on the final code; `swift format lint --strict --recursive Package.swift Sources Tests` passed; `python3 .hooks/hard-eng.py hot-paths` on the changed sources: 0 findings.
E2E: Passed — `scripts/pool-e2e.sh --remote` (Docker, real helper binary) passed all 6 cases on the final code (third review round; one run before it failed `helperMoves` when the real Claude Code installer exited with no message, and the next run passed unchanged): `clientInstalls` (fake install sites: Keep gave `agy`, `agy+`, the `agy` link and the three entries; Replace gave `agy+` and only Antigravity+; Remove took away `agy`, the link and the `~/.profile` lines) and `clientConnects` (the real Antigravity CLI installer ran in the container, T3 Code got all three entries, Remove left no trace).
Real service: Passed — the owner's helper on their Linux helper computer through this Mac's tunnel: `agy+ -p "Reply with exactly: POOL-OK"` answered `POOL-OK`; `agy+ acp` listed only Antigravity models (33, no Claude or ChatGPT plan models) and answered a prompt; real T3 Code listed **Antigravity+** with only Antigravity models once its executable was the `agy` link (it refused the `agy+` name), and a T3 Code task on Antigravity+ with `gemini-2.5-flash-thinking` replied `ANTIGRAVITY-PLUS-OK`. Not checked: Gemini 4 family requests, which need the helper's nightly update to CLIProxyAPI 8.1.26 or later; a real T3 Code run on an added Linux computer (delivery step).
AI calls: N/A — Relaybar makes no AI calls; it only writes launchers and settings.
Retro: Ready check wanted a `path::test` on the E2E row → None — fixed at once, the template already asks for it; old test expectations failed after the change → None — they were updated with the behavior; `agy+` broke because agy's ACP mode ignores `--settings` → Outside cause: None — upstream agy change, now pinned by `Tests/RelaybarCoreTests/PoolConfigTests.swift::agyPlusOffersOnlyAntigravityModels`.; T3 Code refused the `agy+` file name and the review found 8 gaps → Judgement: the review step (`python3 .hooks/hard-eng.py challenge`) caught them before the PR, and `Tests/RelaybarCoreTests/PoolSetupTests.swift::refreshUpdatesAgyPlusAndAddsAntigravityEntry` pins the `agy` link; `helperMoves` failed once because it read the hub settings after CLIProxyAPI rewrote them with a hashed secret → Mechanical: fixed at its owner, `scripts/pool-e2e-moves.sh` reads the settings before the restart; `helperMoves` failed once when the real Claude Code installer gave no message → Outside cause: None — internet download in the container, the next run passed unchanged

Delivery target: PR
Delivery: Pending — required remote proof.
