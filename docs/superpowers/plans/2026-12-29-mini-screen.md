# Mini Screen Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A live second display for the MilkSuite Log app showing the player's bags (as they look open in the game), gold and minimap, fed by a small dot strip a new MilkSuite part paints on the game screen.

**Architecture:** A new addon part, `MilkSuite_MiniScreen`, keeps a copy of the player's bags, gold and chosen page, packs changes plus a round-robin slice of the full state into byte records, and paints them each 100 ms as a grid of 4-level colour blocks in a screen corner. The app reads that corner of the WoW window ten times a second, decodes and checksums the frame, keeps the state, and draws it in a borderless WebView2 window on the monitor the player chose. One byte format is shared by both sides and pinned by a golden fixture file that the Lua encoder writes and the C# decoder reads.

**Tech Stack:** Lua 5.1 (WoW addon, tested with `dev/harness/mockwow.lua`), C# .NET Framework 4.8 WinForms + WebView2 (built with `dotnet build`, self-tests run under `mono`), HTML/JS page in `app/ui/mini/` (checked with Playwright).

**Spec:** `docs/superpowers/specs/2026-12-29-mini-screen-design.md`

## Global Constraints

- Interface 16001 (WoW Forever); same addon limits as retail Midnight. Nothing about combat goes in the strip.
- The app never sends input to the game and never touches its files or memory; it only reads pixels of the WoW window.
- Only `addons/MilkSuite/MilkSuite.toc` declares SavedVariables. The new table is `MilkSuite_ScreenDB` (account), added to `MilkSuite.toc`, to `Suite.DATA` in `addons/MilkSuite/Core.lua` and to `dev/saved-variables-history.txt`; never removed or renamed later.
- No Blizzard art in the repo or zip. Icons are fetched at runtime from `https://wow.zamimg.com/images/wow/icons/large/<name>.jpg` (already used by `app/ui/games/games.js`).
- Public repo: no personal names in files.
- The part and the app share the MilkSuite version (2.5.x); each new version bumps every `.toc`, `Suite.VERSION`, `MainForm.AppVersion`, the csproj, `app/ui/app.js` (2 places), `app/ui/index.html`, `app/README.txt` line 1, and gets a `CHANGELOG.md` entry.
- The player tries a test zip before anything is pushed; nothing goes to GitHub until they say go.
- Plain wording in every message the player sees.

## The strip format (shared by Tasks 1 and 5)

- Block: 3x3 physical pixels, one solid colour. Each channel is level 0-3, drawn as `level * 85` (0, 85, 170, 255). A block carries 6 bits: `r*16 + g*4 + b`.
- Grid: 48 blocks wide, 4 rows (144 x 12 physical pixels). Blocks are numbered row by row from the top-left.
- Blocks 0-3: sync pattern, levels `(3,0,3) (0,3,0) (3,3,0) (0,0,3)`.
- Blocks 4-5: frame counter, 12 bits (high 6 bits first), wraps at 4096.
- Blocks 6-7: payload length in bytes, 12 bits.
- Blocks 8-189: payload bytes as a bit stream, most significant bit first, zero-padded. Capacity: 136 bytes.
- Blocks 190-191: checksum, 12 bits: `(sum of payload bytes * 7 + payload length * 13 + frame counter) % 4096`.
- Records (all numbers big-endian):
  - `0x01 PAGE page` (1 = bags, 2 = gold, 3 = map), 2 bytes
  - `0x02 GOLD copper(4)`, 5 bytes
  - `0x03 BAG bag(1) slots(1) bagItemID(3)`, 6 bytes (bag 0 = backpack; slots 0 = no bag there)
  - `0x04 SLOT bag(1) slot(1) itemID(3) count(2) quality(1)`, 9 bytes (itemID 0 = empty)
  Records always state the full value, so receiving one twice is harmless.

## Review Focus

1. UI scale other than 1, and odd monitor sizes: blocks must still land on whole physical pixels, and decode must still pass (Task 3 and Task 5 tests with scale 0.64 and 1.15).
2. A bag swapped or removed: the old slots must disappear on the mini screen (BAG with the new slot count, SLOT records for the new bag; Task 2 test).
3. Many changes at once (vendoring a full bag, logging in): changes must spread over several frames without losing any (Task 2 test with 100 changed slots).
4. Entering combat: the strip keeps painting, but no record type beyond the four listed may ever appear (Task 2 test scans every frame during combat).
5. The WoW window covered or minimised, or the strip off: the app must mark pages "not live" within 5 seconds and keep the last bags (Task 6 test).

---

### Task 1: Strip encoder (Lua) and the shared fixture

**Files:**
- Create: `addons/MilkSuite_MiniScreen/Strip.lua`
- Create: `dev/harness/test_screenstrip.lua`
- Create: `dev/fixtures/strip_sample.txt` (written by the test)
- Modify: `dev/run-tests.sh` (add the test)

