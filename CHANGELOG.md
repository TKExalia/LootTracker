## v0.4.199
- Keep the skinning source when personal loot chat arrives before the slot clears. Replay Heavy Leather from creature 686 and check that the later clear queues no duplicate.

## v0.4.198
- Track Herbalism as a separate category with unique plant counts. Match successful gathers to a single object and use the actual loot receipt even when the source quantity differs.
- Show average collected value per observed herb or mining node on world hover using current prices. Use the object GUID when available, otherwise require a unique learned title. Preserve earlier generic object records.
- Replay Silverleaf and Peacebloom gathers, including missing and unrelated tooltip titles, and test grouping, tooltip matching and duplicate suppression.

## v0.4.197
- Allow Merge into Current on newly combined visits to the same zone or dungeon. Track shared visits to prevent repeat merges and automatic resumes. Mixed routes and older combinations stay available for viewing.
- Refresh open Combine Records totals when filtering or unfiltering items without clearing the selection.

## v0.4.196
- Correct crafting and vendor sale quantities after removing an item from a record. Test multi-unit removal and lifetime scope isolation.

## v0.4.195
- Fix group member receipts consuming matching local loot slots before the player's own receipt; keep local slot evidence reserved for personal loot, including skinning and containers.
- Attribute other players' non-roll receipts from readable looter targets instead of matching the player's pending item queue. Allow a short grace for possibly shared corpse slots, prefer unchallenged cleared slots and expire unresolved competing evidence.
- Replay the Keen Raptor Tooth incident, duplicate clear events, both same and different corpse targets, delayed receipts, personal skinning and group roll deduplication in regression tests.

## v0.4.194
- Add default-off General setting Count all vendor sales, to include confirmed receipts from older inventory in net totals and gold/hour in every scope. The existing acquisition-only accounting remains the default.
- Immediately revalue already recorded sales, preserve confirmed payments and GUID-based acquisition consumption, and show the correct counted quantities on vendor rows, tooltips and slash reports.
- Detailed archive views obey the option; new cached history summaries retain both vendor subtotals for reversible accounting. Old cached summaries stay unchanged. Add regression coverage for earlier inventory, known and unlinked sales, purchases, scopes and archive toggles.

## v0.4.193
- Combine independent bundled and personal solo observations in Bestiary and world mob estimates, weighting by actual samples, rather than switching at 100 personal kills.
- Check complete cumulative item and coin distributions for possible overlap with the original export; retain personal-only estimates where likely duplicated. Label combined estimates and show sample breakdown in Bestiary hover.
- Shared observations never enter personal history, proceeds, gold/hour or exports. Add weighted distribution, overlap and incomplete/empty observation regressions.

## v0.4.192
- Bundle the first reviewed source dataset: 164 Crazed Ancient and 172 Withered Ancient solo loot samples. Value the observed drop distribution at current prices in Bestiary and world mob tooltips.
- Use explicitly labelled bundled estimates until the selected personal scope has 100 solo samples, with a default-on General setting to disable the fallback. Never add bundled loot or sample counts to personal history, earnings or exports.
- Preserve the reviewed JSON dataset and validate reproducible generated Lua data in CI; unknown locations are not invented.

## v0.4.191
- Add /lt export to copy review-ready raw farming sample data: complete solo monster samples and independent normal/Arcane Salvager disenchant samples, with a minimum of 100 observations per source.
- Keep item IDs, quantities, hits, ranges and raw copper; do not export prices, inventory GUIDs, character/account names or identifiers. Do not mix personal and bundled data, publish mixed corpse records, or attempt to infer full gathering yields.

## v0.4.190
- Track confirmed Mining separately from generic Objects, preserving individual vein names and collected quantities. Add Mining visibility and combine controls, a mining icon, unique node count, average value per node and source value/hour.
- Deduplicate repeated taps by exact node GUID in every scope, rolling hour and historical merges. Learn mining object types from verified casts, without guessing from loot names or rewriting older records.
- Add a regression replay of the Copper Vein log and ambiguous gathering cases. Herbalism awaits a confirmed live gathering trace.

## v0.4.189
- Automatically merge eligible previous zone and dungeon sessions on re-entry by default. Disable Auto-merge previous zone sessions in General settings to restore the Merge session / New session popup.
- Preserve the existing eligibility rules and keep confirmed resets, manually declined and combined records separate. Add automatic-resume regression coverage.

