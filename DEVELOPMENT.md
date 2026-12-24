# LootTracker — development handover

Updated 30 November 2026. Current baseline: v0.4.74, main branch. Earlier checkpoint sections are retained as history; the final checkpoint supersedes older proposals.

## Workflow and constraints
- Canonical repository: https://github.com/TKExalia/LootTracker. User clones directly into Interface/AddOns/LootTracker, pulls with GitHub Desktop, then /reload. Commit changes to main and bump TOC version and CHANGELOG.md.
- WoW Forever, not vanilla or retail: do not assume APIs or AoE looting. Combat log registration was blocked; use guarded optional events and LL.Plain for restricted values.
- Preserve MIT upstream credit (Daylight), SavedVariables ForeverLedgerDB and ForeverLedgerCharDB, existing loot history and working Auctionator pricing.
- Work autonomously on agreed tasks; stop for necessary user input, significant decisions, or completion. Keep responses concise; one gameplay test at a time. Do not claim unperformed tests.

## Current features and verification
| Feature | Status |
|---|---|
| Fishing, named containers, disenchanting, consumed GUID value exclusion | Verified basic cases |
| Fishing object ID 35591 | Verified; pool and open water indistinguishable; do not infer pool |
| Fishing Rack object ID 612090 | Implemented; attribution/icon retest deferred |
| Simultaneous identical nonstackable trunks | Batch GUID matching implemented; test deferred |
| Four scopes: This Session, Last Hour, This Zone/Dungeon, All Time | Verified transitions and reload persistence |
| Last Hour expiry | Provisionally passed; user may have reset |
| Independent scope resets | User confirmed working |
| Account-wide/current-character All Time toggle | User confirmed cross-character isolation |
| UI virtualization and lazy portraits | User confirmed major CPU improvement; no portrait options needed |
| Per-source hourly rates | Implemented; not separately verified |
| Empty corpse counting | v0.4.16 verified: one normal and one empty corpse yielded two kills |
| Observed drop rate | v0.4.17 verified 100% (2/2) for two stack drops |
| Average quantity per drop and per kill | v0.4.18 user confirmed looks good |
| Automatic rolling debug log | v0.4.21 retains 500 lines, no time expiry; runtime wrap/performance not separately verified |

## Attribution and statistics
- Kills mean corpses opened, not every combat kill. Normal windows use GetLootSourceInfo(slot) GUIDs, deduped for 600 seconds. Empty windows probe slot 0 (returned nil in test), then use dead mouseover creature with UnitIsTapDenied false. Verified Dust Stormer GUID matched death and empty window. Mouseover fallback remains heuristic; no AoE looting in Forever. Do not count UNIT_DIED alone: it fires for other players too.
- Drop rates count each item key once per identifiable single-corpse window, including empty windows. Exclude ambiguous windows. Numerator is offered drops, not necessarily items received. Historical data before v0.4.17 is not included. Quantity samples start v0.4.18, separately from probability samples; sum stack quantities per corpse.
- Container/disenchant consumption must match exact tracked item GUID, retain original quantity/history and exclude consumed value. Untracked originals must not be deducted. Bag snapshot and delayed GUID matching are used.
- Group loot preference: reliable NPC, then zone for confirmed roll win, otherwise Other Loot. Needs validation.
- Debug: /lt debuglog, automatic rolling 500-line circular buffer, pause/resume/clear/select all. Copy before reload/logout; not persisted. No time expiry so AFK does not itself erase logs.

## Deferred gameplay backlog
- v0.4.29 simultaneous tooltip comparison and colours user-confirmed; no-sample scopes and both lifetime modes not separately verified.
- Intermittent normal mob loot attributed to Other Loot: observed once, no log. Capture rolling log on recurrence; do not guess cause.
- Group Need/Greed attribution: next dungeon.
- Fishing Rack attribution/icon and simultaneous identical trunks: next fishing session.
- Quest rewards grouped by quest (items, gold, completion count): defer until new character.
- Last Hour definitive expiry test if convenient. Empty containers low priority; existence uncertain.
- Dungeon auto session restart/archive was an earlier proposal, not a current commitment; reassess given independent dungeon scope.
- Portrait configuration removed from backlog after performance fix.

## Next task: comprehensive code review (no gameplay required)
Read actual current source, identify reproducible issues, prioritize correctness, then add automated regression tests and review performance. Inspect existing test harness before claiming it runs. Do not blindly implement speculative fixes.

Known review targets (suspected risks, not all confirmed):
1. Delayed item GUID attachment: Ledger.AttachGuid searches recent/current zone/current character records rather than retaining exact receipt references. Scope resets, zone changes and repeated identical items may misattribute GUIDs. Review batch and individual matching together.
2. Last Hour aggregates all timestamped buckets repeatedly (Mobs/Totals/Unattributed); expiry uses table.remove at front; review ticker refresh and memory/CPU under large histories.
3. Empty loot mouseover fallback can misidentify an unrelated dead creature; tapDenied=false alone is not proof of ownership. Check dedup, reopened corpses, noncorpse empty windows, and source availability.
4. Drop samples: verify all scope merges/resets, stack quantities, multiple source slots, historical migration, filtered/unclaimed entries, and offered versus received semantics.
5. Loot receipt matching: inspect pending slot queues, event order, duplicate LOOT_READY/OPENED/CLOSED, alternate chat receipts, group fallback and Other Loot diagnostics.
6. Zone key uses instance map ID rather than unique run ID; same-instance resets and non-dungeon instance types may need review. Scope reset confirmation may race zone changes.
7. Review random suffix item-key collisions, archive behavior, debug window geometry, and always-on diagnostic overhead.

After review: add targeted automated tests, fix confirmed issues, then update README and this handover. Preserve tested behavior and user data. First source-review pass completed for delayed item GUID scope matching. Exact receipt references now guard delayed attachment to all five scopes, including cross-zone/session/reset and expired-hour cases. Added standalone regression harness at tests/ledger_guid.lua (not executed in this environment; no Lua interpreter available). Also fixed quadratic front-removal for expired hour buckets and prevented competing identical pending receipts from grabbing a single GUID. Hour aggregation now caches the read-only aggregate until a mutation or expiry and Report.Build uses a single snapshot. The UI still refreshes once per second in Last Hour; pricing and rendering costs have not been benchmarked. Review targets 3–7 remain open.

## Next feature proposal: optional RuneLite-style grid view
User wants to explore an alternative layout inspired by the RuneLite Loot Tracker screenshot: compact source headers with count and total value, square item grid, yellow quantity overlays, dark backgrounds and subtle borders. Preserve current list layout as an option, existing tooltips, scopes, filters, pricing and history. Exact layout, sizing, sorting and implementation remain to be decided. Review UI virtualization before implementation; do not regress performance. Pause comprehensive review while exploring this feature; remaining review targets and deferred tests remain open.

## Current checkpoint (v0.4.45)

- Session renaming, reload persistence and history navigation verified.
- Container drop sampling implemented for identifiable complete loot windows only; direct receipts and empty windows excluded. Fishing and disenchanting deliberately excluded.
- Next gameplay test: open multiple identical containers and verify drop samples and consumed GUIDs. Batch GUID matching already exists.
- History combination selection mode implemented; reopening menu between selections remains a UX limitation. Combining archived records into active session remains outstanding.

- RuneLite style implemented alongside Modern and Blizzard.
- Session and zone history navigation, dungeon re-entry persistence and paused dungeon timers implemented; zone navigation and re-entry verified in game.
- Successful English system reset message confirmed solo. Automatic separation implemented with default-on toggle; test enabled/disabled and non-leader receipt later (instance reset limit).
- Scoped item/source removal verified in game.
- History dropdown implemented; awaiting in-game test on session and zone tabs.
- History selection, detached aggregation and custom names implemented. Combined records and unfinished dungeon records cannot be combination inputs. In-game verification pending; test rename and combination before further feature work.
- Deferred: group loot deduplication, lockbox receipt attribution, remaining review targets above.

## Latest handover — end of 29 November 2026 session

This section supersedes earlier test statuses and next-task proposals.

Verified:
- Session renaming, reload persistence, archiving, history navigation and scoped removal.
- UBRS log confirms three roll wins (one own, two other players) attributed to roll zone, with all three duplicate receipt messages ignored.

Outstanding gameplay tests:
- Container drop statistics and simultaneous identical container GUID matching: open at least three identical containers, inspect tooltip and debug log. Only identifiable full windows sampled; direct receipts and empty windows excluded. Fishing and disenchanting intentionally have no drop statistics.
- Non-leader dungeon reset: user ran same dungeon twice and believes records merged. Cause unconfirmed; capture reset and re-entry log while another party member resets. Solo reset message previously verified. Toggle-off test deferred.
- History combining: no suitable completed dungeon records available yet. Test archived originals, summed loot/duration, unchanged lifetime totals. Current UI requires reopening between selections. Combining archived records back into active session remains unimplemented.
- Reset footer alignment latest adjustment not explicitly verified.

New findings from UBRS log:
- UNIT_HEALTH trace floods rolling buffer with repeated nil-target entries. Prioritize suppressing redundant diagnostics without changing tracking behavior.
- Roll dedup passed observed cases; boss attribution fell back to dungeon. No reliable source GUID observed for roll starts.
- Tarnished Undermine Real slot classified as other; investigate currency handling separately.
- Comprehend Scroll outputs (You receive item:) unmatched; investigate only with reliable attribution/consumption evidence. Conjured water ignored correctly.
- No changes made in response to UBRS log yet.

Next development task: reduce diagnostic noise, then finish history combination UX and active-session merge with overlap safeguards. Add regression tests; do not claim execution unless actually run. Continue agreed work without requiring gameplay tests that the user cannot conveniently perform. One test at a time when needed.

## Checkpoint v0.4.46

Target health/flag diagnostics now skip missing GUIDs and deduplicate unchanged target state across both events. Target changes, clearing and toggling recording reset the diagnostic cache. No loot tracking logic changed. Runtime verification pending. Next: history combination UX and active-session merge safeguards; outstanding gameplay tests above remain deferred.

## Starting a new conversation

Review context size after roughly 5–10 development iterations or sooner after large logs/source reviews. This is a heuristic, not a measured limit. Proactively recommend a fresh conversation at a suitable checkpoint. Before switching, update this checkpoint with version, verified features, outstanding tests, known issues and next task. Read DEVELOPMENT.md, CHANGELOG.md and relevant current source at the start of the next conversation. The current checkpoint supersedes older task proposals above.

## v0.4.47 checkpoint
Empty zone archive suppression and display fallback implemented; runtime validation pending. Dedicated combination window and session merge provenance remain next. User confirmed originals must remain and other scopes must not change. Continue autonomously until gameplay input is needed.

- v0.4.48: use displayed zone name in navigation, including fallback records; runtime verification pending.

- v0.4.49: dedicated combination window implemented; test persistent selection and combined result. Active-session merge remains pending.

- v0.4.50: unified compact source headers across styles; gameplay verification pending. Portrait flicker remains unresolved: occurs in both styles, on tab/window transitions and when hovering disenchantable bag items, even with Disenchant Buddy disabled.

- v0.4.51: portrait diagnostics added; user confirmed compact headers and that portrait animation restarts while character window model is unaffected. Await controlled bag-hover log; no fix yet.

- v0.4.52: generic GameObject attribution uses negative half-integer keys distinct from integer NPC/container/group IDs. Cactus Apple log confirms object 171938. Object names fall back to ID; no verified client name API. Existing Other Loot unchanged. Test arbitrary world-object loot and reload persistence.