**Interfaces:**
- Produces (on the addon table `MS`): `MS.Strip.Record.page(n)`, `.gold(copper)`, `.bag(bag, slots, bagItemID)`, `.slot(bag, slot, itemID, count, quality)` each returning a byte array (Lua table of 0-255); `MS.Strip.Frame(seq, bytes) -> blocks` (192 entries of `{r,g,b}` levels 0-3); `MS.Strip.CAPACITY = 136`.

- [ ] **Step 1: Write the failing test.** `test_screenstrip.lua` loads `Strip.lua` alone and has its own small Lua decoder (blocks -> seq, bytes, ok). Assertions:
  - sync blocks are exactly the four levels above; `#blocks == 192`;
  - round trip: a frame of `page(1)`, `gold(123456789)`, `bag(0,16,0)`, `slot(0,3,2287,12,1)` decodes to the same bytes with `ok == true`;
  - a full 136-byte payload round-trips; 137 bytes raises an error;
  - flipping one block in the payload makes `ok == false`;
  - seq 4095 then 0 both round-trip.
  It then writes `dev/fixtures/strip_sample.txt`: line 1 the seq, line 2 the payload bytes as hex, then 4 lines of 48 `rgb` digit triples (e.g. `303`).
- [ ] **Step 2: Run it and watch it fail.** `lua5.1 dev/harness/test_screenstrip.lua addons/MilkSuite_MiniScreen dev/harness` -> fails: `Strip.lua` missing.
- [ ] **Step 3: Write `Strip.lua`** to the format above.
- [ ] **Step 4: Run it**, expect `ALL GOOD`, and check the fixture file exists.
- [ ] **Step 5: Commit** `Strip.lua`, the test, the fixture and `run-tests.sh`.

### Task 2: What the strip carries (bags, gold, page, pacing)

**Files:**
- Create: `addons/MilkSuite_MiniScreen/State.lua`
- Create: `dev/harness/test_screenstate.lua`; add it to `dev/run-tests.sh`

