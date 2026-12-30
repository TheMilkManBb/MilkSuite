MilkSuite Log 2.5.8.2
===================
Collects the MilkSuite addon's log from WoW into one file you can share.
Each time WoW saves (/reload, logging out, or exiting), the app picks up the
new lines. Nothing is collected twice, and it keeps everything across as many
reloads as you like, until you export. It also keeps backups of MilkSuite's
saved data (gold history, journeys, triggers...) and can put them back.

SETUP
  1. Extract the whole zip, keep the folder anywhere (Documents, Desktop...) and run
     MilkSuiteLog.exe.
     It's not signed, so Windows may say "Windows protected your PC": click
     "More info", then "Run anyway". (If it won't start at all: right-click the
     zip > Properties > tick Unblock > OK, then unzip again.)
  2. It looks for your WoW folder by itself. If the top line says it couldn't find
     it, click "WoW folder..." and pick the folder that holds WoW
     (the one with _retail_ / _classic_ or WTF inside).
  3. It offers to install the addons that came with it (the AddOns folder). Exit WoW and
     click OK. Later: Update addon > Install the addons that came with this app.
  4. In game: /reload. The log shows up in the app a couple of seconds later.

INSTALLED ON THIS PC, AND UPDATES (2.4.3)
  Run MilkSuiteLog.exe from a new download and it offers to install itself in
  %LocalAppData%\Programs\MilkSuite Log (your own Programs folder, no admin needed), with
  desktop and Start menu shortcuts. A newer download replaces the installed copy: the old
  one is closed first and only taken away once the new one is in place. Your settings,
  logs and backups (Documents\MilkSuite Logs) and WoW's saved data are never touched.
  Say No and it just runs from where it is (Updates page: "Install on this PC" later).
  Remove it like any app: Windows Settings > Apps > MilkSuite Log > Uninstall.

  Updates: about once a day the app looks at MilkSuite's GitHub page for a newer version.
  If there is one, it shows what's new and asks: Install now, Not now, or Skip this version.
  It only downloads from MilkSuite's own GitHub releases, over a secure connection, checks
  the file against the fingerprint published with it, and never goes to an older version.
  Updates page (classic: Update addon menu): "Check for updates" any time.
  A private copy (one with "MilkSuite channel.txt" saying private, made for friends)
  never checks by itself and keeps updating by zip.

  Never backwards: installing MilkSuite addons older than the ones in WoW now asks first
  (default No), and when you install a newer zip, the addons kept with the app become
  that version too, so "Install the addons that came with this app" can't undo a fix.

THE NEW LOOK (2.3.0)
  The pages are down the left: Log, Parts, MemeBoard (the converter), Games, Backups
  and Updates. It needs Microsoft Edge WebView2 (Windows 11 and up-to-date Windows 10 have
  it); without it the app opens in the classic look. Switch with "Classic look" at the
  bottom left, or from the hearthstone icon's menu by the clock.

GAMES (2.4.1)
  The Games page has the MilkSuite arcade, the same games as in WoW. Keep the AddOns
  folder next to MilkSuiteLog.exe (the games are read from it). High scores are shared:
  WoW's show in the app, and the app's go into WoW's saved files while WoW is closed,
  so you see them at your next login. The app backs up your saved data before that.

PLAYING TOGETHER (2.5.0)
  Murloc Massacre co-op, up to 4 players. On the Games page click "Play together".
  - The host clicks "Host a game". The panel shows two addresses: "Friends elsewhere"
    (send them that one) and "Same house" (for someone on your home network).
    Windows may ask to let MilkSuite Log through the firewall the first time: say Allow.
  - Friends type the address and click "Join". Everyone needs the same version of the app.
  - When everyone's listed, the host clicks "Start Murloc Massacre" and you each pick a class.
  - Fallen friends are helped up by standing next to them for 3 seconds.
  - Keep the app open on screen while you play (minimised, Windows slows it down).
  If friends elsewhere can't connect: after you click "Let friends elsewhere join", the app asks your router to let them in,
  and some routers don't allow that. Then forward port 47815 (TCP) on your router to the
  host's PC, or let a friend with a friendlier router host.

CHOOSING PARTS
  Parts page (classic: Update addon > Choose which parts to install...): untick the
  addons you don't want and click "Install chosen parts". Only ticked parts go in your
  AddOns folder, so the rest never show up in the game. Unticking removes a part's folder
  (backed up first); its saved data is kept. Your choice is used for every update.

EVERY DAY
  - Closing the window keeps it running by the clock (the hearthstone icon).
    Right-click that icon to export, open the logs folder, turn on
    "Start with Windows", or exit.
  - It pops up when new errors come in (untick "Pop up on new errors" to stop that).
  - In game, /milk sendlog or the "Send to app" button on MilkSuite's Debug tab
    reloads so the app gets the latest lines right away.

