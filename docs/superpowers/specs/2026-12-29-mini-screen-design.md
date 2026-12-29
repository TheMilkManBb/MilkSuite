# Mini screen: a live second display for MilkSuite

## Intent

A small always-on monitor beside the main one, run by the MilkSuite Log app, that shows game information at a
glance so the player doesn't have to open windows over the game. The headline is a live view of the player's bags
that looks like the bags open in the game: every item in its real slot, updating as they loot, sell or move things,
whether the bags are open or closed in the game. The player switches what the mini screen shows from inside the game.

## Goals

- A **Bags** page that looks like the game's bag windows: one panel per bag (backpack plus each equipped bag), in the
  game's order and slot arrangement, each item in its actual slot with its real icon, stack count and quality border;
  empty slots empty; free-slot count at the top; all bags fitted to the mini monitor at once (like Shift+B).
- Live: a change in the bags shows on the mini screen within about a second.
- A **Gold** page: current gold, live, plus the GoldTrail graph and stats from saved history.
- A **Minimap** page: a live copy of the in-game minimap.
- Pages are switched in the game: a small MilkSuite button cycles Bags, Gold, Minimap; `/milk screen` does the same,
  and `/milk screen bags|gold|map` picks one.
- In the app, a "Mini screen" setting picks which monitor is the mini one; the app runs a borderless, full-screen
  dashboard there.

## Non-goals