- v0.4.53: skinning success (8613 or Skinning) followed by creature loot within three seconds routes to Skinning (-4), without recording kills or drop samples. Await live test. Portrait log also confirms refresh hides/shows pooled frames and reassigns models; bag-hover-specific cause still unverified.

- v0.4.54: user confirmed skinning classification works; now group by creature using negative quarter-integer keys, distinct from object half-integer keys. Legacy generic skinning retained. Test species grouping.

- v0.4.55: skinning species grouping confirmed by user. Quest reward attribution pending event-order evidence; trace quest events, quest identity/title/money and merchant boundaries. Backlog: independent reversible display grouping for corpse, skinning, quest, world-object and container categories across live and archived scopes; never merge stored data for display grouping.

- v0.4.56: logs confirm QUEST_TURNED_IN(id,xp,money) precedes Earth Sapta receipt even after dialogue advances. Quest IDs use negative .75 namespace. One-second receipt window, merchant guard, money from event. Test item and money-only quests; verify no duplicate money chat and no unrelated quest acceptance items. No live test yet.

- v0.4.57: Rough Quartz post-turn-in confirmed tracked; Earth Totem receipt preceded QUEST_TURNED_IN for 1518 and was missed. Buffer unmatched receipts during QUEST_COMPLETE, commit only on matching turn-in within two seconds; clear on finish/merchant. Buffered receipts currently lack bag GUID matching. Retest both event orders and money-only rewards.

- v0.4.58: quest header prefix and GossipFrame AvailableQuestIcon; display-only, existing records included. Burning Blade Medallion two post-turn-in rewards verified; pre-turn-in and money still need live tests. Quest icon path needs visual confirmation.

- v0.4.59: /lt dl opens the existing debug log window; original commands retained.

- v0.4.60: user reported quest exclamation icon pixelated; trial standard INV_Misc_Note_01 parchment icon. Await visual confirmation.

- v0.4.61: custom 64x64 transparent quest marker TGA; verify texture loads in client.

- v0.4.62: category grouping settings and view-only aggregation; defaults off. Grouped source stats/removal disabled; toggle off to inspect/remove individual records. Quest marker confirmed by user. Verify totals and settings layout in client.

- v0.4.63: restart button center anchored at footer midpoint; visual confirmation pending.

- v0.4.64: screenshot confirms Blizzard footer imbalance; raise button 4 UI units, other styles unchanged.

- v0.4.65: remove record selector arrow suffix per user preference; menu behavior unchanged.

- v0.4.66: hover trace confirms 4 refreshes/sec with complete ScrollBox provider release. Use existing pooled virtualized ScrollFrame list across skins; Blizzard/Modern scrollbar appearance may change. Retest hover, scrolling, resizing, and loot updates. Refresh trigger still under investigation.

- v0.4.67: portrait flicker confirmed fixed by user. Add tooltip identity diagnostics for world-object naming; no attribution changes. Test hover then loot on shaman.

- v0.4.67: active-session merge via combination window; persistent source IDs on live and archived sessions; reject overlapping archives, retain originals, merge only live scope in place. Test totals, repeat import, reload, restart and overlapping archives. Imported historical item GUIDs are not copied.

- v0.4.67 user reports merge working. v0.4.68: only refresh prices for item metadata awaited by pricing; unrelated item-data events previously triggered full UI refresh. Retest hover trace; exact trigger not yet confirmed.

- v0.4.69: user verified portrait flicker fixed and quest gold working. Fixed fallback zone rename targeting and skip combined/empty fallback records. Test renaming previous populated zone while in an empty zone, including reload. Remaining: world-object naming log, non-leader dungeon reset, category grouping verification, performance/data integrity review.

- v0.4.70: combination window no longer rebuilds every archived report on every checkbox click; cached values invalidated on history, prices and settings events. Verify selection responsiveness with a large archive.

- v0.4.71: header rates use displayed report duration rather than live scope; avoids repeated scope lookups and incorrect archived rates. Unknown labels preserve fractional IDs. Verify archived header rate against archived duration.

- Added standalone tests/session_merge.lua covering live receipt identity, archive immutability, scope isolation, duration and overlap rejection after restart. Run from repository root with Lua; not executed in connector environment.

- Initial GitHub Actions run 46457629475 passed both regression tests. Added grouping regression coverage for five categories, independent toggles, unchanged totals, consumed/unclaimed quantities and snapshot immutability.

## Handoff checkpoint — 2026-11-30
- Runtime version 0.4.71. User verified portrait flicker, quest gold, and initial active-session merge. Do not reopen these tests unnecessarily.
- GitHub Actions now runs ledger_guid, session_merge and report_grouping regression tests. Latest observed run: completed, success, https://github.com/TKExalia/LootTracker/actions/runs/46457890074.
- Next: expand zone history/dungeon reset regression coverage; investigate remaining data integrity issues. Await natural world-object tooltip log (different object and item names), non-leader dungeon reset log, category grouping UI verification, historical header rates and fallback zone rename verification.
- User explicitly wants autonomous commits to main, no acknowledgement-only turns, and no stopping unless a concrete test, decision or blocker requires input. Keep outstanding list free of verified tasks. Periodically checkpoint and recommend a new chat before context grows too large.

- v0.4.72: Added tests/zone_history.lua and CI coverage for same-map re-entry, reset notification and toggle, unrelated dungeon reset, finishing a run outside, empty-zone display fallback, and manual zone reset. This does not establish whether non-leaders receive reset notifications. Next review: receipt/drop-sample correctness and data-integrity edge cases. Verify CI for this version before treating tests as passed.

- v0.4.73: Data-integrity review found that Report.Build attached drop statistics only to positive NPC IDs; named container samples were recorded but never exposed to item tooltips. Container items now receive the same stats (with no fishing/disenchant/object sample display). Fractional object IDs are rejected from container sampling defensively. Added tests/drop_samples.lua and tests/report_drop_stats.lua plus a Lua syntax pass to CI. Automated tests are not a substitute for the deferred natural container gameplay test. Next: review quest receipt buffering and money attribution for event-order/data integrity, without speculating about unobserved gameplay.

- v0.4.74: Quest completion counter now records every confirmed QUEST_TURNED_IN, including quests with no items/coin, independent of receipt order. Subsequent item receipts do not double-increment the counter. Added tests/quest_completion.lua for reward/no-reward cases, buffered receipts, wrong quest identity and merchant guard. No in-game quest event-order claim added. Next natural gameplay verification: at least three identical named containers, inspect item tooltip Drop Stats and optionally copy /lt dl if attribution/sample counts look wrong. Other deferred checks: non-leader dungeon reset, world-object identity, grouped UI totals and archived scope rates. Do not reopen verified portrait flicker, quest gold, session merges.

## Latest checkpoint — v0.4.74 (30 November 2026)
- Main includes v0.4.72 zone history/reset regression tests, v0.4.73 container tooltip sample reporting, and v0.4.74 unconditional quest completion counting on confirmed turn-in.
- GitHub Actions **passed** all seven Lua suites plus Lua 5.1 syntax validation on commit d67c9a24f5b80f876eb5d603dee4eecb0915db7b: https://github.com/TKExalia/LootTracker/actions/runs/46459500941. This does not constitute in-game verification.
- Container drop statistics **verified in game**: three Mithril Bound Trunks, including one coin-only window, yielded Thick Leather 2/3 (66.67%), average 4, range 4–4, total 8, matching both tooltip scopes. Duplicate window events did not inflate samples. Combined coin receipt 281 copper matched 103+178; separate 165 copper receipt also attributed correctly. Consumed GUID matching was false for two trunks and true for one; their original tracked status is unknown, so consumption exclusion is not independently verified by this test.
- Outstanding evidence-dependent work: non-leader instance reset event, alternate world-object tooltip identity, quest rewards arriving before QUEST_TURNED_IN, category grouping UI totals/setting layout, archived header rates, fallback zone renaming. These are not verified; do not reopen portrait flicker, quest gold, or active session merging.
- Follow-up source review: coin receipt duplicate detection around quest rewards and non-window receipts; avoid speculative changes without event evidence.

- v0.4.75: Fix stale pending coin entries for combined solo receipts observed in the trunk log. Only combine consecutive confirmed same-source slots with exact summed amount; mixed-source and group split behavior unchanged. Regression coverage added to quest_completion.lua. CI pending. No additional gameplay test required for this narrow fix.


### v0.4.81 live verification
- User confirmed single LFG eye crop and expand/collapse-all toolbar toggle work in-game.
- v0.4.80 screenshots verified grouped Group Loot and separate GL - dungeon headings, header counts, and removal of header +/- icons. No repeat testing needed.


## Latest handoff — v0.4.82
- Removed individual quest header prefix; icon and grouped Quests heading retained. Visual confirmation pending, no dedicated test needed.
- v0.4.81 CI passed; group loot naming/grouping, eye crop, collapse toggle and header layout verified in game.
- Next autonomous task: performance and data integrity review, starting with Report.Build and refresh costs. Archived duration and fallback rename have automated coverage. Deferred natural gameplay evidence: non-leader reset, alternate world-object identity, pre-turn-in quest receipts. Do not repeat verified tests.

- v0.4.83: Added /lt resetwindow recovery command. User reports intermittent resize jump; underlying cause not yet established. Verify recovery command in game.

- v0.4.84: User reports dungeon runs consistently combine. Added instance GUID probes on target change; compare initial entry, same-instance reentry and reset/reentry. Map ID is not a unique run ID. No separation logic changed until evidence confirms a stable discriminator.

- Scholomance live evidence: two creatures in the same run had different GUID server and candidate instance fields (4312/15082582 vs 40716/8278302). Do not use these fields as run identity. v0.4.86 logs reset handling status and finished record count; existing reset tests pass historically, live cause not established. Empty live records intentionally display previous populated history until loot arrives.

- v0.4.87: Reviewed uploaded Nova Instance Tracker Modules/Data.lua: cast GUID detection uses fifth field. Added raw player cast GUID diagnostics; test same instance reentry and reset before changing run identity. No tracking behavior change.

- v0.4.88: Live Ruins of Lordaeron test confirms cast GUID fields vary per cast, Nova records four entries despite one reset. Reset notification enabled finished=0 with no loot. Default separation now creates fresh run on entry, disabled resumes unfinished history. Empty visits discarded; fresh dungeon view shows empty. Regression updated. Manual merging remains fallback; no reliable automatic identity available.

- Live verification v0.4.88: user confirmed fresh zone record and archived prior loot on Ruins of Lordaeron reentry without reset (04:59). Dungeon separation verified; do not retest. CI: success. Empty corpse without GUID remains an API limitation. Earlier log also showed unmatched Comprehend Scroll output; backlog for attribution review.

- v0.4.89: Report.Build shares metadata/icon lookups per exact query within one build and reuses empty drop-stat fallback table. Regression added to report_grouping.lua; CI pending. No measured performance claim. Next review: refresh scheduling and item metadata event invalidation.

- v0.4.89 CI passed. v0.4.90: Last Hour ticker checks cached snapshot identity and duration before rebuilding. During first hour, duration changes still trigger refresh to preserve header rates. Live test: after rolling duration reaches 3600, idle Last Hour should stop emitting UI refresh traces, but new loot and expiry must refresh. CI pending.

- v0.4.90 CI passed; live idle Last Hour refresh and new empty corpse refresh verified. Expiry live test deferred. v0.4.91 fixes historical summary duration (previously read live clock despite archived report totals). Test archived session summary remains constant while live clock advances. Compact strip caching remains next.

- v0.4.91 CI and historical summary live test passed. v0.4.92 caches compact strip report until UI.Refresh or strip show; timer/rate still updated every second. Live test compact strip timer, loot total, reset and reopening. CI pending.

