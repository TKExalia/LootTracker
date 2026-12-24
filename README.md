# LootTracker


A gold-per-hour and loot tracker for **World of Warcraft: Forever**. It runs from the moment you log in: every corpse you loot, every item and every coin drop is attributed to the mob it came from, valued, and rolled into a live gold/hour rate - alongside a persistent per-mob loot history with a portrait of each mob and a grid of everything it has dropped.

## Install

1. Copy the `LootTracker` folder into `World of Warcraft\_classic_beta_\Interface\AddOns\`.
2. Enable it on the AddOns list.

That's it. Nothing to configure. If **Auctionator** is installed, auction prices are used automatically; without it, items are valued at their vendor price.

## Using it

- `/lt` opens the ledger. It's also in the minimap's addon menu, and an optional classic minimap button can be turned on in Settings.
- **This Session** and **All Time** tabs at the bottom. The session keeps running across `/reload` and relogs and is per character; All Time is shared across your characters.
- Each mob shows its kill count, total value, and a grid of drops. Hover an icon for the price breakdown; **right-click an icon** to filter that item out of tracking for good; **click a mob's header** to collapse it; **right-click a header** to reset just that mob.
- The clock/coin button switches between **most recently active** and **highest value** ordering.
- **Restart Session** archives the current stretch into **History** (auto-labelled with the instance you were in or your most-killed mob) and starts a new clock.
- The collapse button shrinks the window to a one-line strip: `time · gold/hr · kills/hr · total`.
- Two looks: a flat dark style with a purple accent (default), or the game's own portrait-frame style - switch in Settings.
- **Reset All** wipes everything, after asking.

Settings (Esc → Options → AddOns → LootTracker, or the gear button): window style, minimap button, whether to show items other players picked up, mob portraits, and the list of filtered items.

## How it works

- **Kills and attribution** come from the loot window itself. When you open a corpse the client tells the addon exactly which creature each slot came from, so loot is never guessed from your target. A kill is a corpse you opened - one you never loot doesn't count, which is the right definition for gold per hour.
- **Groups:** the coin you're credited is your share, not the corpse total; items you win on a roll count for you; items other players pick up are shown dimmed under the mob and never counted toward your total.
- **Pricing:** by default, the higher of vendor price and any available auction-house price. Settings → Pricing lets you instead value uncommon, rare and epic weapons and armor at the higher of vendor or expected disenchant proceeds (normal or Arcane Salvager). Disenchant Buddy supplies outcome data; material auction quotes are reduced by 5%. Salvager uses the provisional +0.5 expected dust/essence per applicable outcome model from SkillUpForever, with no shard/crystal bonus or consumable cost. Only transferable loot is eligible for direct auction pricing. In either disenchant mode, bind-on-pickup/nontransferable gear uses vendor value unless the current character knows Disenchant; BoE gear can still be sent to an enchanter. Missing DE data/prices fall back to vendor. All scopes use the current character's eligibility, not historical ownership. Existing history is revalued, never rewritten. Grey items are always vendor price. Price providers are pluggable - `Pricing_Auctionator.lua` is one; add another file that calls `LL.Pricing.Register` and list it in the `.toc`.
- **No combat-log dependence.** The addon never reads the combat log, so it works under the client's addon restrictions and keeps working inside instances.

## Commands

| Command | |
|---|---|
| `/lt` | toggle the window |
| `/lt loot` | print this session's loot |
| `/lt alltime` | print the all-time ledger |
| `/lt status` | one-line status |
| `/lt restart` | archive this session and start a new one |
| `/lt reset` | wipe everything (asks first) |
| `/lt history` | open the session history |
| `/lt settings` | open the settings panel |
| `/lt filter` | list filtered items |
| `/lt debug` | price provider status; toggles event tracing |
| `/lt debugprice <itemID or link>` | show how an item is priced |

## Development

The non-UI code runs headless. From the addon folder:

```
luajit tests/run.lua
```

`tests/wow_stub.lua` fakes the small slice of the client API the addon uses; `tests/fixtures/probe_session.lua` is a real recorded loot session the engine is replayed through.

## Additional tracking

Fishing, Fishing Rack, container openings and disenchanting have dedicated sources. Use `/lt debuglog` for diagnostics. Tracked consumed items retain their drop history without contributing their original value.

## License

MIT - see [LICENSE](LICENSE). Based on [LootLedger by Daylight](https://github.com/dayightt/LootLedger---An-OSRS-Style-Loot-Tracker-for-WoWForever).


### Developer regression tests

Run `lua tests/ledger_guid.lua` with a local Lua interpreter. The harness uses mocked WoW APIs and does not replace in-game gameplay validation.

### Crafting and vendor sales

Crafting tracks actual created item quantities and estimated gross output value. Vendor Sales tracks confirmed quantities and actual copper received. When an item's physical inventory GUID can be linked to a recorded acquisition in the selected scope, its remaining estimated value is consumed and replaced by actual vendor proceeds. Items obtained before that scope (e.g. before the current session) do not increase its earnings. The vendor row shows the credited quantity and value; hover for all gross receipts, including older inventory. Uncertain GUID/stack matches and older unlinked sale records are not retroactively credited. Crafting does not allocate reagent costs to individual outputs, and vendor receipts are gross sales (not net of purchases, repairs or buybacks). Merchant sales that cannot be confirmed from buyback and money updates are skipped rather than guessed. Enable **Settings → General → Count all vendor sales** to include every confirmed visible vendor receipt in totals and gold/hour, even from pre-scope inventory. Off by default. This is a reversible display/accounting choice: proven in-scope acquisitions are still consumed exactly once, receipt history is unchanged, and purchases are still deducted. Older inventory already valued in another session (or an unlinked acquisition in the same scope) can then contribute twice to combined earnings. Existing snapshot views re-evaluate immediately; cached summaries of archives created before v0.4.194 retain their original value, whereas newer summaries adjust their exact saved vendor split when the option changes.

### Auction House expenditure

Confirmed commodity purchases are recorded at the exact paid price (not the current market value). The tracker subtracts visible Auction Purchases from the selected scope's total and gold/hour, including negative balances. Loot and remaining unsold crafted output are estimated values; proven in-scope vendor proceeds replace those estimates; optional all-vendor-sales mode can also include previously acquired inventory receipts. This is tracked net value, not full realised profit: noncommodity auction purchases, repairs, buybacks, auction deposits/refunds and sale income are not yet tracked. As with other categories, hiding or searching out Auction Purchases excludes it from the displayed total; ordinary item filters do not erase confirmed expenditure. Mail collection does not count as an additional purchase.

### Vendor purchases

Gold-only merchant purchases (including crafting reagents) are tracked separately from vendor sales. The tracker records the quantity and actual confirmed cost (matching an exact wallet debit and direct item receipt or inventory addition), and subtracts visible Vendor Purchases from net value and gold/hour along with Auction Purchases. Hover the purchased item for price paid; spending is not credited as loot. Failed or ambiguous transactions, buybacks, repairs and extended-currency purchases are not counted. Historical purchases before the feature are not reconstructed.

### Export farming samples

Run `/lt export` to open a copyable JSON export. Only complete account-wide solo monster records and independent confirmed disenchant groups with at least 100 observations are included. Normal and Arcane Salvager (`boosted`) outcomes remain separate; unknown status is excluded. No gold prices, player IDs, inventory GUIDs, timestamps, or item links are sent or exported.

JSON schema 1:

- `monsters`: source NPC `id`, optional `name` and `classification`, `samples`, `coin` (raw copper `total`, `hits`, optional `minimum` / `maximum`), and `items`.
- `disenchant`: source `itemID`, `status`, `samples`, and `items` (materials).
- Each item has `key` (item ID:suffix ID), `quantity` (raw total), `hits` (observations containing the item), and `minimum` / `maximum` (quantity on a hit).

Expected quantity per observation is quantity / samples; drop probability is hits / samples. Expected coins per kill is coin.total / samples. Use current item prices when valuing reviewed data, not the exporter’s prices. The threshold is a screening criterion, not proof of rare-drop probabilities. Export is read-only and manual. The reviewed source dataset in `data/source_samples.json` is validated and converted to `BundledSamples.lua` by `python3 tools/generate_bundled_samples.py`. Do not edit the generated file or add overlapping observations to the reviewed dataset. Replace a cumulative export from the same contributor rather than adding its counts.

The Bestiary and world mob tooltips combine independent bundled and personal solo observations by default, weighting each by its actual sample count. Shared observations still require 100 samples for inclusion, but personal observations contribute immediately. Combined estimates are labelled and Bestiary row hover shows each sample count. If the account's complete coin and item distributions could contain the entire bundled snapshot, use personal samples instead to avoid likely overlap (including character subsets). Legacy exports have no contributor identity, so this is a conservative heuristic, not a guarantee: unrelated large samples may be excluded from combining, and partial overlap cannot always be recognised. With no personal solo observations, use the bundle alone where available. Disable **Use bundled farming estimates** in General settings for personal-only estimates. Bundled records do not affect your loot history, gold/hour, vendor accounting or subsequent export. They appear in the All Zones Bestiary; zone filters still require a personally observed location. Prices are evaluated using current pricing settings; rare drops remain uncertain and missing item prices are flagged. Disenchant samples in the reviewed JSON are not used to override Disenchant Buddy.
