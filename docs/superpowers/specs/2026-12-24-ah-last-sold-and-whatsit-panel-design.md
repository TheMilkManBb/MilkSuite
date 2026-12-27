# GoldTrail "Last sold on AH" and Whatsit4 recipe panel: icons and resizing

## Why
Players want to see at a glance what they last got for an item on the Auction House, and
the Whatsit4 recipe panel should be quicker to read (item pictures) and sized by hand
without opening Settings.

## GoldTrail: last Auction House sale on item tooltips
- On any item tooltip, if one of your characters has sold that item on the AH, add one line:
  `Last sold on AH: Dec 21 · 4g 20s each (Altname)`. Nothing is added for items never sold there.
- Price is per item, after the AH cut (money taken from the "Auction successful" mail / count).
- Date is the sale day: the mail's days left (AH mail lasts 30 days) gives it, so mail taken
  days later still dates right. Sales recorded before this version use the day the mail was taken.
- Uses the history GoldTrail already keeps (works at once for past sales), from all characters.
- Settings (Options): **Show last Auction House sale on tooltips** (on), and under it
  **...with the date** (on) and **...with which character sold it** (on, shown only when it
  wasn't the character you're on). The two sub-options let players choose detail or less clutter.
- Matching is by item name (the mail only gives the name).

## Whatsit4: recipe panel
- Each recipe row shows the made item's icon at its left (e.g. hovering Fire Oil lists
  Elixir of Fire Power with its picture).
- The corner grip resizes the panel (width and height) instead of zooming it. Taller shows
  more rows; wider gives the names more room. Size is saved.
- A−/A+ buttons at the top change text size (the old zoom, same saved value), so Settings
  are never needed.

## Approaches considered
- GoldTrail: read the AH's own sale history (not available in this client) vs. use GoldTrail's
  saved mail sales (chosen: already recorded, works for past sales).
- Whatsit resizing: keep the zoom grip (text grows, no more rows) vs. a real size grip plus
  text-size buttons (chosen: what was asked).

## Left to the builder
Row height, icon size and size limits; exact wording of the settings.
