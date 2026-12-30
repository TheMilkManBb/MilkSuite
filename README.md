# MilkSuite

My World of Warcraft addons in one window with tabs, for the **WoW Forever** client
(Interface 16001). It comes with **MilkSuite Log**, a small Windows app that installs the
addons, collects their log, backs up your saved data, turns your own sounds and pictures
into MemeBoard files and lets you play the arcade outside WoW, with your high scores shared
both ways. **One zip has everything.**

| Part | What it does | Slash |
|---|---|---|
| MilkSuite (core) | The window, General and Debug tabs, saved data and its safeguards | `/milk` |
| Threat Callouts | Calls out group members who pull aggro off you, or are about to | |
| MilkMan's Buffer | Watches group buffs and debuffs and asks the right player to fix them | |
| MilkMan-ager | Clickable Cooldown Manager icons, and a marquee when a cooldown is ready | |
| Milkman's Journey | Draws your path and deaths on the world map, with a replay timeline | |
| MemeBoard | Plays your sounds and shows your pictures when things happen in game, with a kill switch | `/mb` |
| GoldTrail | Gold history: gains, losses, gold per hour, graph and notes | `/gold` |
| Whatsit4 | Hold Shift over a reagent to see which recipes use it, and which you know | `/whatsit` |
| FrameTune | FPS and latency monitor, tips, auto tuning, headroom test, max-quality mode | `/ft` |
| OneBagSort | Sorts one bag at a time, with a small sort button on each bag | `/obs` |
| Quest Journal | A pixel-art quest journal: sort quests by level, zone, XP or gold, see rewards, keep a history | `/journal` |
| Finder | Search every item in the game by name, with real tooltips and Shift-click to link | `/find` |
| Emote bar | A small button you can drag anywhere that opens your favourite emotes, as a bar or a wheel | `/emotes` |
| Mini Screen | Your bags, gold or minimap live on a small second monitor, shown by the MilkSuite Log app | `/milk screen`, `/miniscreen` |
| Stream Dock | Gold and gold per hour, XP to level and XP per hour, bags, mail, durability, latency and who's online on a Stream Dock (N4), plus buttons with the real game icons for Hearthstone, character info, interact, map, bags and screenshot, through the MilkSuite Log app | `/milk dock`, `/streamdock` |
| Extras (the arcade) | Mini-games in WoW, opened with the Arcade button in the MilkSuite window: Murloc Massacre (a first-person dungeon run), Murloc Munch, Rock Rocket, Horde Pinball and Loot Breaker, with high scores | |

**MilkTable** (a separate addon in the same zip, in `extras/MilkTable`): board, dice and card games to play
with friends or the computer (Easy, Normal or Hard) in WoW: Four in a Row, Tic-tac-toe, Five Dice, Wild Cards and Rock Paper Scissors (`/table`), with each player's nameplate at the table. Everyone playing needs it.
The app installs it along with MilkSuite (untick it on the Parts page to leave it out).

**Games in the app:** MilkSuite Log's **Games** page runs the same arcade outside WoW, full window, with WoW's own
icons and creature sounds fetched on your PC. High scores are shared both ways with WoW.
Since 2.5.0 you can **play Murloc Massacre together** there: one player hosts, up to three friends join
with the host's address (see the app's README).

## Step-by-step guide

**New here? Follow [docs/GUIDE.md](docs/GUIDE.md).** It covers setting up the desktop app,
installing the addons, adding your own sounds and pictures, updating, backups, fixing problems,
and sending a debug log here for review.

## Download and install (short version)

Get the newest `MilkSuite-<version>.zip` from [`releases/`](releases). It has the app, the
MemeBoard Converter and all the MilkSuite addons.

1. **With the app (recommended):** exit WoW, extract the whole zip, and run `MilkSuiteLog.exe`.
   It offers to install itself on your PC (your own Programs folder, no admin, desktop and Start
   menu shortcuts), then finds WoW and offers to install the addons. It backs up your old version
   and your saved data first.
2. **By hand:** copy all the folders inside the zip's `AddOns` folder into
   `World of Warcraft\_forever_\Interface\AddOns\`: `MilkSuite` plus the `MilkSuite_*` parts.

**Updating:** from 2.4.3 the app checks this page's [Releases](../../releases) by itself, shows
what's new and asks before installing (checked against a published fingerprint, never an older
version). Or run the new zip's `MilkSuiteLog.exe`, or drop the zip on the app.

**Only want some of them?** Untick the rest on the app's **Parts** page. Parts you don't
install don't show up in the game at all, and their saved data is kept if you add them back.

The full addon guide is in [`addons/MilkSuite/README.md`](addons/MilkSuite/README.md), and the app
guide is in [`app/README.txt`](app/README.txt).

**MemeBoard ships with one test sound**, and the pictures included are simple stand-ins. Add your
own: open the app's **MemeBoard** page, drop your sounds, videos, pictures or a zip of
them in, save, then fully restart WoW. Updating never overwrites your own sounds or pictures.

## Repository layout

```
addons/   MilkSuite and its MilkSuite_* part folders, as they go in Interface\AddOns
extras/   MilkTable, a separate addon shipped in the same zip, and its tests
docs/     the step-by-step guide
app/      MilkSuite Log (C#, .NET Framework 4.8 WinForms): src/, ui/ (the new look: HTML, CSS,
          pictures; packed into the exe), assets/ (icon), README.txt
dev/      developer rules (DEVELOPING.md), the fake-WoW test harness, run-tests.sh, and art/
          (the Python scripts that draw the icons, banners and characters)
releases/ downloadable zips for each version
docs/images/ screenshots and mockups of the app and addons, and art/ previews of the app's pictures
```

## Releases in Discord

New release zips are posted to a Discord channel automatically, once a webhook is set up.
See [guide section 14](docs/GUIDE.md#14-release-downloads-in-discord).

## Problems and debug logs

Open an issue with **New issue > Bug report** and attach a log exported from the MilkSuite Log
app. [Guide section 12](docs/GUIDE.md#12-send-a-debug-log-on-github-for-review) explains how,
step by step.

## Developing

- Read [`dev/DEVELOPING.md`](dev/DEVELOPING.md) first. The main rule is that players' saved data is
  never lost: only the core declares SavedVariables, every saved table is in the data guard,
  and deliberate deletes go through `Suite:AllowShrink`.
- Tests: `dev/run-tests.sh` needs Lua 5.1 and runs every part in a fake WoW.
- Build the app: `dotnet build app/src -c Release -o build`.
- Make the all-in-one zip: `dev/package.ps1 -App build -Out out`. GitHub does the tests, the
  build and the zip on every change (Actions > **Build all-in-one zip**).

## Versions

See [CHANGELOG.md](CHANGELOG.md). Each version is its own commit ("MilkSuite 1.4.0", "MilkSuite 1.7.0", ...), and its zips are in [`releases/`](releases).