- v0.4.93: user reported compact strip cannot move or expand. Independent UIParent anchor and higher strata address possible layout/input overlap; root cause not confirmed. Test collapse, drag, expand and resetwindow. CI pending.

- v0.4.93: user confirmed compact strip works after positioning/input changes. Do not reopen drag/expand unless regression reported. Compact strip live timer, loot and reset cache invalidation still need verification.

- User confirmed compact strip cache behaviour looks correct on v0.4.93. Close compact strip verification; resume data integrity review.

- v0.4.94: avoid no-op hour cache invalidation in Consume and SetName. Regression coverage added. CI pending. No gameplay test needed for this change.

- v0.4.94 CI passed. User explicitly decided archived sessions retain original loot valuation when items are consumed later; do not retroactively mark archived loot consumed. Existing behavior is intentional.

- v0.4.95: filtered items no longer contribute to summary item counts; regression covers mob and unattributed loot, filter/unfilter. CI pending. Live test All Time count and value after filtering an existing item.

- v0.4.95: user confirmed filter/unfilter summary behavior works. Do not retest unless regression reported.

- v0.4.95 CI passed. v0.4.96 invalidates pricing cache on optional pricing addon load; regression added. CI pending. No live test required unless provider loading issue observed.

- v0.4.96 CI passed. v0.4.97 flushes pricing on AUCTION_HOUSE_CLOSED; regression added. Live verification requires an Auctionator price change during an auction visit; close AH and check existing loot valuation. CI pending. No claim of immediate scan-event support.

- v0.4.97: user verified prices update when auction house closes.

- User confirmed dynamic market pricing for archived reports. Archived quantities and consumption state remain frozen; current market prices are applied when displaying reports. This clarifies the earlier historical valuation decision. No code change needed.

- Added delayed grey item pricing regression covering invalidation of multiple suffix keys when base item metadata arrives. No runtime change.

- Added item metadata request tests: deduplication across suffixes, retry after failure, successful load and distinct suffix query. No runtime change.

- Dec 1 live log: single fished Mithril Bound Trunk GUID resolved and consumed matched=true; two identical trunks received in same loot window at 11:21:58 both GUID expired and later consumed matched=false. Investigate simultaneous identical receipt GUID matching next. Three container samples and combined 184+146=330 copper plus 150 copper correctly attributed. Fishing pool hover names available but nil at loot time; no reliable pool attribution established. Remind user during future development to hover and loot a world object whose name differs from contents, then send /lt dl; deferred until natural gameplay.

- Follow-up Dec 1 log 11:23–11:25: three trunks acquired in separate windows, including mixed-item windows and existing identical trunks in bags. All three resolved distinct GUIDs and consumed matched=true. Combined 177+142=319 and separate 147 copper correct. Failure narrowed to simultaneous identical receipts; preserve existing baseline exclusion and delayed resolution. Floating Wreckage tooltip present at one loot event but absent at others, so not reliable pool identity.

- User reported Stonescale Eel in Other Loot. Dec 1 11:32–11:39 500-line log contains eel bag hover at 11:33:57 and UI hover at 11:38:59 but no receipt; eight captured fishing windows correctly attributed. Cause unknown. Tooltip diagnostics dominate buffer; consider separating verbose tooltip diagnostics from core receipt history. Await receipt evidence before changing attribution.

- v0.4.98: batch GUID rejection explained by per-receipt rolling-hour buckets (scope 4); preserve shared scope checks and attach each GUID to its own receipt. Add regression for partial and complete batches and mixed sources. Add opt-in Other Loot incident snapshot, first incident retained until cleared, and restrict tooltip trace to type 4. CI pending. Live tests: simultaneous trunks, and enable /lt otheralerts for natural Other Loot receipt; /lt incident retrieves snapshot. User requests autonomous continuation until actual input needed.

- v0.4.98 CI passed. v0.4.99 adds transient case-insensitive literal source search across scopes, before grouping and pricing; matching sources retain drop stats. Summary reflects filtered records, rates use full scope duration. Search persists across tabs during login, not saved. Live test search, clear, grouping, layout across skins. CI pending.

- v0.4.100: Other Loot alerts default to enabled via ApplyDefaults; explicit false remains preserved across reloads. Existing /lt otheralerts toggle already writes saved account settings.

- v0.4.101: header hover averages use net ledger value, observed kills/actions, selected scope and lifetime; grouped sources aggregate weighted counts, unknown prices marked approximate, no average for Other Loot or group rolls. CI pending. Live test header hover in all styles and historical records.

- v0.4.102: denomination-aware coin tile icons at 100 and 10000 copper; use standard MoneyFrame textures, keep existing abbreviated amount text. Boundary tests added; live visual verification pending.

- Dec 2 live verification 13:19:32: two Mithril Bound Trunks from one fishing window resolved distinct GUIDs via batch; both consumed matched=true at 13:19:41–42. Two container samples and all contents attributed correctly, combined coin 190+163=353 copper. Simultaneous trunk regression verified; no further dedicated test needed. Stackable cloth GUIDs expired, not evidence of failed loot attribution. Pool tooltip Floating Wreckage present at trunk catch but nil at preceding catch, still not reliable.

- v0.4.103: user reported low-resolution silver/copper tiles; switch to native inventory stacks 02/04/06, preserving denomination thresholds. Visual verification pending.

- Dec 2 13:20–13:24 additional live log: six trunks (four individual, two simultaneous), six distinct GUID resolutions and six matched consumptions, six drop samples including coin-only opening; combined coin 299+321+294=914 copper. No Other Loot fallback observed. Final fishing catch tooltip=Quests despite prior Floating Wreckage hover, confirming tooltip names are unreliable for pool attribution. Exact installed version unknown, batch fix active.

- User verified v0.4.103 average header tooltips and search, explicitly likes automatic separation of grouped categories during search. Silver inventory coin icon looks good; copper not yet seen, no dedicated test required. Close search and average live verification; copper visual confirmation deferred to natural gameplay.

- v0.4.104: fix retained history selection affecting live scope removal targets and header averages; use displayedHistoryEntry set during report rebuild. Search now uses displayed source names, including GL prefix, with regression coverage. CI pending. Historical/live removal isolation is the next targeted live check; use disposable loot only.

- v0.4.105: user reports unknown mobs in both live session and lifetime. Guid.remember uses Ledger.SetName for live scopes and fires refresh on newly cached name; report falls back to cached name even for archived records, without mutating history. Regression covers historical search. Names never learned still require live unit evidence. CI pending.

- v0.4.106: tighten toolbar/summary/history/search vertical spacing, reserve 14px only when note text is present. Shared layout for all skins; visual verification needed, especially notes and All Time.

- v0.4.107: add << jump to oldest available record, mirroring >> jump to live; disable at oldest. Visual verification pending.

- v0.4.108: attempt right-edge cursor anchoring on returned context menu frame, guarded for client API compatibility. Live test required to establish whether Forever returns the menu frame and retains the anchor.

- User verified record menu positioning, oldest-record shortcut and compact spacing. v0.4.109 evenly distributes summary values in three responsive columns, including All Time. Visual verification at narrow widths pending; unknown names still awaiting feedback.

- v0.4.110: user approved Archive Session/Dungeon/Zone labels; Reset Hour and Reset All Time unchanged. No behavior change.

- v0.4.111: add two-stroke disclosure chevrons on every header, with 14px reserved width and existing whole-header click behavior. Visual verification pending in all styles.

- v0.4.112: user approved excluding hidden categories from summary totals and rates; filter report snapshot without mutating stored data, preserve elapsed duration. Category and filtered-item panels separated; full settings redesign pending. Live verification pending.

- User verified v0.4.112 category settings layout and visibility behavior. Added regression coverage for historical totals, search, restoration, Other Loot and hiding every category. No runtime change; CI pending.

- User verified header chevrons update correctly for individual and bulk collapse/expand. Close live verification.

- v0.4.113: move destructive global reset into Settings with explicit warning; scope-specific actions unchanged. Visual verification pending. User reports window jumps on initial mouse-down, resetwindow recovers; root cause remains unconfirmed.

- v0.4.114: swap zone and session tab positions, update selection mapping and dynamic zone/dungeon label index. Saved scope keys unchanged. Visual verification pending.

- v0.4.115: user clarified swap Last Hour and Zone from original order; restore Session first, Zone second, Hour third. Update selection mapping and dynamic label index.

- v0.4.116: Stratholme log 20:59:02 confirms four Runecloth from NPC 10416 delivered as one plus three; second receipt unattributed because popItem removed whole entry. Preserve confirmed remainder, add regression. Tentative entries unchanged. Separate shared coin 570 copper lacked source; do not guess. Chest naming and world mob tooltip still pending.

- v0.4.117: capture object tooltip at opening cast, require matching success and single object loot within two seconds; cache name and replace placeholder in live records. World unit tooltip uses existing source averages, default enabled toggle, modern post-call with guarded legacy fallback. Fixed dungeon checkbox callback signature. Live verification required.

- v0.4.118: incident log from 20:59 retained despite later coin incident; capture unattributed coin after trace and replace old snapshot with latest. Keep source attribution unchanged pending evidence.

- v0.4.119: allow matching unfinished archived dungeon fragments to merge into actual live zone; consume selected archives, preserve account/session totals and add elapsed time. Regression covers wipe reentry and repeated merge. Archived-only combine remains unchanged.

- v0.4.120: allow unfinished archived dungeon records in archived-only combinations regardless of current location. Originals retained, combined records remain non-resumable and non-selectable. Live merge still requires matching zone.

- v0.4.121: unattributed shared money uses existing group loot zone ID rather than stale recent corpse; incident notifications limited to once per 60 seconds while latest snapshot updates on every incident. Live verification pending.

- v0.4.122: direct Comprehend Scroll receipt matched to successful spell 1310030 and recently used Scroll: item; record container action/sample and consume input GUID. Add unit tooltip callback diagnostics and guarded data GUID fallback. Live tests pending; scroll output prefix constrained to observed Scroll of names.

- User confirmed world mob tooltip working in v0.4.122. Close live verification for tooltip display.

- v0.4.123: delayed trunk incident: retain used-item contexts by GUID for 90 seconds, extend container-only pending expiry to 90 seconds, match exact own item receipt against uncleared identified container slot before later clear. Preserve ordinary pending expiry. Remaining limitations: unseen windows and ambiguous receipts cannot be attributed reliably; live and automated verification pending.

- v0.4.124: footer shows Merge into Current on eligible archived session/zone; confirm retention semantics and navigate to live after successful merge. Live verification pending.

- v0.4.125: independent account-wide session and zone history limits, default 100, 0 unlimited; settings Apply confirms immediate deletion for current character, other characters enforce on next archive. Combined archive creation still preserves originals. Live layout and regression verification pending.

- User reports Merge into Current working in v0.4.125. CI run 47309626182 passed after incident regression update. History limit controls remain pending live verification.

- v0.4.126: explicitly set history edit box font/color and refresh values on settings show; user saw blank fields. Add session and zone cap/unlimited tests with lifetime isolation. Live display and CI pending.

- v0.4.127: Delete footer action for explicitly selected archived session/zone records, including combined records. Confirm deletion, remove only matching history entry, return to live. No changes to current or lifetime data. Live verification pending.

- Live log 2026-12-04 21:33–21:34 verifies object attribution with distinct item names: Abandoned Dagger (693674) -> Orcish Dagger (286012), Weapon Piece (693669) -> Broken Bone Trident (286010), Strange Debris (693670) -> Banner Scrap (286011). All receipts matched window and GUIDs resolved. Weapon Piece retained correct name despite creature tooltip at loot time. Object attribution verified; UI category presentation not established by log.

