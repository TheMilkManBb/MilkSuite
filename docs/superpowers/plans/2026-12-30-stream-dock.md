# Stream Dock (N4) part — build plan

Spec: docs/superpowers/specs/2026-12-30-stream-dock-design.md. Executed inline, test-first.

1. **Game part** `addons/MilkSuite_Dock` (Strip, Info, Keys, Draw, Suite) + core registration and data
   rules. Test: `dev/harness/test_dockpart.lua` (records, session across level-up, keys never set in
   combat, place beside Mini Screen, pacing).
2. **App: reading** `MiniStrip.Decode(px, w, h, sync)`; `DockState.Apply(records)`; the reader looks for
   both strips (corner box 260x48); minimap copied only while the mini screen window is on; page
   requests from the dock removed. Test: `--docktest` (records from a fixture the Lua test writes).
3. **App: link** dock.json with every figure, `key <n> <id>` requests, Ctrl+Shift+Alt+F<n> pressed only
   when WoW is in front, icon buttons drawn as PNGs into dock-img/ (icons fetched from Wowhead's icon
   images and cached). Tests in `--docktest`.
4. **Plugin** new actions (Gold, XP, Bags, Mail, Durability, Latency/FPS, Online, Hearthstone, Character,
   Interact, World map, Open bags, Screenshot); Mini screen page action and page presses removed.
   Test: `streamdock/test/plugin.test.js`.
5. **App page** "Stream Dock" in the nav (switch, install, status); its section leaves the Mini screen page.
   Test: `dev/ui-tests/dock-settings.test.js`.
6. **Release prep** version 2.5.9, changelog, guides, test zip; no push until the player says go.