UPDATING
  Drop the new MilkSuite .zip (or the unzipped folder) on the app's window,
  or use Update addon > Install from a .zip...
  - The zip has the app too. After the addons, it offers to update itself and restarts.
    Or unzip the new version and run its MilkSuiteLog.exe: it takes over from this one.
  - Exit WoW first. The app waits for you if it's still running.
  - MilkSuite 1.5 and newer comes as several addon folders (MilkSuite and the
    MilkSuite_ parts, 9 in 1.6). The app installs all of them at once, refuses a zip
    that's missing one, and removes parts a newer version no longer has.
    If anything fails, every folder is put back the way it was.
  - Your saved data is backed up before every update (see DATA BACKUPS).
  - Your MemeBoard sounds, pictures and converter list (MilkSuite\Media\MemeBoard)
    and your GoldTrail pictures (MilkSuite\Media\GoldTrail) are never deleted or
    overwritten. Everything else is replaced, so files the
    new version doesn't have anymore are gone too.
  - The old version is backed up first (the last 10 backups are kept).
    Update addon > Go back to a backup... puts one back (your media is kept then too).
  - If your old MemeBoard or GoldTrail addon folder is still there, it offers
    to copy their sounds and pictures over (once). Files MilkSuite already has
    are left alone. You can also do that any time: Update addon > Copy my files
    from the old MemeBoard / GoldTrail addons.
  - If old separate versions of MilkSuite's parts (GoldTrail, MemeBoard, MilkArcade,
    OneBagSort, MilkJournal, MilkEmotes...) are still in your AddOns folder, it asks
    whether to remove them. "No" keeps them. "Yes" moves them into the backups folder
    (nothing is deleted, and their saved settings stay). Any time: Updates page >
    "Remove old separate addons..." (classic window: Update addon > Remove the old
    separate addons MilkSuite replaced...).

SAVE MY FINDER LIST (2.5.2)
  The "Save my Finder list" button (or right-click the tray icon) saves the item names
  Finder has found to a text file in the Reports folder: item numbers, kinds and names
  only, nothing else from your saved data. Sent in, it's added to Finder's starter list,
  so everyone's Finder starts already filled in.

INSTALLING OTHER ADDONS
  Update addon > Install another addon (.zip)... (or "from a folder..."), or just
  drop the addon's .zip on the app's window.
  - It finds every addon folder in the zip (a folder with its own .toc file), also
    when the zip has an extra folder around it, and puts it in your AddOns folder.
  - If the addon is already there, that copy is backed up first and replaced.
    Update addon > Go back to a backup... puts it back.
  - It never touches MilkSuite's own folders (use Install from a .zip for those),
    Blizzard's folders, or your saved settings.
  - Exit WoW first. Only install addons you trust.

MEMEBOARD CONVERTER
  Click "MemeBoard Converter" (or right-click the hearthstone icon). It opens in its
  own window, in Chrome or Edge, and turns sounds, videos and pictures into files
  MemeBoard can use.
  - Drop a file in, trim or crop it, then click Convert or Download. It saves
    straight into MilkSuite and adds it to MemeBoard's list.
  - Lots at once: drop many files, or a .zip of sounds and pictures, on the converter's
    window. Then click "Save all pictures" (Images) and "Save all sounds" (Audio).
  - Fully exit and restart WoW (/reload isn't enough for new files), then type /mb.
    Your files are in the Library, ready to pick for a trigger.
  - Everything happens on your PC. Only the AI cutout and "From a link" go online.
  - Keep MilkSuite Log running while you use it.

DATA BACKUPS
  Each time WoW saves MilkSuite's data (logout, /reload, exit), the app copies
  the account's MilkSuite.lua and every character's MilkSuite.lua. It keeps the
  last 20 copies and one a day for 30 days.
  - If a save has much less data than the one before (for example half your
    gold history is gone), it warns you and keeps the copy from before for good.
  - Data backups > Restore a backup... : pick the account and a copy (each one
    shows what's in it), and with WoW closed it puts those files back. What was
    there is backed up first ("before restore"), so a restore can be undone.
  - Data backups > Back up now makes a copy right away.

SHARING A LOG
  Export > Everything (or Errors only). The file is saved in
  Documents\MilkSuite Logs\ and Explorer opens on it. Send that .txt file.
  "New since the last export" only has what came in after your last export.
  "Start fresh" puts the current collection in the Archive folder and starts over.

SHARING WHATSIT4 RECIPES
  Whatsit4 learns recipes as you play. Ones its built-in list doesn't have are
  "discovered". Click "Share recipes" (or right-click the hearthstone icon >
  Share Whatsit4 recipes on GitHub...) to send them to MilkSuite's GitHub.
  - /reload or log out first, so WoW saves what Whatsit4 learned.
  - Your browser opens the "Share recipes" form already filled in. You need a
    free GitHub account; click Create. A check runs on them, and good ones are
    added to Whatsit4 for everyone in a later update.
  - Only item names, professions and amounts are sent, no character names.
  - The app remembers what you shared, so next time only new ones are sent.

REPORTING A PROBLEM ON GITHUB
  Click "Report on GitHub" (or right-click the hearthstone icon > Report a
  problem on GitHub...). Pick the part, say what happened, and click Open GitHub.
  - MilkSuite's bug report form opens in your browser with your versions, the
    recent errors and the newest log lines already filled in. You need a free
    GitHub account; check the form and click Create.
  - Your full log is saved in Documents\MilkSuite Logs\Reports\ and Explorer
    opens on it: drag that file into the "Debug log" box on GitHub.
  - Character, realm and account names and your Windows user name are replaced
    (Character1, Realm1, ACCOUNT1, USER) in everything that goes to GitHub.
    Reports there are public, so still have a quick look before you click Create.

WHERE THINGS ARE
  Documents\MilkSuite Logs\              your exports
  Documents\MilkSuite Logs\App data\     the collection and settings
  Documents\MilkSuite Logs\Archive\      collections put aside by "Start fresh"
  Documents\MilkSuite Logs\Addon backups\  MilkSuite versions saved before each update
  Documents\MilkSuite Logs\Data backups\   copies of your MilkSuite saved data
  Documents\MilkSuite Logs\Reports\       logs saved for GitHub reports (names removed)

Needs Windows 10 or 11 (it uses .NET Framework 4.8, which Windows already has).
