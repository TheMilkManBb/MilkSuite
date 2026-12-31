# Working on MilkSuite

Run `./run-tests.sh` before every release. It needs `lua5.1` and checks the files in
`../addons` (or the AddOns folder you pass it).

## Layout

MilkSuite is one **core** addon (`MilkSuite/`) and one addon per part (`MilkSuite_Threat/`,
`MilkSuite_Buffer/`, ...). Each part's `.toc` has:

```
## Title: |cffffffffMilk|r|cff40c0ffSuite|r <Name>
## Group: MilkSuite
## Dependencies: MilkSuite
## IconTexture: Interface\Icons\...
## X-MilkSuite-Module: <key>
```

Its Lua files start with `local X = ...` / `local Suite = MilkSuite` (the core is a global
because each addon gets its own private `...` table), and get their part's shared table with
`Suite:Module("<key>", { title = ..., icon = ... })`.

## The saved-data rules (the safeguard)

Players' history (gold, journeys, triggers, remembered players, recipes...) must survive
every update, split, rename and part being turned off. So:

1. **Only the core declares SavedVariables.** WoW keeps each addon's saved data in a file
   named after that addon. If a part declared its own, it would start from an empty file,
   and turning the part off would leave its data behind.
2. **Never remove or rename a saved variable.** Every name ever shipped is in
   `saved-variables-history.txt`; the manifest test fails if one is missing from
   `MilkSuite.toc` or changed between account and character. Data nothing uses any more
   stays declared (mark it `retired = true` in `Suite.DATA`).
3. **A new part, or a new table:** add the name to `MilkSuite.toc`, to `Suite.DATA` in
   `MilkSuite/Core.lua` (with `count` and `paths` if it holds records a player would hate to
   lose) and to the bottom of `saved-variables-history.txt`. Add the folder to
   `## X-MilkSuite-Parts` in `MilkSuite.toc` and to `Suite.MODULE_ADDONS`. The manifest test
   checks all of these, and also that every `MilkSuite_...DB` the code uses is declared.
   Give the part an `about` line in `Suite.MODULE_ADDONS` and the same text as
   `## X-MilkSuite-About:` in its `.toc` (the app's Parts page reads it; a test checks they
   match), and an icon in `dev/art/icons.py` (then run it).
4. **Deleting records on purpose** (the player clicked Clear/Delete/Forget, or a
   keep-N-days setting trimmed history): call `Suite:AllowShrink("<var>")` first. Without it
   the logout guard treats a big drop as a bug and puts the old table back.
