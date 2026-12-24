# Changelog

From 2.0.0 the addons and the MilkSuite Log app share one version number and come in one zip.
Before that, each version lists the app version it shipped alongside.
Versions before 1.4.0 were not kept.

## 2.3.0

- **Choose your parts.** The app's new **Parts** page lists every MilkSuite addon with its
  icon and what it does. Untick the ones you don't want and click **Install chosen parts**:
  only the ticked ones go in your AddOns folder, so the others never show up in the game at
  all. Unticking a part takes its folder out (after a backup); **its saved data is kept**, so
  it's all there if you add it back. New parts in later versions go in until you untick them.
  (Classic look: **Update addon ▾ > Choose which parts to install...**)
- In game, parts you don't have are left out of the MilkSuite window, its commands and
  `/milk help`. A new **All addons** tab (above Debug) lists every MilkSuite addon with an
  icon and a short description, and says which ones you can add with the app.
- **New look for the app**, in the style of WoW: animated pixel-art banners (a snowy
  Icecrown; Molten Core with Ragnaros; a beach with a murloc and a goblin), a frosted stone
  sidebar, gold-trimmed panels and buttons that glow when you point at them. The plain
  Windows title bar is replaced by a matching one: drag it to move the window, double-click
  it to maximise, and resize from the window's edges. (The Classic look keeps the normal one.) The pages are **Log**, **Parts**, **MemeBoard**, **Backups** and **Updates**.
- The **MemeBoard Converter** is now the app's MemeBoard page instead of a separate window.
- Quest Journal fixes: it now reads your quest log on game versions that count quests the
  newer way (before, the list could stay empty), and a quest picked up or finished right
  after the journal read the log is no longer missed. New: `/qj scan` reads the log again
  by hand, and `/qj debug` says how many lines the game reports.
- Quest Journal: sorting the book now puts your on-screen quest tracker in the **same**
  order (it came out upside down, because the game's tracker shows the quest added last on
  top). If another tracker shows it upside down, untick **Tracker shows the newest quest on
  top** in the journal's options.
- Quest Journal: **Show item rewards** shows each quest's own items (it showed the same
  item on every quest).
- Quest Journal: sorting by **Zone** puts the zone you're in first, then the next nearest
  and so on outward (other continents last), with dungeons after them. Click Zone again to
  put **dungeons first**, nearest first. Headings that aren't places (Seasonal, your class)
  go at the end.
- Quest Journal: changing the sort now changes **which quests are tracked**: the quests at
  the top of the book become the ones on your on-screen tracker (as many as it holds), top
  to bottom, and the rest are let go. Untick **Sorting tracks the top quests** in the
  journal's options to keep tracking your own picks.
- The new look uses Microsoft Edge WebView2, which comes with Windows 11 and up-to-date
  Windows 10. Without it, the app opens in the classic look. Switch any time: **Classic look**
  at the bottom left, or right-click the hearthstone by the clock.

## 2.2.0

- **OneBagSort** joins MilkSuite: sorts one bag at a time, with a small sort button on each bag
  (`/obs`, or its tab in `/milk`).
- **Quest Journal** joins MilkSuite: your quests in a pixel-art book (`/journal`). Sort by
  level, zone, XP or gold; the right page shows objectives and rewards, and scrolls when a
  quest is long. Clicking a quest tracks it, and the on-screen quest tracker follows the book's
  order (can be switched off). Every quest you hand in is kept in a history per character.
  Item rewards are off by default (switch them on in its options).
- If you tried the separate test versions of these, their settings and history are copied in
  on your first login, and MilkSuite offers to turn the old copies off.
- Every window can be **resized**: drag its bottom-right corner (the MilkSuite window, the
  journal, OneBagSort, Whatsit4's recipe list, GoldTrail's note editor).
- Fix: with MemeBoard's tab open, a text box could keep hold of the keyboard, so WASD didn't
  move you and Esc didn't close the window. Text boxes now let go when they appear, when you
  switch tabs and when the window closes.

## 2.1.1

- GoldTrail: the mini ticker can show **profit or loss** for the period (last 24 hours by
  default), **gold per hour**, or **gold you have**. Right-click it to switch, or use
  **Ticker shows** in GoldTrail's Settings. Its tooltip shows all three.
- MilkMan's Journey: the path line has a **thickness** (1 to 10 pixels) and a **style**:
  solid, dotted, or gradient (your oldest steps faded blue, your newest bright green). Both are
  under **Path line** on the Journey tab.
- Whatsit4: point at a recipe in the recipe panel to see that item and its **whole recipe**:
  every reagent, how many you need, how many you have (green when you have enough) and
  whether you know it. Shift-click a row to link it in chat.
- Whatsit4 **learns recipes as you play**: opening a profession window saves every recipe in
  it with amounts and the profession (unlearned ones too), and pointing at a Recipe, Pattern,
  Plans or Schematic item saves the recipe it teaches. Recipes its built-in list doesn't have
  are marked as discovered: see them with **Discovered recipes** on the Whatsit4 tab.
- MilkSuite Log app: **Share recipes** sends Whatsit4's discovered recipes to MilkSuite's
  GitHub. A check runs on them there, and good ones are added for everyone in an update.
  Only item names, professions and amounts are sent.
- Fix: "the game blocked MilkSuite from calling ActionButton...SetShown()" errors in combat.
  MilkMan-ager wrote its own notes onto the game's Cooldown Manager icons, which can make the
  game distrust its action bar code. It now keeps them to itself and draws its "ready" outline
  on its own layer.
- The log now names which part the game blocked, and whether it was in combat.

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
