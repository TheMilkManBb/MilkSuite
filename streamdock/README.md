# MilkSuite for the Stream Dock (VSDinside / MiraBox N4)

A VSD Craft / Stream Dock plugin with three actions, each for a key or a knob:

| Action | Shows | Press / turn |
|--------|-------|--------------|
| Gold | Gold now and today's change | Mini screen shows Gold |
| Free bag slots | Free slots of total (red at 5 or fewer) | Mini screen shows Bags |
| Mini screen page | Bags, Gold or Minimap | Key: next page. Knob: turn to pick, press for next |

It reads `%LocalAppData%\MilkSuite Log\dock.json`, which the MilkSuite Log app writes once a second
while **Share with the Stream Dock** is on (gold, today's change, free and total slots, page, live),
and asks for a page by writing `dock-request.txt` (`<page> <id>`) beside it. It never touches WoW;
nothing about what's in the bags is shared.

## Install, remove, go back

- Install: the app's **Mini screen** page, **Install the plugin in VSD Craft**; then close and reopen VSD Craft.
  By hand: unzip `com.milksuite.streamdock.milksuite.sdPlugin` (it's a ZIP) into
  `%APPDATA%\HotSpot\StreamDock\plugins` so that folder holds `com.milksuite.streamdock.milksuite.sdPlugin\manifest.json`.
- Remove: delete the plugin in VSD Craft, or close VSD Craft and delete that folder.
- Go back to an older version: install the plugin from that version's MilkSuite zip the same way.

## Build and test

```
cd streamdock
npm install
npm test          # the plugin against a stand-in for VSD Craft
npm run build     # release/com.milksuite.streamdock.milksuite.sdPlugin (one bundled plugin/index.js)
```

Build it before the app (`app/src`), which carries the installer inside. Made with the protocol of
MiraBox's MIT-licensed StreamDock plugin SDK (SDKVersion 3, Node 20); no SDK code is copied.