- The bank (an addon can only read it while it's open). Possible later as "as of your last bank visit".
- Anything about combat: health, auras, cooldowns, enemies, damage. None of it goes through the strip.
- Touch or mouse control on the mini screen. It only shows.
- Any second-monitor hardware beyond a plain Windows display.

## Anti-goals (a failure even if it works)

- The app sending any input to the game, or changing the game's files or memory. It only reads a few screen pixels.
- A visible, distracting blob on the game screen. The strip is small, in a corner the player picks, and can sit
  under UI art.
- A frame-rate cost the player notices, in the game or from the app's screen reading.
- Shipping Blizzard art in the download. Icons are fetched at runtime, as the Games page already does.
- Losing or changing any saved data: the new part keeps nothing of its own beyond its settings, and those live in the
  core SavedVariables (MilkSuite rule).

## Constraints

- WoW Forever, Interface 16001, with the same addon limits as retail Midnight; those limits are about combat. No
  WoW Forever rule about programs reading the screen was found; Blizzard bans software that modifies the client or gets
  past its protections, which this does neither of, but nothing has been approved by Blizzard either.
- The app is C# WinForms on .NET Framework 4.8 with a WebView2 page (app/ui). The dashboard is a second window of the
  same app, drawn with the same web page technology.
- WoW must run in a window or borderless windowed ("Windowed (Fullscreen)"), not exclusive fullscreen, for the app to
  see the strip. The app says so when it can't find the strip.
- The repo is public: no personal names, no third-party art.

## Approaches considered

1. **Saved data only.** Bags written to saved data, drawn by the app. Simple, no screen reading; updates only on
   /reload or logout, and no switching pages from the game. Rejected: not live.
2. **Live dot strip (chosen by the user).** The addon paints a small grid of coloured blocks in a screen corner that
   carries the bags, gold and the chosen page; the app reads that corner several times a second. Live, and switching
   pages works. Costs: a small strip on screen, windowed/borderless WoW needed, and a rules question noted above.
3. **Mirror screen regions.** Copy the bag windows from the game screen. No addon work, but bags show only while open.
   Rejected for bags; used for the Minimap page, where copying the screen is the right tool.

Chosen: 2, with 1 as the fallback: when the strip can't be seen, the Bags page shows the last bags it knew, marked
"not live" with the time.

## The design

### In the game: a new MilkSuite part, "Mini Screen" (addons/MilkSuite_MiniScreen)

- **The strip.** A grid of solid-colour blocks drawn on a frame at the top of the strata, at a corner the player picks
  (default: top-left), sized in real screen pixels whatever the UI scale is (snap to physical pixels using the effective
  scale). Each block is 3x3 screen pixels; the app reads the middle pixel. Each colour channel takes one of four levels
  (0, 85, 170, 255), so a block carries 6 bits. Default grid: 48 blocks x 4 rows = 1,152 bits (144 bytes) a frame, a
  strip 144 x 12 pixels.
- **Framing.** The first row starts with a fixed colour pattern (so the app can find the strip and check it isn't
  blurred), then a frame counter and a length; the frame ends with a checksum. The app drops a frame whose checksum
  fails.
- **What it carries.** Short records:
  - the chosen page;
  - gold (copper);
  - for each bag: bag number, number of slots, the bag's own item ID;
  - for each slot: bag, slot, item ID, stack count, quality.

  Changed records go first. Every frame also carries a slice of the full state, round-robin, so an app that starts or
  misses frames catches up within a couple of seconds. Bag records come from the game's bag events
  (BAG_UPDATE / BAG_UPDATE_DELAYED, PLAYER_MONEY) and the game's own container functions, whether bags are open or not.
- **Pace.** The picture changes at most every 100 ms, and not at all when nothing changed and the round-robin has just
  completed. This keeps the cost near zero.
- **In combat** the strip keeps sending only these out-of-combat facts (bags, gold, page). It never carries combat
  information.
- **The page button.** A small button (movable, hideable) cycles Bags, Gold, Minimap, and `/milk screen [bags|gold|map]`
  does the same. The settings page has: on/off, corner, strip size (small/normal/large blocks for high UI scales), the
  button on/off, and a "test pattern" that shows a recognisable strip for setting up.
- **Saved data.** Settings only, in the core SavedVariables (Suite.DATA), per the MilkSuite rule.

### In the app

- **Settings ("Mini screen" panel):** pick the monitor (lists the PC's monitors by size and position, with an
  "identify" flash), on/off, and a "start with the app" switch.
- **Finding the strip.** The app finds the WoW window and reads a small rectangle at the chosen corner of its client
  area several times a second (GDI copy of that rectangle only). It finds the start pattern, decodes the blocks, checks
  the checksum and updates its copy of the bags and gold. If it sees no strip for 5 seconds it marks the pages
  "not live" and shows a short hint: WoW windowed or borderless, the Mini Screen part switched on, nothing covering the
  corner.
- **The dashboard window.** Borderless and full-screen on the chosen monitor, drawn by a WebView2 page in the app's
  style.
  - **Bags page:** the bag panels, as described in Goals, scaled to fit the monitor.
  - **Gold page:** big current gold, today's change, and the GoldTrail graph from saved data (read as the app
    already reads saved data).
  - **Minimap page:** a live copy of the minimap's area of the WoW window, a few times a second. The area is found
    automatically from the game's default minimap position, with an in-app "adjust" to drag a box if a UI addon moved it.
- **Icons.** For each item ID the app needs the icon's name to fetch it from the public WoW icon site, the same one the
  Games page uses. It looks the name up once per item from a public item-information service and keeps it in a cache
  file, so each item is looked up once ever. Until the icon arrives, the slot shows the item's quality border and a
  plain placeholder.
- **Remembering.** The last bags it knew are kept in the app's own data folder, so after a restart the Bags page
  shows them straight away, marked "not live".

## Left to the builder

- The exact slot order and panel arrangement must match the game's bag windows; check against the live game (the
  player will compare). Get it right for the backpack, and for bags of 4 to 18 slots.
- The minimap's default position at each common window size.
- Which public item-information service to use for icon names, provided it needs no account and its terms allow it.
- Block size and colour levels can be tuned if testing shows misreads; keep the checksum.
- Tests: a decoder test that draws strips (with UI scaling and a little colour noise) and decodes them; an addon test in
  the MilkSuite harness that the strip carries the right records after loot/sell/move events and nothing in combat.
