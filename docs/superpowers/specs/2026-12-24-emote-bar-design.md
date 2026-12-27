# Emote bar: emotes one click away

## Intent
Players who like to emote (and friends new to slash commands) get a small button that opens
their favourite emotes with a picture for each, as a bar or as a wheel, instead of typing
`/wave`, `/dance` and so on.

## Goals
- A small button (one emote picture) the player can drag anywhere; its spot is kept.
- **Bar style:** click the button and a box opens with the chosen emotes as picture + name,
  in rows. Click one to do it; the box closes.
- **Wheel style:** press and hold the mouse button on the small button; the wheel opens
  around it with the chosen emotes in a circle. While holding, moving the mouse toward an
  emote lights it up; letting go does that emote and closes the wheel. Letting go in the
  middle closes it without doing anything.
- Emotes aim at your target when you have one, the same as typing them ("You wave at Grukk").
- **Edit** (from the bar, and on the part's tab): the full list of the game's emotes with a
  search box; tick or untick emotes for your bar; drag to reorder; how many per row; bar or
  wheel style.
- Pictures: simple, still, black-and-white original pixel art (no plain round faces). About 30 popular emotes get their own picture;
  every other emote gets a speech bubble with its first letter.

## Non-goals
- Animated pictures (asked for simple, still pictures).
- A hold-a-key wheel (the wheel opens from the button only).
- Custom emote text or macros.

## Anti-goals
- Any art not drawn by us, or anything copied from another game's emote wheel.
- Doing an emote the player didn't mean to: letting go in the middle must never emote.
- Emote changes lost between sessions.

## Constraints
- WoW Forever client (Interface 16001, Lua 5.1). Emotes are done with `DoEmote(token)`;
  the game's emote list comes from its numbered emote globals (each emote's token and slash
  command), so the list matches the client and its language.
- A new MilkSuite part (`MilkSuite_Emotes`) under the suite's saved-data rules (core TOC,
  `Suite.DATA`, `saved-variables-history.txt`, `X-MilkSuite-Parts`, the app's
  `DataBackup.Count`); can be unticked on the Parts page; All addons tab entry.
- The art is shown for critique before it goes in.

## Approaches considered
- **Bar and wheel as two looks of the same list** (chosen): one saved list of emotes, two
  ways to show it, switched in Edit.
- Separate bar and wheel lists: more to set up, no request for it.
- Wheel on a held key: offered; the user chose press-and-hold on the button.

## Drawn emotes (first 30, for the art pass)
Wave, Dance, Bow, Laugh, Cheer, Applaud, Thank, Hello, Bye, Salute, Kiss, Hug, Cry, Point,
Flex, Roar, Sleep, Kneel, Beg, Chicken, Train, Rude, No, Yes, Shrug, Ponder, Flirt,
Victory, Shy, Angry. The bar starts with: Wave, Dance, Bow, Laugh, Cheer, Thank, Salute, Hug.

## How it works (decided)
- One list of chosen emotes, in order, saved per account (all characters share it).
- The wheel holds up to 12 emotes so each slice stays easy to hit; with more chosen, it uses
  the first 12 and Edit says so.
- The wheel watches the mouse while the button is held; the slice under the mouse direction
  lights up once the mouse is a little way from the middle (the "dead zone").
- Pictures are 32x32 pixel art in one picture sheet, drawn with the existing art tools.

## Left to the builder
- Button size, bar row height, wheel radius and dead-zone size.
- The speech-bubble picture's letter style.
- Behaviour when an emote token is missing on this client (skip it in the list).