## v0.4.188
- Confirm merchant purchases using the exact direct item receipt when bag enumeration is stale or incomplete, still requiring a matching purchase request and exact gold debit.
- Guard delayed receipt deduplication, competing acquisition windows and mismatched payments. Log the specific expected, received and observed bag quantities when a purchase cannot be confirmed.

## v0.4.187
- Add Vendor Purchases as a separate negative-value category, using confirmed gold-only merchant purchases, exact paid copper and inventory additions. Include it in scope totals, gold/hour, history, item tooltips and category visibility.
- Guard secure purchase observations and skip ambiguous or unsupported transactions; do not classify repairs, buybacks, unrelated wallet activity or extended-currency offers as purchases.
- Correct the purchase item tooltip to describe the net-value deduction and add merchant expenditure regressions.

## v0.4.186
- Deduct confirmed Auction House expenditure from the displayed total and gold/hour in every scope, including the compact strip, history and slash reports. Preserve gross value, counted vendor proceeds and loot counts; negative balances and rates are displayed correctly.
- Update archived-session summaries without mutating old history or deducting costs twice; preserve category and source-search filtering behavior. Give the two money columns more room in timed scope headers.
- Add net positive, negative and zero totals, exact rate, signed currency and archive regression coverage.

## v0.4.185
- Fix rapid merchant sale bursts where inventory changes and wallet payments arrive separately: preserve the original baseline and click evidence until the burst settles, instead of discarding incomplete transactions at a fixed deadline.
- Reconcile immediately when complete, otherwise use a bounded quiet window. Expand mismatch diagnostics and add a regression that fails on v0.4.184.

## v0.4.184
- Track confirmed commodity buyouts in a separate Auction Purchases category, using the requested quantity, accepted server quote, success event and exact wallet debit.
- Show actual spent copper and average paid per item, including session, zone, rolling hour and character/account lifetime history. Exclude purchases from loot counts, gross earnings and gold/hour.
- Keep item filters from hiding real expenditure; category visibility remains reversible. Failed/ambiguous purchases, mail receipts, merchant purchases, noncommodity buyouts, bids, deposits and refunds are not counted yet.
- Replay the two verified Forever commodity transactions and negative cases in automated tests.

## v0.4.183
- Fix missed merchant sales when the buyback queue becomes full of identical items, including when aggregate item counts lag or the merchant-update event is absent. Require exact matching wallet and inventory evidence, supported by a merchant event or a matching bag-use GUID.
- Retain fresh pending click evidence across rapid sales; add diagnostics for unmatched wallet increases and regressions reproducing repeated Raptor Hide Harness sales and scope-specific proceeds.

## v0.4.182
- Add read-only Auction House diagnostics for purchase requests, price quotes, completion/failure notifications, bids, posting, and exact wallet changes.
- Capture restricted/missing APIs safely and suppress automatic search/scan events. No expenditure or earnings totals are changed until the live purchase event sequence is verified.
- Add diagnostic regressions and CI coverage.

## v0.4.181
- Count actual vendor proceeds only for the quantity proven to have been acquired in the selected ledger scope. Consume the corresponding original estimated value, preserving gross loot/drop history and preventing double counting.
- Show how many vendor sales count toward the selected scope and the total gross receipts on hover. Include unsold crafted output at its estimated gross value, before reagent costs.
- Track receipt GUID quantities and conservative mixed-stack sales; unlinked or historical sales remain visible but do not inflate earnings.
- Add regressions for one newly crafted item sold alongside eight pre-session items, mixed stacks, and scoped totals.

## v0.4.180
- Add separate Crafting and Vendor Sales categories in all ledger scopes. Track actual craft output quantities and merchant sale quantities/copper; use gross estimated output value for crafting and observed copper for vendor rows.
- Keep both categories out of farming item totals and gold/hour to avoid counting transformed or sold loot twice.
- Add commerce event and archive/total regression coverage.

## v0.4.179
- Respect item binding in all price modes: no direct auction value for nontransferable loot. In DE/Salvager modes, bound equipment requires Enchanting on the current character; transferable equipment remains eligible.
- Reprice when Disenchant is learned or unlearned; show ineligible valuation reasons in /lt debugprice.