- Live log 2026-12-04 21:55–22:04: Gnomish Toolbox (3236) correctly attributed three Gnomish Tools receipts, Battered Chest (106318) correctly attributed four item types and 30 copper, quest 825 correctly attributed Sandrunner Wristguards. Chest naming and multi-slot coin/item attribution verified. Empty Pygmy Surf Crawler at 21:54:48 still lacks source/mouseover GUID despite preceding XP/death; known limitation. Stackable Gnomish Tools subsequent receipts tracked but GUID resolution expired (first resolved); investigate stack handling separately. Tooltip traces remain noisy.

- v0.4.128: remove verified unit tooltip diagnostic spam; resolve archived object placeholder names using learned name cache without rewriting snapshots. CI for previous changes passed. Stack GUID handling remains under investigation.

- v0.4.129: live CWAL test failed due to different Comprehend Scroll cast ID 1309973; match spell name or known IDs, require same cast and spell on success. Retest pending. User verified archive deletion; history fields still blank.

- Live v0.4.129 22:16:00: KWYJIBO item 211780 cast 1309973 yielded Scroll of Intellect; source #-212780, consumed original GUID matched=true, sample recorded, receipt attributed direct container. Result GUID 955:0 expired; attribution and consumption verified, output GUID resolution remains open.

- v0.4.130: separate Scrolls display category by existing source name prefix; preserve IDs, receipts, consumption and samples in every scope. Independent visibility/grouping, scroll icon and comprehension average. Regression added; live UI pending.

- v0.4.131: replace history limit InputBoxTemplate with explicit backdrop, font, insets and text alignment; remove numeric widget mode (Apply still validates nonnegative integers). Prior CI passed; live display test pending. Root cause of blank fields not confirmed.

- v0.4.132: explicit roll awards take priority over corpse pending entries without consuming them. Added regression and duplicate receipt order diagnostic. Reverse-order receipt reconciliation remains open; need real group-roll log to confirm formats and ordering before choosing safe correction.

- v0.4.133: screenshot confirms both history values visible in v131; restore native InputBoxTemplate while retaining explicit font/insets/cursor and nonnumeric mode. Shorten labels, constrain width and align rows. Live verification pending.

## Checkpoint — v0.4.134
Implemented outdoor zone re-entry confirmation (latest populated record only), skinning tooltip averages and premature empty LOOT_OPENED guard. In-game verification pending for all three. Dungeon auto-resume behavior unchanged; no new dungeon prompt. Verify outdoor re-entry first, then skinning profession detection and loot event ordering. No tests executed in connector environment.

## Checkpoint — v0.4.135
Skinning tooltip confirmed visible in user screenshot. Compact paired-value layout implemented; visual verification pending. Native tooltip has two columns, so paired values share the right column with a separator. Earlier zone prompt and loot attribution verification remain pending.

## Checkpoint — v0.4.136
Extended resume confirmation to unfinished dungeon fragments when automatic dungeon merging is disabled. Declining preserves the archive and displays the empty live zone. Added regression tests; execution and gameplay verification pending.

## Checkpoint — v0.4.137
User approved lifetime-only compact tooltip, sample counts on Shift and independent account-wide default. Implemented; verify modifier while opening tooltip and settings layout in game. Live modifier refresh not implemented. Earlier resume and attribution tests remain pending.

## Checkpoint — v0.4.138
Renamed scroll category to Comprehend Scroll; combined category uses item 211780 icon, individual sources retain their own item icons. Verify icon availability in game.

## Checkpoint — v0.4.139
Added quest display filters, using item class ID 12 for quest items. Verify settings layout, unknown prices and historical quest filtering in game. Raw ledger retained.

## Handoff — v0.4.141
Settings redesigned into three tabs, with General default, appearance/tracking/tooltips grouped, history limits on right, reset at bottom, and quest filters in Categories. User requested fresh context after this change. Pull/reload and verify layout at actual game scale (not tested in client). Recent changes awaiting verification: v0.4.137 lifetime-only mob tooltip, Shift sample counts on hover, independent account-wide default; v0.4.138 Comprehend Scroll category/icon; v0.4.139 reversible quest filters (class ID 12, unknown prices retained); v0.4.140 Show portraits label. Next accuracy priority: group loot sometimes attributed to corpses; investigate logs and attribution code. Earlier resume prompt and zero-slot LOOT_OPENED fix also await verification. Read DEVELOPMENT.md and CHANGELOG.md at start of next chat; commit to main, update version/checkpoint, work autonomously until user input required.

## Checkpoint — v0.4.142 (2026-12-06)
- Investigated group-loot misattribution: v0.4.132 prioritizes explicit roll announcements, but an ordinary physical receipt can arrive first and be recorded against a corpse. The subsequent award was previously discarded as a duplicate without correcting the source.
- Added Ledger.MoveReceipt for exact receipt-reference reassignment across valid current account/session/zone/hour/character scopes, preserving total quantities, and handling known item GUIDs. Both own and other-player physical receipts can be corrected when a matching explicit roll announcement arrives within the existing three-second dedup window.
- Added tracker_batch tests for physical-first and roll-first ordering. GitHub Actions run 47605109200 passed following the test commit. Live verification is still required; no WoW client run was performed.
- Caveats: this assumes matching winner, item, quantity and <=3 second message delay; possible multiple identical awards and source-slot consumption are not conclusively resolved by client evidence. Delayed GUID attachments remain a separate limitation. Do not describe this as fully verified until a dungeon log confirms the real event order.
- Settings v0.4.141 still needs an in-game screenshot at native game scale. Other pending gameplay verification from the v0.4.141 handoff remains deferred; do not re-open verified items.
- Next: verify current settings tabs visually; obtain one natural group Need/Greed event and rolling log where attribution is wrong or corrected. Preserve the 500-line rolling buffer before reload. Continue source/data integrity review after actual client evidence.

## Checkpoint v0.4.143
- User log confirms object 3290 (Stolen Supply Sack) is correctly attributed by GUID but unnamed. Added optional QuestieDB Object.name(id) lookup, prioritized over cached names, with guarded fallback. No bundled database due to upstream licensing and update considerations. Live verification requires a compatible QuestieDB installation; existing historical entries may need re-looting. Settings and group roll verification remain pending.

## Checkpoint v0.4.144
- ForeverCore is UI-only; optional ForeverDB (foreverfraddons/forever-db) supports exact object ID lookup via ForeverDB.obj[id][1]. Load once on demand, guarded; QuestieDB takes precedence. No database bundled. User has ForeverCore, not known to have either database. Live test needs one supported database and a quest object; CI not yet verified. Previous settings/group loot tests remain pending.

## Checkpoint v0.4.145
- Report resolves historical unknown NPC/object names via cached names or optional QuestieDB/ForeverDB exact IDs. No loot quantities changed. Live and automated verification pending; QuestieDB NPC API casing requires verification. pfQuest README identifies VMaNGOS upstream data, so MIT code licence alone is insufficient to establish redistribution rights for extracted data. No database bundled yet.

## Checkpoint v0.4.146
- AV incident 13:34:24 Remove Insignia 22027, Corpse GUID, 199 copper and three item stacks. Exact single-source Corpse GUID now maps to reserved -5, action dedup uses recentCorpses; no NPC kill sample. Report category and average added. Mixed-source slots not addressed. CI and live test pending; verify money and items, count once, category settings. Zone selector simplification included, visual test pending. Database installation conflict unresolved.

## Context handoff — v0.4.146
- Player corpse regression added in tests/tracker_batch.lua (04c583fdafc404923658fbd2e3fe65ef15454f2f): four AV loot slots, 199 copper, stacks 40/14/8, single action, reopen dedup, no NPC kill. CI result not yet checked; next task verify CI and fix failures, extend receipt-level coverage if needed.
- User cannot test AV now; defer until natural gameplay. Continue autonomously on non-gameplay work. Group roll live verification, zone selector truncation and settings visual verification remain pending.
- Self-contained NPC/object database remains desired; optional ForeverDB install conflict unresolved. Do not bundle third-party data without confirming redistribution rights. Review exact source and tests before further changes.


## Checkpoint — v0.4.147 (2026-12-09)
- Verified GitHub Actions run 48199998982 for the v0.4.146 automated AV player-corpse test: completed successfully. Checkpoint run 48200085284 also passed. This is automated verification only, not client gameplay verification.
- Expanded tests/tracker_batch.lua to exercise physical item chat receipts (40, 14 and 8) and the money receipt (1 silver 99 copper = 199 copper), verifying recorded source -5, queue consumption, one action, and no NPC kill. The original slot/reopen regression remains intact. Commit e236fdf13; corresponding CI run 48200214341. Check CI result before claiming the expanded regression passed.
- AV Remove Insignia gameplay validation remains deferred at user's request. Mixed-source Corpse slots remain unverified. Keep verified automated and gameplay statuses distinct.
- Next: if expanded CI fails, repair it; otherwise continue correctness review of receipt ambiguity and player corpse boundaries, avoiding unrelated verified features. Group roll ordering still awaits natural client evidence. Visual checks (zone selector truncation, settings) await convenient in-game opportunity; optional ForeverDB install conflict and database redistribution rights remain unresolved. Do not require unavailable AV testing.


## v0.4.147 verification update
- Expanded AV player-corpse regression initially failed due to inconsistent test item IDs, then because the simulated duplicate reopen queued tentative second-window slots. Fixed fixture and moved reopen check after receipt consumption, retaining the original dedup assertion. GitHub Actions run 48200408061 completed successfully (commit 9a4ededa). All checks green for current runtime version v0.4.147; this does not establish in-game AV behaviour. No production attribution code changed.
- Proposed future disenchant enhancement (not yet implemented): identify the consumed item by capturing item link/name/id/GUID before cast from C_Container.UseContainerItem or a pre-cast bag snapshot; associate with GetLootSourceInfo Item GUID on result slots. Current code already detects spell 13262, uses state.usedItem/state.usedItems and credits results to -2, but does not preserve per-input item identity in the ledger. Treat ambiguous/missing GUIDs as unattributed input rather than guessing, and avoid double-counting consumed item value. Need define desired display grouping before changing data model.


## Checkpoint v0.4.148
- Added exact GUID-matched disenchant input attribution using reserved negative item ID minus 0.125; legacy -2 remains generic. Report category, grouping, average and icon updated. No historical migration or duplicate material entries. Automated regression added; CI and live verification pending. Existing item-use hook coverage is unchanged; unsupported targeting methods may not identify the input. AV gameplay remains deferred.

- User confirmed disenchant source detection works in-game; original-item consumption not separately confirmed. Added cross-source exact GUID consumption tests; corrected unset consumed count expectation. CI previously failed on grouping fixture and then consumption fixture; latest results pending.
- Fixed delayed direct-container GUID resolution: direct-use snapshots were incorrectly rejected because they differed from the loot-window baseline. Pending direct-use matches now require the same use context and unchanged window baseline; batch matching requires identical baselines. Retains two-second timeout and conservative ambiguity handling. Added regression for direct match and changed-use rejection. Commit 2ccd8671 includes tests. Verify CI before claiming success; no live verification yet.

## Checkpoint v0.4.149
- CI run 48205411679 passed all tests for direct-container GUID fix, disenchant grouping and exact cross-source consumption. Runtime version bumped to 0.4.149. Live direct-container delayed GUID verification remains pending.

## Checkpoint v0.4.150
- v0.4.149 release CI 48208819086 passed. Code review found grouped disenchant icon branch unreachable; corrected to use disenchant spell texture with fallback. Visual verification deferred; no gameplay test requested. CI for this change pending.