5. **Change tables in place.** Don't replace a saved table with a new one (`DB = {}`); wipe
   or edit it. The guard can restore a replaced table, but not one emptied in place (the
   desktop app's backups are the safety net for that).
6. **Importing from an old addon never overwrites** records MilkSuite already has
   (`Suite:ImportLegacy` keeps MilkSuite's copy if it has more than 2 records).
7. **Media** (MemeBoard sounds/pictures, GoldTrail pictures) lives in the core folder, under
   `MilkSuite\Media\`. The desktop app carries it over on every update; parts refer to it by
   `Interface\AddOns\MilkSuite\Media\...`.

## The tests (`harness/`)

| Test | What it checks |
|---|---|
| `test_manifest.lua` | the saved-data rules above, every TOC's Group/Dependencies/Version/Interface |
| `test_suite.lua legacy/fresh` | upgrading from the old separate addons, and a new install; clicks everything in every tab |
| `test_split.lua all` | all 8 addons load; the General tab's AddOn-list buttons |
| `test_split.lua off` | parts turned off: window, chat-command hint, their data untouched |
| `test_split.lua guard` | a replaced table is put back, AllowShrink is honoured, in-place wipes are reported |
| `test_split.lua warn` | the warning when much less data loads than was saved |
| `test_split.lua import` | the old addon's copy never replaces MilkSuite's |
| `test_gold.lua`, `test_whatsit.lua`, `test_savedlog.lua` | GoldTrail, Whatsit4 and the saved log |
| `test_whatsitrecipes.lua` | Whatsit4 whole recipes: profession windows, recipe items, the Discovered list, the recipe tooltip on panel rows |
| `test_goldticker.lua`, `test_journeyline.lua` | GoldTrail ticker choices, Journey path line thickness and styles |
| `test_newparts.lua` | OneBagSort and Quest Journal as parts, copying from their test builds, the hidden Extras (title clicked 5 times or `/milk moo`, no tab, movement keys held during a game), text boxes letting go of the keyboard, resize grips |
| `test_bagsort_part.lua`, `test_journal_part.lua`, `test_arcade_part.lua`, `test_pinball_part.lua` | each new part on its own (run with the part's folder) |
| `test_finder_part.lua`, `test_finder_list.lua`, `test_finder_seen.lua`, `test_finder_search.lua`, `test_finder_window.lua`, `test_finder_gentle.lua` | Finder: registration and its tab; the background list, combat and loading-screen pauses, Rescan; items you've seen; search order and speed; the window (rows, scrolling, tooltips, Shift-click, tabs, resizing, text size, status line); never more than 20 server asks a second, filling or rescanning |
| `test_emotes_part.lua`, `test_emotes_list.lua`, `test_emotes_bar.lua`, `test_emotes_wheel.lua`, `test_emotes_edit.lua` (with `emotes_fake.lua`) | Emote bar: registration; the game's emote list and missing emotes; the button, bar and moving it; the wheel's slices, the middle that never emotes, quick clicks and moving in wheel style; Edit, the tab and Reset |
| `test_screenstrip.lua`, `test_screenstate.lua`, `test_screenpart.lua` (with `strip_decode.lua`) | Mini Screen: the dot strip's code and the shared sample `fixtures/strip_sample.txt`; what it carries and that nothing is lost (moves, bag swaps, 100 changes, combat); the part, sharp blocks at any UI scale, pages, button. The app's side: `MilkSuiteLog.exe --striptest/--minitest/--icontest/--goldtest`, and `ui-tests/mini*.test.js` (Playwright) for the mini screen page and the app's Mini screen page |
| `test_dockpart.lua` | Stream Dock part: every record of its strip, the session across a level up and a /reload, keys never changed in combat, its place next to Mini Screen's, pacing; writes the sample `fixtures/dock_strip_sample.txt` |
| `streamdock/test/keys.test.js`, `streamdock/test/inspector.test.js` | The key reader the plugin, its settings panels and the app share, on `fixtures/key_cases.txt` (the app checks the same file in `--docktest`), and the settings panels in a browser: recording a key, typing one, refusing Alt+F4, Game key's name and icon |
| `streamdock/test/plugin.test.js` (node, after `npm install` in `streamdock/`) | The Stream Dock plugin against a stand-in for VSD Craft: registration, what each info button draws, icon buttons showing the app's pictures, key presses writing key requests, updates, per hour, not live and app closed; also on a `dock.json` the app wrote. The app's side: `MilkSuiteLog.exe --docktest <dock strip sample> [dock.json out]` (reads the game's sample, both strips in one corner, key requests, pictures, install) and `ui-tests/dock-settings.test.js`. Build the installer with `npm run build` in `streamdock/` before building the app, which carries it inside |
| `phone/` — `"MilkSuite Phone.exe" --test <empty folder>`, `ui-tests/phone.test.js`, `ui-tests/phone-live.test.js "<exe>"` | MilkSuite Phone, its own program and zip (never in the MilkSuite zip): the web server (private code, GET only, odd requests), QR codes (read back with OpenCV when it is installed), finding the gold history next to WoW, the phone page in a phone-sized browser, and the real program serving it (`--demo`) |
| `test_upgrade.lua` | plays a session on `baseline/MilkSuite-1.4.0`, then loads its saved files on this version twice; every count must hold |

`mockwow.lua` is a small fake of the WoW API. It loads the core, fires `ADDON_LOADED`, then
each part that's on (`ADDON_ENABLED["MilkSuite_X"] = false` turns one off), the way WoW does.

When you ship a version, copy it to `baseline/` too if its saved data changed shape, and add
an upgrade run from it in `run-tests.sh`.

## The hidden Extras

`MilkSuite_Arcade` is listed as "Extras" in the game's AddOn list and has no tab, no General
entry and no chat command on purpose: it's an Easter egg. It is in `## X-MilkSuite-Parts` (so
the updater installs it) and in `Suite.MODULE_ADDONS` with `hidden = true`, but not in
`Suite.MODULE_ORDER`. The core opens it with `Suite:OpenSecret()`.

## Releases, app install and self-update

- A release is `releases/MilkSuite-<version>.zip` plus its CHANGELOG.md section, pushed to main.
  `discord-release.yml` posts the zip to Discord; `release.yml` makes the GitHub release `v<version>`
  with the zip and `SHA256SUMS.txt`, and that release's notes are the changelog section.
- The app (`SelfUpdate.cs`) reads `releases/latest` of this repo and only accepts
  `MilkSuite-<version>.zip` from `https://github.com/TheMilkManBb/MilkSuite/releases/download/`, whose
  SHA-256 matches `SHA256SUMS.txt`, whose app is exactly that version and newer than the running one.
  It then runs the new exe with `--install-now`.
- `Installer.cs`: one copy per user in `%LocalAppData%\Programs\MilkSuite Log`, desktop and Start menu
  shortcuts, uninstall entry under HKCU (`--uninstall`). Data stays in Documents\MilkSuite Logs.
- A copy for friends that must not take public updates: put `MilkSuite channel.txt` containing
  `private` next to MilkSuiteLog.exe in that zip. It never checks GitHub by itself.
- Test: `MilkSuiteLog.exe --apptest <empty folder>` (also run on Windows by build.yml; under mono here).

## The Games tab (the arcade in the app)

The app's **Games** tab runs the arcade's own Lua files, unchanged, so a fix to the addon is a
fix in the app. `app/ui/games/`:

- `wow.lua`: a small imitation of the WoW interface (frames, textures, text, anchors, keys,
  mouse, sounds), written in Lua. Each frame it returns one string listing what to draw.
- `sync.lua`: shares high scores with WoW. It reads an account's `SavedVariables\MilkSuite.lua`
  by running it in an empty sandbox, merges the scores and the Night of the Undead unlock,
  and replaces only the `MilkSuite_ArcadeDB = ...` lines. Before handing the file back it reads
  the result again and refuses if any other variable differs.
- `games.js`: the Lua 5.1 engine (`vendor/`, wasmoon-lua5.1, MIT) runs the files; WebGL draws.
  WoW's spell icons and sound numbers get stand-ins (they can't be used outside WoW).
