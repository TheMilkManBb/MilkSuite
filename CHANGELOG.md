# Changelog

From 2.0.0 the addons and the MilkSuite Log app share one version number and come in one zip.
Before that, each version lists the app version it shipped alongside.
Versions before 1.4.0 were not kept.

## 2.5.19

**Test build (unstable).** 3.0 will be the next stable release.

- **Fixed: MilkTable boards froze after the first draw.** The game won't crop a picture that has a
  round mask, and redrawing a player's portrait did just that, so the error stopped the board
  from drawing anything else. Moves were being made (yours and the computer's) but the board never
  showed them. MilkTable 0.2.6 takes the mask off before cropping.

## 2.5.18

**Test build (unstable).** 3.0 will be the next stable release.

- **Price Check: the crafting box fits.** It now takes the width of the panel it sits in, so the
  money on the right is no longer cut off, and its text is a size smaller.
- **MilkTable 0.2.5: names on games with no realm name.** Your game gives no realm name and signs
  messages "Name Something", so MilkTable didn't know your own party invite was yours (it invited
  you to your own table) and whispered to names ending in "-". It now knows you either way, and
  never adds a dangling "-".
- **MilkTable: more in `/table debug`.** Every move (yours and the computer's), errors while drawing
  the board (with where they happened), and whether the board's animation timer is running.

## 2.5.17

**Test build (unstable).** 3.0 will be the next stable release.

- **Price Check: profit in the recipe list.** Each recipe in the profession window's list shows its
  profit on the right: a coin, then the amount, green for a profit and red with a minus for a loss.
- **Price Check: a cleaner crafting box.** Words on the left, money on the right, more room between
  the lines and bigger text, a line above the totals, and the profit or loss in large letters. The
  profit under the crafted item's name instead of up in the corner. A reagent the game hasn't
  loaded yet says so, then shows its name when it arrives (instead of "item 7067").
- **MilkTable 0.2.4: troubleshooting.** `/table debug` opens a box with what MilkTable sent and
  heard (and whether the game accepted each message), any errors it caught, and how the table looks,
  ready to copy and send. A message the game refuses is said straight away. Errors no longer stop
  the table silently: a computer that can't move says so and tries again.
- **MilkTable: no more "still in a game".** Only a game being played makes you busy now. A table
  that hadn't started (or one you joined and walked away from) no longer turns invites away.

## 2.5.16

**Test build (unstable).** 3.0 will be the next stable release.

- **MilkSuite Log notices new versions sooner.** It used to look for an update only once, half a
  minute after starting, and then not again for 20 hours, so if it sat in the tray a new release
  could go unnoticed for a day or more. It now looks again every 3 hours while it runs, and tells
  you (a tray notice if the window is hidden).

## 2.5.15

**Test build (unstable).** 3.0 will be the next stable release.

- **Price Check: is it worth crafting?** In the profession window (the newer Professions window or
  the older one), the profit or loss shows next to the crafted item, and a box under it shows the
  working-out: each reagent at its AH price, the reagents' total, what the item sells for, and the
  profit. Two boxes choose the sale price: **AH cheapest** (less the auction house's 5% cut) or
  **Vendor price**. A reagent with no AH price yet is said, and no profit is claimed. `/prices craft`
  reports what it found in the profession window.
- **Price Check: stacks.** Hovering a stack shows the price for one, then the whole stack's value,
  and the vendor price each and for the stack.
- **GoldTrail: auction house spending no longer counts as Mail.** The mailbox often stands by the
  auction house, and money spent there while the mail was open (or had just closed) was put down
  as a mail loss. Money going out while the auction house is open now counts as auction house;
  mail keeps postage, COD payments and money taken from letters. Earlier records stay as they were.
- **Fixed: a blank auction house page after the Consumables or Price Check tab.** Going from our
  tab back to the page you were on before (Buy, say), the game thought it was already there and
  did nothing, so the page stayed empty. MilkSuite now puts that page back itself.
- **Fail-safe:** if the auction house window stays blank for 3 seconds anyway (a row click that
  never opens its item, or the game hanging up), it goes back to the MilkSuite tab you used last
  and says so.
- **Price Check: fewer silly prices, a longer tooltip, and settings.** A full scan now leaves out
  listings priced far above the going price (5 times by default) when working out the average and
  the highest, and the tooltip says how many it left out. The tooltip can show the cheapest, the
  average, the highest, how many were up and when, and (switched off unless you want it) a rough
  guess of how many sell a day from what went between your scans. Each line has its own box on the
  Price Check page, along with the **Main price** (Usual, Cheapest or Average: the one the tooltip
  leads with and the vendor-or-auction hint goes by) and the silly-price limit (3, 5 or 10 times).

## 2.5.13

**Test build (unstable).** 3.0 will be the next stable release.

- **New part: Price Check** (`/prices`). At the auction house, open its **Price Check** tab at the
  bottom. **Full scan** reads every listing at every price in seconds (the game allows it about
  every 15 minutes): the usual price comes from the cheaper listings, not just the single cheapest.
  **Cheapest prices** goes page by page for the cheapest of each item, any time. A progress bar
  counts through the listings, and the tab shows how many listings and different items the auction
  house had. Then every item's tooltip shows the usual price (with gold, silver and copper coins),
  the cheapest when lower, how many were up, the vendor price and **Auction it** or **Vendor it**.
  No login, no desktop program, nothing sent anywhere. Consumables uses its prices too.
- **Consumables tab fixed on the newer auction house.** It never appeared: Consumables asked the game
  for an event only the old auction house has, the newer one refuses it, and that stopped Consumables
  hearing the auction house open at all. Each event is now asked for on its own.
- **Consumables: clicking a row goes to that item on Buy** (opening it directly where the game
  allows, otherwise searching for its name).
- A part the game hasn't found yet (installed while WoW was running) answers its command with a
  reminder to quit WoW and start it again: a /reload doesn't find new addons.
- `/consumables ah` at the auction house reports where MilkSuite's tabs and the window are, the last
  row click and any errors, to send when something doesn't show.

- **Stream Dock game keys:** the app now reads the key bindings from every WoW account's saved file and uses
  the newest, and its Stream Dock page says exactly what's missing when it has none.
- **Consumables tab on the newer auction house** (Buy, Sell, Auctions): it now has its own tab after the game's
  and other addons' tabs (TSM and the like), with **Check prices** using the newer auction house's search, and
  clicking a row searches for it on Buy. 2.5.9 only had the tab for the older auction house.
- **Consumables list:** the buttons fit their words (Ranged AP, Spell dmg, Enhance, Bandage no longer overlap),
  and rows fill in what an item gives as soon as the game has loaded it.
- **Stream Dock: animated buttons.** Every button now moves a little every few seconds (a shine sweeping
  across, the envelope bobbing), staggered so they don't all go at once, and plays a short animation when
  something happens: new mail opens the envelope and a letter pops out and back in (again every 15 s while
  the mail waits), gold going up floats the amount up, bags shake at 5 free slots or fewer, durability under
  25% pulses red, a ding flashes "Level up!", and an icon button flashes when you press it. The mail button
  is a drawn envelope now and always in colour.
- **Stream Dock: XP to level** button: your level, the XP left, and about how long it'll take at this
  session's XP per hour (after two minutes of play).
- **Stream Dock: MilkSuite parts.** MilkSuite's pages are now a group of their own in VSD Craft,
  **MilkSuite parts**, with one button per part (GoldTrail, Journey, Finder, Consumables...) and nothing to
  set, apart from the in-game buttons (gold, XP per hour and the rest). Install the plugin from the app again
  to get it; the old MilkSuite page button is gone.
- **Stream Dock: page buttons work.** Newer WoW clients pass a bound key to a button as a press down, which
  the page buttons ignored, so pressing one did nothing. The app also sends F13-F24 with their keyboard codes.
- **Stream Dock game keys: more icons.** Pet bar and stance bar keys now show their ability's name and icon,
  and macros (a /sit macro with a campfire icon, say) show the icon you gave them: WoW gives these icons as a
  number, and the app now turns that number into the picture, using a list of the game's icons built in.
- **Consumables tab:** found and placed however the auction house keeps its tabs (with TSM and others' tabs
  too), with a look the game really has, so it shows up instead of being an invisible button.
- **`/streamdock binds`** saves your key bindings straight away and says how many it found; then /reload so
  the app can read them. They're also saved a few seconds after you log in and whenever a binding changes,
  not only at logout.

## 2.5.9

**Test build (unstable).** Releases before 3.0 are test builds while everything gets ironed out; 3.0 will be
the next stable release.

- **New part: Consumables (`/consumables`).** Every food, elixir, flask, potion, scroll, bandage and weapon or
  armor enhancement in the game, from the game's own data. Pick a stat (Strength, Agility, Stamina, Intellect,
  Spirit, attack power, spell damage, healing, mana every 5 sec, crit, resistances) or a kind, or type part of
  a name. **Best for me** picks the stats for your class and the talent tree with the most points. **Usable
  only** hides what your level or class can't use yet. Sort by the stat, price, level or name. What each one
  gives comes from its own tooltip in the game.
- **Consumables at the auction house:** a **Consumables** tab after Browse, Bids and Auctions shows the same
  list. **Check prices** looks up the items on screen one at a time, only as fast as the game allows, and
  remembers the lowest buyout for one and when it was seen, so prices show away from the auction house too.
  Click a row to search for it on Browse. It never buys, bids or posts, and never scans the whole auction
  house. A Stream Dock **MilkSuite page** button can open it (Shift+F17).
- **New part: Stream Dock (`/milk dock`).** The Stream Dock (VSDinside / MiraBox N4) now has its own part in
  the game and its own page in the MilkSuite Log app, apart from the mini screen. It no longer needs Mini
  Screen on, and the app copies the minimap only while the mini screen window is showing.
- **Info buttons:** Gold (now, today's change, gold per hour this session), XP (to level up, XP per hour,
  rested XP; "Max level" at the top), Free bag slots, Mail (lights up with new mail), Durability (your most
  worn item), Latency and FPS, Friends and guild online. Per-hour figures start after two minutes of play and
  carry over a /reload.
- **Key buttons with the real game icons:** Hearthstone (with its cooldown and where it's set), Character
  info, Interact, World map, Open all bags, Screenshot. The part binds them to Ctrl+Shift+F1 to F6 while
  it's on (never in combat); the app presses them only while WoW is the window in front.
- **Your own keybinds:** click a key button in VSD Craft and press your WoW key in its **Key in WoW** box (or
  type it the way WoW's Key Bindings show it). Leave it empty to use MilkSuite's own key.
- **Game key button:** presses any key you've bound in WoW, with a name and a game icon you pick (a short list,
  or any icon by its Wowhead name).
- **MilkSuite page button:** opens any MilkSuite part's page in WoW (GoldTrail, Journey, Finder, MilkTable
  and the rest), with that part's own icon; press it again to close the page. Pick the part in its settings.
  The part binds spare keys for these, Ctrl+Shift+F13 to F24 and Shift+F13 to F16, keys no keyboard has.
- **Game key fills itself in:** pick a key that's bound in WoW and the button takes the name and icon of what's
  on it (a spell, mount, item, macro or game action). Your bindings are kept when you log out or /reload, so do
  that once after changing them. A name or icon you set yourself is never replaced.
- **Friends and guild online** now count for real: the game reports 0 until something asks the server for the
  lists, so the part asks every half minute. Battle.net friends online count too.
- **Game key fill-in now finds more keys:** keys bound through bar addons (Bartender, ElvUI, Dominos and
  the like) and keys set to a spell, item or macro by name. A button set before your bindings reached the
  plugin fills in as soon as they do. The app's Stream Dock page says how many bindings it read from WoW.
- **Mini screen in a window:** on the app's Mini screen page, choose to fill the monitor or show it in a
  window you can move and size. The window opens where you left it.
- **One bag at a time:** show all bags together, or one bag at a time, big, with dots saying which. Click it
  for the next bag, or let it change by itself every 5, 10 or 30 seconds.
- **Reagent bag** shows on the mini screen, in games that have one.
- **More detailed gold graph:** gold amounts up the side, days or hours along the bottom, the high and low
  marked, gold per hour today, and the change over 24 hours, 3 days or 7 days (click to pick). The line now
  steps, the way your gold really changes.
- **Quest Journal, keep only so many tracked:** one button picks 5, 10 or Max (as many as the game allows).
  New tick box **Never untrack completed**: quests ready to hand in stay tracked and don't count toward your
  number. New **Put back** button: tracks again the quests that were let go of to keep your number.
- Alt+F4, the Windows key and Windows' own shortcuts are refused everywhere, so no button can close WoW.
- **Removed:** the Mini screen page button on the Stream Dock, and page picks from it. Reinstall the plugin
  from the app's Stream Dock page, then put the new buttons on your keys.
- Nothing about combat, your target or what's in your bags is sent.

## 2.5.8.2

- **Mini screen and Stream Dock: finds WoW Forever's window.** 2.5.8.1 only knew one name for WoW's game
  window, so some clients showed "WoW not seen" even with the dots on. It now knows the others too, still
  without mistaking WowUp or a launcher for the game.
- **Says what's wrong.** The app's Mini screen page and the Stream Dock buttons now say whether the app can't
  find WoW at all, or found it but not the dots (then: tick Send to the mini screen in /milk screen, use
  Windowed or Windowed (Fullscreen), keep that corner uncovered).

## 2.5.8.1

- **New: MilkSuite on the Stream Dock (VSDinside / MiraBox N4).** A plugin for VSD Craft with three buttons
  you can put on a key or a knob:
  - **Gold:** your gold now and today's change (green up, red down). Press it to show Gold on the mini screen.
  - **Free bag slots:** how many are free, of how many; it turns red at 5 or fewer. Press it to show Bags.
  - **Mini screen page:** on a key, press for the next page; on a knob, turn to pick Bags, Gold or Minimap and
    press for the next.
  - Set up: in the MilkSuite Log app's **Mini screen** page, click **Install the plugin in VSD Craft**, then close
    and reopen VSD Craft and drag the MilkSuite buttons onto your keys or knobs. Mini Screen must be on in WoW
    (/milk screen); the small monitor doesn't have to be.
  - The buttons say **WoW not seen** or **Open MilkSuite Log** when there's nothing to show. Only gold, free
    slots and the page are shared with the plugin, never what's in your bags.

## 2.5.8

- **New part: Mini Screen.** Puts your bags, gold or minimap on a small second monitor, live while you play.
  - **Bags** look like your bags open in the game: each bag in its own panel, every item in its real slot with
    its picture, stack size and quality colour. They update within about a second when you loot, sell or move
    something, with your bags open or closed.
  - **Gold** shows your gold now, today's change and the GoldTrail graph for the last 7 days.
  - **Minimap** is a live copy of your minimap.
  - Switch pages in the game with the small page button, or /miniscreen bags, /miniscreen gold, /miniscreen map.
  - How it works: the part paints a small strip of coloured dots in a corner of the game (top left unless
    you choose another), and the MilkSuite Log app reads it. It only carries your bags, gold and the chosen page,
    never anything about combat, and the app never touches the game.
  - To set it up: turn on Mini Screen in /milk screen, then open the app's new **Mini screen** page, switch it
    on and pick the monitor. WoW has to be in a window or **Windowed (Fullscreen)**, not Fullscreen.
  - The strip is off until you turn it on.

## 2.5.7

- **App: installing waits for a busy file.** If an older copy was still closing, or Windows Security was
  still checking the app, installing failed straight away with "being used by another process". It now
  waits up to 20 seconds, asks you to close a running copy it can't look inside, and says what to try.

## 2.5.6

- **Quest Journal: "Completed on top" now catches every finished quest.** The game doesn't mark quests
  like "Speak with Mura Runetotem" (nothing to collect or kill) as complete, so they stayed at the
  bottom. A quest now counts as ready when every objective is done or there is nothing to do but hand
  it in; the book shows those as "Ready to hand in!" too. A failed quest never counts.
- **Quest Journal: the menu on the book button beside the tracker is readable.** Its dark border was
  drawn over the parchment, leaving dark text on dark brown.

## 2.5.5

- **Quest Journal: completed quests on top.** A new option puts quests that are ready to hand in at
  the top of your on-screen quest tracker, and moves each one up as soon as you finish it. Turn it on
  in the journal's Options page, in MilkSuite's settings, or from the book button beside the tracker
  ("Completed on top"). It works with "Sort the quest tracker to match" on (finished quests first, then
  the journal's order) or off (your own order, with finished quests lifted to the top). Off by default.
- **MilkTable 0.2.3: a stuck lobby.** If drawing one seat's nameplate failed, the whole window stopped
  updating: the computer you added didn't appear, the difficulty buttons did nothing, and + Computer said
  the table was full. Each nameplate is now drawn on its own, so the rest of the window keeps working,
  and the error is shown once in chat so it can be fixed.

## 2.5.4

- **FrameTune learns your busy places.** With auto tuning on, FrameTune logs each place you visit:
  how long you stayed, your frame rate, and how low auto had to take each setting. After 3 visits to
  a place where auto had to step in at least half the time, it works out a **one-shot**: those
  settings at the level they usually needed. Next time, if your FPS dips a few seconds after you
  arrive, the whole one-shot goes on at once instead of one step every few seconds. When you leave,
  those settings go back. Your floors and unticked settings on the Auto tab still apply.
  See them on the new **Places** tab (turn any one-shot off, forget a place, or save what auto has
  lowered right now), or type **/ft places**.
- **FrameTune leaves you alone while WoW is in the background.** When you switch to another window,
  WoW drops to its background frame limit (often 30). FrameTune now spots FPS sitting right at that
  limit, with evenly paced frames, and changes nothing until you're back: no auto tuning, no
  one-shots, and those seconds stay out of the FPS numbers and the busy-place logs. If your FPS
  really sits at that number while you play (vsync can do this), untick **Pause while WoW is in the
  background** on the Auto tab.
- **Quest Journal: one history per character.** Characters with the same name each get their own
  book now, told apart by the game's own character ID. An old shared book stays with whichever of
  them logs in first.
- **App: Play together only reaches outside when you ask.** Hosting a co-op game no longer opens
  your router or looks up your internet address by itself: click "Let friends elsewhere join" when
  you want friends outside your house to connect. Friends in the same house can join straight away.
- **App: removing it no longer runs a hidden command.** Uninstalling used a hidden command window to
  delete the app's folder after it closed, a pattern antivirus programs distrust. It now moves
  itself to the temp folder and deletes the folder directly.
- **MilkTable 0.2.2: Invite my group.** The game can write your realm name more than one way, so
  MilkTable didn't recognise its own invite coming back to you and showed you an invite to your
  own table, and a friend who joined might not have found their own seat. Names are now compared
  however the realm is written. Invite my group now asks each person in your group by name and
  tells you who it asked (they need MilkTable too).
- **MilkTable: adding computers.** Removing a player no longer muddles which seats are
  computers, two computers can't get the same name, and when a computer can't sit down the window
  says why (the table is full, you're not the host, or the game has started).

## 2.5.3

- **Quest Journal no longer untracks your quests on its own.** Before, tracking a quest or changing
  the sort let go of quests until only 5 were left. Now nothing is untracked unless you turn on
  **Keep only N tracked** in the journal's Options (or MilkSuite's Quest Journal page) and pick how
  many to keep, 1 to 25.
- **Clicking a quest just shows it.** To track it, click **Track this quest** under the right-hand
  page. (Want the old way? Tick "Clicking a quest tracks it" in Options.)
- **A button beside your on-screen quest list:** a small book to the left of it. Left-click it to pick
  how to sort the list (level, zone, XP or gold; pick the same one again to flip it). Right-click it to
  open Quest Journal. You can hide it in Options.

## 2.5.2

- **Finder starts with its list already filled in:** about 25,000 item names, shared from a
  player's own list. They're added once, to the names you don't have yet. Anything Finder has already
  found for you is kept, and Finder still checks the rest in game as before.
- **Whatsit4 uses Finder's names too.** An item the game hasn't loaded yet shows its real name instead
  of "item 12345", and Whatsit4 can work out what more recipe items make.
- **App: Save my Finder list.** A new button next to "Share Whatsit4 recipes" saves the item names
  Finder has found to a small text file. It holds only item numbers, kinds and names, nothing else
  from your saved data. Send it in to have it added to the starter list for everyone.

## 2.5.1

- **GoldTrail: characters with the same name no longer share one history.** Before, two of your
  characters with the same name on the same realm were counted as one. Now each character gets its own
  history (GoldTrail goes by the game's own id for the character). Existing history stays with the
  first one of that name to log in, and the others start fresh from then on.
- **GoldTrail: "All characters".** The top of the character list (and the character menu) has an
  **All characters** choice. It adds everyone's gold together, along with what came in and went out,
  the graph and your notes. A note you add while viewing everyone goes on the character you're playing.
- **GoldTrail: sort the character list** by most gold, name, class, level or last played (click the
  **Sort** button above the list). Each character also shows its level and class, so two characters
  with the same name are easy to tell apart.
- **App: remove the old separate addons.** After an update, if the old separate versions (GoldTrail,
  MemeBoard, MilkArcade, OneBagSort, MilkJournal, MilkEmotes and the rest) are still in your AddOns
  folder next to MilkSuite, the app offers to remove them. **No** keeps them. You can also do it any
  time with **Remove old separate addons...** on the Updates page. They're moved to the app's backups
  folder rather than deleted, and their saved settings aren't touched. Only addons whose MilkSuite
  part is installed are offered.

## 2.5.0

- **Play Murloc Massacre together (co-op), in the app.** On the Games page click **Play together**.
  One player clicks **Host a game** and tells the others the address it shows; they type it and click
  **Join**. Up to 4 players. When everyone's in, the host clicks **Start**, each of you picks a class,
  and you all go through the same dungeon:
  - murlocs go after whoever is closest, and are tougher with more of you;
  - when someone falls they're **down, not out**: stand next to them for 3 seconds to help them up.
    The game ends when everyone is down;
  - Flash Heal and Power Word: Shield also help friends close by;
  - the next level starts once everyone has picked their upgrade;
  - you see your friends, their boars and what they fire, and their dots on the map.
  The host's app runs the game and the others' apps follow it. The app asks your router to let
  friends in (most home routers allow this). If it can't, friends in the same house can still join,
  and for friends elsewhere the host forwards port 47815 (TCP) to their PC. Night of the Undead,
  boss scenes and the surprise upgrade are single player for now.
- **Mage:** the AK now fires **magic bullets** and never needs ammo or reloading. It hits a little softer
  and fires a little slower to make up for it. **Ice Shield** replaces Blink: it soaks 50 damage,
  stops you being chilled, and bursts when it breaks, freezing murlocs close by.
- **Night of the Undead:** everyone starts with a **pistol**. Your class's own gun and its second weapon
  are for sale in the starting hall (the warrior's sword, the priest's book, the hunter's bow, the
  rogue's dagger, and a new **Frostbolt** for the mage). Press 4 to switch between them.

## 2.4.5

- **MilkTable 0.2.0** (installed along with MilkSuite):
  - **Play the computer** on every game, straight away, at **Easy, Normal or Hard**. Hard never loses
    Tic-tac-toe, looks five moves ahead in Four in a Row, works out the best dice to keep in Five Dice,
    and learns your habits in Rock Paper Scissors.
  - **New game: Rock Paper Scissors.** Both pick at once; the fists bob "Rock... Paper... Scissors..."
    and show both picks. First to three.
  - **Nameplates** for every player: portrait or class emblem, name in class colours, level, race and
    class, and their guild when you point at it.
  - **New art and animation:** Four in a Row has round pieces that drop in behind the board and
    bounce, with your piece shown over the column you point at. Five Dice rolls out of a leather cup
    onto a felt tray, with a bigger score card. Wild Cards is played on a card table, the others
    seated round it with their cards face down, and played cards slide onto the pile. Tic-tac-toe is
    a wooden board.

## 2.4.4

- **MilkTable installs with MilkSuite.** The app now puts MilkTable in your AddOns folder along
  with MilkSuite (before, you had to copy it by hand, so /table did nothing). An older copy is
  backed up first and a newer one is never replaced. Untick it on the Parts page to leave it out.
- MilkSuite's **All addons** page lists MilkTable, with an **Open** button, or a note on how to get
  it or turn it on in the AddOns list.
- Whatsit4: 10 more cooking recipes shared by players.

## 2.4.3

- **Finder: the item list fills all the way.** It used to stall at about 10%: it asked the game
  for names one way and listened for the answer on the wrong channel. It now hears both kinds
  of answer, picks up names that arrive without any answer, and asks again for the ones that
  never come. Items the game says don't exist are left alone after two tries.
- **Finder: a progress bar** on its page, with how many names it has, how many are left and
  about how long it will take. It pauses (grey) while you fight and turns green when done.
- The **Enabled** box is gone from Finder and Quest Journal, where it did nothing (both are
  always on).
- With many parts installed, the Debug page's part list has its own scroll area instead of
  running over the log, and the General and All addons pages fit the window.
- **The app installs itself.** Run MilkSuiteLog.exe from a new download and it offers to
  install itself in your own Programs folder (no admin needed), with desktop and Start menu
  shortcuts and an entry in Windows' installed apps list. A newer download replaces the
  installed copy: the old app is closed first and kept until the new one is in place.
  Settings, logs, backups and WoW's saved data are kept.
- **The app updates itself** from MilkSuite's GitHub releases: about once a day it looks for a
  newer version, shows what's new and asks first. It only takes MilkSuite's own release
  download, checks it against the fingerprint published with it, and never goes back to an
  older version. "Check for updates" is on the Updates page. Private copies keep updating by zip.
- **Never backwards:** installing addons older than the ones already in WoW asks first, and a
  newer zip also refreshes the addons kept with the app.
- Report on GitHub: the link is kept short enough to survive GitHub's sign-in page, and the form
  lists OneBagSort, Quest Journal, Finder, Emote bar and Games.
- Shared recipes are picked up even when GitHub drops the form's "recipes" tag.
- **MilkTable 0.1.0 comes in the zip** (AddOns/MilkTable, copy it into WoW by hand): Four in a Row,
  Tic-tac-toe, Five Dice and Wild Cards to play with friends in WoW, `/table`.
- The arcade (Murloc Massacre, Loot Breaker and the Arcade button) is now public on GitHub too.

## 2.4.1

- **Games in the app.** MilkSuite Log has a **Games** tab with the whole arcade: Murloc
  Massacre, Murloc Munch, Rock Rocket, Horde Pinball and Loot Breaker, the same games as in WoW.
  High scores are shared both ways: WoW's show up in the app, and the app's go into WoW's saved
  files whenever WoW is closed, so you see them at your next login (the app backs up your data
  first, and waits while WoW is running). Your name on scores is the last character you played;
  change it under the game.
- Games tab: picking a game gives it the whole window (the arcade's Menu or X brings the app
  back). WoW's own ability and game icons show, fetched on your PC from Wowhead's public icon
  server (a lettered tile shows if you're offline). In Murloc Massacre your first click locks the
  mouse: moving left and right turns you exactly that far, up and down do nothing, Esc lets go.
- App: the top bar with minimize, maximize and close sits at the very top of the window again
  (the classic toolbar no longer shows above it).
- Games tab: WoW's own sounds play in the app: the murlocs, quillboar, troggs, ghouls and the
  rest, the boss music, and the arcade's menu sounds. They're fetched on your PC from wago.tools
  (a public copy of WoW's files); with no internet the game's own sounds play instead.
- Games tab: Murloc Massacre's floor stones draw properly, the walls are smoother (twice the
  strips in the app), and Esc pauses with the game's settings (Esc again plays on).
- **Whatsit4: action bars no longer vanish in fights.** Pressing Shift over an action button
  used to re-run the button's own code from Whatsit4, which made WoW block the bars in
  combat. Whatsit4 now only adds its lines to the tooltip that's already showing.
- **An Arcade button** in the MilkSuite window, under the tabs.
- **Extras: Loot Breaker**, a brick game with WoW loot colours. The ball speeds up with every
  brick and slows back down when you lose it or reach a new zone.
- **Extras: Murloc Massacre**, a silly first-person dungeon game. Five classes, each with
  its own weapon and three abilities; 7 levels and 6 bosses; beat them all to unlock Night
  of the Undead for good (endless rounds, a shop, gear sets, high scores). Mouse aiming,
  a resizable window and a settings menu (volume, music, view, graphics).
- **Extras: the arcade window can be resized** from its corner and opens a little bigger.
- **Fixed:** the arcade could fail to open when its settings came from an older version
  (copied from the old separate MilkArcade, or put back from a backup).


- **GoldTrail: Last sold on AH.** Items one of your characters sold on the Auction House show
  **Last sold on AH** in their tooltip: the day it sold, the price each (after the Auction
  House's cut) and, if it was another character, which one. Items never sold there show
  nothing. It uses the sales GoldTrail already recorded, so past sales show straight away.
  The date is the day the item sold, even if you took the mail days later (sales recorded
  before 2.4.0 use the day the mail was taken). In GoldTrail's **Settings**, turn the line
  off, or just the date or the character for a shorter line.
- **Whatsit4: recipe panel.** Each recipe in the panel shows its item's picture, and
  pointing at one shows each ingredient's picture too. Drag the panel's bottom-right corner
  to resize it: taller shows more recipes, wider gives names more room, and the size is
  kept. **A-** / **A+** at the top change the text size.
- **New part: Finder.** Search every item in the game by name: weapons, armour, recipes,
  anything. Type `/find` (or set a key: Game Menu, Key Bindings, AddOns, **Open Finder**).
  Results show as you type, with each item's picture; point at one for its real tooltip, and
  Shift-click to put it in chat. Tabs narrow it to **Weapons**, **Armour**, **Recipes** or
  **Other**. Drag the title to move the window and the corner to resize it; **A-** / **A+**
  change the text size. The list of every item builds itself quietly while you play (a few
  items a second, never in combat) and is shared by all your characters, so it only fills
  once; the bottom line says how far it is. Tick **Only items I've seen** to search just the
  items you've had, looted or pointed at. **Rescan** on its tab checks every item again if
  the game changes. Untick it on the app's **Parts** page if you don't want it.
- **New part: Emote bar.** A small button you can drag anywhere on your screen. Click it and
  a box opens with your favourite emotes, each with a picture and its name; click one to do
  it (at your target, if you have one). Prefer a wheel? Pick **Wheel** in Edit: hold the
  mouse button down on the emote button, move toward an emote and let go, or let go in the
  middle to close (a quick click leaves the wheel open for your next click). Shift-drag or
  right-drag moves the button in wheel style. **Edit** (on the bar, or `/emotes edit`) lists
  every emote in the game with a search box: tick the ones you want, put them in order and
  choose how many go in a row. It starts with Wave, Dance, Bow, Laugh, Cheer, Thank, Salute
  and Hug. Six emotes have their own black-and-white picture so far; the rest show a speech
  bubble with their first letter. `/emotes` opens its tab.

## 2.3.0

- **Choose your parts.** The app's new **Parts** page lists every MilkSuite addon with its
  icon and what it does. Untick the ones you don't want and click **Install chosen parts**:
  only the ticked ones go in your AddOns folder, so the others never show up in the game at
  all. Unticking a part takes its folder out (after a backup); **its saved data is kept**, so
  it's all there if you add it back. New parts in later versions go in until you untick them.
  (Classic look: **Update addon ▾ > Choose which parts to install...**)
- In game, parts you don't have are left out of the MilkSuite window, its commands and
  `/milk help`. A new **All addons** tab (above Debug) lists every MilkSuite addon with an
  icon and a short description, and says which ones you can add with the app.
- **New look for the app**, in the style of WoW: animated pixel-art banners (a snowy
  Icecrown; Molten Core with Ragnaros; a beach with a murloc and a goblin), a frosted stone
  sidebar, gold-trimmed panels and buttons that glow when you point at them. The plain
  Windows title bar is replaced by a matching one: drag it to move the window, double-click
  it to maximise, and resize from the window's edges. (The Classic look keeps the normal one.) The pages are **Log**, **Parts**, **MemeBoard**, **Backups** and **Updates**.
- The **MemeBoard Converter** is now the app's MemeBoard page instead of a separate window.
- Quest Journal fixes: it now reads your quest log on game versions that count quests the
  newer way (before, the list could stay empty), and a quest picked up or finished right
  after the journal read the log is no longer missed. New: `/qj scan` reads the log again
  by hand, and `/qj debug` says how many lines the game reports.
- Quest Journal: sorting the book now puts your on-screen quest tracker in the **same**
  order (it came out upside down, because the game's tracker shows the quest added last on
  top). If another tracker shows it upside down, untick **Tracker shows the newest quest on
  top** in the journal's options.
- Quest Journal: **Show item rewards** shows each quest's own items (it showed the same
  item on every quest).
- Quest Journal: sorting by **Zone** puts the zone you're in first, then the next nearest
  and so on outward (other continents last), with dungeons after them. Click Zone again to
  put **dungeons first**, nearest first. Headings that aren't places (Seasonal, your class)
  go at the end.
- Quest Journal: changing the sort now changes **which quests are tracked**: the quests at
  the top of the book become the ones on your on-screen tracker (as many as it holds), top
  to bottom, and the rest are let go. Untick **Sorting tracks the top quests** in the
  journal's options to keep tracking your own picks.
- The new look uses Microsoft Edge WebView2, which comes with Windows 11 and up-to-date
  Windows 10. Without it, the app opens in the classic look. Switch any time: **Classic look**
  at the bottom left, or right-click the hearthstone by the clock.

## 2.2.0

- **OneBagSort** joins MilkSuite: sorts one bag at a time, with a small sort button on each bag
  (`/obs`, or its tab in `/milk`).
- **Quest Journal** joins MilkSuite: your quests in a pixel-art book (`/journal`). Sort by
  level, zone, XP or gold; the right page shows objectives and rewards, and scrolls when a
  quest is long. Clicking a quest tracks it, and the on-screen quest tracker follows the book's
  order (can be switched off). Every quest you hand in is kept in a history per character.
  Item rewards are off by default (switch them on in its options).
- If you tried the separate test versions of these, their settings and history are copied in
  on your first login, and MilkSuite offers to turn the old copies off.
- Every window can be **resized**: drag its bottom-right corner (the MilkSuite window, the
  journal, OneBagSort, Whatsit4's recipe list, GoldTrail's note editor).
- Fix: with MemeBoard's tab open, a text box could keep hold of the keyboard, so WASD didn't
  move you and Esc didn't close the window. Text boxes now let go when they appear, when you
  switch tabs and when the window closes.

## 2.1.1

- GoldTrail: the mini ticker can show **profit or loss** for the period (last 24 hours by
  default), **gold per hour**, or **gold you have**. Right-click it to switch, or use
  **Ticker shows** in GoldTrail's Settings. Its tooltip shows all three.
- MilkMan's Journey: the path line has a **thickness** (1 to 10 pixels) and a **style**:
  solid, dotted, or gradient (your oldest steps faded blue, your newest bright green). Both are
  under **Path line** on the Journey tab.
- Whatsit4: point at a recipe in the recipe panel to see that item and its **whole recipe**:
  every reagent, how many you need, how many you have (green when you have enough) and
  whether you know it. Shift-click a row to link it in chat.
- Whatsit4 **learns recipes as you play**: opening a profession window saves every recipe in
  it with amounts and the profession (unlearned ones too), and pointing at a Recipe, Pattern,
  Plans or Schematic item saves the recipe it teaches. Recipes its built-in list doesn't have
  are marked as discovered: see them with **Discovered recipes** on the Whatsit4 tab.
- MilkSuite Log app: **Share recipes** sends Whatsit4's discovered recipes to MilkSuite's
  GitHub. A check runs on them there, and good ones are added for everyone in an update.
  Only item names, professions and amounts are sent.
- Fix: "the game blocked MilkSuite from calling ActionButton...SetShown()" errors in combat.
  MilkMan-ager wrote its own notes onto the game's Cooldown Manager icons, which can make the
  game distrust its action bar code. It now keeps them to itself and draws its "ready" outline
  on its own layer.
- The log now names which part the game blocked, and whether it was in combat.

## 2.1.0

- The app installs **other addons** too: drop an addon's .zip on its window, or use
  **Update addon > Install another addon (.zip)...** It finds the addon folders in the zip,
  backs up an older copy first, and never touches MilkSuite's folders, Blizzard's folders
  or your saved settings. **Go back to a backup...** works for these too.

## 2.0.0

**Everything in one download.** One zip has the app, the MemeBoard Converter and all nine
addons. Unzip it and run MilkSuiteLog.exe: it finds WoW and installs the addons for you.

- One version number for the app and the addons from now on.
- Drop a newer all-in-one zip on the app and it updates the addons, then itself.
- A new version of the app takes over from an older one that's still running.
- MemeBoard: **Shuffle** plays a random sound from your library.
- MemeBoard Converter: built into the app, takes a .zip of sounds and pictures, and keeps
  each picture's own name when you save them all.
- Whatsit4 works for everyone, and GoldTrail handles a hidden AFK status.

## App 1.5.1
MilkSuite Log app, MemeBoard Converter:
- Drop a .zip of sounds and pictures on it to load them all.
- Saving all pictures at once keeps each picture's own name. They all got the same name.

## 1.8.0 (app 1.5.0)

- MemeBoard: new **Shuffle** choice in a trigger's sound list. It plays a random sound from
  your library each time, never the same one twice in a row, and skips files that are missing.

## App 1.5.0
MilkSuite Log app:
- The MemeBoard Converter is built in: new **MemeBoard Converter** button, also in the
  hearthstone icon's menu. It finds MilkSuite by itself and saves straight into it, also when
  WoW is in Program Files, which the old converter page couldn't do.

## 1.7.2 (app 1.4.1)

- Whatsit4: works for everyone. It crashed on every item for players who didn't also have an
  addon that brings back an old game function.
- Whatsit4: "Scan now" without a recipe list open tells you to open one.
- Threat Callouts: chat callouts use the game's current chat function.
- MilkMan's Journey: recognizes hearth, teleport and portal spells by name again.
- MemeBoard: the test sound used by the starter triggers is included.

## 1.7.1 (app 1.4.1)

- GoldTrail: no more errors when the game hides your AFK status. It keeps using the last
  status it could see.
- MilkSuite Log app: the "Pop up on new errors" checkbox is no longer cut off. The buttons
  move to a second row in a narrow window.

## App 1.4.0
MilkSuite Log app:
- New **Report on GitHub** button, also in the hearthstone icon's menu. Pick the part and say
  what happened, and MilkSuite's bug report form opens in the browser already filled in: your
  versions, the recent errors and the newest log lines.
- The full log is saved to attach. Character, realm and account names and the Windows user
  name are removed first.

## 1.7.0 (app 1.3.1)
FrameTune 1.1.0:
- The target and the game's frame cap stay matched (option, on by default).
- FPS colours are a percent of your target: 97% or more is green, fading to red at 60%.
  The FPS tiles show the percent.
- Auto gives settings back while you sit steadily at the cap, and takes one straight back
  if FPS drops.
- New Headroom tab:
  - Headroom test: lifts the cap for 15 seconds, measures, and puts the cap back.
    Results are kept per place.
  - More frames: suggests a higher target and cap.
  - Max quality at a lower cap: raises graphics while the cap still holds.
  - Monitor refresh rate: detected, or typed in.

## 1.6.4
- GoldTrail: a logout saved the balance as 0, so the next login counted the whole balance
  as gold earned "while offline". Fixed, and old entries are repaired once (nothing deleted).

## 1.6.3
- MemeBoard finds sound files whose names differ by spaces vs underscores or file type,
  and logs sounds it can't find.

## 1.6.2
- MemeBoard kill switch: a bindable key (Key Bindings > MilkSuite) and buttons on the tab.
  `/mb kill` stops everything and turns MemeBoard off; `/mb stop` stops only what's playing.

## 1.6.1
- A picture pops up when you point at a tab (can be turned off). The pictures are also
  added to the MemeBoard library.

## 1.6.0 (app 1.3.1)
- FrameTune added as a ninth folder: FPS and latency monitor, overlay, tips, auto tuning,
  graphics settings and profiles.

## 1.5.0 (app 1.3.0)
- Split into a core addon plus part addons. Each part can be turned off in the AddOn list
  from the General tab.
- Saved-data safeguards:
  - an in-game data guard;
  - import never overwrites;
  - the app keeps data backups with restore.
- Developer rules and tests.
- Whatsit4 added (hearts fixed).

## 1.4.0
- One MilkSuite folder: Threat Callouts, MilkMan's Buffer, MilkMan-ager, Milkman's Journey,
  MemeBoard, GoldTrail, the Debug tab and the saved log.
