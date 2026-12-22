# Changelog

MilkSuite addon versions (with the MilkSuite Log desktop app version they shipped alongside).
Versions before 1.4.0 were not kept.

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