## Checkpoint v0.4.151
- Implemented initial-login session rotation using PLAYER_ENTERING_WORLD initialLogin/reloadingUI flags. Default-on setting newSessionOnLogin. Accept merges previous archive into current and removes that temporary archive; decline keeps it. Empty sessions restart without history. History trimming deferred until prompt response. Added automated login/reload/merge/decline/empty/disabled coverage. CI and live client event flag verification pending.

## Checkpoint v0.4.152
- v0.4.151 CI 48259867005 passed. Login continuation now preserves GUIDs and reconciles consumption during the prompt only on acceptance, preserving declined archives. Added regression coverage. CI pending; actual login/reload flags and prompt still require client verification.

## Checkpoint v0.4.153
- Added optional hover fading to main window and compact strip across skins. Appearance settings: disabled by default, 50% inactive opacity, adjustable 10–100%. Client visual verification pending, including settings layout, child hover and dragging/resizing. CI pending.

## Checkpoint v0.4.154
- User reported animated NPC portraits remain opaque during window fade. Apply explicit model alpha (frame alpha fallback), including newly created models. Client verification pending.

## Checkpoint v0.4.155
- Added independent coin distribution sampling on unambiguous single-corpse windows, including identifiable empty corpses. Historical income unchanged; legacy kills excluded from sample denominator. Grouped sources and ambiguous windows do not show per-NPC statistics. Added merge regression. CI and client verification pending.

## Checkpoint v0.4.156
- User reported tabs do not trigger hover fade. Explicitly check tab button bounds, including Blizzard tabs outside the parent frame. Client verification pending.

## Checkpoint v0.4.157
- Bestiary initial implementation uses gross observed item quantities at current prices, excluding unclaimed loot, independent of category filters. Character/account scopes, search, sort and minimum kills, detail rows and item tooltips. Open via book icon or /lt bestiary. Client layout and automated verification pending. Deferred AV taint investigation: enable /console taintLog 2, reload, reproduce and capture Logs/taint.log. Group-roll unequal quantity incident remains unresolved.

## Checkpoint v0.4.158
- Replaced Bestiary cycling controls with explicit selection menus and numeric minimum kills. Aligned rankings and clickable headings; added large creature model using existing portrait widget with zoom and rotation. Classification learned from guarded UnitClassification on live unit tokens; historical unknowns remain unknown until observed. Client visual/model/classification verification and CI pending.

## Checkpoint v0.4.159
- Bestiary model rotates by holding either mouse button and dragging horizontally. Stop on release or hide; reset facing on creature change. Wheel zoom unchanged. Client verification pending.

## Checkpoint v0.4.160
- User requested removal of coins/kill metric from Bestiary ranking and summary. Coin loot detail and underlying data retained. Client verification pending.

## Checkpoint v0.4.161
- Bestiary uses LL.FormatMoney with rounded copper amounts for rankings, summary, per-item contribution and coin quantity statistics. Widened ranking value column; client layout verification pending.

## Checkpoint v0.4.162
- Save tracker and Bestiary visibility per character on PLAYER_LOGOUT; restore on first PLAYER_ENTERING_WORLD only when reloadingUI is true. Existing tracker compact setting respected. Fresh login unchanged. Client reload flag and visibility verification pending.

## Checkpoint v0.4.163
- Permanent zone aggregates for positive NPC IDs, kills, claimed items, coin and observed samples. Independent of run history, no historical migration. Bestiary zone selector includes All Zones, Current Zone and recorded zones; scrollable selection menu. Added zone isolation/reset regression to session_merge.lua. Client and CI verification pending. Receipt attribution follows existing current-zone semantics; delayed receipts crossing zones remain a limitation.

## Checkpoint v0.4.164
- User clarified zone filter should select NPC IDs, not restrict their lifetime statistics. Account-wide npcZones membership union imports retained character zone history, live zone and permanent zone records; no loot migration. Report filters lifetime records by membership. Retain per-zone aggregates for future use. Added idempotence/history recovery regression. CI and client verification pending; unknown locations remain absent until observed.

## Checkpoint v0.4.165
- User reported stale Bestiary models when rapidly selecting NPCs. Preview-only 150ms debounce with serial guard, fallback during pending load, ClearModel before SetCreature. Stats update immediately. Client verification required; underlying asynchronous client model behavior not confirmed.

## Checkpoint v0.4.166
- Persist Bestiary filters in account SavedVariables on dropdown selection, minimum kills edit and sort header click; restore before window creation. Current Zone stored as dynamic selector, not resolved map. Search text and selected NPC remain transient. Client verification pending.

## Checkpoint v0.4.167
- Shared Report.MonsterAverage for world tooltip and Bestiary; gross claimed items plus coin per kill, missing price indicator preserved. Tracker SourceAverage and skinning unchanged. Compare same NPC and same scope in client; verification pending.

## Checkpoint v0.4.168
- Bestiary list rows 38px, second muted line for known zone, selected zone preferred when filtering; additional location count and hover list. Unknown locations explicitly labelled. Client layout verification pending.

## Checkpoint v0.4.169
- Bestiary custom combo-box appearance retains scrollable choices; compact 26px item rows and aligned columns, coin average/range on hover. Portrait opacity now applied to frame and model and reapplied on assignment/model load; client may multiply alpha or ignore either API, verify visually. Client and CI verification pending.

## Automated test follow-up v0.4.169
- CI run 48963558980 failed at ledger_guid.lua:23 because positive NPC receipts now include two permanent zone scopes. Updated assertions to require seven references and no GUID/consumption in permanent records. Added shared valuation and zone membership regression in session_merge.lua. Await fresh CI result.

## v0.4.170
- Account-wide disenchantSamples records source item ID, observed materials, timestamp and boosted/normal/unknown aura status at cast start (fallback first observed cast event). Only complete GUID-attributed loot windows sampled once. Historical data unchanged. Client aura API and attribution verification pending; no Salvager valuation formula assumed.

## v0.4.171
- Incident: auto-looted Vicious Gray Bear, Bloody Bear Paw arrived after second OPENED/READY ignored by existing snapshot. Recover only after all prior slots cleared and a readable creature item/source differs. No guessed attribution; identical batches and late drop sampling remain limitations. Client and CI verification pending.

## v0.4.172
- Header and item context menus expose existing category display settings, including grouped rows. Settings icon right-click provides restore access even when all categories hidden. Existing removal/filter actions retained for individual sources. Native MenuUtil required for new actions; existing settings remain fallback. Client verification pending.

## v0.4.173
- Battleboar Splintered Tusk incident: initial slot 3 identified, receipt before clear/close. Extend existing container early-receipt fallback to positively identified creature slots, exact item/quantity and unique match only. Mark matched slot cleared to prevent later duplicate queueing. Client and CI verification pending.

## v0.4.174
- Account and character soloFarming datasets record complete single-corpse observed windows only when IsInGroup explicitly false. Bestiary and unit tooltip prefer solo samples; fallback to mixed lifetime records labelled with * and mixed heading/tooltip. No historical deletion. Mixed fallback can still include new group receipts until first solo sample. Initial snapshot completeness and group status at loot time (not kill time) remain limitations. CI and client verification pending.

## v0.4.175
- Settings style row reduced to 300 units; three 62-unit buttons with 3-unit gaps instead of 75-unit buttons with 6-unit gaps. Preserves single row and tracking column alignment. Client visual verification pending.

## v0.4.176
- Replace native StartSizing in shared resize grip with cursor deltas scaled to frame coordinates, fixed top-left anchor, minimum dimensions and release/hide cleanup. Existing position save callback retained. Client visual verification pending.

## v0.4.177
- Simplify solo mob tooltip label to Kill; retain Kill (mixed) for historical fallback. No statistical changes. Client visual verification pending.


## v0.4.178
- Pricing tab: vendor/auction (default), vendor/DE, vendor/Arcane Salvager. Conservative scope is quality 2–4, class 2 or 4 (weapons/armor, including items lacking a Buddy outcome table). Missing DE data/prices fall back to vendor; other loot retains normal pricing. Disenchant Buddy API v1 GetDisenchantResults supplies itemID outcomes. Match SkillUpForever DE v29 model: +0.5 expected dust/essence per eligible outcome, unchanged shards/crystals, 5% AH cut, no allocated consumable cost. Uses LootTracker auction providers (Auctionator item-ID material quote); different configured providers in SkillUpForever can produce different totals. Normal DE wins a tie with Salvager; vendor wins ties. Settings are account-wide and valuation-only; history and disenchant samples unchanged. No buff or enchanting requirement. Invalidate cached estimates on mode changes, auction DB updates/close, and late addon load. Bestiary refreshes on PRICES_CHANGED. Client verification pending.

- Local syntax checks and all ten CI-listed regression scripts passed under texlua (Lua 5.3). Fixed the stale Tracker test clock stub and asserted the recorded disenchant sample; production attribution is unchanged. Lua 5.1 CI runtime and in-game visual/price matching remain to be verified.

## v0.4.179
- Cache item acquisition binding (14th C_Item.GetItemInfo return). Only no-bind, BoE and BoU (0, 2, 3) are treated as transferable. Nontransferable/unknown binding never uses the direct auction quote, including default pricing; metadata not loaded yet returns an unpriced result until item data arrives. In DE modes, nontransferable gear needs a readable known Disenchant spell (13262); prefer C_SpellBook API, fall back to legacy spell-known APIs or Enchanting skill line 333 only when spell APIs are unavailable. Re-evaluate on login, SPELLS_CHANGED and SKILL_LINES_CHANGED; invalidate memo only on eligibility change. Does not establish specific per-item skill requirements, current soulbound state of previously equipped BoE items, or historical owning character for account-wide aggregates; all views apply current character eligibility for comparable farming estimates. Unknown binding/profession is conservative. No changes to stored loot or sample data. /lt debugprice explains unavailable binding/profession choices. Local syntax/regression checks passed; in-game API verification pending.

## v0.4.180
- Commerce.lua logs positive inventory outputs from TRADE_SKILL_ITEM_CRAFTED_RESULT (skip enchant operations and first-craft rewards; do not infer from spellcasts or chat receipts). Actual quantity/result link used when available. This event is documented for Forever but its delivery is not yet verified in the live client. No chat fallback until live evidence. Merchant sales use ordered GetBuybackItemInfo/GetBuybackItemLink snapshots while a merchant is open and the exact matching GetMoney increase; on full identical queues also require merchant update and matching bag-count decrease. Commit complete observations immediately, otherwise settle a 150ms burst. Opening existing buyback inventory, buybacks, other money, purchases and repairs do not create sales. Mixed/coalesced sales plus spending, unsupported/read-restricted APIs, unmatched event order or evicted batches without sufficient evidence may be skipped; log diagnostics rather than invent proceeds. Gross sales, not net after buybacks. No backdating or linking sold stacks to original drops.
- New reserved -6 crafting and -7 vendor source IDs in normal ledger scopes, separate from farming totals (no duplicate valuation). Crafting uses gross estimated output price and no ingredient cost/profit calculation; soldCopper per item is exact observed proceeds and merges across history/hour data. Existing historical loot/drop samples unchanged. Both categories visible by default and hideable like other categories. Item tooltips identify crafted/sold quantities and separate value. Tests/commerce.lua covers actual craft quantities, both event orders, buyback list eviction, identical sales, unrelated money, archive merging, category hiding and farming totals. All 11 local Lua regression scripts and syntax checks passed (texlua); CI and game verification pending.

