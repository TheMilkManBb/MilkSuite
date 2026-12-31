# Stream Dock: animated buttons and an XP-to-level button

## Intent
The user wants the N4's MilkSuite buttons to feel alive: always in color, with a gentle idle motion, and a
short animation when something happens. Their example: the mail button opens and a letter pops out and goes
back in when there's mail. Also a new button: XP until level, with how long that will take.

## Agreed (with the user)
- Buttons stay in full color. Mail is never grey.
- Event animations: mail (envelope opens, letter pops out and back in, again every 15 s while mail stays),
  gold (coin flip and "+12s" floating up when gold goes up), bags (shake every few seconds at 5 free or
  fewer), durability (number pulses red under 25%), XP (bar fills and "Level up!" flashes on a ding),
  every other button a quick flash when pressed. About 1.5 s each, then back to the figures.
- Idle animation as well ("I like the idle animation as well").
- New XP to level button: Level, XP left, and about how long at this session's XP per hour.

## Approaches
1. Plugin draws everything as SVG frames. Simple, but the icon buttons use real WoW icons the app draws as
   PNG, and SVG with embedded pictures may not show in VSD Craft.
2. App draws every frame as PNG. Works for everything but heavy: idle frames for every card, constantly.
3. **Chosen (my call):** the plugin animates its own vector cards (gold, XP, XP to level, bags, durability,
   latency, online, and a drawn envelope for mail); the app draws a few extra PNG frames for the icon
   buttons (a glint sweeping across, and a pressed frame), which the plugin plays.

## Builder's calls (mine)
- Idle motion is a brief motion every ~8 s per button (a shine sweeping across, the envelope bobbing),
  staggered so buttons don't move together, not a constant loop: keeps the N4 and VSD Craft light.
- Frames at about 8 per second; nothing is sent between animations.
- Hearthstone on cooldown and "WoW not seen" stay dimmed: that's information, not decoration.
- The mail button becomes a drawn envelope (MilkSuite's own art) instead of the WoW letter icon, so it can open.
- XP to level shows "≈ 1h 25m" after two minutes of play (like the per-hour figures); before that, "earning...".
- Our own drawings only; WoW icons stay fetched at runtime by the app.
