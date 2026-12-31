# MilkSuite

A World of Warcraft addon pack (Interface 16001): a core addon, **MilkSuite**, plus eight
parts that are each their own addon, so each one can be turned on or off in the AddOn list:

- **Threat Callouts**: calls out group members who pull aggro off you, or are about to.
- **MilkMans Buffer**: watches group buffs and debuffs and asks the right player to fix them.
- **MilkMan-ager**: clickable Cooldown Manager icons, and a marquee when a cooldown is ready.
- **MilkMan's Journey**: draws your path and deaths on the world map, with a replay timeline.
- **MemeBoard**: plays your own sounds and pops up your own pictures when things happen in game.
- **GoldTrail**: tracks your gold: gains and losses, gold per played hour, where it came from,
  history, and a graph with notes.
- **Whatsit4**: hold Shift over a reagent to see which recipes use it, and which of them you know.
- **FrameTune**: FPS and latency monitor with a small overlay, graphics tips, optional auto
  tuning toward a target FPS, and every hidden graphics setting.
- **OneBagSort**: sorts one bag at a time, so the rest stay how you like them, with a small
  sort button on each bag.
- **Quest Journal**: your quests in a pixel-art book. Sort them by level, zone, XP or gold, see
  each quest's rewards, track one by clicking it (the on-screen tracker follows the book's
  order), and keep a history of every quest you hand in.
- **Finder**: search every item in the game by name, with each item's picture and real
  tooltip; Shift-click to link it. The full item list fills itself quietly while you play.
- **Emote bar**: a small button you can drag anywhere that opens your favourite emotes, with
  a picture for each, as a bar or a press-and-hold wheel.
- **Mini Screen**: your bags (laid out like your open bags), gold or minimap, live on a small
  second monitor, drawn by the MilkSuite Log app. It sends only bags, gold and the chosen
  page, through a small strip of coloured dots in a corner; never anything about combat.
- **Stream Dock**: gold and gold per hour, XP to level and XP per hour, bags, mail, durability,
  latency and who's online on a Stream Dock (N4), plus buttons with the real game icons for
  Hearthstone, character info, interact, world map, bags and screenshot. The MilkSuite Log app
  reads its own small strip of dots; nothing about combat, your target or your bags' contents.
- **Consumables**: every food, elixir, flask, potion and scroll in the game, by stat and kind, with
  Best for me (your class and talents), Usable only, and an auction house tab that checks prices gently.

They share one settings window (`/milk`) with a tab for each:

| Tab | What's on it |
|---|---|
| General | Every part, loaded or not: turn it on or off for this session, or in the AddOn list (reload), minimap buttons, open on login, window size, chat commands |
| Threat Callouts | Alerts, channel, thresholds, tank list, recent callouts, live status |
| Buffer | Its own General / Checks / Players sub-tabs. Callouts can go to any mix of whisper, party/raid chat, /say (dungeons and raids only) and your own chat window, and only to players near you |
| MilkMan-ager | Clickable icons, marquee length, minimum cooldown, color, test |
| Milkman's Journey | Map options, recording, icon limit, this character's stats, open map, clear, and help if the path doesn't show on the map (dots, draw above the map, drawing test, debug report) |
| MemeBoard | Its own Triggers / Sound & image library sub-tabs, the same as the old `/mb` window |
| Whatsit4 | Tooltip options, recipes listed, the recipe panel, scanning, and the data it has |
| FrameTune | Its own Monitor / Advice / Auto / Graphics / All CVars / Profiles / Headroom sub-tabs, the same as the old FrameTune window, and the Overlay button |
| GoldTrail | Its own Summary / Graph / Notes / History / Settings sub-tabs, the same as the old GoldTrail window, plus a character picker |
| OneBagSort | Bag buttons, sort order, stacks, junk and free slots, and the OneBagSort window |
| Quest Journal | Item rewards, tracker sorting, click-to-track, lock, and the Open button |
| Finder | Only items I've seen, how far the item list has got, Rescan, and the Open button |
| Emote bar | Show the emote button, its look (bar or wheel), and Open Edit |
| Mini Screen | Send to the mini screen, the page button, test pattern, the strip's corner and dot size |
| Stream Dock | Send to the Stream Dock, the strip's corner and dot size, the game keys it sets up |
| Consumables | Open the list, Usable only, Best for me |
| Debug | Debug logging, status of every module, a log you can copy, reload, reset all settings |

## Install