## v0.4.181
- User confirmed one harness crafted, nine sold: session earnings must consume the one new output and include only its actual 30s96c sale, not 2g78s64c of gross receipts. Record per-scope creditedQty and creditedCopper, preserve saleCopper for gross receipts; show counted quantity / total sold, and actual receipts on hover. Crafting now includes remaining gross estimated output (not net profit; no reagent costs). Sales of pre-scope inventory do not contribute to the session/hour/zone-specific scope; lifetime scopes may credit their own proven acquisitions.
- Commerce verifies ordered buyback and exact wallet changes as before, plus bag GUID quantity losses before assigning sale credit. Coalesce delayed bag changes. Craft result uses readable itemGUID when available; loot receipts attach unique full-quantity GUID increases including an existing stack. Mixed stacks consume only the minimum tracked quantity necessarily sold, not arbitrary same-item matches. Unknown GUID, conflicting/split inventory changes, or unsupported APIs can leave gross sales uncredited; no backfill of older unlinked sale records. Retain gross acquisition/drop samples and existing archives. Buyback reversals, other cash spending and reagent cost attribution not implemented.
- Local tests: 11 regression scripts passed with texlua (including screenshot-specific session credit, all-time versus session scopes, mixed stacks, delayed bag changes, archive merging). Client event/GUID availability and UI still need in-game testing; CI on push.
- Next requested feature (handover): track actual gold spent at the Auction House. Investigate Forever's confirmed purchase/bid/deposit/refund events and exact wallet changes; never count unrelated money loss or failed purchases. Keep spending separate from gross farming proceeds by default pending user confirmation on net earnings presentation. Confirm what purchase evidence the live client exposes before implementing; add regression coverage including delayed/duplicate events, wallet-only changes, bids and refunds. User requested this as the next task and wants a fresh conversation/context checkpoint.

## v0.4.182 — Auction House evidence collection (2026-12-21)
- Reviewed the Forever 1.60.1 API documentation and another Forever addon maintainer's observed buyout event, at https://braden1996.github.io/wow-forever-luau-types/api/events/AUCTION_HOUSE_PURCHASE_COMPLETED/ and https://github.com/matejkadlec/forever-addons/blob/master/docs/forever-api-notes.md (buying section). Modern C_AuctionHouse is the documented path, not legacy PlaceAuctionBid. Non-commodity buyout uses PlaceBid(auctionID, bidAmount) and an ID-specific AUCTION_HOUSE_PURCHASE_COMPLETED; commodities have Start/ConfirmCommoditiesPurchase(itemID, quantity), COMMODITY_PRICE_UPDATED(unitPrice, totalPrice), COMMODITY_PURCHASED and COMMODITY_PURCHASE_SUCCEEDED. The actual Forever client delivery, wallet ordering and availability in this addon are still unverified.
- AuctionDiagnostics.lua is a deliberately read-only probe: secure post-hooks on existing purchase/bid/post/cancel calls; guarded optional events; observed wallet copper and delta at each trace line (not counted as expenditure). Hook timing may trail synchronous events; PlaceBid's guarded GetAuctionInfoByID may return nil after purchase. Record unavailable APIs, don't hook scans, trace only while AH open and for five seconds after close. Existing rolling /lt dl log remains ephemeral. No saved-data, pricing, UI or gold/hour changes; deposits/refunds and bid semantics still require separate evidence. Unrelated wallet changes are observable but never classified as spending.
- Next required gameplay test: pull v0.4.182, /reload, open AH, make one ordinary inexpensive commodity buyout (prefer an item the user already needs, note quantity and total accepted price), wait briefly, then copy /lt dl before reload. Do not require buying equipment or bidding yet. Use this event trace to design confirmed expenditure accounting. Keep expenditure separate from gross farming value until agreed; avoid guessing price from the wallet alone or double-counting completion notifications.
- Exact main baseline v0.4.181 was verified against GitHub blob hashes. All 12 local Lua regression scripts and syntax checks passed under texlua; new suite exercises both observed wallet/event orders, unsupported hooks/events, restricted/unreadable data, duplicate hooks, and late notifications. Actual client/taint checks and Lua 5.1 CI remain pending at time of this entry.

