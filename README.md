# LootTracker

LootTracker records loot, coins and confirmed transactions in **World of Warcraft: Forever**. See where drops came from, compare farming locations and follow your estimated net value per hour. Tracking starts at login.

## Install

1. Copy the `LootTracker` folder into `World of Warcraft\_classic_beta_\Interface\AddOns\`.
2. Enable it on the AddOns list.

Open the ledger with `/lt`. Auctionator supplies optional auction quotes. Without quotes, ordinary loot uses vendor value. The Auctioneer adapter is a placeholder.

## Using it

- **This Session** survives `/reload`. By default a new login archives the previous session and offers to continue it. Disable **Start new session on login** to keep it running. **Restart Session** archives the current session in **History**.
- **Last Hour** is a rolling window. **This Zone** or **This Dungeon** tracks local activity. Eligible prior zone sessions resume automatically by default.
- **Combine Records** supports routes across several zones. For combinations created since v0.4.197 from a single zone or dungeon, return to that location and browse to the combination with the history arrows to use **Merge into Current**. This removes the combined entry and keeps the original visits readable. Once a visit has been merged or resumed, overlapping combinations cannot be merged. Older combinations lack visit IDs and cannot be merged.
- **All Time** switches between account-wide and current-character records. Use the relevant scope reset to clear one view. Read the confirmation carefully before a full reset.
- Hover items for pricing details. Search and category visibility affect displayed totals. Use the gear button for settings, filters and pricing.
- Open **Bestiary** to compare observed drops and estimated value per kill. Shared estimates never add income to your ledger.

## How it works

- **Kills** count opened corpses, including identifiable empty ones. Loot-slot evidence is preferred. Some events need a dead-unit fallback, and unresolved receipts can appear under **Other Loot**. Tracking works without combat-log access.
- **Groups** credit your coin share and your items, including roll wins. Other members' visible loot contributes nothing to your earnings.
- **Sources** include fishing, Fishing Rack, mining, Herbalism, skinning, containers and disenchanting. Consumed tracked items retain their history while their original value is excluded.
- **World tooltips** show average collected value per observed plant or vein at current prices, with the node count in parentheses. Gather a node first to teach the tracker its type. Earlier generic Object records stay separate. A missing GUID requires a unique learned name. Partial gathers, filtered receipts and removals can affect this estimate. Selling collected items does not reduce it. The world tooltip settings apply to both mobs and nodes.
- **Pricing:** by default, the higher of vendor price and any available auction-house price. Settings → Pricing lets you instead value uncommon, rare and epic weapons and armor at the higher of vendor or expected disenchant proceeds (normal or Arcane Salvager). Disenchant Buddy supplies outcome data; material auction quotes are reduced by 5%. Salvager uses the provisional +0.5 expected dust/essence per applicable outcome model from SkillUpForever, with no shard/crystal bonus or consumable cost. Only transferable loot is eligible for direct auction pricing. In either disenchant mode, bind-on-pickup/nontransferable gear uses vendor value unless the current character knows Disenchant; BoE gear can still be sent to an enchanter. Missing DE data/prices fall back to vendor. All scopes use the current character's eligibility, not historical ownership. Existing history is revalued, never rewritten. Grey items are always vendor price. Price providers are pluggable - `Pricing_Auctionator.lua` is one; add another file that calls `LL.Pricing.Register` and list it in the `.toc`.

## Commands

| Command | Action |
|---|---|
| `/lt` | toggle the window |
| `/lt loot` | print this session's loot |
| `/lt alltime` | print the all-time ledger |
| `/lt status` | one-line status |
| `/lt restart` | archive this session and start a new one |
| `/lt reset` | confirm a full reset affecting account-wide and current-character data |
| `/lt history` | open the session history |
| `/lt settings` | open the settings panel |
| `/lt filter` | list filtered items |
| `/lt debug` | price provider status; toggles event tracing |
| `/lt debugprice <itemID or link>` | show how an item is priced |
| `/lt bestiary` | open creature statistics |
| `/lt export` | show a manual farming sample export |
| `/lt debuglog` or `/lt dl` | view the rolling log before reload or logout |
| `/lt incident` | retrieve a captured Other Loot incident |

## Transactions and estimates

### Crafting and vendor sales

Crafting tracks actual created item quantities and estimated gross output value. Vendor Sales tracks confirmed quantities and actual copper received. When an item's physical inventory GUID can be linked to a recorded acquisition in the selected scope, its remaining estimated value is consumed and replaced by actual vendor proceeds. By default, items obtained before that scope (e.g. before the current session) do not increase its earnings. The vendor row shows the credited quantity and value; hover for all gross receipts, including older inventory. Uncertain GUID/stack matches and older unlinked sale records are not retroactively credited. Crafting does not allocate reagent costs to individual outputs, and vendor receipts are gross sales (not net of purchases, repairs or buybacks). Merchant sales that cannot be confirmed from buyback and money updates are skipped rather than guessed. Enable **Settings → General → Count all vendor sales** to include every confirmed visible vendor receipt in totals and gold/hour, even from pre-scope inventory. Off by default. This is a reversible display/accounting choice: proven in-scope acquisitions are still consumed exactly once, receipt history is unchanged, and purchases are still deducted. Older inventory already valued in another session (or an unlinked acquisition in the same scope) can then contribute twice to combined earnings. Existing snapshot views re-evaluate immediately; cached summaries of archives created before v0.4.194 retain their original value, whereas newer summaries adjust their exact saved vendor split when the option changes.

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

## Development

Follow the [current handover](DEVELOPMENT.md#current-status) and [Windows setup](DEVELOPMENT.md#windows-regression-tests). With the documented environment, run the [regression runner](tools/run_tests.py) from the addon root in PowerShell.

```powershell
& "$env:LOCALAPPDATA\LootTracker-tests-py313\Scripts\python.exe" tools/run_tests.py
```

The [CI workflow](.github/workflows/lua-tests.yml) lists individual Lua 5.1 commands. Tests mock client APIs. Validate gameplay separately.

## License

MIT - see [LICENSE](LICENSE). Based on [LootLedger by Daylight](https://github.com/dayightt/LootLedger---An-OSRS-Style-Loot-Tracker-for-WoWForever).
