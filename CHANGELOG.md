# Changelog

From 2.0.0 the addons and the MilkSuite Log app share one version number and come in one zip.
Before that, each version lists the app version it shipped alongside.
Versions before 1.4.0 were not kept.

## 2.1.0

- The app installs **other addons** too: drop an addon's .zip on its window, or use
  **Update addon > Install another addon (.zip)...** It finds the addon folders in the zip,
  backs up an older copy first, and never touches MilkSuite's folders, Blizzard's folders
  or your saved settings. **Go back to a backup...** works for these too.

## 2.0.0

**Everything in one download.** One zip has the app, the MemeBoard Converter and all nine
addons. Unzip it and run MilkSuiteLog.exe: it finds WoW and installs the addons for you.

- One version number for the app and the addons from now on.
- Drop a newer all-in-one zip on the app and it updates the addons, then itself.
- A new version of the app takes over from an older one that's still running.
- MemeBoard: **Shuffle** plays a random sound from your library.
- MemeBoard Converter: built into the app, takes a .zip of sounds and pictures, and keeps
  each picture's own name when you save them all.
- Whatsit4 works for everyone, and GoldTrail handles a hidden AFK status.

## App 1.5.1
MilkSuite Log app, MemeBoard Converter:
- Drop a .zip of sounds and pictures on it to load them all.
- Saving all pictures at once keeps each picture's own name. They all got the same name.

## 1.8.0 (app 1.5.0)

- MemeBoard: new **Shuffle** choice in a trigger's sound list. It plays a random sound from
  your library each time, never the same one twice in a row, and skips files that are missing.

## App 1.5.0
MilkSuite Log app:
- The MemeBoard Converter is built in: new **MemeBoard Converter** button, also in the
  hearthstone icon's menu. It finds MilkSuite by itself and saves straight into it, also when
  WoW is in Program Files, which the old converter page couldn't do.

## 1.7.2 (app 1.4.1)

- Whatsit4: works for everyone. It crashed on every item for players who didn't also have an
  addon that brings back an old game function.
- Whatsit4: "Scan now" without a recipe list open tells you to open one.
- Threat Callouts: chat callouts use the game's current chat function.
- MilkMan's Journey: recognizes hearth, teleport and portal spells by name again.
- MemeBoard: the test sound used by the starter triggers is included.

## 1.7.1 (app 1.4.1)

- GoldTrail: no more errors when the game hides your AFK status. It keeps using the last
  status it could see.
- MilkSuite Log app: the "Pop up on new errors" checkbox is no longer cut off. The buttons
  move to a second row in a narrow window.

## App 1.4.0
MilkSuite Log app:
- New **Report on GitHub** button, also in the hearthstone icon's menu. Pick the part and say
  what happened, and MilkSuite's bug report form opens in the browser already filled in: your
  versions, the recent errors and the newest log lines.
- The full log is saved to attach. Character, realm and account names and the Windows user
  name are removed first.

## 1.7.0 (app 1.3.1)
FrameTune 1.1.0:
- The target and the game's frame cap stay matched (option, on by default).
- FPS colours are a percent of your target: 97% or more is green, fading to red at 60%.
  The FPS tiles show the percent.
- Auto gives settings back while you sit steadily at the cap, and takes one straight back
  if FPS drops.
- New Headroom tab:
  - Headroom test: lifts the cap for 15 seconds, measures, and puts the cap back.
    Results are kept per place.
  - More frames: suggests a higher target and cap.
  - Max quality at a lower cap: raises graphics while the cap still holds.
  - Monitor refresh rate: detected, or typed in.

## 1.6.4
- GoldTrail: a logout saved the balance as 0, so the next login counted the whole balance
  as gold earned "while offline". Fixed, and old entries are repaired once (nothing deleted).

## 1.6.3
- MemeBoard finds sound files whose names differ by spaces vs underscores or file type,
  and logs sounds it can't find.

## 1.6.2
- MemeBoard kill switch: a bindable key (Key Bindings > MilkSuite) and buttons on the tab.
  `/mb kill` stops everything and turns MemeBoard off; `/mb stop` stops only what's playing.

## 1.6.1
- A picture pops up when you point at a tab (can be turned off). The pictures are also
  added to the MemeBoard library.

## 1.6.0 (app 1.3.1)
- FrameTune added as a ninth folder: FPS and latency monitor, overlay, tips, auto tuning,
  graphics settings and profiles.

## 1.5.0 (app 1.3.0)
- Split into a core addon plus part addons. Each part can be turned off in the AddOn list
  from the General tab.
- Saved-data safeguards:
  - an in-game data guard;
  - import never overwrites;
  - the app keeps data backups with restore.
- Developer rules and tests.
- Whatsit4 added (hearts fixed).

## 1.4.0
- One MilkSuite folder: Threat Callouts, MilkMan's Buffer, MilkMan-ager, Milkman's Journey,
  MemeBoard, GoldTrail, the Debug tab and the saved log.