## v0.4.183 — repeated vendor sales (2026-12-21)
- User reported 17 crafted harnesses, only two sold tracked, zero counted in displayed zone. Logs show merchant opens at 10 buyback entries, first two sales recorded at 3096 copper each, subsequent sales wallet gain 3096 but rejected. Reopening baseline 12 and three newly crafted harnesses all rejected. Craft result GUIDs for the three (ending 3AE2E, 3CEF9, 3F140) exactly match their later UseContainerItem GUIDs; crafting GUID delivery is confirmed for these items, so do not guess by item ID. Cause of zero credit on the first two recorded sales is not independently established.
- Repeated identical buyback queue requires exact candidate sale copper and complete matching bag GUID loss, supported by MERCHANT_UPDATE at full queue or exact matching recent bag-use GUID(s). The existing Tracker secure post-hook forwards matching uses only while merchant is open. This avoids relying on potentially stale GetItemCount or a MERCHANT_UPDATE that might not arrive for unchanged rows. Missing GUID snapshots retain the older exact count+merchant-event fallback; contradictory available GUIDs never qualify. No sale is recorded from a click or wallet alone. Exact client event sequence, count staleness and missing MERCHANT_UPDATE remain hypotheses pending fresh logs (new mismatch diagnostics include row counts, limit, event, uses and bag availability).
- Extend settle window to 450ms; retain fresh unused click intents if unchanged across successful settlements; no speculative recovery of already missed transactions, no backfill. Gross confirmed sales still separate from scope credit, which uses existing acquisition GUIDs.
- Regression replays 17 identical harness sales at 3096 copper with 10 pre-existing buyback rows, no MERCHANT_UPDATE and stale bag counts; all 17 counted as gross, only three proven crafted in scope credited, estimated crafted value consumed. Covers wallet before/after post-hook, failed attempts, unrelated same-value gains, and rapid separate clicks. All 12 texlua regression scripts and syntax checks passed locally; CI and client verification pending.
- Next: test selling a few newly crafted harnesses with a full buyback list (user's existing list is full); compare gross and credited counts and /lt dl. AH diagnostic v0.4.182 test remains pending; user can buy an ordinary commodity when convenient. Do not alter gold/hour or AH expenditure data before confirming purchase evidence.

## v0.4.184 — confirmed AH commodity expenditure (2026-12-21)
- User v0.4.182/183 diagnostic confirms all AH events/hooks registered. First actual purchase Start(4461,60), quote(220,13200), Confirm(4461,60), COMMODITY_PURCHASE_SUCCEEDED, PURCHASE_COMPLETED(0), commodity-won notification (Raptor Hide,60), PLAYER_MONEY 83167->69967. Second Start(4234,40), quote(275,11000), Confirm, PURCHASE_COMPLETED(0), won notification, SUCCEEDED, PLAYER_MONEY 69967->58967. Exactly 24200c for 100 commodities. Subsequent mailbox receipts (six stacks of 10 hide and two of 20 leather) and merchant Fine Thread purchases are not additional AH expenses.
- AuctionPurchases.lua receives the guarded observer inputs. Match fresh Start item/qty + most recent readable positive quote + identical Confirm + the canonical COMMODITY_PURCHASE_SUCCEEDED + one exact wallet debit within five seconds; support money/success either order and close grace, deduplicate multiple notifications and ignore PURCHASE_COMPLETED(0) as a second success. Reject missing/changed quote, stale/overlapping transactions, partial/mixed wallet movements, failures, cancellation, unrelated AUCTION_HOUSE_PURCHASE_COMPLETED IDs, post/bid/cancel hooks, and unreadable data. Mail/merchant opening/logoff ends the pending transaction. Quote then confirmation post-hook order is observed; unsupported/synchronous/reordered quote/confirm sequences may be skipped, never guessed. No protected auction action is called.
- Reserved -8 Auction Purchases in existing five ledger scopes; merge purchaseCopper exactly and aggregate quantities; no acquisition GUIDs, no market valuation, no loot filter impact, no change to loot item count, coins, gross total or gold/hour. Reversible category visibility, exact red negative header cost, per-item average paid and gold spent tooltip, slash report/status. Archived snapshots and merges include purchase costs; archived top loot ignores them. No backfill of previously logged purchases. Session/zone attribution occurs at transaction confirmation/debit, not request. No reagent, deposit, bid, refund or mail-income accounting, no noncommodity item buyouts until a matching live trace is available. No net profit metric agreed.
- v0.4.183 vendor CI 50734974537 passed; user's original craft result GUIDs confirmed, v0.4.183 live vending fix still awaits retest. v0.4.184: all 13 local regression scripts and syntax checks passed under texlua, including exact 24200c trace, reverse wallet/success order, quote update, duplicate/failed/ambiguous operations, mail/merchant cutoff, scope/merge/archive/reset/removal/filter isolation. Lua 5.1 CI and current in-game UI/accounting verification pending. Next test: ordinary commodity buyout in v0.4.184, check bought count and exact spend. Later test one noncommodity buyout (prefer an item already needed) before implementing it; bids/deposits/refunds separate deferred cases.

## v0.4.185 — interleaved vendor sale bursts (2026-12-21)
- User v0.4.184 live retest sold six harnesses at 3096c each, full 12-row buyback list, MAX_BUYBACK_ITEMS nil and no MERCHANT_UPDATE in failed cases. First two and last logged as session matched=1; middle three mismatches showed 1, 1 and 0 retained uses. This confirms scope credit works for recorded fresh crafts but gross confirmation still missed three. No AH purchase live retest yet.
- Prior implementation used a fixed 450ms deadline from the first event, replacing the baseline and clearing uses even during an incomplete rapid burst. Preserve the baseline and intents until exact matching evidence, or 1.5 seconds without meaningful activity (hard cap eight seconds); reset the quiet timer on new click, merchant update or changed wallet/queue/bags/item counts. Immediate complete transactions still commit promptly; stale timer tickets cannot commit twice. Allow use evidence for the bounded burst, still require exact wallet gain and bag/queue evidence (never wallet or click alone). Log observed bag loss quantity and quantity with matching use if evidence ultimately fails. Actual client event ordering was not directly captured; the interleaving is a plausible reproduced failure, not a proven exact replay.
- Simulated real timer test with six crafted harnesses and interleaved middle-three inventory losses and incremental payments fails against v0.4.184 and passes with this change. Includes stale unmatched click timeout and independent subsequent sale. All 13 texlua scripts plus syntax checks passed; Lua 5.1 CI and live verification pending. Rapid click/bag evidence beyond the bounded burst or unavailable/mixed wallet/queue changes can still be skipped. No historical backfill and no changes to AH accounting.
- Next: after pull/reload, sell a few harnesses at the usual pace; expect every fresh craft to count and its estimated item value to be consumed. Also await ordinary commodity purchase confirmation from v0.4.184+.

### 05:55 live evidence follow-up (2026-12-21; documentation only)
- Commodity expenditure confirmed in the client: 60 Raptor Hide at 220c (13200c), 40 Heavy Leather at 274c (10960c). Wallet 86687 -> 73487 -> 62527; exactly two "AH purchase: counted" lines, totaling 24160c, with no extra purchase when the 100 items are retrieved from mail. No screenshot of the Auction Purchases category was supplied, so visual layout remains unverified.
- Four separate harness sales at 05:39 were all confirmed and scope-matched. Ten rapid sales at 05:55 had six confirmations and two unmatched gains of 6192c each. Screenshot shows 6/6 counted = 18576c and 10 crafted, remaining estimated value 12384c. The rejection signature is still "bags=true", which is emitted by the pre-v0.4.185 code, not the v0.4.185 loss-summary diagnostic. Therefore this trace does not verify or disprove the latest burst fix. Do not add another speculative fix or backfill from this log.
- v0.4.185 Lua 5.1 CI passed (run 50736552362). Next required input: pull v0.4.185, reload, and test a rapid merchant sale sequence with fresh tracked crafts; retain the new diagnostic if anything is missed. No new AH commodity purchase required for transaction validation. Noncommodity buyouts and merchant expenditure still need evidence when convenient. Gross earnings and spending remain separate.

## v0.4.186 — net tracked value (2026-12-21)
- User provided a screenshot of 2 crafted harnesses worth 6192c and 100 AH items costing 23989c, but header showed 6192c and positive GPH. This confirms the purchase category UI in game and requests deducting the spend from header total and average/hour.
- Report total = remaining estimated loot/craft value + loot coins + scope-credited vendor receipts - confirmed AH expenditure. Keep grossTotal and auctionSpent separately, no change to item counts, ledger data, scope-credit rules or Bestiary. Negative totals and rates use signed magnitude formatting (client coin API receives nonnegative copper); negative header/strip values are red. Preserve previously user-approved category/source-search exclusions (v0.4.112/v0.4.99): hiding Auction Purchases or filtering it out of source search excludes it from the displayed net; item filters do not erase completed purchase costs. Rebalance timed summary columns to accommodate signed coin values; all-time retains equal columns.
- New session and combined archive summaries store net total, grossTotal and auctionSpent; historical v0.4.184/185 cached gross summaries subtract the stored expenditure at read time, or exact merged snapshot purchases for old combinations lacking the cached field. No saved-history rewrite, no double deduction, no retroactive missing transaction recovery. Credit vendor proceeds to new archive coin summaries and exclude purchases from combined top-loot lists. Archived tracker itself continues pricing snapshots dynamically; old frozen summaries retain their original gross estimates.
- This is tracked net value, not comprehensive realised profit: unsold items are estimated and noncommodity buys, merchant reagent costs, repairs, deposits, refunds and auction sale income still untracked. No new shop tracking in this patch. v0.4.185 rapid-vendor game retest remains pending.
- Regression checks reproduce the screenshot (-17797c; at 263 seconds, approximately -243609c/hr), zero and positive net, exact negative rates, 60-second minimum, signed currency API/fallback formatting, all scopes, historical and combined records, filtering and exclusion from loot counts. All 13 local texlua scripts and syntax checks passed; CI and visual validation pending.

## v0.4.187 — vendor expenditure (2026-12-21)
- v0.4.186 live screenshot: 10/10 counted harness sales = 30960c, remaining crafted output = zero, AH spend = 23989c, net = 6971c, gold/hour positive; user confirms everything so far working. This is direct live validation of the rapid-sale fix and net header. v0.4.186 CI 50739996364 passed. User requests bought vendor items alongside AH spending.
- Forever API source: https://braden1996.github.io/wow-forever-luau-types/api/namespaces/C_MerchantFrame/ and /api/structures/MerchantItemInfo/ document GetItemInfo (price, stackCount, hasExtendedCost, currencyID, spellID); /api/globals/b/ documents BuyMerchantItem(index,quantity?) and /api/events/ITEM_PURCHASED/ documents itemID. https://github.com/matejkadlec/forever-addons/blob/master/docs/forever-api-notes.md verifies Forever Mainline merchant APIs, including GetMerchantItemLink and batch price. Quantity defaults to offer stackCount, explicit quantity is the number of units, consistent with https://warcraft.wiki.gg/wiki/API_BuyMerchantItem; exact delivery semantics and event order in the user's client still require a live test.
- VendorPurchases.lua secure post-hook observes BuyMerchantItem (never calls it); guarded modern quote with legacy fallback only when the modern API is absent. Require a readable gold-only offer, integer expected price/quantity, matching exact wallet debit and net bag quantity addition, including existing stacks. A 1.5s quiet window, max 8s burst, handles money/bags before or after the post-hook and repeated clicks; match only complete batches, reset on close and other shopping/mail boundaries. Reject unsupported, incomplete, mixed transactions; optional ITEM_PURCHASED event logged for diagnosis, not an independent confirmation. Buyback and RepairAllItems post-hooks invalidate overlapping pending observations. Failed mixed batches, unavailable GUID snapshot, alternate purchase paths bypassing BuyMerchantItem, synchronous post-buy offer disappearance, foreign currencies and non-integer per-unit quotes can be skipped. Exact debit and quantity are necessary; never infer solely from wallet loss or chat.
- Reserved -9 Vendor Purchases, reuse exact purchaseCopper storage and merging (no GUID attached to purchased inventory). Add vendorSpent separately from auctionSpent; both subtract from net report total/GPH across all scopes and archive/combination summaries. No change to counted loot, tracked vendor sales, scope credit or Bestiary. Purchase item filters do not remove expense; existing category visibility/search semantics retained. UI red category amount, item quantity/paid tooltip, report/status/archives and removal controls. Correct old AH purchase item hover text to reflect v0.4.186 net totals.
- This is net tracked value, not complete accounting. No backfill, no allocation of expenses to individual crafts, no repair costs, buyback reversals, other currencies, noncommodity AH buys, auction proceeds/deposits/refunds or direct credit for vending purchased inventory. No changes to existing user history. All 14 local texlua regression scripts and syntax checks passed. New merchant regression covers bulk and default stack purchases, wallet/bag ordering including before hook, rapid mixed buys, failures, duplicate events, filter visibility, legacy API fallback, restricted data, negative totals, all scopes, archives and exact removal. CI pending.
- Next required live test: pull v0.4.187 and /reload, buy an ordinary reagent such as Fine Thread (one regular or shift-click purchase, preferably something needed), note quantity and actual gold spent, compare Vendor Purchases and net summary. If missing or wrong, send /lt dl; request/quote, wallet baseline, optional ITEM_PURCHASED and counted/unmatched lines are diagnostic. Do not require unnecessary purchases or retest AH commodity accounting.

## v0.4.188 — vendor receipt confirmation (2026-12-21)
- v0.4.187 CI 50770120076 passed. User live trace 09:41:19 merchant opens; purchase wallet baseline 128029, BuyMerchantItem hook true; quote 2321:0 x1, batch 1, price 81c; ITEM_PUSH followed by "You receive item: [Fine Thread]"; close at 09:41:21, unmatched request=1 debit=81 invalid=nil. Confirms modern offer, quantity and discounted wallet debit. The exact reason bag comparison failed is unknown (inventory count/other movement or incomplete snapshot); sale buyback baseline was also unavailable, separate from purchase baseline.
- Reuse Tracker.ClassifyLootMessage's observed direct pendingOwn receipt, require matching item key/quantity aggregate, exact fresh purchase quote and exact wallet debit; only observe during open merchant. Normal loot, roll and craft messages cannot confirm merchant spend; clear evidence on competing loot, quest, trade, mail, AH and logout boundaries. Existing repair/buyback invalidation retained. If the full direct receipt matches, unavailable or stale bag enumeration no longer blocks confirmation. Exact net bag additions with no unrelated changes remain a separate confirmation fallback; incomplete bag observations cannot qualify for that path. Preserve readable wallet independently of bag enumeration. Protect short delayed chat receipts after bag-confirmed purchases from being reused by later requests; if an overlapping receipt is ambiguous this can conservatively skip a buy. No chat-only or wallet-only accounting; unsupported/localized direct receipt formats still require bag evidence. No backfill.
- New failure log includes expected qty, direct receipt qty and before/after counts per requested key, plus wallet and bag availability. Source receipt parser test covers single and stack formats. Regression reproduces 81c observed trace with nonmatching bag snapshot (v0.4.187 fails; v0.4.188 passes), before-hook receipt, unavailable bags, coalesced receipts, stale receipt isolation, and wrong price/item/qty, repair/buyback/loot/mail boundaries. All 14 texlua regression scripts and syntax checks passed. Client validation and Lua 5.1 CI pending. Next: pull 0.4.188 and test an ordinary Fine Thread purchase; expect 81c (or actual applicable price) recorded once. Send log if it still does not count. No changes to already verified vendor sale, AH or net report behavior.

## v0.4.189 — automatic zone session continuation (2026-12-23)
- User requests automatic acceptance of the recurring Merge session / New session popup, enabled by default. This is the zone re-entry offer (ZONE_RESUME_AVAILABLE in Ledger.lua / UI_History.lua), not the separate initial-login session setting. General settings adds the account-wide Auto-merge previous zone sessions checkbox, default true for both new and existing saved variables. Disable to restore the original manual offer.
- When the existing eligibility check succeeds, call Ledger.ResumeZone instead of displaying the prompt. Reuse its archive-consuming merge to preserve counts, time, expenditure and scope isolation; only the latest matching unfinished, non-combined, non-declined populated fragment qualifies. No changes to explicit dungeon resets, manual archive/reset/merge behavior, separate-dungeon-runs or login settings. Existing zone-merge semantics (including historical GUID handling) remain unchanged.
- Regression covers default with missing saved setting, explicit enabled/disabled, repeated re-entry and stale acceptance, preserved time, exact purchase expenditure without duplicating session/account totals, finished dungeon reset, declined/combined/older fragments and manual prompt acceptance. Client UI and transition verification pending.

## v0.4.190 — Mining nodes (2026-12-24)
- User supplied the 12:59:18 and 12:59:21 Copper Vein trace: successful spell 2575 (Mining), then LOOT_READY with exact GameObject ID 1731 and the same full GUID (ending B882E50301) on both taps. First receipt Copper Ore x1 and Rough Stone x2, second Copper Ore x1, all correctly attributed as generic Object -1731.5. Silverleaf was only hovered; Find Minerals is not a gathering action. User requested dedicated mining/herbalism tracking and autonomous work until missing live evidence.
- Mining classification requires a fresh successful player Mining cast (observed ID 2575 or exact spell name Mining), a nonempty window within two seconds with one full GameObject GUID across all slots, exactly one readable source matching each item quantity, and matching opening tooltip GUID if available. Exclude known fishing objects. Learn the proven exact object type in the account cache; later exact single-node windows from that type qualify without a new cast, supporting reopening. Clear pending cast evidence on competing player casts, interruptions/failures, loot windows and world transition. Missing/ambiguous evidence falls back to existing generic Objects; no protected actions or guessing from ore/herb names. Only one Mining spell ID was observed; unusual gathering APIs/event sequences may remain generic.
- Reserve negative fractional source IDs -objectID-0.375 for Mining (previous -objectID-0.5 generic records remain untouched). Track distinct observed full GameObject GUIDs per source per scope as a node set plus count. Include a node in the rolling hour if any observed window remains, merge sets rather than summing counts across historical/session/zone merges (inventory GUID behavior unchanged). This is an observed node-identity count, not a count of successful casts or proven fully depleted nodes. If the client reuses an identical GUID on respawn, that GUID counts only once per scope; lifetime storage grows with recorded distinct nodes. No retrospective migration/backfill, coordinates or spawn prediction.
- Mining rows use names and mining icon; optional combine/visibility in Categories, unique node count/rate on header, average net loot value per node and estimated source value/hour on hover (same scope timer/valuation rules as existing totals; minimum 60 seconds). No loot, net expenditure, vendor credit or Bestiary accounting changes. Mining uses estimated remaining loot value, not realised sale revenue alone.
- New end-to-end regression replays the two taps with exact GUID, duplicate READY/CLEAR/CLOSED, actual chat receipts and no false kills; tests repeated and distinct nodes, learned exact type, generic old records, grouping and filtering, avg and timed value, recent expiry, zone/session archive merges, scoped reset, and rejection of expired, failed, other-player, unrelated, mixed GUID/source and contradictory tooltip evidence. Added to Lua 5.1 CI. Local syntax and all 15 regression scripts passed under texlua; CI and client verification pending.
- Next: pull v0.4.190, reload, mine a vein twice if convenient (expect 1 node and both taps' items) and another vein (expect 2 nodes). Hover for per-node average and value/hour after at least a minute. Need one successful herb gathering trace (/lt dl before reload) with its spell cast, loot source and receipt to implement Herbalism confidently. No dedicated herb source added yet.

## v0.4.191 — curated source-data export (2026-12-24)
- v0.4.190 CI 51591291911 passed. Live mining trace 13:07:49 and 13:07:54 confirms Copper Vein ID 1731, exactly the same full GUID (CD6E0874E0), mining source -1731.375, both Copper Ore receipts attributed and no false kills. Screenshot then shows 2 nodes and a positive value. User confirmed to leave vendor gross/scope-credit behavior unchanged: 0/31 counted from prior session inventory is intentional. Verified in code that personal skinning receipts contribute irrespective of group membership.
- User wants a curated bundled source database from reliable observed data, starting with 100 observations per source, with current prices applied to raw yields rather than frozen gold estimates. Disenchanting is optional if low effort; existing complete account-wide disenchant samples already supply the outcome and normal/boosted/unknown state independently of the Buddy model. No need to acquire or disenchant items solely for data collection.
- SampleExport.lua: /lt export opens a copyable, deterministic JSON export from the account-wide complete soloFarming dataset only (no mixed corpse data or duplicate per-character copy). A source must have >=100 solo samples, equal kill/count/quantity/coin denominators, consistent observed item counts/hits/ranges and exact copper; skip contradictory/incomplete records. Export NPC ID, optional name/classification, n, raw copper total/hits/min/max and item key/quantity/hits/min/max, including legitimate zero-loot samples. Rare observations remain uncertain even at n=100; raw hit counts are included for review.
- Export disenchant samples by exact source item ID and normal/boosted Salvager status; exclude unknown status, malformed/invalid groups, and groups below 100. Raw per-material quantities, hits and ranges, no allocated costs, pricing or change to Disenchant Buddy/Salvager valuation. No fabricated observations, no automatic import or upload, no account/character identifiers, timestamps, item links, inventory GUIDs, prices or mutable ledger state. Stable JSON schema 1 documented in README. Existing item IDs preserve suffix keys.
- Dedicated skinning/gathering public estimates need unfiltered complete observations. Current skinning/mining records track personal claimed receipts (filters/removals/partially mined nodes may bias data); do not publish those as complete source samples. Need reliable complete skinning samples, full-node depletion or explicitly labelled observed-node samples, and the still-missing herbalism trace before adding those to curated exports. World gathering tooltip not implemented yet; log shows object tooltip GUID nil, so exact-ID resolution needs verification. No source database is populated or used for valuation until actual export is supplied and reviewed; never merge bundled data into personal counts due potential overlapping samples.
- New regression covers threshold, zero drops, inconsistent samples, separate normal vs boosted and unknown exclusion, exact raw sums, no price reads, no identity/links, deterministic escaped JSON, empty dataset and no mutation. Local all 16 scripts/syntax passed; CI and live copy dialog pending.
- Next: pull v0.4.191 and run /lt export, Select All and Ctrl+C; send the output here even if empty or only some sources qualify. Review and add actual curated data in source, then add a clearly identified bundled fallback estimate without modifying personal loot history. Still need one successful herbalism log to implement matched node tracking.

## v0.4.192 — first bundled source observations (2026-12-24)
- v0.4.191 CI 51599259807 passed. User submitted the actual schema-1 /lt export: 164 Crazed Ancient (NPC 3834, normal, 13837c total coin, 21–144c, 34 distinct item keys, 69 items), 172 Withered Ancient (NPC 3919, normal, 12477c total coin, 19–134c, 36 distinct keys, 70 items). Both coin hit counts equal their sample count; all individual item observations have min=max=1, total quantity=hits. 336 total complete solo samples; no disenchant rows qualified. User's export window and copied output are verified. No locations or sale gold estimates were supplied.
- Preserve supplied item IDs/suffixes, exact counts, hit/range and raw copper in data/source_samples.json. tools/generate_bundled_samples.py validates schema, required fields and threshold, duplicates, integer counts, ranges and status, converts deterministically into BundledSamples.lua using the existing Report record shape, and validates generated source in CI. Non-ASCII names are escaped safely. Curated records are loaded separately (only read by report selection, never merged into LL.DB/LL.CharDB), never used as inventory or lifetime receipts and excluded from export. For future cumulative exports from the same contributor replace rather than sum overlapping records; combine data from independent sources only with proven disjoint provenance.
- Report.MonsterRecord chooses one record: bundled reviewed default if available and selected personal scope has fewer than 100 solo samples (even if many mixed kills); otherwise prefer personal solo, then mixed fallback if bundled unavailable/disabled. General setting Use bundled farming estimates default-on; revert to previous personal selection when disabled. Bestiary includes bundled-only IDs in All Zones and shows origin in row/detail/tooltips. Zone filters still require personal known locations; do not infer Ashenvale or other locations from NPC name or previous chat. Reuse same MonsterAverage gross valuation and current pricing options, missing-price indicator, raw item counts/drop rate/hit average/range; fix item search to use resolved item name for bundled rows. World mob tooltip uses same record selection, explicitly labels Kill (bundled), Shift shows n. Existing personal skinning line stays independent. No change to session/hour/zone/all-time loot or vendor/AH totals, inventory credit, own kill samples, prices or disenchant model. A 100-sample cutoff is a practical screening threshold, not proof of rare drop rates; both mob values can still be volatile or partial.
- New end-to-end bundled regression validates exact 164/172 denominators, raw quantity and coin totals, dynamic repricing and missing prices, item search, sample/class/zone filters, no ledger/export mutation, selection at 99/100 and explicit disable, same Bestiary/world tooltip estimate. All 17 local Lua scripts and syntax passed under texlua; source generator check passed. Lua 5.1 CI and client UI pending.
- Next: pull v0.4.192 and view Bestiary or hover Crazed/Withered Ancient on a character with fewer than 100 solo samples in the selected scope; expect bundled label and 164/172 counts (hold Shift for world tooltip). Toggle off to inspect personal-only data. Existing account that supplied export will continue to show its personal estimates. Still need successful herb gather log; dedicated complete skinning/node sampling and world gathering tooltip remain pending.


## v0.4.193 — weighted shared and personal farming estimates (2026-12-24)
- User prefers pooling personal and bundled observations. Combine complete solo records in a detached report using existing ledger aggregate code, weighting raw coin and item quantities/hits/ranges by observation count. The 100 threshold is only for reviewed exports. Mixed or incomplete local data is never pooled; retain bundle-only estimates in those cases. Bestiary indicates Combined, sample count, and personal/shared breakdown on hover; world tooltip uses Kill (combined), Shift total samples. Settings toggle remains personal-only; shared observations never enter histories, earnings or exports.
- The initial v1 export lacks a stable contributor identifier. Check whether the account or selected complete record can contain the entire bundled snapshot, using all item/coin distributions and feasible residual quantities/hits/ranges, not just kill count. If so, conservatively use the selected personal record, including character subsets, rather than double count. This recognises the submitted exact record and subsequent cumulative observations but is not identity proof: very large unrelated records may also satisfy it and partial overlaps may remain (e.g. account history reset). Independent pools with identical averages leave the point estimate unchanged but double-counting old observations would distort later updates and confidence. Future multi-contributor provenance is a separate task.
- All 17 local Lua regression scripts and bundled generator and syntax checks passed under texlua; new coverage uses the 164 + 36 = 200 example with distinct items, ranges and zero-loot samples, passes the old personal 100 threshold without switching, verifies exact and cumulative contributor overlap, and checks tooltip/Bestiary agreement, disable and export isolation. In-game display remains unverified.


## v0.4.194 — optional all-vendor-receipts accounting (2026-12-24)
- User started a new session and sold older inventory, found zero contribution counterintuitive, requested an option. Settings → General → Count all vendor sales defaults off to preserve the established acquisition-only policy. When on, confirmed visible gross vendor proceeds contribute to the displayed totals, gold/hour and vendor row (sold count). Existing confirmed receipts can be revalued immediately; no backfill of missed transactions or change to verification, ledger writes, GUID consumption, purchase deduction, item counts or filters. This is receipts-plus-unrealised-loot value, not strictly new farming income: sales of previously valued inventory can count again across sessions; unlinked items within a selected scope may also double count.
- Use the selected report value and counted quantity in row/tooltip/slash output; keep raw credited/gross amounts separate. All scopes and detailed archive views follow the setting. Cache archive-time visible credited/gross/selected vendor amounts in new summary records; on setting changes adjust those summary totals/coin/rates without repricing other items, mutating archives or guessing older filtering. Pre-v0.4.194 cached summary rows and archived top item/mob lists retain their archive-time values; full snapshot reports still reflect current settings.
- Regression with two pre-session items and one new item, actual receipts 300c, additional unlinked receipt 50c, 10c direct coin and 70c tracked purchases: default session total 40c, optional total 290c, gold/hour 80c vs 580c at 30 min. Test exact sale credit consumption, all five scopes, filter visibility, no double deduction, toggle before/after recording and after archiving in either mode, legacy summaries unchanged. All 17 local Lua scripts, syntax and bundled generator checks passed; Lua 5.1 CI and client UI pending.


## v0.4.195 — group receipt steals local slot (2026-12-24)
- User supplied latest /lt incident. At 14:43:24 NPC 260801 single-creature window has Long Bastard Sword and Keen Raptor Tooth, both quantity 1; CLEAR 2 twice, CLEAR 1, CLOSED; another group member receives a tooth and is attributed to #260801 (window), ITEM_PUSH, player receives a tooth but gets #nil (none), triggering Other Loot snapshot. Existing attribute() called popItem for any non-roll receipt, so the first same-item group message consumed the player's cleared slot; duplicate CLEAR was already deduplicated. It is not proven where the other player's tooth originated. Earlier log verifies personal skinning in group and explicit roll receipt deduplication; unrelated group messages frequently have no readable source.
- Reserve local cleared/tentative pending slots for personal receipts (normal and direct-receipt paths). Other non-roll messages use the existing readable dead looter-target heuristic independently; if unavailable they remain unclaimed Other Loot, without affecting actual earnings or consuming the player's slot. Keep exact creature GUID in pending item evidence. For same-key pending ordinary creature slots that might be shared (other target unknown or same GUID), mark first competing receipt and allow 2s grace for personal receipt; prefer unchallenged confirmed matching slots and expire the contested evidence after grace without extending on repeated other receipts. A known distinct GUID does not challenge the local slot. Do not challenge private skinning, container, gathering or player-corpse sources. No new protected API calls, own roll logic, coin logic, pricing, vendor/auction or solo sampling changes. Unclaimed items may have fewer inferred sources; real shared-slot or unusually delayed receipt ambiguities remain, not guessed; no repair of prior misattributions.
- New end-to-end tests/group_receipts.lua fails against the exact v0.4.194 Tracker at the pending-slot reservation assertion and passes with the fix. Replays exact two-slot/duplicate clear and other/self order using actual Tracker, Ledger, Report and Guid; asserts correct personal tooth and sword under NPC 260801 in all scopes, no incident/no false solo sample, unclaimed independent. Also tests a distinct/shared looter target, repeated other receipts expiry, new cleared evidence priority, tentative slot, personal group skinning and explicit roll duplicate delivery. All 18 local regression scripts, generated samples and syntax checks passed with texlua; Lua5.1 CI and client retest pending.
- Next: pull v0.4.195 and /reload; continue group play normally. If an Other Loot incident recurs, send /lt incident. No need to deliberately recreate it. v0.4.193 and 194 CI runs 51604253007 and 51604731144 passed.