## v0.4.178
- Add optional vendor vs normal disenchant or Arcane Salvager equipment valuation, excluding direct equipment auction prices. Use Disenchant Buddy outcomes and net material auction prices; preserve other pricing and all loot records.
- Reprice open Bestiary and tracker on settings/auction price changes.
- Refresh the disenchant sampling test fixture and add valuation regressions.

## v0.4.177
- Simplify solo mob tooltip label to Kill; retain mixed-data warning.

## v0.4.176
- Prevent tracker window jumps during bottom-right resizing by preserving its top-left anchor and cursor offset.

## v0.4.175
- Fit window style buttons within the Appearance settings column.

## v0.4.174
- Separate solo farming samples from personal loot totals. Bestiary and mob tooltip prefer verified solo windows; mixed fallback is labelled until solo samples exist.

## v0.4.173
- Attribute early personal creature loot receipts to unique matching uncleared snapshot slots, preventing duplicate queueing on later clear/close.

## v0.4.172
- Tracker right-click category grouping, hiding and restoring; settings icon right-click restores hidden categories even with an empty tracker.

## v0.4.171
- Recover distinct creature loot batches arriving after all previous slots clear but before LOOT_CLOSED.

## v0.4.169
- Bestiary combo-box controls with separate arrows and compact single-line loot table with column headings and detailed hover statistics.
- Reapply portrait opacity to frame and model after creature assignment and model load where supported.

## v0.4.168
- Show known zone beneath each Bestiary monster, with additional location count and full location list on hover.

## v0.4.167
- World NPC kill tooltip and Bestiary share gross claimed loot valuation, independent of consumed items and display filters. Character scope remains independently selectable.

## v0.4.166
- Remember Bestiary minimum kills, zone filter, monster type, character scope and sort order across reloads and logins.

## v0.4.165
- Debounce Bestiary creature preview selection, invalidate stale requests and clear the previous model before loading the latest creature.

## v0.4.164
- Bestiary zone filter uses lifetime NPC statistics and account-wide known locations, recovered from retained zone history and permanent records without duplicating loot.

## v0.4.163
- Permanent per-zone creature statistics for character and account; Bestiary zone selector with current zone and recorded locations. Zone statistics start with this version.

## v0.4.162
- Restore independently open tracker and Bestiary windows after UI reload, preserving compact tracker mode.

## v0.4.161
- Use shared full coin-icon money formatting throughout Bestiary; widen ranking value column.

## v0.4.160
- Remove raw coins per kill from Bestiary ranking options and summary; retain coin loot details.

## v0.4.159
- Replace Bestiary Rotate button with left/right mouse drag; retain wheel zoom.

## v0.4.158
- Bestiary: numeric minimum kills, explicit selection menus, aligned sortable rankings, creature model preview with rotation and zoom, learned classification filter.

## v0.4.157
- Add Bestiary window with lifetime NPC rankings, reverse item search, character scope, minimum kills and clickable observed loot details.

## v0.4.156
- Restore full opacity when hovering over tabs outside the window bounds.

## v0.4.155
- NPC coin icon tooltip shows observed coin drop rate, average and range for current scope and all time.

## v0.4.154
- Explicitly fade animated NPC portraits with the loot window.

## v0.4.153
- Optional hover fading for full and compact loot windows, with adjustable inactive opacity and full opacity during dragging/resizing.

## v0.4.152
- Preserve inventory GUIDs when continuing a login session; reconcile consumption during the prompt only on acceptance.

## v0.4.151
- Start a fresh session on initial login by default, with a prompt to continue the previous session. Preserve reloads, avoid empty archives, and add a General tracking setting.

## v0.4.150
- Fix combined Disenchanting portrait falling back to a coin icon.

## v0.4.149
- Fix delayed GUID matching for direct container and scroll receipts while retaining original-use and loot-window boundaries.
- Add exact consumption and disenchant grouping regressions.

## v0.4.148
- Attribute disenchant results to the exact known input item ID and name; add optional combined Disenchanting grouping. Preserve legacy generic records and consumed-item accounting.

## v0.4.147
- Expand the automated AV player-corpse regression to replay item and money chat receipts, asserting their recorded source and amounts rather than only loot-slot queues. No gameplay logic changed.