- `vendor/` is built by `app/games-build` (`npm ci && npm run build`); the result is committed.

The app (`MainForm.Games.cs`) serves the arcade folder that came with it (else an installed
one) at `https://arcade.milksuite.ui/`, keeps its own copy of the scores in
`App data\Arcade.lua`, and writes WoW's files only while WoW is closed, only if they haven't
changed since the page read them, and after a data backup.

Tests: `app/test/test_arcade_runs.lua` (every game on the imitation) and
`app/test/test_score_sync.lua` run with the others. To see the tab in a browser, serve the
repository root and open `/app/ui/index.html#games` (the preview pretends to be the app).

### Playing together (co-op, since 2.5.0)

Murloc Massacre co-op runs only in the app; in WoW none of it runs (`team` stays nil).

- **The link** (`app/src/CoopNet.cs`): the host's app listens on TCP port 47815 (and asks the router
  to open it with UPnP); friends connect. Lines of UTF-8 text end in `\n`. A friend says
  `hello|<version>|<name>`, the host answers `welcome|<id>|<roster>` (`full` or `old|<v>` otherwise).
  The host is `h`, friends `1`-`3`. The app passes every other line to the page untouched.
  `MainForm.Coop.cs` joins it to the page (`coopHost`, `coopJoin`, `coopSend`, `coopLeave`; back:
  `coop`, `coopRoster`, `coopAddress`, `coopLine`, `coopGone`, `coopNote`). Check it with
  `MilkSuiteLog.exe --nettest`.
- **The page** (`app/ui/app.js`, the Play together panel): the host's Start sends `go|<roster>` and
  every page calls `Games.coop(...)` (`games.js`), which calls `G.Coop` and starts the game. Lines in
  go to `G.NetIn`, someone leaving to `G.NetGone`.
