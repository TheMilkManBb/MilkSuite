-- Finder: the part loads, is registered everywhere, and /find opens its window.
-- lua5.1 test_finder_part.lua <AddOns dir> <harness dir>
dofile(arg[2] .. "/mockwow.lua")
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end

local Suite = LoadAddon()
Fire("PLAYER_LOGIN"); RunTimers(); Fire("PLAYER_ENTERING_WORLD", true, false); Tick(0.1)
check(#ERRORS == 0, "loads with no errors" .. (ERRORS[1] and (": " .. ERRORS[1]) or ""))

local db = MilkSuite_FinderDB
check(type(db) == "table", "MilkSuite_FinderDB exists")
db = db or {}
for _, k in ipairs({ "names", "kinds", "seen", "fill", "settings" }) do
  check(type(db[k]) == "table", "the saved table has " .. k)
end
check(db.settings and db.settings.w == 420 and db.settings.h == 360, "the window starts 420 x 360")
check(db.fill and type(db.fill.next) == "number" and db.fill.done == false, "the filler has its place saved and has started")

-- the core knows the part
check(Suite.MODULE_ADDONS.finder and Suite.MODULE_ADDONS.finder.addon == "MilkSuite_Finder", "the core lists the part")
local inOrder = false
for _, k in ipairs(Suite.MODULE_ORDER) do if k == "finder" then inOrder = true end end
check(inOrder, "Finder has a tab")
local declared = false
for _, d in ipairs(Suite.DATA) do if d.var == "MilkSuite_FinderDB" and d.module == "finder" then declared = true end end
check(declared, "the core keeps the data safe (Suite.DATA)")
local toc = ReadToc("MilkSuite_Finder")
check(toc.fields["X-MilkSuite-About"] == Suite.MODULE_ADDONS.finder.about, "About line matches the core")
check(Suite.MODULE_ADDONS.finder.about == "Search every item in the game, with real tooltips.", "About text")
check(not toc.fields.SavedVariables, "the part declares no saved tables itself")
local core = ReadToc("MilkSuite")
check(core.fields.SavedVariables:find("MilkSuite_FinderDB", 1, true) ~= nil, "core TOC declares MilkSuite_FinderDB")
check(core.fields["X-MilkSuite-Parts"]:find("MilkSuite_Finder", 1, true) ~= nil, "core TOC lists the part")

-- the key binding name
check(BINDING_NAME_MILKSUITE_FINDER_TOGGLE == "Open Finder", "the key binding has a name")

-- /find opens and closes the window
Slash("/find")
local w = _G.MilkSuite_FinderWindow
check(w and w:IsShown(), "/find opens the window")
Slash("/find")
check(w and not w:IsShown(), "/find again closes it")
Slash("/finder")
check(w and w:IsShown(), "/finder opens it too")
w:Hide()

-- the tab
Slash("/milk find")
check(MilkSuiteFrame and MilkSuiteFrame:IsShown() and Suite.db.lastTab == "finder", "/milk find opens the Finder tab")

-- the tab's settings
local page = FD_PAGE or {}
local FD = MilkSuite_Finder
check(AnyText("^Only items I've seen$") ~= nil, "the tab has \"Only items I've seen\"")
check(AnyText("Key Bindings") ~= nil, "and a hint about Key Bindings")
check(AnyText("^Finished: ") or AnyText("^Getting item names: ") or AnyText("^Counting the game's items: "), "and how far the list has got (2.4.2 progress line)")
local seenBox = FD.tabWidgets and FD.tabWidgets.seen
check(seenBox ~= nil, "the tick box is reachable")
if seenBox then
  seenBox:SetChecked(true); seenBox:Click()
  check(MilkSuite_FinderDB.settings.onlySeen == true, "ticking it turns on only-seen")
end
local rescan = FD.tabWidgets and FD.tabWidgets.rescan
check(rescan ~= nil, "a Rescan button")
local called = 0
local realRescan = FD.StartRescan
FD.StartRescan = function() called = called + 1; return realRescan() end
if rescan then
  POPUPS = {}
  rescan:Click()
  check(called == 0 and POPUPS[1] and POPUPS[1].key == "MILKSUITE_FINDER_RESCAN", "Rescan asks first")
  local dlg = StaticPopupDialogs.MILKSUITE_FINDER_RESCAN
  check(dlg and dlg.OnAccept, "the question has a Yes")
  if dlg and dlg.OnAccept then dlg.OnAccept() end
  check(called == 1, "Yes starts the rescan")
end
FD.StartRescan = realRescan

-- Reset all settings: settings go back, the list stays
MilkSuite_FinderDB.names[123] = "Kept Name"; MilkSuite_FinderDB.seen[123] = true
MilkSuite_FinderDB.settings.w = 700
Suite:ResetAllSettings()
check(MilkSuite_FinderDB.settings.w == 420 and MilkSuite_FinderDB.settings.onlySeen == false, "Reset all settings resets Finder's settings")
check(MilkSuite_FinderDB.names[123] == "Kept Name" and MilkSuite_FinderDB.seen[123], "and keeps the item list and seen items")

check(#ERRORS == 0, "no Lua errors" .. (ERRORS[1] and (": " .. ERRORS[1]) or ""))
out(fails == 0 and "ALL GOOD" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
