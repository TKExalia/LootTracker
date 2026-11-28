# Development notes

Baseline: v0.4.4, tested in WoW Forever. Repository root is the installed addon folder. Preserve SavedVariables names ForeverLedgerDB and ForeverLedgerCharDB. Keep Auctionator pricing unchanged.

## v0.4.5 priorities
- Fishing attribution regression: opening a trunk during a fishing cast was followed by a catch attributed to Other Loot. Investigate state reset; logs show fishing GameObject ID 35591. Verify before relying on it.
- Two identical nonstackable trunks caught simultaneously produced two ambiguous GUID candidates. Resolve only when evidence establishes the same source and matching quantities; never guess across sources.
- Replace Fishing coin icon with the standard fishing profession icon.
- Fishing Rack: verified GameObject ID 612090, Camper's Lure x5 attributed to nil. Attribute by object ID, not item or cast timing.
- Pool detection: pool and open-water logs both expose GameObject ID 35591 in Tanaris. No reliable distinction in captured events. Keep unified Fishing; no mouseover or catch inference.

## Verified in game
- Fishing, named containers, disenchanting attribution.
- Container coin attribution and alternate "You receive item:" receipts when matched to pending loot.
- Tracked consumed items retain drop history and lose their value contribution; untracked originals must not be deducted.
- v0.4.4: Escape no longer closes main window; Catches, Opened and Disenchanted counters work. Historical counters not reconstructed.
- Group loot zone fallback implemented according to prior development notes but still needs in-game verification. Prefer reliable NPC, then zone for confirmed roll wins, otherwise Other Loot.

## Backlog
- Count kills without loot; combat-log event registration previously triggered a blocked-action error.
- Improve All Time performance and support per-character totals.
- Archive and restart sessions on dungeon entry without duplicates.
- Animated/static/disabled portrait options.
- Quest rewards grouped by quest, including gold, items and completion count.
- Investigate random suffix item-key collisions.
- Verify debug window position persistence and group loot.

## Diagnostics
Use /lt debuglog; recording is optional and must not affect normal tracking. Capture actual event sequences before changing attribution. Preserve existing data. Test changes in game before marking verified.

These notes summarize prior in-game testing and decisions, not a fresh source-code audit.