- **The game** (`Murloc.lua`, "Co-op" sections): the host's game runs everyone. The code was written
  for one hero `p`; `Be(m)` swaps a hero in, `Each(f)` runs `f` for each one. A friend's app moves its
  own hero at once and sends `in|angle|x|y|keys|force` 30 times a second, plus `act|...` for keys like
  R, 1-4 and F; the host sends `snap|{world}|{events}` 20 times a second (a small text form, `Pack`
  and `Unpack`, never `loadstring`). When the host's game moves a friend (a charge), it bumps their
  `force` number and their app snaps to the host's place. Anything odd in a message is ignored.
  The helpers sit in the table `C`, because the file is close to Lua's limit of 200 local names.
- **Tests:** `app/test/test_coop.lua` (two copies of the game wired together, in one Lua) runs with
  the others; `node app/test/coop_browser_test.js <repo>` plays two real pages in Chromium.

## The desktop app

`app/src`, .NET Framework 4.8 WinForms. Build with
`dotnet build -c Release -o ../build`. Command-line checks:

- `MilkSuiteLog.exe --updatetest <AddOns> <backup dir> <zip or folder>`: install an update
- `MilkSuiteLog.exe --datatest <...\SavedVariables> <backup dir> backup|list|restore <n>`
- `MilkSuiteLog.exe --selftest ...`: log collection

One version number covers the app and every addon. To ship a version:

1. Set it in every `.toc`, `Core.lua` (`Suite.VERSION`), `MainForm.cs` (`AppVersion`) and
   `MilkSuiteLog.csproj`, and add a `## <version>` part to `CHANGELOG.md`.
2. Build the app, then run `dev/package.ps1 -App build -Out out`. It makes the all-in-one
   `MilkSuite-<version>.zip` and stops if any version differs. GitHub does the same on every
   change (Actions > Build all-in-one zip).
3. Put that zip in `releases/`. Adding it to `main` posts it to Discord.

In the zip, everything is in one folder: `MilkSuiteLog.exe` with an `AddOns` folder beside it.
The app offers those addons on its first start (`Bundle.cs`).

The updater installs every folder in `## X-MilkSuite-Parts` and refuses a package missing one.
Data backups count records with the same rules as `Suite.DATA` (`DataBackup.Count`); keep
the two in step when adding a part.

## Shared recipes

The app's **Share recipes** opens the `recipes.yml` issue form with lines like
`R 990001 | Name | Alchemy | 150 | 1 | 6371x2, 990002x3`. `.github/workflows/recipes.yml` runs
`.github/scripts/merge-recipes.py` on the issue, which checks every field and rewrites
`addons/MilkSuite_Whatsit/Whatsit_Community.lua`, then opens a pull request to review. Try it
locally with `python3 -I .github/scripts/merge-recipes.py <file with R lines>` (and put the file back
with `git checkout` afterwards). The app side: `MilkSuiteLog.exe --recipetest <out dir> <MilkSuite.lua>...`.

## Consumables' built-in list

`addons/MilkSuite_Consumables/Data.lua` is made from WoW Forever's own tables on wago.tools (product
`wowf`). For a new game build, download `Item`, `ItemSparse`, `ItemXItemEffect`, `ItemEffect` and
`SpellEffect` as csv (`https://wago.tools/db2/<Table>/csv?build=<build>`) into one folder, then:

    python3 -I dev/consumables/make_data.py <csv folder> <build> addons/MilkSuite_Consumables/Data.lua
    lua5.1 dev/consumables/test_data.lua addons/MilkSuite_Consumables

## MilkTable's pictures and screen previews

- `python3 dev/art/milktable_art.py` draws MilkTable's pictures (all original) into
  `extras/MilkTable/Art` as .tga files WoW can load. Add a second folder argument to also get .png copies.
- `dev/preview/` paints a rough screenshot of MilkTable's window without WoW: `record.lua` notes where
  everything sits while the fake WoW runs the addon, `milktable_scenes.lua` sets up each screen, and
  `preview.py` paints them:

      lua5.1 dev/preview/milktable_scenes.lua extras/MilkTable dev/harness OUT
      python3 dev/preview/preview.py OUT/cards.jsonl cards.png ART_PNG_DIR 240,50,1040,670

  Blizzard's own pictures (portraits, icons) show as plain stand-ins, and text widths are guesses.
