# LootTracker development

## Current status

**Authoritative handover · main · v0.4.197** (runtime released 27 December 2026). Start here and read the newest [release notes](CHANGELOG.md). The [historical handover](docs/DEVELOPMENT-HISTORY.md) is a frozen record through v0.4.195. Its baselines, pending checks and proposed next steps describe their own dates only. Search by version or feature when background is needed.

### Open work, in priority order

- **Next client check** — Pull and /reload, then play normally in a group. The player's own loot should retain its source when someone else receives the same item first. If Other Loot recurs, capture /lt incident before reloading. No deliberate reproduction needed. Unknown or shared targets and receipts beyond the two-second grace period can still be ambiguous.
- **Opportunistic client checks** — Verify Count all vendor sales with older inventory and toggle it back off. Check Bestiary sample breakdown on independent personal and bundled observations. Check repeated mining taps count one node per vein and Fishing Rack (612090) attribution/icon when encountered. Request one gameplay check at a time.
- **Awaiting evidence** — Capture /lt dl before reload after a successful herb gather, including cast, source and receipt. Dedicated Herbalism tracking awaits that trace. Complete skinning/node sampling and world gathering tooltips remain deferred.

### Verified and closed

- v0.4.197 tests cover same-zone combinations, overlapping visits, dungeon resume and open filter previews. Mixed routes and legacy combinations remain archive-only. Confirm the merge prompt after /reload and filter preview in client when convenient.
- v0.4.196 corrects scoped crafting and sale counts. The new removal regression failed before the fix and passed after it, including lifetime isolation. In-game header rendering remains unverified.
- v0.4.195 reserves personal slots. The Keen Raptor Tooth replay, duplicate clears, competing receipts, skinning and group rolls pass locally. Live confirmation remains above.
- Windows validation on this baseline passed all 18 regression scripts, the generated sample check and 24 root Lua syntax checks using CPython 3.13 and Lupa 2.6 (standard Lua 5.1). These checks cover mocked events. Client behavior and GitHub Actions results require separate verification.
- Simultaneous identical trunks passed the 2 December live retest (six distinct GUIDs and six matched consumptions including the pair). The original deferred check is closed. Pool and open-water fishing remain indistinguishable using reliable evidence.

## Working rules

- Follow [AGENTS.md](AGENTS.md) for delivery and [README.md](README.md) for user behavior. The user pulls main into Interface/AddOns/LootTracker via GitHub Desktop and runs /reload.
- Target WoW Forever (interface 16001). Guard optional APIs/events and use LL.Plain for restricted values. Combat log registration was blocked. Avoid assumptions about AoE loot or retail APIs.
- Preserve Daylight's MIT credit, ForeverLedgerDB, ForeverLedgerCharDB, existing history and Auctionator pricing. Preserve original acquisition history when consuming tracked GUID value. Keep shared estimates out of personal records and earnings.
- Follow load order in [LootTracker.toc](LootTracker.toc). Start with Tracker for event evidence, Ledger/Session for scopes, Commerce and purchase modules for transactions, Pricing for valuation, Report for aggregation and UI_* for presentation.

## Windows regression tests

From the repository root in PowerShell, use 64-bit CPython 3.13 with pip. Substitute the full python.exe path for python if Windows selects a Store alias. First-time setup needs access to PyPI. Keep the environment outside the addon directory.

~~~powershell
$venv = Join-Path $env:LOCALAPPDATA 'LootTracker-tests-py313'
python -m venv $venv
& "$venv\Scripts\python.exe" -m pip install --only-binary=:all: lupa==2.6
~~~

For every run, including in a new shell, use

~~~powershell
$venv = Join-Path $env:LOCALAPPDATA 'LootTracker-tests-py313'
& "$venv\Scripts\python.exe" tools/run_tests.py
$LASTEXITCODE
~~~

Expect a PASS summary and exit code 0. On failure, inspect the first failing script or traceback. No activation or system Lua installation is needed.

[The runner](tools/run_tests.py) reads the ordered Lua commands from [CI](.github/workflows/lua-tests.yml), checks them against tests/*.lua and runs each in a fresh lupa.lua51 runtime. It runs the sample generator with --check and compiles each root Lua file with loadfile without executing it. CI uses Ubuntu lua5.1 and luac5.1 -p. Keep the runner aligned if workflow steps or syntax change. Add new regression scripts to CI. Never regenerate bundled data just to silence a failed check.