1. Run `MilkSuiteLog.exe` from the download and let it install the addons. Or by hand: copy
   **all nine folders** inside the zip's `AddOns` folder into `World of Warcraft\_<version>_\Interface\AddOns\`:
   `MilkSuite`, `MilkSuite_Threat`, `MilkSuite_Buffer`, `MilkSuite_Manager`, `MilkSuite_Journey`,
   `MilkSuite_MemeBoard`, `MilkSuite_GoldTrail`, `MilkSuite_Whatsit` and `MilkSuite_FrameTune`. Each must contain its
   own `.toc` directly (e.g. `AddOns\MilkSuite_Threat\MilkSuite_Threat.toc`). The MilkSuite Log
   app does this for you (Update addon > Install from a .zip), and replaces 1.4 or older.
2. **Keep your old addons turned on for this first login.** That's how MilkSuite copies your
   settings, remembered players and journey from them.
3. Log in. MilkSuite copies everything and then asks to turn the old addons off and reload.
   Click **Turn off & reload**.
4. Do the same once on each character that has a journey: the journey is saved per
   character, so each one is copied on its own first login.
5. **MemeBoard users:** before you delete the old `MemeBoard` folder, copy everything in
   `MemeBoard\Media\` (the `Sounds` and `Images` folders and `Library.lua`) into
   `MilkSuite\Media\MemeBoard\`, replacing what's there, then fully restart WoW.
   Your triggers come over in step 3; this moves the files they play. From now on, the
   MemeBoard Converter in the MilkSuite Log app saves straight into `MilkSuite\Media\MemeBoard`.
6. **GoldTrail users:** copy your own pictures from `GoldTrail\Media\` into
   `MilkSuite\Media\GoldTrail\` (or let the MilkSuite Log app do it), then fully restart WoW.
   Your gold history, notes and alts come over in step 3.

After that you can delete the old `ThreatCallouts`, `MilkMansBuffer`, `MilkMan-ager`,
`MilkMansJourney`, `MemeBoard`, `GoldTrail`, `Whatsit4` and `FrameTune` folders. Their saved settings in `WTF` are not touched, so you can go back
to them at any time.

If MilkSuite shows as "out of date", tick **Load out of date AddOns**, or put the number from
`/dump select(4, GetBuildInfo())` on the `## Interface:` line in all nine `.toc` files.

## Turning parts on and off

In the game's AddOn list the parts are named **MilkSuite Threat Callouts**, **MilkSuite Buffer**
and so on. On clients that support addon groups they're folded under **MilkSuite**, like
Blizzard's own grouped addons; on clients that don't, they're listed one after another, right
after MilkSuite, and work the same. (WoW Forever's AddOn list hasn't been checked for groups
yet.) Every part needs the MilkSuite core: turn the core off and they all stay off.

You can also do it from `/milk` > General: each part has a **Turn off (reload)** /
**Turn on (reload)** button, and a part that's off is still listed there. Its chat command
(e.g. `/gold`) tells you it's off instead of doing nothing. The **Enabled** tick next to a
loaded part pauses it without a reload.

Turning a part off **never touches its saved data**: all of it is kept by the core addon, so
your gold history, journey, triggers and the rest are there when you turn it back on.

## Commands

