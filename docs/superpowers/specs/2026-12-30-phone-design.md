# MilkSuite Phone — design

**Intent.** See the mini screen (bags with icons, gold and the gold graph, minimap) on a phone at home, live while
playing, without a second monitor. The player asked for it as its own program and its own zip, not added to the
MilkSuite zip.

**Goals.** A phone page with Bags / Gold / Minimap tabs that switch on the phone only; scan a QR code to open it;
add-to-home-screen works across restarts. **Non-goals.** Use away from home; a phone app from a store; changing
anything in the game. **Anti-goals.** Anyone else on the Wi-Fi seeing it; data leaving the house; touching the
MilkSuite zip, release or Discord posts.

**Approaches.** (1) A small program on the PC serves the page on the home Wi-Fi — picked. (2) A store phone app —
weeks more for the same screens. (3) The phone reads a shared folder — clunky, not live.

**Decided.**
- `MilkSuite Phone.exe`, one program in `MilkSuite-Phone-<version>.zip`; source in `phone/` in the repo; never in the
  MilkSuite zip, `releases/`, the release workflow or Discord unless the player says so.
- It reads the Mini Screen part's strip (`/milk screen` must be on), sharing the app's reader code (MiniStrip,
  MiniScreen, MiniGold, IconCache, LuaReader) by linking the same source files.
- Gold history from MilkSuite.lua in the SavedVariables next to the running WoW (found from WoW's own program path).
- Built-in web server on the private network (TcpListener, port 47853, next free if taken), GET only, fixed paths.
  Data needs a private code (random, saved so bookmarks keep working; "New code" makes old links stop working),
  carried in the QR link and kept in a cookie.
- The phone page reuses the mini screen's mini.js / mini.css unchanged, with a tab bar; it polls state twice a
  second, gold every 30 s, the minimap picture once a second while that tab is open (the minimap is copied only then).
- A small PC window: QR code (own encoder, byte mode, level M, versions 1–10), the link, Live / WoW not seen, New code.

**Left to the builder.** Layout details of the phone tab bar and PC window; QR encoder internals.
