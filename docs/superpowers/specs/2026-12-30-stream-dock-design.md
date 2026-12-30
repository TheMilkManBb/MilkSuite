# Stream Dock (N4) part — design

**Why:** the player has a MiraBox / VSDinside N4 (10 LCD keys, 4 knobs). After 2.5.8.2 worked they asked
for the N4 to be its own thing, not tied to the mini screen ("it shouldn't be pulling up things for the
mini screen like minimap"), with more live info and one-press game keys showing the real game icons.
Shipped in the MilkSuite zip (their choice), installed from the app.

## Goals
- Its own game part (**Stream Dock**, `MilkSuite_Dock`, /milk dock) with its own switch, its own dot
  strip and its own page in the app. Works with Mini Screen off or not installed.
- Info buttons: Gold (now, today, per hour this session), XP (to level, per hour, rested), Free bag
  slots, Mail (the new-mail icon), Durability (lowest %), Latency and FPS, Friends and guild online.
- Key buttons, each showing the real game icon: Hearthstone (with cooldown and bind place), Character
  info, Interact, World map, Open bags, Screenshot.

## Non-goals / anti-goals
- No mini screen page switching from the N4; the app copies no minimap for the N4.
- Nothing about combat or targets; no bag contents. One press sends one key; nothing automatic.
- Keys go only to WoW when it is the window in front.

## Approaches
1. **Own strip per part (chosen).** The Dock part paints its own 48x4 strip with its own sync colours;
   the app looks for both strips in the corners. Mini Screen's tested code is untouched; parts stay
   independent (no part depends on another). Cost: the 70-line strip encoder is copied.
2. Shared strip engine moved into the core, both parts as data sources. One strip, but rewrites the
   working Mini Screen and couples the parts.
3. Dock depends on the Mini Screen part. Least code, but the N4 would need Mini Screen installed: the
   opposite of what was asked.

## Design
- **Strip:** same format as Mini Screen (3x3 px blocks, 6 bits a block, seq, length, checksum), sync
  values 15, 48, 12, 51. Records: 1 flags (bit 0 new mail), 2 gold, 3 bags free/total, 4 level/xp/max/
  rested, 5 session seconds/gold change/xp gained, 6 hearthstone cooldown (65535 = none), 7 lowest
  durability % (255 = none), 8 latency ms/fps, 9 friends/guild online, 10 text (id 1 = bind place),
  11 keys ready. All fit in one frame, so every frame carries everything: about 4 a second while
  something changes, 1 a second when quiet.
- **Placement:** own corner and dot size (defaults top left, 3). If Mini Screen's strip is in the same
  corner, the Dock strip sits just below it (above, for bottom corners). The app looks in a 260x48 box.
- **Session:** per character, kept across /reload (a gap under 10 minutes keeps the session); XP gained
  counts across level-ups.
- **Keys:** the part sets override bindings on Ctrl+Shift+Alt+F1..F6 (Hearthstone through a secure
  item button; the rest are the game's own binding actions), only while it's on, and never in combat
  (waits for combat to end). The app presses the combination when the plugin asks and WoW is in front.
- **App:** decodes both strips; DockState; writes dock.json (all values above + wow found + live) once a
  second; reads `key <n> <id>` requests; draws the icon buttons as 144x144 PNGs (game icon from
  Wowhead's icon images, fetched at runtime and cached, never shipped) into dock-img/; own nav page
  "Stream Dock" (switch, install, status). The Mini screen page loses its N4 section; the minimap is
  copied only while the mini screen window is on.
- **Plugin:** actions above; number buttons drawn as SVG; icon buttons shown from the app's PNGs;
  per-hour figures after 2 minutes of session. No settings panel.
- Saved data: `MilkSuite_DockDB` (account) through the core's safeguard like every part.

## Left to the builder
Exact icon names, text sizes and colours; record byte layouts within the list above.