## v0.4.146
- Track single-source player corpse loot as Player Corpses, separate from NPC kills, with per-corpse average and category visibility.
- Simplify zone history selector and constrain its label (previous unversioned change).

## v0.4.145
- Resolve historical unnamed NPCs and objects during report rendering through learned names or optional database lookups, without changing loot records.

## v0.4.144
- Support optional load-on-demand ForeverDB object ID/name lookup alongside QuestieDB. Persist authoritative names over stale cache entries. No mandatory dependency.

## v0.4.143
- Resolve exact game object IDs through the optional QuestieDB public API before cached names or tooltip fallback. No required dependency; unknown IDs retain existing fallback behavior.

## v0.4.142
- Reconcile physical loot receipts that arrive before their explicit Need/Greed roll award: transfer the matching item quantity from its original attribution to dungeon Group Loot without double-counting.
- Preserve scope-specific data and the item's known inventory GUID when transferring; keep roll-first deduplication behavior and ordinary corpse receipts unchanged.
- Add reverse-order award regression coverage. Live group-loot ordering remains to be verified.

## v0.4.141
- Reorganize settings into General, Categories and Filtered items tabs; group related controls and move reset to the bottom.

## v0.4.140
- Rename Show mob portraits to Show portraits and clarify that it controls source icons too.

## v0.4.139
- Add reversible zero-value quest and quest item display filters; unknown prices remain visible.

## v0.4.138
- Rename Scrolls category to Comprehend Scroll and use the actual comprehensible scroll item icon (Scroll: KWYJIBO), with a generic fallback.

## v0.4.137
- Simplify world mob tooltips to lifetime Kill, Skin and Total values; hold Shift when opening the tooltip to reveal sample counts.
- Default tooltip averages to account-wide data, with an independent current-character option.

## v0.4.136
- Offer resume for unfinished dungeon fragments as well as outdoor zones; honor New session and suppress repeat offers for declined records.
- Add zone resume regression coverage.

## v0.4.135
- Compact mob tooltip into paired Session / All Time values for Kill, Skin and Total, retaining sample counts and comparison colors.

## v0.4.134
- Offer to merge the latest outdoor zone record on re-entry after empty travel.
- Add per-skin and combined mob tooltip values for skinners; remove redundant tooltip prefix.
- Defer empty LOOT_OPENED snapshots until LOOT_READY to prevent unattributed loot.

## v0.4.133
- Restore native history input borders and constrain history labels to the settings panel.

## v0.4.132
- Prioritize confirmed group roll awards over corpse loot matching; log duplicate receipt order.

## v0.4.131
- Replace history limit input widgets to address blank default values.

## v0.4.130
- Separate Scrolls from Containers, including historical named scroll records, independent show/combine settings and value per comprehension.

## v0.4.129
- Recognize different Comprehend Scroll spell IDs while matching the actual cast.

## v0.4.128
- Remove verbose unit tooltip diagnostics.
- Resolve historical object placeholder names from learned names.

## v0.4.127
- Add confirmed deletion of individual archived session and zone records from the footer.

## v0.4.126
- Refresh history limit fields when Settings opens and explicitly set visible input font.
- Add archive cap regression tests.

## v0.4.125
- Add configurable session and zone history limits, default 100, with unlimited option and deletion confirmation.

## v0.4.124
- Add context-sensitive Merge into Current footer action.

## v0.4.123
- Preserve container attribution during delayed loot delivery and overlapping item uses.

## v0.4.122
- Track Comprehend Scroll outputs as containers and add world tooltip diagnostics.

## v0.4.121
- Attribute unidentified shared money to Group Loot; throttle incident chat notices to once per minute.

## v0.4.120
- Allow combining unfinished archived dungeon records from any location.

## v0.4.119
- Merge archived dungeon fragments into the current matching dungeon after re-entry.

## v0.4.118
- Capture unattributed money incidents and retain the latest incident instead of the first.

## v0.4.117
- Capture world object names during opening casts.
- Show session and lifetime loot averages on world mob tooltips, with settings toggle.
- Fix dungeon separation settings callback.

## v0.4.116
- Preserve remaining confirmed loot slot quantity across split receipts.

## v0.4.115
- Correct tab order: Session, Zone/Dungeon, Last Hour, All Time.

## v0.4.114
- Swap This Zone/Dungeon and This Session tabs.