**Interfaces:**
- Consumes: `MS.Strip.Record.*`, `MS.Strip.CAPACITY`.
- Produces: `MS.State.Scan()` (reads bags 0-4 and gold, queues changed records), `MS.State.SetPage(n)`, `MS.State.NextPayload() -> bytes` (changes first, then the next round-robin slice, never above CAPACITY; empty table when there's nothing new and a full round has just been sent), `MS.State.Pending() -> number`.
- Bag reading: `C_Container.GetContainerNumSlots` / `GetContainerItemInfo` (fall back to the old global functions, as `addons/MilkSuite_Finder/Seen.lua` does); bag item for bags 1-4 via `GetInventoryItemID("player", C_Container.ContainerIDToInventoryID(bag))`; gold via `GetMoney()`.

- [ ] **Step 1: Write the failing test** with fake bags in the harness (the pattern from the Hunter's Kit test): after `Scan`, payloads decoded with the Task 1 test decoder contain every slot; moving one item between slots queues exactly 2 SLOT records; swapping bag 2 for a smaller bag queues `BAG(2, newSize, id)` and that bag's slots only; 100 changed slots are all delivered over successive `NextPayload` calls with none lost; with `InCombatLockdown()` true, payloads keep coming and contain only record types 1-4; `SetPage(2)` puts a PAGE record first in the next payload.
- [ ] **Step 2: Run it, watch it fail** (State.lua missing).
- [ ] **Step 3: Write `State.lua`.**
- [ ] **Step 4: Run it**: `ALL GOOD`.
- [ ] **Step 5: Commit.**

### Task 3: The part in the game (drawing, button, slash command, settings)

**Files:**
- Create: `addons/MilkSuite_MiniScreen/MilkSuite_MiniScreen.toc` (like `MilkSuite_Emotes.toc`, `X-MilkSuite-Module: screen`), `Draw.lua`, `Suite.lua` (settings page via `Suite:Module("screen", ...)`)
- Modify: `addons/MilkSuite/MilkSuite.toc` (SavedVariables: add `MilkSuite_ScreenDB`), `addons/MilkSuite/Core.lua` (`Suite.DATA` entry `{ var = "MilkSuite_ScreenDB", module = "screen", what = "Mini Screen settings" }`, `MODULE_ORDER` gets "screen"), `dev/saved-variables-history.txt`
- Create: `dev/harness/test_screenpart.lua`; add to `dev/run-tests.sh`

**Interfaces:**
- Consumes: `MS.State.*`, `MS.Strip.Frame`.
- Produces: settings in `MilkSuite_ScreenDB`: `on` (true), `corner` ("TOPLEFT" | "TOPRIGHT" | "BOTTOMLEFT" | "BOTTOMRIGHT"), `block` (3 | 4 | 5 physical pixels), `button` (true), `page` (1-3); `MS.Paint(blocks)` sets 192 textures; `/milk screen [bags|gold|map]`.
- Pixel snapping: physical pixel = `768 / select(2, GetPhysicalScreenSize()) / UIParent:GetEffectiveScale()` UI units; frame strata `TOOLTIP`, top level.

- [ ] **Step 1: Write the failing test:** loads the part through the harness like other parts; after login and 0.1 s of ticks the 192 textures hold the colours of `Strip.Frame(seq, NextPayload())`; at UI scale 0.64 and 1.15 each block's size times effective scale equals `block` physical pixels; `/milk screen gold` sets page 2 and the next payload starts with PAGE 2; turning `on` off hides the frame; the "test pattern" option paints a fixed known frame; `test_manifest.lua` still passes.
- [ ] **Step 2: Run, watch it fail.**
- [ ] **Step 3: Write the toc, `Draw.lua`, `Suite.lua` and the core changes.** Paint on a 0.1 s `OnUpdate` throttle; skip painting when `NextPayload()` is empty and nothing changed.
- [ ] **Step 4: Run the whole suite** `bash dev/run-tests.sh`: all pass.
- [ ] **Step 5: Commit.**

### Task 4: The page button

**Files:** Modify `addons/MilkSuite_MiniScreen/Draw.lua`; extend `dev/harness/test_screenpart.lua`.

**Interfaces:** Produces a movable 24 px button (`MilkSuite_ScreenButton`), position saved in `MilkSuite_ScreenDB.pos`; left-click cycles 1 -> 2 -> 3 -> 1; tooltip names the current page; hidden when `button` is off.

- [ ] **Step 1: Failing test:** clicking cycles the page and the next payload's PAGE record follows; dragging saves `pos`; `button = false` hides it.
- [ ] **Step 2: Watch it fail. Step 3: Implement. Step 4: Suite passes. Step 5: Commit.**

### Task 5: Strip decoder in the app

**Files:**
- Create: `app/src/MiniStrip.cs`
- Modify: `app/src/Program.cs` (new switch `--striptest <fixture>`)

**Interfaces:**
- Produces: `static class MiniStrip { static Frame Decode(int[] argb, int width, int height); }` where `Frame { bool Ok; int Seq; byte[] Payload; int Block; }` finds the sync pattern anywhere in the given pixels, works out the block size (3-5) from it, reads the centre pixel of each block, and checks the checksum; `static List<Record> Parse(byte[] payload)` with `Record { int Type; int Page; long Copper; int Bag; int Slot; int Slots; int ItemId; int Count; int Quality; }`.
- The self-test renders `dev/fixtures/strip_sample.txt` into pixels at block sizes 3, 4 and 5, with a 2-pixel offset, with ±12 random noise on every channel, and expects the fixture's seq and payload; with one block changed it expects `Ok == false`.

- [ ] **Step 1: Write the failing self-test** in `Program.cs`. **Step 2:** `dotnet build -c Release -o ../build` then `mono MilkSuiteLog.exe --striptest ../../dev/fixtures/strip_sample.txt` fails (no decoder). **Step 3: Write `MiniStrip.cs`.** **Step 4:** prints `ALL GOOD`; also add the command to `dev/run-tests.sh` behind a `command -v mono` check. **Step 5: Commit.**

### Task 6: Reading the WoW window, keeping the state

**Files:**
- Create: `app/src/MiniScreen.cs`
- Modify: `app/src/Program.cs` (switch `--minitest`)

**Interfaces:**
- Consumes: `MiniStrip.Decode`, `MiniStrip.Parse`.
- Produces: `class MiniState { int Page; long Copper; Dictionary<int,int> BagSlots; Dictionary<int,int> BagItem; Dictionary<(int,int),Slot> Slots; bool Live; DateTime LastSeen; string ToJson(); static MiniState Load(string path); void Save(string path); void Apply(List<Record>); }` and `class MiniReader { event Action<MiniState> Changed; void Start(string corner); void Stop(); }`.
- `MiniReader` finds the WoW window (process name starting with "Wow", window class `GxWindowClass`), copies a 200 x 40 pixel rectangle at the chosen corner of its client area with GDI `BitBlt` ten times a second, decodes, applies, raises `Changed` at most 5 times a second, and sets `Live = false` after 5 seconds without a good frame. State is saved to `<app data>/mini-state.json` on change (at most every 10 s) and loaded at start.
- `--minitest` feeds `Apply` and the 5-second timeout with a fake clock (no window needed): records from the fixture build the expected bags; a BAG with fewer slots drops the extra slots; no frame for 5 s sets `Live = false` and keeps the slots; save/load round-trips.

- [ ] **Step 1: Failing self-test. Step 2: Watch it fail. Step 3: Implement. Step 4: `ALL GOOD`. Step 5: Commit.**

### Task 7: Item icons

**Files:** Create `app/src/IconCache.cs`; extend `--minitest`.

**Interfaces:** `class IconCache { IconCache(string cacheFile); string NameFor(int itemId); event Action<int,string> Found; }`. `NameFor` returns a cached icon name or null and, for an unknown item, queues one lookup (at most 2 at a time, 1 s apart) to a public item-information service that returns the icon name for an item ID; the builder picks one that needs no account and allows this use, and records the choice in a comment. Results are kept in `<app data>/icon-names.json`, including "no icon" for items that failed twice.

- [ ] **Step 1: Failing test** with the lookup replaced by a fake: one lookup per item ever, the cache survives a restart, failures are remembered. **Steps 2-5 as usual.**

### Task 8: The dashboard window and the Bags page

**Files:**
- Create: `app/src/MiniForm.cs` (borderless form, WebView2, placed on the chosen screen with `Screen.AllScreens`)
- Create: `app/ui/mini/mini.html`, `app/ui/mini/mini.js`, `app/ui/mini/mini.css`
- Create: `dev/ui-tests/mini.test.js` (Playwright; opens the page with `?demo=1`)

**Interfaces:**
- Consumes: `MiniState.ToJson()`, `IconCache`.
- The page receives `{ type: "state", state: {...}, icons: {itemId: name} }` and `{ type: "icon", itemId, name }`; it posts `{ cmd: "ready" }`.
- Bags layout, matching the game's open bags: one panel per bag, 4 slots a row, the short row at the top aligned right, slots numbered left to right, top to bottom; the backpack is the bottom-right panel; the other bags stack upward above it and start a new column to the left when the screen's height runs out, as the game does with Shift+B. Free slots shown at the top ("33/48  15 free"). Each slot: the icon, the stack count bottom-right when above 1, a border in the quality colour. Panels scale to fill the monitor.
- "Not live" banner with the time of the last good frame when `Live` is false.

- [ ] **Step 1: Failing Playwright test** with demo state (a 16-slot backpack, a 6-slot and an 18-slot bag): 40 slot elements; the backpack panel is right-most and lowest; within a panel the top row holds `slots % 4` slots aligned right; a slot with count 12 shows "12"; quality 3 has the blue border; the "15 free" text; with `Live: false` the banner shows. Screenshots at 800x480 and 1024x600 for the player.
- [ ] **Steps 2-4.** Then wire `MiniForm` to `MiniReader.Changed` and run the app's existing self-tests (`--nettest`, `--updatetest`) to make sure nothing else broke. **Step 5: Commit.**

### Task 9: Gold and Minimap pages

**Files:** Modify `app/ui/mini/*`, `app/src/MiniForm.cs`, `app/src/MiniScreen.cs`; extend `dev/ui-tests/mini.test.js`.

**Interfaces:**
- Gold page: live gold from `MiniState.Copper`; today's change and the graph from `MilkSuite_GoldDB` read with `LuaReader` the way `DataBackup.cs` reads it (per character, `chars[name].events`).
- Minimap page: `MiniReader` also copies the minimap rectangle (default: the top-right 190 x 190 client pixels scaled by the WoW window size; adjustable, saved in the app's settings) 4 times a second while the Map page is showing, and sends it as a JPEG data URL.
- The page shown follows `MiniState.Page`.

- [ ] **Step 1: Failing test:** demo state with page 2 shows the gold value formatted `12g 34s 56c` and a graph with the demo points; page 3 shows the image element; switching page in the state switches the view. **Steps 2-5.**

### Task 10: Settings in the app

**Files:** Modify `app/ui/index.html`, `app/ui/app.js`, `app/src/MainForm.Web.cs`, `app/src/Settings.cs`.

**Interfaces:** A "Mini screen" panel: on/off, monitor list (name, size, position) with an "Identify" button that flashes a big number on each monitor for 2 s, "Start with the app", and the minimap "Adjust" box. Messages `miniScreens`, `miniSet`, `miniIdentify`. Settings saved with the app's other settings.

- [ ] **Step 1: Failing check** (Playwright on `index.html` demo mode): the panel lists the demo monitors, choosing one posts `miniSet` with its index. **Steps 2-5.**

### Task 11: Release prep

- [ ] Version bump to the next 2.5.x everywhere listed in Global Constraints; `CHANGELOG.md` entry in plain words, including "WoW must be windowed or borderless" and how to choose the corner.
- [ ] `bash dev/run-tests.sh`, `bash extras/MilkTable-tests/run.sh`, app build, `--nettest`, `--striptest`, `--minitest`, `--updatetest` with the new zip, the Playwright tests.
- [ ] Package with the usual script into a test zip and send it to the player with what to check: slot order against their open bags, the strip's corner, the page button, the monitor choice.
- [ ] Wait for their go before pushing.
