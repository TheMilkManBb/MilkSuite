# Finder: search every item in the game

## Intent
A quick search box for any item in the game (weapons, armour, recipes, anything), for
players who want to look an item up without leaving the game or opening a website. Each
result shows the item's real game tooltip and can be linked in chat.

## Goals
- A key (set in WoW's Key Bindings) or `/find` opens a search box in the middle of the screen.
- The box can be moved (drag the title) and resized (drag the bottom-right corner); position
  and size are kept. A-/A+ change the text size, as in the Whatsit4 recipe panel.
- Typing lists matching item names as you type, each with its picture. Long lists scroll
  (mouse wheel and a scroll bar).
- Pointing at a result shows the item's real game tooltip. Shift-click links it in chat.
- Type tabs above the results: **All**, **Weapons**, **Armour**, **Recipes**, **Other**.
- Settings: **Only items I've seen** / **All items**, and **Rescan**.
- The full item list builds itself quietly in the background while you play and is saved
  for every character, so it only has to fill once. The bottom line shows how far it is
  ("All items: 12,400 known, still filling").
- **Rescan** checks every item again: updates changed names, removes items that are gone,
  adds new ones.
- Later, the user can send their finished saved list and it ships inside MilkSuite, so new
  installs start with every item and the background work only looks for changes.

## Non-goals
- Where an item comes from (drops, vendors, quests).
- Searching anything but items (spells, quests, achievements, players).
- Holiday-item filtering (dropped on purpose).

## Anti-goals (a failure even if it works)
- The game stutters or the server throttles or disconnects the player while the list fills.
- Search feels slow: typing must stay instant with 20,000+ names.
- The saved list is lost or half-wiped by an update (MilkSuite's saved-data safeguard must cover it).

## Constraints
- WoW Forever client (Interface 16001, Lua 5.1, `_forever_` folder). Use `C_Item.GetItemInfo`
  (the old global is missing on this client), `C_Item.GetItemInfoInstant`,
  `C_Item.RequestLoadItemDataByID` and the `GET_ITEM_INFO_RECEIVED` event.
- An item's name only comes from the server, one item at a time; the instant lookup gives
  whether the number is an item, its type and picture without asking the server.
- A new MilkSuite part (`MilkSuite_Finder`) that follows the suite's rules: its saved table is
  declared only in the core TOC, listed in `Suite.DATA`, `saved-variables-history.txt` and
  `X-MilkSuite-Parts`; Rescan's removals call `Suite:AllowShrink` so the safeguard doesn't
  block them; the app's `DataBackup.Count` mirrors `Suite.DATA`. It can be unticked on the
  app's Parts page and gets an entry on the in-game All addons tab.
- Only original art (the part's icon).

## Approaches considered
1. **Ship a ready-made list** in the addon. Complete from the start, but a big file built from
   a public item database that has to match WoW Forever exactly and goes stale.
2. **Build the list in the background** on the player's own game, a few items a second,
   saved for all characters. Always matches the game; the first fill takes a while of play.
   **Chosen.**
3. **Only items you've seen.** Simplest, but can't offer "All items".

Chosen: 2, plus shipping the user's finished list later as a head start (a seed the
background check then keeps up to date).

## How it works (decided)
- **Filling:** step through item numbers; the instant lookup skips numbers that aren't items
  without asking the server. For real items, ask the server for the name at a gentle rate,
  store number -> name (and type), and remember where it got to, so it carries on next session.
  It pauses in combat and while a loading screen is up. When it has gone well past the highest
  item number found with nothing new, it marks the list done.
- **Seen items:** remember every item number the player has had in bags or bank, looted,
  bought, received in mail, or pointed at. "Only items I've seen" searches just those.
- **Rescan:** goes through every number again at the same gentle rate, replaces changed names,
  removes numbers that are no longer items, adds new ones. Search keeps working meanwhile.
- **Search:** case doesn't matter; names starting with the typed text come first, then names
  with a word starting with it, then names containing it. Shift-click and the real tooltip
  work like the Whatsit4 panel.
- **Shipped list:** a built-in name list file can be added later; the saved list starts from
  it and the background pass then only checks for changes.

## Left to the builder
- Items asked for per second (start low, about 20, and measure), the highest item number
  to try and the "nothing new" margin.
- How many results to draw at once (a reusable pool of rows that scrolls).
- Which seen-item sources this client offers; the default key (none: the player picks one).
- Exact tab rules (Recipes = the game's recipe type; Other = everything not weapon, armour or recipe).