## v0.4.113
- Move Reset All Data from the main toolbar to Settings, retaining confirmation.

## v0.4.112
- Add category visibility controls; hidden categories excluded from report totals without deleting data.
- Separate category and filtered-item settings panels.

## v0.4.111
- Add disclosure chevrons to show collapsed and expanded header states.

## v0.4.110
- Label archive actions explicitly; retain reset labels for destructive actions.

## v0.4.109
- Distribute summary values across three equal responsive columns.

## v0.4.108
- Prefer right-edge cursor anchoring for the record selector menu when supported by the client.

## v0.4.107
- Add symmetric oldest-record navigation button (<<).

## v0.4.106
- Compact main window header spacing; reserve note space only when needed.

## v0.4.105
- Resolve unnamed records using cached source names, including archived reports and search.
- Propagate newly learned names across live ledger scopes.

## v0.4.104
- Bind scoped removal and header averages to the displayed historical record, not a retained history selection.
- Match displayed source names in search, including GL prefixes.

## v0.4.103
- Replace small currency textures with full-size inventory coin stacks.

## v0.4.102
- Use copper, silver or gold coin icons according to the displayed coin amount, including grouped sources.

## v0.4.101
- Category header tooltips show average net loot value per tracked action, comparing selected scope with All Time.

## v0.4.100
- Enable Other Loot diagnostic alerts by default while preserving explicitly saved preferences.

## v0.4.99
- Add source-name search across loot tabs, including archived records; temporarily show individual matching sources rather than combined categories.

## v0.4.98
- Resolve simultaneous identical receipts across distinct rolling-hour buckets.
- Add opt-in Other Loot alerts and preserved incident log (/lt otheralerts, /lt incident).
- Limit tooltip diagnostics to world objects.

## v0.4.97
- Refresh cached loot valuations when the auction house closes, allowing updated auction scan prices to appear.

## v0.4.96
- Refresh cached pricing provider availability when Auctionator or Auctioneer loads.
- Add pricing regression coverage.

## v0.4.95
- Exclude filtered items from summary item counts, consistent with displayed loot and valuation.

## v0.4.94
- Preserve rolling-hour cache for unmatched consumption and unchanged creature names.

## v0.4.93
- Anchor compact strip independently of the hidden main window and raise its frame strata.
- Reset saved compact position with /lt resetwindow.

## v0.4.92
- Cache the compact strip session report between refresh events while keeping its timer and rate live.

## v0.4.91
- Use archived duration for the historical summary timer and gold per hour, rather than the live scope clock.

## v0.4.90
- Skip idle Last Hour report rebuilds once the rolling duration is stable, unless the ledger snapshot changes. Preserve expiry and rate updates.

## v0.4.89
- Reuse item metadata and icon lookups within each report build; avoid temporary empty drop-stat tables for historical records.
- Add regression coverage for lookup reuse and per-report invalidation.

## v0.4.88
- Separate dungeon entries by default when Separate Dungeon Runs is enabled; disabled retains legacy resume behavior. Empty dungeon visits are not archived; fresh dungeon view no longer displays previous loot. Removed cast GUID probe.

## v0.4.87
- Diagnostic logging for player spell cast GUIDs to investigate instance identity.

## v0.4.86
- Remove unsuccessful GUID probes; log reset handling status and number of records finished.

## v0.4.85
- Log raw target and mouseover GUID probe results before learning/filtering; diagnose missing instance probe lines.

## v0.4.84
- Log candidate instance identity fields from targeted dungeon creatures, once per identity per entry. Diagnostic only; no changes to run separation.

## v0.4.83
- Add /lt resetwindow to restore the main window to its default size and centered position without resetting loot.

## v0.4.82
- Remove redundant Quest - prefix from individual quest headers; retain quest icon and grouping.

## v0.4.81
- Add toolbar toggle to collapse or expand all displayed loot sections.
- Narrow LFG eye texture crop to one horizontal animation frame (visual verification pending).
- Prefix separate dungeon group loot headings with GL -.

## v0.4.80
- Add optional Group Loot category grouping across dungeon sources, with the LFG eye and no misleading action count. Preserve individual dungeon records when disabled.

## v0.4.79
- Use a static LFG eye texture for dungeon group loot headers and display only the dungeon name, including historical records.

