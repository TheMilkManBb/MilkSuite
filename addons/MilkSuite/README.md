# MilkSuite

One World of Warcraft addon (Interface 16001) that combines:

- **Threat Callouts**: calls out group members who pull aggro off you, or are about to.
- **MilkMans Buffer**: watches group buffs and debuffs and asks the right player to fix them.
- **MilkMan-ager**: clickable Cooldown Manager icons, and a marquee when a cooldown is ready.
- **MilkMan's Journey**: draws your path and deaths on the world map, with a replay timeline.
- **MemeBoard**: plays your own sounds and pops up your own pictures when things happen in game.
- **GoldTrail**: tracks your gold: gains and losses, gold per played hour, where it came from,
  history, and a graph with notes.
- **Whatsit4**: hold Shift over a reagent to see which recipes use it, and which of them you know.

They share one settings window (`/milk`) with a tab for each:

| Tab | What's on it |
|---|---|
| General | Turn each module on or off, minimap buttons, open on login, window size, chat commands |
| Threat Callouts | Alerts, channel, thresholds, tank list, recent callouts, live status |
| Buffer | Its own General / Checks / Players sub-tabs. Callouts can go to any mix of whisper, party/raid chat, /say (dungeons and raids only) and your own chat window, and only to players near you |
| MilkMan-ager | Clickable icons, marquee length, minimum cooldown, color, test |
| Milkman's Journey | Map options, recording, icon limit, this character's stats, open map, clear, and help if the path doesn't show on the map (dots, draw above the map, drawing test, debug report) |
| MemeBoard | Its own Triggers / Sound & image library sub-tabs, the same as the old `/mb` window |
| Whatsit4 | Tooltip options, recipes listed, the recipe panel, scanning, and the data it has |
| GoldTrail | Its own Summary / Graph / Notes / History / Settings sub-tabs, the same as the old GoldTrail window, plus a character picker |
| Debug | Debug logging, status of every module, a log you can copy, reload, reset all settings |

## Install

1. Copy the `MilkSuite` folder into `World of Warcraft\_<version>_\Interface\AddOns\`.
   The folder must contain `MilkSuite.toc` directly.
2. **Keep your old addons turned on for this first login.** That's how MilkSuite copies your
   settings, remembered players and journey from them.
3. Log in. MilkSuite copies everything and then asks to turn the old addons off and reload.
   Click **Turn off & reload**.
4. Do the same once on each character that has a journey: the journey is saved per
   character, so each one is copied on its own first login.
5. **MemeBoard users:** before you delete the old `MemeBoard` folder, copy everything in
   `MemeBoard\Media\` (the `Sounds` and `Images` folders and `Library.lua`) into
   `MilkSuite\Media\MemeBoard\`, replacing what's there, then fully restart WoW.
   Your triggers come over in step 3; this moves the files they play. From now on, when the
   MemeBoard Media Converter asks where to save, pick `MilkSuite\Media\MemeBoard`.
6. **GoldTrail users:** copy your own pictures from `GoldTrail\Media\` into
   `MilkSuite\Media\GoldTrail\` (or let the MilkSuite Log app do it), then fully restart WoW.
   Your gold history, notes and alts come over in step 3.

After that you can delete the old `ThreatCallouts`, `MilkMansBuffer`, `MilkMan-ager`,
`MilkMansJourney`, `MemeBoard`, `GoldTrail` and `Whatsit4` folders. Their saved settings in `WTF` are not touched, so you can go back
to them at any time.

If MilkSuite shows as "out of date", tick **Load out of date AddOns**, or put the number from
`/dump select(4, GetBuildInfo())` on the `## Interface:` line in `MilkSuite.toc`.

## Commands

