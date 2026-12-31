# Consumables part Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A new part, MilkSuite_Consumables: every consumable in WoW Forever, filtered by stat, type, "Best for me" and
"Usable only", with a Consumables tab and a gentle price check at the auction house.

**Architecture:** A generated data file (from WoW Forever's own tables) lists each item's type, level, classes and
stat effects. The part's logic (filters, best stats, tooltip amounts, prices) is plain functions tested in the fake
WoW; the window and the auction house tab sit on top.

**Tech Stack:** Lua 5.1 (WoW addon, Interface 16001), Python 3 (data generator), the dev/harness fake WoW.

**Spec:** docs/superpowers/specs/2026-12-31-consumables-design.md

## Global Constraints
- Interface 16001; Version 2.5.9 in the part's TOC (it ships in the unreleased 2.5.9).
- Saved data only through the core: `MilkSuite_ConsumablesDB` in core TOC SavedVariables, Suite.DATA,
  dev/saved-variables-history.txt, X-MilkSuite-Parts; the part's TOC declares none (feedback memory rule).
- Module key `consumables`, folder `MilkSuite_Consumables`, title "Consumables", slash `/consumables` and `/milk consumables`.
- No buying/bidding/posting; no full auction house scan; at most one auction house query when CanSendAuctionQuery() is true.
- No third-party art shipped; icons come from the game (GetItemIcon) at runtime.
- Plain words in every player-facing string.

## Review Focus
1. An item the game hasn't cached yet (GetItemInfo returns nil): the row still shows (name from data, filled in later), no error.
2. Closing the auction house mid price check: the queue stops, nothing errors, prices already found are kept.
3. A class with no talent points yet (level 1-9): Best for me falls back to the class's first tree.
4. The game's own auction house tab is clicked while ours is showing: ours hides, theirs works as before.
5. A price check with an item nobody is selling: recorded as "none seen" with the time, not as 0 copper.

---

### Task 1: Data generator and Data.lua
**Files:** Create `dev/consumables/make_data.py`, `dev/consumables/test_make_data.py`, `addons/MilkSuite_Consumables/Data.lua` (generated).
**Interfaces — Produces:** `Data.lua` sets `C.ITEMS[id] = { n = "Name", t = type, l = reqLevel, c = classMask or nil, fx = { { stat, amount|false }, ... } }`,
types `p`otion `e`lixir `f`lask `s`croll `d` food&drink `w` enhancement `b` bandage `o` other; stats
`str agi sta int spi all ap rap sp heal mp5 hp5 hp crit scrit res_fire res_frost res_nature res_shadow res_arcane res_all`
(`sp_<school>` folded into `sp` with school noted as `sps`). `amount` is false when it comes from a scaling food buff (aura 227 chain).
`make_data.py <csv dir> <out Data.lua>`; csv from wago.tools product wowf newest build.
- [ ] Test first: Mongoose 13452 → e, l 46, {agi,25}; Greater Agility 9187 → {agi,25}; Chimaerok Chops 21023 → d, {sta,25}; Blessed Sunfruit 13810 → {str,10}; no item without a type; every fx stat in the known list.
- [ ] Run it: FAIL (no script). Write make_data.py. Run: PASS. Generate Data.lua; luac -p it.
- [ ] Commit.

### Task 2: The part, its data rules, filters and Best for me
**Files:** Create `addons/MilkSuite_Consumables/{MilkSuite_Consumables.toc, Logic.lua, Suite.lua}`; modify core Core.lua (MODULE_ORDER, MODULE_ADDONS, Suite.DATA), MilkSuite.toc, UI/MainWindow.lua (page words), dev/saved-variables-history.txt, dev/run-tests.sh; test `dev/harness/test_consumables_part.lua`.
**Interfaces — Produces (Logic.lua, `C = MilkSuite_Consumables`):**
`C.Matches(id, f) -> bool` with `f = { stats = {set}, types = {set}, text = string, usable = bool, level, classFile }`;
`C.BestStats(classFile, treePoints {n1,n2,n3}) -> {stat set}`; `C.Usable(id, level, classFile) -> bool`;
`C.List(f, sortKey) -> { ids }` (sortKey `stat` sorts by the first picked stat's amount, then `price`, `level`, `name`);
`C.SetUpDB()`; DB defaults `{ prices = {}, filter = { stats = {}, types = {}, best = false, usable = true }, sort = "stat" }`.
- [ ] Test first: data rules as test_dockpart does; Matches by stat/type/text; Usable by level and class mask; BestStats for Hunter, Rogue, Warrior, Mage, Holy/Shadow Priest, Feral/Balance/Resto Druid and a level-5 player (Review Focus 3); List sorts by amount; an uncached item still listed (Focus 1).
- [ ] FAIL, implement, PASS, full suite, commit.

### Task 3: Amounts from the game's tooltip
**Files:** Create `addons/MilkSuite_Consumables/Tip.lua`; extend the part test.
**Interfaces — Produces:** `C.Effect(id) -> text` — the item's "Use:" (or "Well Fed"/buff) line read from a hidden tooltip
(`SetHyperlink("item:"..id)`), cached per id; fallback text built from Data (`+25 Agility`, `Agility` when amount false).
`C.Amount(id, stat) -> number|nil` parses the number for that stat from the text, else the data amount.
- [ ] Test first with a fake tooltip line ("Use: Increases Agility by 25 for 1 hour."), a scaling food ("Use: ... gain 20 Strength ..."), and no tooltip yet.
- [ ] FAIL, implement, PASS, commit.

### Task 4: The window
**Files:** Create `addons/MilkSuite_Consumables/Window.lua`; extend the part test.
**Interfaces — Produces:** `C.BuildList(parent, w, h) -> frame` (rows: icon, name, type, effect, level, price+age; stat and type buttons,
search box, Best for me and Usable only ticks, sort), used by both the standalone window (`C.Toggle()`) and the auction house tab.
`frame.Refresh()`; `frame.onRowClick(id)` hook.
- [ ] Test first: toggling opens/closes; picking Agility + Usable shows only usable agility items, sorted; Best for me picks the class's stats; rows reuse on scroll (no new frames past the visible count).
- [ ] FAIL, implement, PASS, commit.

### Task 5: Auction house tab and price check
**Files:** Create `addons/MilkSuite_Consumables/Auction.lua`; mock AH in the part test (AuctionFrame, tabs, QueryAuctionItems, CanSendAuctionQuery, GetNumAuctionItems, GetAuctionItemInfo, AUCTION_ITEM_LIST_UPDATE, BrowseName, AuctionFrameBrowse_Search).
**Interfaces — Produces:** `C.AddTab()` (after Blizzard_AuctionUI loads / AUCTION_HOUSE_SHOW); `C.CheckPrices(ids)`; `C.Price(id) -> copper|false, age seconds` (false: none seen; Focus 5);
`C.PriceText(id)` ("1g 20s · 2 h ago", "none · 3 d ago", "").
Older-style auction house (AuctionFrame + tabs) is built and tested. Ruling: if only the newer one (AuctionHouseFrame) exists, the list opens beside it from a button, with price checks off and a note — the design's "same calls" path is deferred until a player shows that version exists (cost if wrong: no prices there).
- [ ] Test first: tab added once after the game's tabs; clicking it shows our list and hides the game's panels; clicking a game tab hides ours (Focus 4); CheckPrices sends one query only when allowed, records lowest buyout per unit, "none seen" when empty, stops on close (Focus 2); row click searches Browse.
- [ ] FAIL, implement, PASS, commit.

### Task 6: App and Stream Dock lists
**Files:** `app/src/MainForm.Web.cs` (PartOrder), `app/src/DataBackup.cs` (What: "Consumables prices"), `app/ui/app.js` (parts list line), `addons/MilkSuite_Dock/Keys.lua` + plugin `propertyInspector/keys.js` (consumables page key SHIFT-F17, icon inv_misc_food_15 — check it exists in the game's icon list), tests `streamdock/test/keys.test.js` and `app/src/DockTests.cs` (Shift+F17 parses).
- [ ] Tests first, FAIL, implement, PASS (run-tests builds the app), commit.

### Task 7: Release prep
- [ ] CHANGELOG 2.5.9 entry, GUIDE section, DEVELOPING row for the generator.
- [ ] Full suite + streamdock npm test; package MilkSuite-2.5.9.zip; install check; send the zip. No push until the player says go.