## v0.4.78
- Remove redundant expand/collapse icons from source headers; the full header remains clickable.

## v0.4.77
- Reserve separate header space for counts and hourly rates so long source names truncate before their statistics.

## v0.4.76
- Shorten grouped category labels to Corpses, Skinning, Quests, Objects and Containers to leave more room for header counts.

## v0.4.75
- Consume consecutive confirmed same-source coin slots when a combined solo money receipt matches their sum; preserve existing group split and ambiguous-source fallback behavior.
- Add regression coverage for combined receipts and queue isolation.

## v0.4.74
- Count each confirmed quest turn-in once even if it awards XP only or no item/coin reward.
- Keep item/coin attribution independent of the completion counter.
- Add automated quest completion and pre-/post-turn-in receipt-order regression coverage.

## v0.4.73
- Show observed drop-rate and quantity statistics for identifiable containers in item tooltips; data was previously recorded but omitted from reports.
- Exclude fractional world-object source IDs from container sampling.
- Add regression coverage for sample aggregation, historical merges, scope resets, expiry, item tooltips and Lua syntax validation.

## v0.4.72
- Add automated dungeon zone-history regressions for re-entry, confirmed reset, disabled reset, cross-dungeon isolation and manual scope reset.
- Include the new regression in GitHub Actions; non-leader reset behavior still requires live evidence.

## v0.4.71
- Use displayed report duration for historical header rates; avoid repeated scope lookups per header and preserve fractional source IDs in unknown labels.

## v0.4.70
- Cache archive valuations while selecting records in the combination window; invalidate on history, price or settings changes.

## v0.4.69
- Preserve zone fallback renames and skip empty or combined historical records when selecting the previous populated zone.

## v0.4.68
- Ignore unrelated item-data events when refreshing prices.

## v0.4.67
- Merge archived sessions into the current session with persistent overlap protection; preserve original records and lifetime totals.

## v0.4.39
- Add a jump-to-current button to Session and Zone history navigation.

# LootTracker changelog

## v0.4.67
- Diagnose tooltip identity for world-object naming.

## v0.4.66
- Reuse virtualized visible frames in all styles to prevent portrait animation resets on refresh.

## v0.4.65
- Remove redundant arrow character from record selector.

## v0.4.64
- Raise Blizzard footer button by four UI units to account for visible border.

## v0.4.63
- Anchor restart button to the footer midpoint.

## v0.4.62
- Independent display-only grouping for corpse, skinning, quest, object and container loot. Grouped rows omit source-specific stats and removal actions.

## v0.4.61
- Use a custom antialiased golden quest marker texture.

## v0.4.60
- Replace pixelated quest dialogue icon with standard parchment inventory icon.

## v0.4.59
- Add /lt dl as an alias for /lt debuglog.

## v0.4.58
- Label quest headers with Quest - and use the quest exclamation-mark icon, including existing records.

## v0.4.57
- Buffer receipts during quest completion and attribute them on matching turn-in, supporting rewards arriving before or after the event.

## v0.4.56
- Track quest reward receipts after confirmed turn-in and monetary rewards directly from the event; exclude merchant receipts.

## v0.4.55
- Add guarded quest hand-in, merchant and money receipt diagnostics to establish safe reward attribution.

## v0.4.54
- Group skinning loot by creature species, separately from kills; retain legacy generic Skinning records.

## v0.4.53
- Separate skinning loot and action counts from corpse loot and kill/drop statistics.

## v0.4.52
- Attribute arbitrary world-object loot to stable object-specific groups instead of Other Loot; preserve special fishing mappings. Unknown names use Object #ID.

## v0.4.51
- Log portrait visibility, creature assignments and UI refreshes in the existing rolling debug log to diagnose animation resets.

## v0.4.50
- Use compact name x count headers in all UI styles, retaining hourly rates.

## v0.4.49
- Replace dropdown combination selection with a dedicated scrollable checkbox window and selection totals.

## v0.4.48
- Show the displayed zone or dungeon name in the history navigation label.

## v0.4.47
- Skip empty zone archives and display the latest populated record while travelling. Keep tracking and dungeon reset detection on the actual zone.

## v0.4.46
- Suppress nil-target and unchanged target health/flag diagnostics while preserving death and tagging transitions. Tracking logic unchanged.

