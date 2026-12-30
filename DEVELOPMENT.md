# LootTracker development

## Current status

**Authoritative handover Â· main Â· v0.4.199**. Start here and read the newest [release notes](CHANGELOG.md). The [historical handover](docs/DEVELOPMENT-HISTORY.md) is a frozen record through v0.4.195. Its baselines, pending checks and proposed next steps describe their own dates only. Search by version or feature when background is needed.

### Open work, in priority order

- **Next client check** After updating and /reload, skin a raptor and immediately cast Healing Wave. Verify leather appears once under Skinning. Capture /lt incident on recurrence.
- **Gathering** ? Pull and /reload, gather Peacebloom and hover another Peacebloom. Verify a single average per node line and the Herbalism count. Check vein hover and repeat taps opportunistically.
- **Group loot** ? Confirm personal loot retains its source after another player's matching receipt. Capture /lt incident before reload on recurrence. Unknown or shared targets and receipts beyond two seconds remain ambiguous.
- **Opportunistic checks** ? Count all vendor sales with older inventory, Bestiary sample breakdown and Fishing Rack attribution/icon. Request one gameplay check at a time. Complete skinning/node samples for shared estimates remain deferred.

### Verified and closed

- v0.4.199 reproduced the missing Heavy Leather before the fix. A unique matching personal skinning slot now handles early chat and ignores the later clear. The full Windows suite passed.
- v0.4.198 replays spell 2366, Silverleaf and three Peacebloom plants. Receipt quantities can exceed source quantities. Hover uses a unique learned title when the GUID is missing. Earlier Objects remain separate.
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