| Command | What it does |
|---|---|
| `/milk` | Open or close the settings window |
| `/milk sendlog` | Reload so the MilkSuite Log app gets the latest log |
| `/milk threat`, `buffer`, `manager`, `journey`, `meme`, `gold`, `whatsit`, `frametune` (or `ft`), `debug` | Open a tab |
| `/tc` | Threat Callouts tab (`/tc help` for its commands) |
| `/mmb` | Buffer tab (`/mmb help`). `/mmb whisper`, `party`, `say`, `screen` turn each callout output on or off; `/mmb near` turns the range check on or off |
| `/milkman` or `/mmgr` | MilkMan-ager tab (`/milkman help`) |
| `/mmj` or `/journey` | Open the map and replay your journey (`/mmj help`). If the path doesn't show: `/mmj dots`, `/mmj ontop`, `/mmj test`, `/mmj debug` |
| `/mb` or `/memeboard` | MemeBoard tab. `/mb play <word>` fires your slash triggers (works in macros), `/mb sound <file>`, `/mb list`, `/mb kill` kill switch, `/mb stop` stop what's playing |
| `/gold` (or `/goldtrail`, `/gtrail`) | GoldTrail tab. `/gold graph`, `notes`, `history`, `settings`, `/gold note <text>`, `/gold stats`, `/gold ticker`, `/gold on`/`off` |
| `/ft` (or `/tune`, `/frametune`) | FrameTune tab. `/ft hud` overlay on/off, `/ft auto [on\|off]`, `/ft target 75` (sets the game's frame cap too), `/ft headroom` runs the headroom test, `/ft hz 480` your monitor's refresh rate, `/ft restore` undoes everything auto changed, `/ft advice`, `/ft get <cvar>`, `/ft set <cvar> <value>` |
| `/find` or `/finder` | Open or close the Finder window. `/find copper` opens it searching for "copper". A key can open it too: Key Bindings, AddOns, Open Finder |
| `/emotes` or `/emotebar` | Emote bar tab. `/emotes edit` chooses your emotes, their order, bar or wheel |
| `/streamdock` | Stream Dock tab (also `/milk dock`) |
| `/consumables` | The Consumables list (its tab: `/milk consumables`) |
| `/miniscreen` | Mini Screen: the next page. `/miniscreen bags`, `gold` or `map` picks one (also `/milk screen gold`); `/milk screen` opens its tab |
| `/whatsit` or `/wsit` | Whatsit4 tab. `/whatsit scan` scans the open profession window, `/whatsit clear` forgets scanned data (asks first) |

All the old chat commands still work. One change: `/milkman` used to belong to both
MilkMan-ager and MilkMan's Journey. It now opens MilkMan-ager; use `/mmj` for the journey.

## Tab pictures

Point at a tab in the `/milk` window and one of the pictures in
`MilkSuite\Media\MemeBoard\Images\` (`pop_rockon`, `pop_cat`, `pop_cheers`, `pop_cringe`,
`pop_shrug`, `pop_dance`) pops up standing on it, a different one each time. It never gets in
the way of clicking. Turn it off on the General tab ("Pop up a picture when I point at a tab").
The same pictures are in MemeBoard's library, so you can use them in triggers; remove one
there and it stays removed.

## Minimap

There's one MilkSuite button: left-click opens the settings, right-click replays your
journey, drag to move it. The old per-addon buttons (including GoldTrail's coin) are hidden;
turn them back on from the General tab if you want them. GoldTrail's on-screen ticker still
works; clicking it opens the GoldTrail tab.

## Files

```
MilkSuite/                   the core: needed by every part
  MilkSuite.toc              declares ALL saved data (see "Your saved data" below)
  Core.lua                   part registry, debug log, copying old settings, data guard
  Widgets.lua                checkboxes, sliders and buttons shared by the tabs
  UI/MainWindow.lua          the window, General and Debug tabs, minimap button, /milk
  Media/heart.tga            the little hearts (WoW's fonts have no heart character)
  Media/MemeBoard/           your sounds (Sounds/), pictures (Images/) and the converter's Library.lua
  Media/GoldTrail/           pictures for the end of the gold graph line (partyguy.tga, your own)
MilkSuite_Threat/            ThreatCallouts + ThreatCallouts_UI
MilkSuite_Buffer/            Buffer + Buffer_UI
MilkSuite_Manager/           Manager
MilkSuite_Journey/           Core, MapOverlay, Timeline, MinimapButton, Debug, Journey_UI
MilkSuite_MemeBoard/         MemeBoard + MemeBoard_UI
MilkSuite_GoldTrail/         Core, AutoNotes, Widgets, Graph, UI
MilkSuite_Whatsit/           Whatsit_Data (built-in recipes) + Whatsit
MilkSuite_FrameTune/         Data (the settings it knows), Core, Widgets, Monitor, Advisor, Auto, Headroom, Quality, UI
```

Your own sounds and pictures stay in the **core** folder (`MilkSuite\Media\...`), same as before.

### GoldTrail pictures

Put a 32-bit `.tga` (sides a power of two: 32x32, 64x64, 128x128...) in
`MilkSuite\Media\GoldTrail\`, then on the GoldTrail tab > Settings > "Or your own", type its
name without `.tga`. Fully restart WoW after adding a file.

### MemeBoard kill switch

Press it and every MemeBoard sound and picture stops at once, and MemeBoard turns off so
nothing else fires (not even `/mb play`). Press it again to turn MemeBoard back on.

- **Key:** on the MemeBoard tab, top right, click **Set a key...** and press the key you want
  (Shift, Ctrl and Alt combinations work; Esc cancels). Or use the game's Key Bindings, under
  **MilkSuite**: "MemeBoard: kill switch" and "MemeBoard: stop what's playing" (that one stops
  sounds and pictures but leaves MemeBoard on).
- **Button:** **Kill now** / **Turn back on** on the MemeBoard tab.
- **Chat / macro:** `/mb kill`, `/mb stop`.

Keys can't be changed during combat (the game doesn't allow it); the kill switch itself works
any time.

### MemeBoard files

- Sounds: `.ogg` or `.mp3` in `MilkSuite\Media\MemeBoard\Sounds\`. The name in the library should match the file
  name exactly; if it differs only by spaces vs underscores or by file type (`air_horn.ogg`
  vs `air horn.ogg`), MemeBoard finds the file anyway and remembers it. `.wav` may not play
  in this client: convert those to `.ogg`. A sound that can't be found is logged as an error
  (Debug tab and the MilkSuite Log app) with the folder it looked in
- Pictures: 32-bit `.tga` in `MilkSuite\Media\MemeBoard\Images\`, each side 32, 64, 128, 256 or 512 px
- Fully restart WoW after adding files (`/reload` isn't enough for new files). Files from the
  converter show up by themselves (marked *auto*); add others by name on the Library sub-tab.
- Until you've moved your files over, a sound that's missing from the MilkSuite folder is
  tried from the old `MemeBoard\Media\Sounds` folder too. Pictures are only read from the
  MilkSuite folder.

### FrameTune target, frame cap and headroom

- **Target and cap stay matched** (Headroom tab, on by default): changing your target sets the
  game's frame cap, and changing the cap in the game's options changes your target.
- **Colours are a percent of your target**: 97% or more is green (a 120 cap measures 118-119),
  fading through yellow to red at 60%. The FPS tiles show the percent too.
- **Auto while capped**: sitting steadily at the cap counts as room, so Auto gives lowered
  settings back one at a time; if FPS drops after one, it takes that one back and waits 5 minutes.
- **Headroom test**: lifts the cap for 15 seconds, measures how fast the game really runs where
  you're standing, and puts the cap back (also after a /reload, crash or logout mid-test).
  Results are kept per place: open world, city, dungeon, raid.
- **More frames**: the highest common FPS your slowest tested place holds with 10% to spare, never
  above your monitor's refresh rate. One click sets target and cap.
- **Max quality at a lower cap**: pick a cap (say 60). FrameTune raises graphics one step at a
  time, best-looking first, keeping a step only if your slowest moments still hold the cap.
  Your settings, cap and target are saved first: **Put my settings back** restores all of them,
  **Keep these** makes the new ones yours. Nothing changes in combat.
- **Refresh rate**: FrameTune uses what the game reports if it can; type your monitor's Hz on
  the Headroom tab (or `/ft hz 480`) and that wins.

### FrameTune and your graphics settings

FrameTune changes real game settings (saved by the game in `Config.wtf`, as if you'd used the
options menu). Auto tuning is off until you turn it on, and it gives your own settings back
when you turn it off, log out, type `/ft restore`, or turn FrameTune off on the General tab.
Its overlay and monitor stop while FrameTune is off. FrameTune's own settings, profiles and
change history are saved like every other part's.

## Your saved data

Saved settings: `MilkSuiteDB`, `MilkSuite_ThreatDB`, `MilkSuite_BufferDB`,
`MilkSuite_BufferPlayers`, `MilkSuite_ManagerDB`, `MilkSuite_MemeDB`, `MilkSuite_GoldDB`, `MilkSuite_WhatsitDB`, `MilkSuite_FrameTuneDB` and `MilkSuite_Log` (account-wide), and
`MilkSuite_JourneyDB` (per character). They're all declared by the core addon, so they live in
`WTF\Account\<account>\SavedVariables\MilkSuite.lua` and
`WTF\Account\<account>\<realm>\<character>\SavedVariables\MilkSuite.lua`, the same files as in
1.4. Updating, splitting into parts or turning a part off doesn't move or reset any of it.

Three things protect it:

1. **In game.** When you log in, MilkSuite notes how much history each part has (gold entries
   and notes, journey steps, MemeBoard triggers, tank list, remembered players, recipes,
   FrameTune profiles and history). If
   much less was loaded than at your last logout, it warns you right away. At logout, if half
   or more vanished during the session without you clearing it, it puts back what it can and
   tells you at the next login. Clearing things yourself (Clear journey, Forget player,
   Delete trigger, GoldTrail's keep-N-days...) is never blocked.
2. **Copying from the old addons never replaces** history MilkSuite already has.
3. **The MilkSuite Log app** copies both files each time WoW saves them (logout, `/reload`),
   keeps the last 20 copies plus one a day for 30 days, warns you if a save has much less
   data than the one before (and keeps the copy from before for good), and can put any copy
   back: **Data backups > Restore a backup** (with WoW closed). It also backs them up before
   every addon update.

## If something goes wrong

Open the **Debug** tab. Errors from every module are recorded there even with debug
logging off. Click **Select all**, press Ctrl+C, and paste the log wherever you need it.

### Saved log and the MilkSuite Log app

MilkSuite also keeps its log in `MilkSuite_Log` (the last 1,500 lines), so it ends up in
`WTF\Account\<account>\SavedVariables\MilkSuite.lua` whenever WoW saves: on `/reload`,
logout and exit. Uncaught Lua errors from MilkSuite (with the stack) and actions the game
blocked are recorded too, and the same error repeating is counted on one line.

The **MilkSuite Log** desktop app watches that file and collects every new line into one
file, across as many reloads as you like, until you export it. `/milk sendlog` (or
**Send to app** on the Debug tab) reloads so the app gets the latest lines. Turn the saved
log off with **Save the log for the MilkSuite Log app** on the Debug tab.
