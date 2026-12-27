# Games tab in the desktop app: Murloc Massacre first

## Why
Players want to play the arcade's Murloc Massacre outside WoW, in the MilkSuite Log app,
with one high score list shared between the app and the addon. Later steps add the
MilkTable games and online play (step 2: one player hosts from their own computer;
Cloudflare only if hosting yourself proves unworkable), then Murloc co-op (step 3).

## Goals
- A Games tab in the app with Murloc Massacre: all classes, levels, bosses and
  Night of the Undead, the same art and the game's own music.
- One high score list (top 5 for the campaign, top 5 for Night of the Undead) and the
  Night of the Undead unlock, shared both ways:
  - the app reads the addon's saved data when it starts and when WoW closes;
  - app scores are saved at once in the app's own data;
  - when WoW is not running, the app writes merged scores into the addon's saved data, so
    they show at the next WoW login;
  - while WoW runs, the app waits (WoW overwrites the file at logout);
  - several WoW accounts on one computer: one combined list, written to each.
- The app's score name: the last character played; changeable in the Games tab.

## Non-goals
Online play, MilkTable games, co-op (steps 2 and 3).

## Anti-goals
- Never damage or lose any other part's saved data in the shared MilkSuite.lua file.
- No WoW sounds or other third-party sounds: WoW-only sounds get our own replacements.

## Approaches
1. Rewrite the game in JavaScript for the app. Two copies of a 2,600-line game to keep
   in step; every rule re-typed by hand.
2. **Chosen:** run the addon's own Lua files in the app inside a real Lua 5.1 engine
   (wasmoon-lua5.1, MIT, about 200 KB), with a small imitation of the WoW features the
   arcade uses (frames, textures, text, keys, mouse, sounds, timers), drawn on a canvas.
   One copy of the game; addon fixes reach the app. Other arcade games may come along.
3. A separate Unity build: pinned for later as its own project.

## How
- `app/ui/games/`: the Lua engine, `wow.lua` (the imitation, written in Lua so it is tested
  with the existing Lua test tools), `games.js` (canvas drawing, keys, mouse, sound),
  the arcade's Lua files copied in at build time, art converted from .tga to .png.
- Score sharing lives in Lua (`sync.lua`): read a SavedVariables file by running it in an
  empty sandbox, merge, then replace only the `MilkSuite_ArcadeDB = ...` block and check
  by re-reading that every other variable is unchanged before anything is written.
  The C# side finds the files, backs them up (existing data backups), checks WoW is not
  running, and writes.
