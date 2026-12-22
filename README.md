# MilkSuite

My World of Warcraft addons in one window with tabs, for the **WoW Forever** client
(Interface 16001). It comes with **MilkSuite Log**, a small Windows app that collects the
addon's log, installs updates and backs up your saved data.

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

## Step-by-step guide

**New here? Follow [docs/GUIDE.md](docs/GUIDE.md).** It covers setting up the desktop app,
installing the addons, adding your own sounds and pictures, updating, backups, fixing problems,
and sending a debug log here for review.

## Download and install (short version)

Get the newest zip from [`releases/`](releases).

1. **With the app (recommended):** unzip `MilkSuite-Log-app-*.zip`, run `MilkSuiteLog.exe`,
   and use it to install `MilkSuite-*.zip`. It backs up your old version and your saved data first.
2. **By hand:** copy every folder from the MilkSuite zip into
   `World of Warcraft\_forever_\Interface\AddOns\`. There are nine folders: `MilkSuite` plus
   eight `MilkSuite_*` parts.

The full addon guide is in [`addons/MilkSuite/README.md`](addons/MilkSuite/README.md), and the app
guide is in [`app/README.txt`](app/README.txt).

**MemeBoard ships with no sounds**, and the pictures included are simple stand-ins. Add your own:
put `.ogg`/`.mp3` files in `MilkSuite\Media\MemeBoard\Sounds` and 32-bit `.tga` pictures in
`...\Images`, then fully restart WoW. Updating never overwrites your own sounds or pictures.

## Repository layout

```
addons/   the nine addon folders, as they go in Interface\AddOns
docs/     the step-by-step guide
app/      MilkSuite Log (C#, .NET Framework 4.8 WinForms): src/, assets/ (icon), README.txt
dev/      developer rules (DEVELOPING.md), the fake-WoW test harness and run-tests.sh
releases/ downloadable zips for each version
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
- Build the app: `cd app/src && dotnet build -c Release -o ../build`.

## Versions

See [CHANGELOG.md](CHANGELOG.md). Each version is its own commit ("MilkSuite 1.4.0", "MilkSuite 1.7.0", ...), and its zips are in [`releases/`](releases).