## v0.4.45
- Sample drop rates and quantities for identifiable single-container loot windows; exclude fishing and disenchanting.
- Separate history browsing and combination selection modes.
- Adjust reset button alignment.
- Container statistics and simultaneous GUID matching await gameplay verification.

## v0.4.44
- Select and combine completed original history records without modifying lifetime totals or originals.
- Rename active and archived session and zone records, including combinations.
- Gameplay verification pending.

## v0.4.43
- Make the history navigation label a clickable record selector for sessions and zones, retaining previous, next and live buttons.

## v0.4.42
- Right-click items, coins or source headers to remove loot from the displayed record only, including archived sessions and zones. Filtering remains separate. Item removal preserves observed drop statistics.

## v0.4.41
- Separate dungeon runs on the confirmed English system reset message, with an enabled-by-default settings toggle.

## v0.4.40
- Trace system messages, instance reset events and instance transitions to investigate reliable dungeon run boundaries.

## v0.4.38
- Archive zone and dungeon loot on departure and manual reset, with history arrows on the Zone tab.
- Resume the latest unfinished dungeon record by map identity, pausing its timer outside. Manual reset separates runs because unique instance identity is not established.

## v0.4.37
- Archive complete session loot snapshots on restart and navigate them with arrows on the Session tab. Older summary-only history remains available in the history window.

## v0.4.36
- Deduplicate group roll announcements and matching loot receipts within three seconds, per winner and item.

## v0.4.35
- Recognize direct item receipts from Reinforced Steel Lockbox after a matching bag use and loot close without a loot window.
- Preserve normal loot-window attribution and exclude unmatched mail/purchase receipts. Scope the fallback to the confirmed lockbox ID pending further client evidence.

## v0.4.34
- Record observed minimum and maximum quantities per item drop across all scopes, including rolling-hour aggregation.
- Show observed ranges beside average quantity in tooltips; preserve historical averages and rates. Ranges start with newly observed drops.

## v0.4.33
- Center the RuneLite restart/reset button in the footer, away from the resize grip.

## v0.4.32
- RuneLite: shorten summary labels, remove empty grid cells and move the scope restart/reset button to the bottom-right footer.

## v0.4.31
- RuneLite: arrowless scrollbar, tighter list margins, full-width tabs, labelled summary and single-line source headers with rounded hourly rates.
- Draw Modern and RuneLite quality borders above item textures.

## v0.4.30 — RuneLite style
- Add a selectable RuneLite-inspired charcoal loot grid with contiguous cells, empty final-row slots, compact headers and top-left yellow quantities.
- Retain portrait toggle, existing controls, resizing and shared virtualized rendering.
- Align item icons and quality borders across window styles.

## v0.4.29
- Independently colour current-scope drop rate and average quantity green/red when above/below All Time at displayed precision; equal or missing values and All Time remain neutral.


## v0.4.28
- Shorten the tooltip heading to Avg Qty; calculation unchanged.


## v0.4.27
- Remove average quantity per kill from tooltips; retain drop rate and average quantity per drop. Preserve historical statistics.


## v0.4.26 — single-line scope statistics
- Use one shared heading and one line per scope for rate and average quantities; remove the extra spacer.


## v0.4.25 — compact drop statistics comparison
- Display current scope and All Time statistics together, with explicit scope labels and no Shift interaction.
- Compact drop rate and average quantity per drop/kill into two lines per scope; omit redundant sample and reciprocal-rate lines.
- Show All Time only once on its own tab.


## v0.4.24 — scoped drop statistics
- Explicitly label the statistics scope in item tooltips, including the selected lifetime mode.
- Hold Shift to show All Time statistics without changing displayed loot quantity or value; release to restore the current tab.
- Show an explicit no-samples message when the selected scope has no observed corpses.


## v0.4.23 — Last Hour aggregation
- Reuse the rolling-hour aggregate until a ledger mutation or bucket expiry invalidates it.
- Build each report from one scope snapshot, keeping totals and sections consistent.
- Add regression coverage for cache reuse, mutation, consumption, reset and exact expiry boundaries.


