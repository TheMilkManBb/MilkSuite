# Price Check Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A MilkSuite part that scans the auction house and shows the going price, vendor price and a
vendor-or-auction hint on every item tooltip.

**Architecture:** New addon `addons/MilkSuite_Prices` (module key `prices`): Store.lua (saved prices, usual
price), Scan.lua (replicate or browse scan, the Scan button), Tip.lua (tooltip lines), Suite.lua (page,
`/prices`). Saved table MilkSuite_PricesDB, kept by the core like every part's.

**Tech Stack:** Lua 5.1 (WoW 16001), the repo's mock (dev/harness/mockwow.lua), C# app lists.

**Spec:** docs/superpowers/specs/2026-12-31-price-check-design.md

## Global Constraints
- Saved data rules: SavedVariables only in the core TOC; Suite.DATA entry with a count; X-MilkSuite-Parts;
  dev/saved-variables-history.txt; app DataBackup (What + Count); app PartOrder.
- Never asks for or stores any login; no network.
- Version 2.5.10 (unreleased) in the part's TOC.

## Review Focus
- Auction house closes mid-scan: stops, keeps what it had, says so; no half-written scan marks items "not listed".
- The fast scan isn't allowed yet (throttled) or isn't in this client: falls back to browsing, no error.
- Items with odd links (battle pets, keystones) or no item number: skipped, no error.
- Tooltip shown before any scan: no AH line at all.
- A buyout of 0 (bid only) listing: ignored for the price.

### Task 1: Store and usual price
Files: Create addons/MilkSuite_Prices/{MilkSuite_Prices.toc, Store.lua}; register in core (Core.lua MODULE_ORDER,
MODULE_ADDONS, DATA; MilkSuite.toc; MainWindow aliases), history file, app DataBackup + PartOrder.
Interfaces — Produces: `P.Record(prices, at)` where prices = { [itemID] = { p = copper, q = count } };
`P.Usual(id) -> copper|nil, ageSeconds, count`; `P.Seen(id) -> "listed"|"gone"|nil`.
- [ ] Tests (dev/harness/test_prices_part.lua): registered and safe; Record keeps 5 scans; Usual is the middle
  of scans within 14 days; older: the last with its age; "gone" when the latest scan lacked it.
- [ ] Implement; pass; commit.

### Task 2: Scan
Files: addons/MilkSuite_Prices/Scan.lua. Interfaces: `P.StartScan()`, `P.Scanning() -> bool`, status text.
- [ ] Tests: replicate path (every listing, cheapest unit buyout, count summed, bid-only ignored, done in
  chunks); throttled/missing replicate → browse path paging until full; AH close stops without recording;
  the Scan button exists on AuctionHouseFrame.
- [ ] Implement; pass; commit.

### Task 3: Tooltip, page, Consumables
Files: Tip.lua, Suite.lua; Consumables Auction.lua C.Price falls back to Price Check.
- [ ] Tests: tooltip lines for listed / gone / never scanned / soulbound; hint text; Consumables shows a
  Price Check price.
- [ ] Implement; full suite; CHANGELOG, GUIDE, README; zip; send.