| Command | What it does |
|---|---|
| `/milk` | Open or close the settings window |
| `/milk sendlog` | Reload so the MilkSuite Log app gets the latest log |
| `/milk threat`, `buffer`, `manager`, `journey`, `meme`, `gold`, `whatsit`, `debug` | Open a tab |
| `/tc` | Threat Callouts tab (`/tc help` for its commands) |
| `/mmb` | Buffer tab (`/mmb help`). `/mmb whisper`, `party`, `say`, `screen` turn each callout output on or off; `/mmb near` turns the range check on or off |
| `/milkman` or `/mmgr` | MilkMan-ager tab (`/milkman help`) |
| `/mmj` or `/journey` | Open the map and replay your journey (`/mmj help`). If the path doesn't show: `/mmj dots`, `/mmj ontop`, `/mmj test`, `/mmj debug` |
| `/mb` or `/memeboard` | MemeBoard tab. `/mb play <word>` fires your slash triggers (works in macros), `/mb sound <file>`, `/mb list` |
| `/gold` (or `/goldtrail`, `/gtrail`) | GoldTrail tab. `/gold graph`, `notes`, `history`, `settings`, `/gold note <text>`, `/gold stats`, `/gold ticker`, `/gold on`/`off` |
| `/whatsit` or `/wsit` | Whatsit4 tab. `/whatsit scan` scans the open profession window, `/whatsit clear` forgets scanned data (asks first) |

All the old chat commands still work. One change: `/milkman` used to belong to both
MilkMan-ager and MilkMan's Journey. It now opens MilkMan-ager; use `/mmj` for the journey.

## Minimap

There's one MilkSuite button: left-click opens the settings, right-click replays your
journey, drag to move it. The old per-addon buttons (including GoldTrail's coin) are hidden;
turn them back on from the General tab if you want them. GoldTrail's on-screen ticker still
works; clicking it opens the GoldTrail tab.

## Files

```
MilkSuite.toc
Core.lua                     module registry, debug log, copying old settings
Widgets.lua                  checkboxes, sliders and buttons shared by the tabs
UI/MainWindow.lua            the window, General and Debug tabs, minimap button, /milk
Modules/ThreatCallouts.lua   + ThreatCallouts_UI.lua
Modules/Buffer.lua           + Buffer_UI.lua
Modules/Manager.lua
Modules/Journey/             Core, MapOverlay, Timeline, MinimapButton, Debug, Journey_UI
Modules/MemeBoard/           MemeBoard + MemeBoard_UI
Modules/GoldTrail/           Core, AutoNotes, Widgets, Graph, UI
Modules/Whatsit/             Whatsit_Data (built-in recipes) + Whatsit
Media/heart.tga              the little hearts (WoW's fonts have no heart character)
Media/MemeBoard/             your sounds (Sounds/), pictures (Images/) and the converter's Library.lua
Media/GoldTrail/             pictures for the end of the gold graph line (partyguy.tga, your own)
```

### GoldTrail pictures

Put a 32-bit `.tga` (sides a power of two: 32x32, 64x64, 128x128...) in
`MilkSuite\Media\GoldTrail\`, then on the GoldTrail tab > Settings > "Or your own", type its
name without `.tga`. Fully restart WoW after adding a file.

### MemeBoard files

- Sounds: `.ogg` or `.mp3` in `MilkSuite\Media\MemeBoard\Sounds\`
- Pictures: 32-bit `.tga` in `MilkSuite\Media\MemeBoard\Images\`, each side 32, 64, 128, 256 or 512 px
- Fully restart WoW after adding files (`/reload` isn't enough for new files). Files from the
  converter show up by themselves (marked *auto*); add others by name on the Library sub-tab.
- Until you've moved your files over, a sound that's missing from the MilkSuite folder is
  tried from the old `MemeBoard\Media\Sounds` folder too. Pictures are only read from the
  MilkSuite folder.

Saved settings: `MilkSuiteDB`, `MilkSuite_ThreatDB`, `MilkSuite_BufferDB`,
`MilkSuite_BufferPlayers`, `MilkSuite_ManagerDB`, `MilkSuite_MemeDB`, `MilkSuite_GoldDB`, `MilkSuite_WhatsitDB` and `MilkSuite_Log` (account-wide), and
`MilkSuite_JourneyDB` (per character).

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
