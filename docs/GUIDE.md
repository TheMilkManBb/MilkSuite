# MilkSuite: the complete setup and help guide

This guide takes you from nothing to a working MilkSuite:
1. the MilkSuite Log desktop app;
2. the addons;
3. your own sounds and pictures;
4. how to find problems and send a debug log here on GitHub for review.

It is written for Windows 10/11 and the **WoW Forever** client.

**Contents**

1. [What you need](#1-what-you-need)
2. [Download the files](#2-download-the-files)
3. [Set up the MilkSuite Log app](#3-set-up-the-milksuite-log-app)
4. [Install the addons](#4-install-the-addons) (with the app, or by hand)
5. [Check it worked in game](#5-check-it-worked-in-game)
6. [Coming from the old separate addons](#6-coming-from-the-old-separate-addons)
7. [First-time setup of each part](#7-first-time-setup-of-each-part)
8. [Add your own sounds and pictures](#8-add-your-own-sounds-and-pictures)
9. [Updating to a new version](#9-updating-to-a-new-version)
10. [Your saved data and backups](#10-your-saved-data-and-backups)
11. [When something goes wrong](#11-when-something-goes-wrong)
12. [Send a debug log on GitHub for review](#12-send-a-debug-log-on-github-for-review)
13. [Where everything is](#13-where-everything-is)
14. [Release downloads in Discord](#14-release-downloads-in-discord)

---

## 1. What you need

- **Windows 10 or 11.** The app uses .NET Framework 4.8, which Windows already has.
- **WoW Forever installed**, and you know where its folder is. It's the folder that contains
  `_forever_`. Inside that are `Interface` and `WTF`.
- **A free GitHub account**, only if you want to report problems
  ([section 12](#12-send-a-debug-log-on-github-for-review)).

## 2. Download the files

1. Open the repository's **[`releases`](../releases)** folder.
2. Download **`MilkSuite-<newest version>.zip`**, e.g. `MilkSuite-2.3.0.zip`. It has
   everything: the desktop app, the MemeBoard Converter and all the MilkSuite addons.

   To download a file on GitHub, click its name, then click the **Download raw file** button
   (the arrow pointing down, top right of the file view).
   From 2.0.0 there's one zip. The older `MilkSuite-Log-app-*.zip` files aren't needed anymore.

## 3. Set up the MilkSuite Log app

The app does four jobs:
- **collects** MilkSuite's log every time WoW saves;
- **installs** the addons and their updates safely;
- **converts** your own sounds, videos and pictures for MemeBoard;
- **backs up** your saved data: gold history, journeys, MemeBoard triggers and so on.

You don't have to use it, but it makes installing, updating and reporting problems much
easier.

**The app's pages (2.3.0 and newer).** Down the left side are **Log** (what MilkSuite
noticed in game), **Parts** (which addons you want), **MemeBoard** (the converter),
**Backups** and **Updates**. If your PC can't show the new look (it needs Microsoft Edge
WebView2, which Windows 11 and up-to-date Windows 10 have), the app opens in the **classic
look**: one window with menus along the top. This guide names the classic menu too, e.g.
**Update addon ▾ > ...**; in the new look the same buttons are on the **Updates** and
**Backups** pages. Switch looks with **Classic look** at the bottom left, or right-click the
hearthstone by the clock.

1. **Unblock the zip.** Right-click `MilkSuite-<version>.zip`, choose **Properties**,
   tick **Unblock** at the bottom if it's there, and click **OK**. If you skip this, Windows
   may refuse to start the app.
2. **Unzip it.** Right-click it, choose **Extract All...** and pick a lasting place, such as
   `Documents`. You get a folder called
   **MilkSuite App and Addons**. Extract everything, and don't run the app from inside the zip.
3. **Start it.** Open the folder and double-click **`MilkSuiteLog.exe`**. The app isn't
   signed, so Windows may say *"Windows protected your PC"*. Click **More info**, then
   **Run anyway**. This happens only the first time.
4. **Point it at WoW.** The line at the top shows which WoW folder it's watching. If it says
   *"Couldn't find your WoW folder"*:
   1. Click **WoW folder...** at the top right.
   2. Pick the main WoW folder, the one that contains `_forever_`.
   3. The top line should now show your account, e.g. `_forever_ / YOURACCOUNT`.
5. **Choose how it runs.** Closing the window doesn't quit the app; it keeps running as the
   **hearthstone icon** by the clock. Right-click that icon for these options:
   - **Start with Windows**: tick it if you want the app always ready.
   - **Exit**: really quits.
   - **Pop up on new errors** (in the main window): leave it ticked if you want the window
     to open by itself when MilkSuite records an error.

## 4. Install the addons

### Option A: with the app (recommended)

1. **Exit WoW completely.** If WoW is open, the app waits until it's closed.
2. Start the app. When it finds WoW, it offers to install the addons that came with it.
   Click **OK**. To do it later: **Update addon ▾ > Install the addons that came with this app**.
3. If you have more than one WoW install, tick the one(s) to install into, then click **Install**.
4. Wait for the message that says it was installed, e.g.
   *"Installed MilkSuite 2.0.0 (9 addon folders)"*.

The app first backs up any MilkSuite you already had, and your saved data. If anything goes
wrong partway, it puts everything back the way it was.

### Only the parts you want (2.3.0 and newer)

1. Open the **Parts** page (classic look: **Update addon ▾ > Choose which parts to install...**).
2. Untick the parts you don't want. The core can't be unticked.
3. Click **Install chosen parts**.

Unticked parts aren't put in your AddOns folder, so they don't show up in the game at all;
MilkSuite's **All addons** tab still lists them. Unticking a part you already have removes its
folder (it's in the backup first). **Its saved data is kept**: tick it again later and
everything is back. The app remembers your choice for every update.

### Option B: by hand

1. Exit WoW.
2. Open `World of Warcraft\_forever_\Interface\AddOns\`. Create the `AddOns` folder if it
   doesn't exist.
3. Open the `AddOns` folder in the download and copy **every folder** inside it into WoW's
   `AddOns` (they all start with `MilkSuite`: `MilkSuite`, `MilkSuite_Threat`, `MilkSuite_GoldTrail`,
   `MilkSuite_Finder` and the rest).
4. The result must be `AddOns\MilkSuite\MilkSuite.toc`, **not**
   `AddOns\AddOns\MilkSuite\MilkSuite.toc`. An extra folder level means WoW won't see it.
5. If you're replacing an older MilkSuite by hand, delete the old `MilkSuite` and
   `MilkSuite_*` folders first. Keep a copy of `MilkSuite\Media\MemeBoard` and
   `MilkSuite\Media\GoldTrail` if you added your own sounds or pictures, and put them back
   afterwards. The app does this for you.

## 5. Check it worked in game

1. Start WoW. At the character screen, click **AddOns** (bottom left).
2. Check that every **MilkSuite** entry is ticked. Depending on the client, the parts show
   either nested under MilkSuite or as separate lines named "MilkSuite Threat Callouts",
   "MilkSuite Buffer" and so on.
3. Set the dropdown at the top of the AddOn list to **All characters** before ticking, so it
   applies everywhere.
4. Enter the world and type **`/milk`**. The MilkSuite window opens, with a tab per part on the
   left.
5. Open the **Debug** tab. The log should show each part loading and no red error lines.
6. Type **`/reload`**. A few seconds later, the MilkSuite Log app should show the lines it
   collected. That confirms the app and the addon are talking.

## 6. Coming from the old separate addons

If you used ThreatCallouts, MilkMansBuffer, MilkMan-ager, MilkMansJourney, MemeBoard,
GoldTrail, Whatsit4 or FrameTune on their own before:

- On the first login, MilkSuite **copies their settings and history over**. Nothing is
  deleted, and it never overwrites data MilkSuite already has.
- If the old addons are still turned on, MilkSuite shows *"These old addons are still turned
  on"*. Both copies running means double sounds, double tracking and so on. To fix it:
  1. Click **Turn off & reload**. This turns them off for the character you're on.
  2. To cover every character at once instead, untick them in the AddOn list with
     **All characters** selected.
  3. Once they're off, you can delete their folders from `AddOns`. Their old saved files in
     `WTF` are left alone either way.
- If your old MemeBoard or GoldTrail folder is still in `AddOns`, the app offers to copy your
  sounds and pictures into MilkSuite, once. You can do it again any time:
  **Update addon ▾ > Copy my files from the old MemeBoard / GoldTrail addons**.

## 7. First-time setup of each part

Open `/milk` and go through the tabs. Each tab has its own settings, and hovering over an
option shows what it does. Some quick starts:

- **General:**
  - Turn each part on or off. A part that's off stays installed and keeps its data. Turning
    one off or on asks for a reload.
  - Show or hide the minimap button, and choose whether a picture pops up when you point at a tab.
- **MemeBoard** (`/mb`):
  - The **Triggers** page says what plays when: level up, loot, low health, killing blows,
    whispers, chat words, slash words, and more.
  - The **Sound & image library** page lists your files; see
    [section 8](#8-add-your-own-sounds-and-pictures).
  - **Kill switch** (top right of the tab): click **Set a key...** and press a key, e.g.
    Ctrl+K. Pressing it stops every MemeBoard sound and picture and turns MemeBoard off;
    pressing it again turns it back on. `/mb kill` and `/mb stop` do the same from chat.
- **GoldTrail** (`/gold`): starts tracking on its own. The **Settings** sub-tab chooses the
  period (a rolling window like the last 24 hours, or a daily reset). The **Summary** sub-tab
  has a gold goal.
  To keep an eye on your gold while you play, tick **Mini ticker on screen** in GoldTrail's
  **Settings**. Right-click the ticker to switch between profit or loss for the period, gold per
  hour, and gold you have.
  Items you've sold on the Auction House (on any of your characters) show **Last sold on AH**
  in their tooltip, with the day it sold, the price each after the Auction House's cut, and
  which character sold it. **Settings** turns the line off, or just its date or character.
- **FrameTune** (`/ft`):
  1. **Headroom** tab: type your monitor's refresh rate (for example `144`) and press Enter.
     Leave **Keep the game's frame cap matched to my target** on.
  2. Stand somewhere typical, out of combat, and click **Run headroom test**. It takes
     15 seconds and puts your frame cap back afterwards.
  3. Optional: **More frames** suggests a higher frame target your PC can hold.
     **Max quality at a lower cap** raises graphics as far as a cap you choose still holds;
     **Put my settings back** undoes all of it.
  4. **Auto** tab: tick **Auto tune my graphics** if you want FrameTune to lower settings
     when FPS drops, and give them back when there's room.
- **Milkman's Journey** (`/mmj`): works out of the box. Under **Path line** on its tab, pick
  the line's thickness and style: solid, dotted, or gradient (old steps blue, new steps green).
- **Whatsit4** (`/whatsit`): hold Shift over a reagent to see what it makes; a panel lists
  every recipe, each with its item's picture. Drag the panel's bottom-right corner to make it
  bigger (taller shows more recipes), and use **A-** / **A+** at its top for the text size. Point at a recipe in that panel to see the whole recipe and how many of each
  reagent you have. Open your profession windows now and then: Whatsit4 saves their recipes,
  and recipes it didn't know show under **Discovered recipes** on its tab. To share those with
  everyone, click **Share recipes** in the MilkSuite Log app.
- **Finder** (`/find`): type part of an item's name; point at a result for its tooltip,
  Shift-click to link it. To open it with a key: Game Menu, **Key Bindings**, **AddOns**,
  **Open Finder**. The full item list fills itself while you play (the window's bottom line
  says how far it is); until then, results show what it has so far. Tick **Only items I've
  seen** to search just your own items. **Rescan** on its tab checks every item again.
- **Emote bar** (`/emotes`): the small button starts near the bottom middle of your screen;
  drag it where you like. Click it, then an emote. Click **Edit** on the bar to choose your
  emotes, put them in order, and pick **Bar** or **Wheel**. In wheel style, hold the mouse
  button down on the emote button, move toward an emote and let go (let go in the middle to
  close); Shift-drag or right-drag moves the button.
- **Mini Screen** (`/milk screen`): shows your bags, gold or minimap on a small second
  monitor. Tick **Send to the mini screen** on its tab: a small strip of coloured dots
  appears in the top-left corner of the game (choose another corner there). Then open the
  MilkSuite Log app's **Mini screen** page, switch it on and pick the monitor; **Identify
  monitors** shows each one's number. WoW has to be in a window or **Windowed
  (Fullscreen)**. The small page button, or `/miniscreen bags`, `gold` or `map`, switches
  pages. If it says **Not live**, check WoW isn't minimised and nothing covers the corner;
  **Test pattern** on the tab makes the app say **Strip found** when it can see it. If
  another addon moved your minimap, use **Adjust...** on the app's page. Under **How it shows**:
  fill the monitor, or a window you can move and size (it opens where you left it; closing it
  turns the mini screen off); all bags together, or one bag at a time (click it for the next, or
  let it change every 5, 10 or 30 seconds). The reagent bag shows too, in games that have one.
  The Gold page has gold per hour today, the high and low, and a graph with amounts and days;
  click **24 hours**, **3 days** or **7 days** to change it.
- **Stream Dock** (`/milk dock`): puts your gold (with today's change and gold per hour), XP
  (to level up, per hour, rested), free bag slots, mail, durability, latency and friends or
  guild online on a VSDinside / MiraBox N4, plus buttons with the real game icons for your
  Hearthstone (with its cooldown and where it's set), character info, interact, world map,
  open all bags and screenshot. Tick **Send to the Stream Dock** on its tab: a small strip of
  coloured dots appears in a corner (next to Mini Screen's if both are on in the same corner).
  On the MilkSuite Log app's **Stream Dock** page, switch on **Share with the Stream Dock** and
  click **Install the plugin in VSD Craft**, close and reopen VSD Craft, then drag MilkSuite
  buttons onto your keys or knobs. To use your own WoW keybinds, click a key button in VSD
  Craft and press your key in its **Key in WoW** box (or type it as WoW's Key Bindings show
  it, such as `SHIFT-C`). Left empty, a button presses MilkSuite's own key, Ctrl+Shift+F1 to
  F6, which the part binds while it's on (only out of combat); leave those free in WoW. A
  **XP to level** button shows the XP left and about how long it'll take at this session's rate. Buttons
  move a little every few seconds and animate when something happens (new mail opens the envelope, a
  ding, gold coming in, nearly full bags). The
  **MilkSuite parts** group in VSD Craft has a button for each part (GoldTrail, Journey, Finder,
  MilkTable...) with its own icon: it opens that part's page, and closes it on the next press. A
  **Game key** button presses any key you've bound in WoW (pick a bound key and its name and
  icon fill in, pet and stance bar keys and macros included; type `/streamdock binds` then
  `/reload` in WoW after changing your bindings), with a name and game icon you pick. Key buttons press only while WoW is the window in front, and never Alt+F4 or the
  Windows key. Per-hour figures start after two minutes of play and carry
  over a /reload. Mini Screen doesn't have to be on. To remove it, delete it in VSD Craft (or
  its folder `com.milksuite.streamdock.milksuite.sdPlugin` in
  `%APPDATA%\HotSpot\StreamDock\plugins`) and untick **Share with the Stream Dock**.
- **Consumables** (`/consumables`): every food, elixir, flask, potion, scroll and enhancement in
  the game. Click stat buttons (Agi, Int...) and kind buttons (Food, Elixir...) to narrow the list,
  or tick **Best for me** for your class and talents. **Usable only** hides what you can't use yet.
  At the auction house, its **Consumables** tab is at the bottom (after Buy, Sell and Auctions, or
  Browse, Bids and Auctions, and any other addons' tabs): click **Check prices** for the
  items on screen (one at a time, so it never floods the server) and click a row to go to it on Buy.
  Prices are remembered with how old they are. If `/consumables ah` at the auction house shows
  the tab wasn't made or is hidden, send what it prints.
- **Price Check** (`/prices`): at the auction house open the **Price Check** tab at the bottom
  of its window. **Full scan** reads every listing at every price in seconds (the game allows
  it about every 15 minutes); the usual price comes from the cheaper listings (the average of
  the cheapest 30% of what's up), so one low listing doesn't set it. **Cheapest prices** goes
  page by page for the cheapest of each item and works any time. A bar shows how far it is
  (by listings, so an item with thousands up makes a big jump), and the tab shows how many
  listings and different items the auction house had. Then every item's tooltip, anywhere,
  shows **AH** with the usual price (the middle of the last scans from the past two weeks), the
  cheapest when lower, how old it is and how many were up, and **Vendor** with the vendor price
  and **Auction it** or **Vendor it** (the auction has to beat the vendor by a fifth after the
  auction house's 5% cut). Items the last scan didn't see say "not listed". Prices are kept per
  realm and faction. Soulbound items get no lines. It only reads what the auction house shows
  you: no login, no desktop program, nothing sent anywhere. Consumables uses these prices too.
  `/prices scan` starts a scan at the auction house. On its page in the MilkSuite window, each
  tooltip line has its own box (Cheapest, Average, Highest, how many up and when, and a rough
  **Sold a day** guess, off unless you want it: it counts what went between your scans, so
  cancelled and expired listings count too). **Main price** picks Usual, Cheapest or Average for
  the tooltip's first line and the hint. Listings over the **silly-price** limit (3, 5 or 10
  times the going price; 5 unless changed) are left out of the average and the highest.
  In the profession window, Price Check shows the profit or loss next to the crafted item and,
  under it, the working-out: each reagent at its AH price, the total, what the item sells for
  (tick **AH cheapest**, less the 5% cut, or **Vendor price**) and the profit. Hovering a stack
  shows the price for one, then the whole stack's value. `/prices craft` reports what it found in
  the profession window, to send if nothing shows.
- **Threat Callouts, Buffer, MilkMan-ager:** they work out of the box. Their tabs hold their
  options.

The full feature list and every slash command are in the
[addon guide](../addons/MilkSuite/README.md). Type `/milk help` in game for the basics.

## 8. Add your own sounds and pictures

MilkSuite from GitHub comes with **one test sound** and only stand-in pictures. Add your own.

### The easy way: the MemeBoard Converter

1. In the app, open the **MemeBoard** page (classic look: click **MemeBoard Converter**; it
   opens in its own window).
2. Drop in sounds, videos or pictures, or a `.zip` of them.
3. Trim or crop if you like, then save. **Save all pictures** (Images tab) and **Save all
   sounds** (Audio tab) do everything at once. It all goes straight into MilkSuite.
4. **Fully restart WoW**, then type `/mb`. Your files are in the library.

To play a random one, pick **Shuffle** as a trigger's sound.

### By hand

1. **Sounds:** `.ogg` (best) or `.mp3` files go in
   `World of Warcraft\_forever_\Interface\AddOns\MilkSuite\Media\MemeBoard\Sounds\`.
   - `.wav` often doesn't play in this client; convert it to `.ogg` first.
   - Free tools for that include Audacity: File > Export > Export as OGG.
2. **Pictures:** 32-bit `.tga` files with sides of 32, 64, 128, 256 or 512 pixels go in
   `...\MilkSuite\Media\MemeBoard\Images\`.
   - Free tools such as GIMP can save TGA: File > Export As > `.tga`, with RLE off and alpha on.
3. **Fully restart WoW.** Exit the game, not just `/reload`: WoW only finds new files at startup.
4. In game, open `/mb` and go to **Sound & image library**. Type the file name exactly as it
   is on disk (e.g. `air horn.ogg`) in the box under the list and click **Add**.
   - Spaces vs underscores and the file type matter. MemeBoard tries close matches,
     but an exact name is safest.
5. Click **Play** or **Show** next to the file to test it.
6. Use the file in a trigger on the **Triggers** page.

Updating MilkSuite, with the app or by hand as described above, never deletes or replaces
your sounds and pictures.

To replace the tab pop-up pictures or GoldTrail's picture with your own, save yours over the
file with the same name:
- the tab pop-ups are `pop_rockon.tga`, `pop_cat.tga`, `pop_cheers.tga`, `pop_cringe.tga`,
  `pop_shrug.tga` and `pop_dance.tga` in `Media\MemeBoard\Images`;
- GoldTrail's picture is `partyguy.tga` in `Media\GoldTrail`.

They must be 256 × 256, 32-bit TGA.

## 9. Updating to a new version

1. Download the new `MilkSuite-<version>.zip` from [`releases`](../releases).
2. Exit WoW.
3. Drag the zip onto the app's window, or use **Update addon ▾ > Install from a .zip...**
4. When it asks to update the app too, click **Yes**. It restarts by itself.

From app 1.5.1 or older, step 4 doesn't happen: exit the old app (right-click its hearthstone
icon > **Exit**), extract the new zip, and run the `MilkSuiteLog.exe` in it.

The app backs up the old version (the last 10 are kept) and your saved data first.
To undo an update: **Update addon ▾ > Go back to a backup...**

### Installing other addons with the app (2.1.0 and newer)

The app can also install addons that aren't MilkSuite, such as a test addon a friend sends you:

1. Exit WoW.
2. Drag the addon's `.zip` onto the app's window, or use
   **Update addon ▾ > Install another addon (.zip)...**
3. Check the list of addons it found, and click **OK**.
4. Start WoW. If the addon is off, turn it on in the **AddOns** list on the character screen.

If that addon is already installed, the app backs up the old copy first. Use **Go back to a
backup...** to undo. It never touches MilkSuite's folders, Blizzard's folders or your saved
settings. Only install addons you trust.

## 10. Your saved data and backups

MilkSuite keeps all its data in WoW's saved files:
- the account file `WTF\Account\<ACCOUNT>\SavedVariables\MilkSuite.lua`;
- one per character, `WTF\Account\<ACCOUNT>\<Realm>\<Character>\SavedVariables\MilkSuite.lua`.

WoW writes these when you log out, `/reload` or exit.

Three safeguards protect them:
1. **In game:** if a save would suddenly lose a big part of your data, such as half your gold
   history, MilkSuite puts it back and tells you.
2. **The app's data backups:** every time WoW saves, the app keeps a copy. It keeps the last
   20, plus one a day for 30 days.
   - If a save has much less data than the one before, it warns you and keeps the earlier
     copy for good.
   - **Data backups ▾ > Back up now** makes a copy right away.
3. **Restoring:**
   1. Exit WoW. A restore while you're logged in would be overwritten at logout.
   2. **Data backups ▾ > Restore a backup...**
   3. Pick the account and a copy. Each copy shows what's in it, e.g. "GoldTrail entries 412".
   4. Click **Restore this one**. What was there before is backed up first, so a restore can
      be undone.

## 11. When something goes wrong

Work down this list:

1. **Is it really loaded?** At the character screen, check the AddOn list:
   - all nine MilkSuite entries are ticked;
   - **Load out of date AddOns** is ticked, if WoW calls them out of date.
2. **Read the Debug tab.** `/milk debug` opens it. Errors from every part are recorded there
   in red, even with debug logging off.
3. **Turn on detail.** On the Debug tab, tick **Debug logging**, then do the thing that goes
   wrong again. The log now records much more about what each part is doing.
4. **Common fixes:**

   | What you see | Try |
   |---|---|
   | `/milk` does nothing | The `MilkSuite` folder is missing, nested one level too deep, or unticked ([section 4](#4-install-the-addons)) |
   | A tab is missing | That part is turned off on the General tab, or its `MilkSuite_*` folder is missing |
   | A MemeBoard sound won't play | Exact file name; `.ogg` not `.wav`; WoW fully restarted after adding it; WoW's sound on, with Master volume up. The Debug tab says where it looked |
   | A picture is a green or black box | Not 32-bit TGA, or not a power-of-two size, or WoW not restarted |
   | Everything happens twice | The old separate addons are still on ([section 6](#6-coming-from-the-old-separate-addons)) |
   | Numbers look wrong (gold, journey) | Send a debug log ([section 12](#12-send-a-debug-log-on-github-for-review)). Don't delete anything; the data backups can put things back |

5. **Undo a bad update:** **Update addon ▾ > Go back to a backup...**

## 12. Send a debug log on GitHub for review

The best way to get a problem looked at is a GitHub **issue** with a log attached.

### Step 1: Capture the problem in the log

1. In game, open `/milk debug` and tick **Debug logging**.
2. Make the problem happen again: play the sound, log in again, open the tab, and so on.
3. Note roughly what time it happened.
4. Type **`/milk sendlog`** in chat, or click **Send to app** on the Debug tab. This reloads
   the UI so WoW saves the log to disk and the app collects it straight away.

### Quickest way: the Report on GitHub button (app 1.4.0 and newer)

1. In the MilkSuite Log app, click **Report on GitHub**. You can also right-click the hearthstone
   icon and choose **Report a problem on GitHub...**
2. Pick **Which part?**, write **What happened**, and optionally the **Steps**. Leave **Include my
   log** ticked.
3. Click **Open GitHub**. Your browser opens MilkSuite's **Bug report** form with your versions,
   the recent errors and the newest log lines already filled in. Sign in if GitHub asks.
4. Explorer opens on your full log, saved in `Documents\MilkSuite Logs\Reports\`. Drag that file
   into the form's **Debug log** box.
5. Look over the form, then click **Create**.

The app replaces your character, realm and account names and your Windows user name with
`Character1`, `Realm1`, `ACCOUNT1` and `USER` everywhere, both in the form and in the saved
file. Steps 2–4 below are the manual way, if you'd rather not use the button.

### Step 2: Export the log from the app

1. Open the MilkSuite Log app. You can double-click the hearthstone icon by the clock.
2. Click **Export ▾** and choose:
   - **Everything**: best for "something isn't working right";
   - **Errors only**: when there are red error lines and the full log is huge;
   - **New since the last export**: if you've already sent a log before.
3. The app saves a `.txt` file in `Documents\MilkSuite Logs\` and opens that folder with the
   file selected.

**No app?** Open the Debug tab, click **Select all**, press **Ctrl+C**, and paste the text
into the issue instead.

### Step 3: Check it before posting

Issues on this repository are **public**. A log can contain your **character names, realm
and zone names**, and the names of your sound and picture files. Open the `.txt` in
Notepad and replace anything you'd rather not share. For example, use Ctrl+H to replace
your character's name with `MyChar`.

### Step 4: Open the issue

1. Sign in to GitHub and open this repository's **Issues** tab.
2. Click **New issue** and choose **Bug report**.
3. Fill in the form:
   - what you expected and what happened;
   - the steps to make it happen;
   - your MilkSuite version (shown as "MilkSuite v1.7.0" in the MilkSuite window, and at the top of every exported log);
   - whether you came from the old separate addons.
4. **Attach the log:** drag the `.txt` file into the **Debug log** box, or click the box and
   paste. GitHub uploads it and puts a link in.
5. Screenshots help a lot. Drag them in the same way.
6. Click **Create**. You'll get an email when someone replies. Keep the log file in case a
   new one is asked for.

To collect a fresh log for a new problem, click **Start fresh** in the app. The old
collection is moved to the Archive folder, not deleted.

## 13. Where everything is

| What | Where |
|---|---|
| The addons | `World of Warcraft\_forever_\Interface\AddOns\MilkSuite` and `MilkSuite_*` |
| Your MemeBoard sounds / pictures | `...\AddOns\MilkSuite\Media\MemeBoard\Sounds` / `Images` |
| GoldTrail picture | `...\AddOns\MilkSuite\Media\GoldTrail` |
| Saved data | `World of Warcraft\_forever_\WTF\Account\<ACCOUNT>\...\SavedVariables\MilkSuite.lua` |
| Exported logs | `Documents\MilkSuite Logs\` |
| App collection and settings | `Documents\MilkSuite Logs\App data\` |
| Logs put aside by "Start fresh" | `Documents\MilkSuite Logs\Archive\` |
| Old MilkSuite versions, and old copies of other addons the app replaced | `Documents\MilkSuite Logs\Addon backups\` |
| Saved-data backups | `Documents\MilkSuite Logs\Data backups\` |
| Logs saved for GitHub reports (names removed) | `Documents\MilkSuite Logs\Reports\` |

In-game commands:

| Command | What it does |
|---|---|
| `/milk` | Opens the window |
| `/milk debug` | Opens the Debug tab |
| `/milk sendlog` | Saves the log so the app can collect it |
| `/milk help` | Lists the commands |
| `/mb` | MemeBoard; `/mb kill` and `/mb stop` for the kill switch |
| `/gold` | GoldTrail |
| `/ft` | FrameTune; `/ft headroom` runs the headroom test |

## 14. Release downloads in Discord

Every finished release can be posted automatically to a text channel on your Discord server:
the version, what's new, and the **.zip files themselves**, so friends download straight from
Discord. This is set up once. After that it runs by itself whenever:
- a new zip is added to the [`releases`](../releases) folder on `main`; or
- a GitHub Release is published. Every `.zip` attached to it is posted.

### Step 1: Make a webhook for the channel (in Discord)

You need the **Manage Webhooks** permission on the server. The server owner has it.

1. In Discord, hover over the text channel and click the **gear** (Edit Channel).
2. Go to **Integrations > Webhooks > New Webhook**.
3. Click the new webhook. Give it a name, e.g. *MilkSuite Releases*, and optionally a picture.
   Check that **Channel** is the one you want.
4. Click **Copy Webhook URL**.

**Keep that URL private.** Anyone who has it can post in that channel. Don't paste it in a
chat, an issue or a file in the repository. If it ever leaks, delete the webhook in Discord
and make a new one.

### Step 2: Give the URL to GitHub as a secret (on GitHub)

1. Open the repository on GitHub and go to **Settings** (top bar).
2. In the left menu: **Secrets and variables > Actions**.
3. Click **New repository secret**.
4. **Name:** `DISCORD_WEBHOOK_URL`, exactly like that.
5. **Secret:** paste the webhook URL.
6. Click **Add secret**.

GitHub never shows the secret again, not even to you, and it never appears in logs.

### Step 3: Test it

1. Open the repository's **Actions** tab. If GitHub asks, click to enable workflows.
2. Click **Post release zips to Discord** on the left.
3. Click **Run workflow**, keep the branch `main`, and leave the file box empty to post the
   newest version. You can also type one zip's name, e.g. `MilkSuite-1.7.0.zip`.
4. Click the green **Run workflow** button. After about 30 seconds, the release appears in
   your Discord channel with the zips attached.

If it fails, click the run to see why. *"The DISCORD_WEBHOOK_URL secret isn't set"* means
step 2 is missing or the name is misspelled. An HTTP 401 or 404 means the webhook was deleted:
make a new one and update the secret.

### Notes

- Discord lets webhooks attach files up to **10 MB**, and MilkSuite's zips are well under that.
  A bigger file gets a link to GitHub instead.
- The post never pings anyone: `@everyone` and role mentions are switched off.
- Changing a zip that's already in `releases/` posts it again. Deleting one posts nothing.
- To stop the posts, delete the secret, or disable the workflow in the Actions tab.