## v0.4.22 — receipt GUID scope correctness
- Attach delayed bag GUIDs to the exact five scope entries recorded by the loot receipt rather than searching current/recent records.
- Prevent delayed matches from writing to replaced session, zone, lifetime or expired Last Hour buckets; preserve simultaneous identical-item batch matching.
- Add standalone Lua regression tests for receipt references, scope resets and delayed GUID attachment.
- Avoid misassigning a single new bag GUID when several identical pending receipts compete for it.
- Expire Last Hour buckets using a single compaction instead of repeated front removals.


## v0.4.21
- Retain the latest 500 debug entries without time-based expiry.

## v0.4.20
- Reduce rolling debug buffer to 100 entries.

## v0.4.19 — rolling debug log
- Enable recording automatically on load; retain the latest 2,000 entries in a bounded circular buffer.
- Preserve pause, resume, clear and copy controls. Logs remain in memory until reload or logout.

## v0.4.18 — average drop quantities
- Track observed stack quantities and show average quantity per drop and per sampled kill.
- Quantity samples begin with this version; existing drop-rate samples are preserved.

## v0.4.17 — observed drop rates
- Sample identifiable single-corpse loot windows, including empty corpses, and count each item key once per corpse.
- Show observed drop probability and sample size in item tooltips; historical quantities are not used as samples.

## v0.4.16 — experimental empty corpse tracking
- Count identifiable empty corpse loot windows using the existing GUID deduplication; fallback requires a dead, non-denied mouseover creature.
- Skip unidentified empty windows; in-game validation required.

## v0.4.15 — diagnostic build
- Trace target tagging API availability and values to distinguish eligible kills from nearby deaths.

## v0.4.14 — pending in-game verification
- Add independent reset buttons for Last Hour, This Zone/Dungeon and the selected All Time view, with confirmation.
- Preserve other scopes when resetting an individual tab.

## v0.4.13 — pending in-game verification
- Display per-source hourly action rates in timed views after 60 seconds (updated on row refresh).
- Add diagnostic-only death event tracing; no new kill counting yet.

## v0.4.12 — pending in-game verification
- Track lifetime loot per character alongside existing account history.
- Add a setting to switch the All Time view; old account records are not migrated.

## v0.4.11 — pending in-game verification
- Render only visible rows in classic scroll lists; lazily create creature models.
- Cache item icons and avoid global metadata invalidation on item loads.
- Coalesce UI refreshes and remove kills/hr from the summary and compact strip.

## v0.4.10 — pending in-game verification
- Restore compact header spacing in WoW style; reserve extra tab space only in modern style.

## v0.4.9 — pending in-game verification
- Add rolling Last Hour and current Zone/Dungeon views, independent of session history.
- New views collect data from installation onward.

## v0.4.8 — pending in-game verification
- Display the installed addon version in the main window title using metadata.

## v0.4.7 — pending in-game verification
- Use the question mark icon for Other Loot.

## v0.4.6 — pending in-game verification
- Use actual item icons for containers and Fishing Rack, and spell icon for Disenchanting.

## v0.4.5 — pending in-game verification
- Identify Fishing and Fishing Rack by observed GameObject IDs.
- Resolve matching batches of identical item GUIDs.
- Use fishing profession icon and Fishing Rack opening counter.
- Keep pool and open-water fishing unified.

## v0.4.4
- Source-specific action counters, Escape behavior, group roll zone fallback and fishing diagnostics.

## Upstream history
# LootLedger by Daylight

## [v1.1.0](https://github.com/dayightt/LootLedger---An-OSRS-Style-Loot-Tracker-for-WoWForever/tree/v1.1.0) (2026-09-19)
[Full Changelog](https://github.com/dayightt/LootLedger---An-OSRS-Style-Loot-Tracker-for-WoWForever/compare/v1.0.0...v1.1.0) [Previous Releases](https://github.com/dayightt/LootLedger---An-OSRS-Style-Loot-Tracker-for-WoWForever/releases)

- Release 1.1.0  
- Flat dark window style with purple accent, logo in the title bar, new screenshot  
- Use a smaller README screenshot  
- Use an absolute image URL in the README so it renders off GitHub  

## v0.4.170
- Account-wide disenchantSamples records source item ID, observed materials, timestamp and boosted/normal/unknown aura status at cast start (fallback first observed cast event). Only complete GUID-attributed loot windows sampled once. Historical data unchanged. Client aura API and attribution verification pending; no Salvager valuation formula assumed.
