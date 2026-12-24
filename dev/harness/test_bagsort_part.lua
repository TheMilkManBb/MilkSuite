-- lua5.1 test_onebagsort.lua <addon dir> <harness dir with mockwow.lua>
arg[1] = arg[1]; dofile(arg[2] .. "/mockwow.lua")
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end

-- items: id -> name, quality, ilvl, maxStack, classID, subID
local ITEMS = {
  [1] = { "Hearthstone", 1, 1, 1, 15, 0 }, [2] = { "Linen Cloth", 1, 5, 20, 7, 5 },
  [3] = { "Minor Healing Potion", 1, 5, 5, 0, 1 }, [4] = { "Broken Fang", 0, 1, 10, 15, 0 },
  [5] = { "Copper Sword", 2, 10, 1, 2, 7 }, [6] = { "Peacebloom", 1, 5, 20, 7, 9 },
  [7] = { "Rusty Ring", 3, 20, 1, 4, 0 }, [8] = { "Wolf Meat", 1, 5, 10, 0, 5 },
}
local function link(id) return "|cffffffff|Hitem:" .. id .. "::|h[" .. ITEMS[id][1] .. "]|h|r" end
GetItemInfo = function(x)
  local id = type(x) == "number" and x or tonumber(tostring(x):match("item:(%d+)"))
  local i = ITEMS[id]; if not i then return end
  return i[1], link(id), i[2], i[3], 1, "", "", i[4], "", "", 1, i[5], i[6]
end
-- bags[bag][slot] = { id, count } ; locked slots ; cursor
BAGS, LOCK, CURSOR, PICKUPS = {}, {}, nil, {}
local function key(b, s) return b .. ":" .. s end
C_Container = {
  GetContainerNumSlots = function(b) return BAGS[b] and BAGS[b].n or 0 end,
  GetContainerItemInfo = function(b, s)
    local it = BAGS[b] and BAGS[b][s]; if not it then return nil end
    return { itemID = it.id, hyperlink = link(it.id), stackCount = it.count, isLocked = LOCK[key(b, s)] or false, quality = ITEMS[it.id][2], iconFileID = 1 }
  end,
  PickupContainerItem = function(b, s)
    PICKUPS[#PICKUPS + 1] = b
    if not CURSOR then
      if BAGS[b][s] then CURSOR = { b = b, s = s }; LOCK[key(b, s)] = true end
      return
    end
    local fb, fs = CURSOR.b, CURSOR.s; CURSOR = nil
    local src, dst = BAGS[fb][fs], BAGS[b][s]
    if dst and dst.id == src.id and ITEMS[src.id][4] > 1 and dst.count < ITEMS[src.id][4] then
      local room = ITEMS[src.id][4] - dst.count; local mv = math.min(room, src.count)
      dst.count = dst.count + mv; src.count = src.count - mv
      if src.count == 0 then BAGS[fb][fs] = nil end
    else
      BAGS[b][s], BAGS[fb][fs] = src, dst
    end
    LOCK[key(fb, fs)] = true; LOCK[key(b, s)] = true   -- the game unlocks them a moment later
  end,
  GetBagName = function(b) return b == 0 and "Backpack" or ("Test Bag " .. b) end,
}
function CursorHasItem() return CURSOR ~= nil end
function ClearCursor() if CURSOR then LOCK[key(CURSOR.b, CURSOR.s)] = nil; CURSOR = nil end end
function InCombatLockdown() return INCOMBAT end
function hooksecurefunc() end
Enum = { BagIndex = { ReagentBag = 5 } }
UISpecialFrames = {}; tinsert = table.insert
GameTooltip = CreateFrame("Frame", "GameTooltip")
CHAT = {}; DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) CHAT[#CHAT + 1] = m end }
SlashCmdList = SlashCmdList or {}

local function Fill(b, n, list) BAGS[b] = { n = n }; for s, it in pairs(list) do BAGS[b][s] = { id = it[1], count = it[2] } end end
local function Snapshot(b) local t = {} for s = 1, BAGS[b].n do local it = BAGS[b][s]; t[s] = it and (it.id .. "x" .. it.count) or "-" end return table.concat(t, " ") end
local function Total(b) local t = {} for s = 1, BAGS[b].n do local it = BAGS[b][s]; if it then t[it.id] = (t[it.id] or 0) + it.count end end return t end
local function SameTotals(a, c) for k, v in pairs(a) do if c[k] ~= v then return false end end for k, v in pairs(c) do if a[k] ~= v then return false end end return true end

-- separate bag windows like the game's
for i = 1, 6 do local f = CreateFrame("Frame", "ContainerFrame" .. i); f._id = i - 1; f.GetID = function(self) return self._id end; f.CloseButton = CreateFrame("Button", nil, f) end
ContainerFrameCombinedBags = CreateFrame("Frame", "ContainerFrameCombinedBags")
ContainerFrameCombinedBags.CloseButton = CreateFrame("Button", nil, ContainerFrameCombinedBags)

-- load the addon
local NS = {}
for _, f in ipairs({ "OneBagSort.lua", "UI.lua" }) do
  local chunk = assert(loadfile(arg[1] .. "/" .. f)); local ok, err = pcall(chunk, "MilkSuite_BagSort", NS); check(ok, "loads " .. f .. (ok and "" or (": " .. tostring(err))))
end
Fire("ADDON_LOADED", "MilkSuite_BagSort"); Fire("PLAYER_LOGIN")
local OBS = MilkSuite_BagSort

-- run the sort to the end: each tick the game unlocks what was moved before
local function Run(maxTicks)
  local runner
  for _, f in ipairs(AllFrames()) do if f._scripts.OnUpdate and f ~= OBS.buttonWatcher then runner = f end end
  local t = 0
  while runner and runner._scripts.OnUpdate and t < (maxTicks or 2000) do
    runner._scripts.OnUpdate(runner, 0.05); t = t + 1
    if t % 2 == 0 then LOCK = {} end
  end
  return t
end

Fill(0, 16, { [1] = {1,1}, [3] = {2,7}, [4] = {4,3}, [6] = {5,1}, [7] = {2,15}, [9] = {3,2}, [10] = {6,4}, [12] = {7,1}, [13] = {3,3}, [16] = {8,9} })
Fill(1, 8, { [2] = {2,5}, [5] = {4,1}, [8] = {1,1} })
Fill(2, 6, { [1] = {6,20}, [3] = {3,1} })
local other1, other2 = Snapshot(1), Snapshot(2)
local before0 = Total(0)
out("before: " .. Snapshot(0))

-- buttons: the watcher shows a bag's button while its window is open
local function Watch() OBS.buttonWatcher._scripts.OnUpdate(OBS.buttonWatcher, 0.3) end
for i = 1, 6 do _G["ContainerFrame" .. i]:Show() end
Watch()
check(ContainerFrame1.OneBagSortButton ~= nil and ContainerFrame1.OneBagSortButton:IsShown(), "sort button on each separate bag window")
check(ContainerFrame3.OneBagSortButton.num:GetText() == "2" and ContainerFrame1.OneBagSortButton.num:GetText() == "B", "buttons are labelled B, 2...")
local pt = ContainerFrame1.OneBagSortButton._points and ContainerFrame1.OneBagSortButton._points[1]
check(ContainerFrame1.OneBagSortButton:GetParent() == UIParent or ContainerFrame1.OneBagSortButton._parent == UIParent, "the button sits on the screen, not inside the bag's title bar")
ContainerFrame2:Hide(); Watch()
check(not ContainerFrame2.OneBagSortButton:IsShown() and ContainerFrame1.OneBagSortButton:IsShown(), "a closed bag's button goes away")
ContainerFrame2:Show(); Watch()
check(ContainerFrame2.OneBagSortButton:IsShown(), "and comes back when it opens")
ContainerFrame2._id = -2; Watch()
check(not ContainerFrame2.OneBagSortButton:IsShown(), "no button on the keyring")
ContainerFrame2._id = 1; Watch()
PICKUPS = {}
ContainerFrame1.OneBagSortButton:Click(); Run()
out("after:  " .. Snapshot(0))
local onlyBag0 = true; for _, b in ipairs(PICKUPS) do if b ~= 0 then onlyBag0 = false end end
check(onlyBag0 and #PICKUPS > 0, "the backpack's button only moved things inside the backpack (" .. #PICKUPS / 2 .. " moves)")
check(Snapshot(1) == other1 and Snapshot(2) == other2, "the other bags are exactly as they were")
check(SameTotals(before0, Total(0)), "nothing was lost: same items and counts in the backpack")
check(OBS.IsSorted(0), "the backpack is in order")
local s = Snapshot(0)
check(s:find("^3x5 8x9 5x1 7x1 2x20 2x2 6x4 1x1 4x3 %- %- %- %- %- %- %-$") ~= nil, "order: potions, food, weapon, ring, cloth, herb, hearthstone, junk last, free slots at the end")
check(not CURSOR, "nothing left on the cursor")
check(CHAT[#CHAT]:find("Backpack sorted"), "says it's done: " .. tostring(CHAT[#CHAT]))

-- already sorted: no moves
PICKUPS = {}; OBS.Sort(0); Run()
check(#PICKUPS == 0 and CHAT[#CHAT]:find("already in order"), "sorting a sorted bag does nothing")

-- combined bag (default): a small button for each bag
ContainerFrameCombinedBags:Show()
local col = {}
for _, f in ipairs(AllFrames()) do if f.bag ~= nil and f.num then col[#col + 1] = f end end
local shownCol = {}
for _, b in ipairs(col) do if b:IsVisible() then shownCol[#shownCol + 1] = b end end
check(#shownCol == 3, "merged bag: one small button for each of the 3 bags (" .. #shownCol .. ")")
local labels = {}
for _, b in ipairs(shownCol) do labels[#labels + 1] = b.num:GetText() end
check(table.concat(labels, " ") == "B 1 2", "buttons are labelled B, 1, 2: " .. table.concat(labels, " "))
Fill(2, 6, { [4] = {6,20}, [6] = {3,1} })
local b0, b1 = Snapshot(0), Snapshot(1); PICKUPS = {}
for _, b in ipairs(shownCol) do if b.bag == 2 then b:Click() end end
check(OBS.IsSorting(2), "clicking bag 2's button starts sorting bag 2")
Run()
local only2 = true; for _, x in ipairs(PICKUPS) do if x ~= 2 then only2 = false end end
check(only2 and Snapshot(0) == b0 and Snapshot(1) == b1 and Snapshot(2) == "3x1 6x20 - - - -", "bag 2's button sorted only bag 2: " .. Snapshot(2))
other2 = Snapshot(2)

-- the old single button with a list, when "a button for each bag" is off
OBS.db.eachBag = false; OBS.RefreshButtons()
check(not shownCol[1]:IsVisible(), "setting off: the small buttons hide")
local cb; for _, f in ipairs(AllFrames()) do if f._parent == ContainerFrameCombinedBags and f._scripts.OnClick and f ~= ContainerFrameCombinedBags.CloseButton and f.bag == nil then cb = f end end
check(cb ~= nil and cb:IsShown(), "setting off: the merged bag has one button with a list")
cb:Click()
local rows = MilkSuite_BagSortPicker.rows
check(#rows == 3 and rows[2].text:GetText() == "Test Bag 1", "picker lists the 3 bags this character has")
local b0 = Snapshot(0); PICKUPS = {}
rows[2]:Click(); Run()
local only1 = true; for _, b in ipairs(PICKUPS) do if b ~= 1 then only1 = false end end
check(only1 and Snapshot(0) == b0 and Snapshot(2) == other2, "picking Test Bag 1 sorted only that bag")
OBS.db.eachBag = true; OBS.RefreshButtons()
check(Snapshot(1) == "2x5 1x1 4x1 - - - - -", "Test Bag 1 in order: " .. Snapshot(1))

-- options: free slots first, by name, no stacking
OBS.db.emptyAtEnd = false; OBS.db.order = "name"; OBS.db.stack = false
Fill(3, 6, { [1] = {6,3}, [2] = {2,4}, [4] = {6,5}, [5] = {1,1} })
NUM_BAG_SLOTS = 4
OBS.Sort(3); Run()
check(Snapshot(3) == "- - 1x1 2x4 6x3 6x5" or Snapshot(3) == "- - 1x1 2x4 6x5 6x3", "by name, free slots first, part stacks left alone: " .. Snapshot(3))
OBS.db.emptyAtEnd = true; OBS.db.order = "type"; OBS.db.stack = true

-- stopping: combat, and holding an item
Fill(0, 16, { [16] = {1,1}, [1] = {4,1}, [2] = {5,1}, [3] = {3,1} })
OBS.Sort(0); INCOMBAT = true
local runner; for _, f in ipairs(AllFrames()) do if f._scripts.OnUpdate and f ~= OBS.buttonWatcher then runner = f end end
runner._scripts.OnUpdate(runner, 0.05); INCOMBAT = false
check(not OBS.IsSorting() and CHAT[#CHAT]:find("combat"), "stops when you enter combat")
CURSOR = { b = 2, s = 1 }
check(OBS.Sort(0) == false and CHAT[#CHAT]:find("holding"), "won't start while you're holding an item")
CURSOR = nil
-- a slot that never unlocks
OBS.Sort(0)
local t = 0; while OBS.IsSorting() and t < 400 do runner._scripts.OnUpdate(runner, 0.05); t = t + 1 end
check(not OBS.IsSorting() and CHAT[#CHAT]:find("locked"), "gives up if a slot stays locked: " .. tostring(CHAT[#CHAT]))
LOCK = {}

-- slash commands and the window
SlashCmdList.MILKSUITE_BAGSORT("")
check(MilkSuite_BagSortWindow and MilkSuite_BagSortWindow:IsShown(), "/obs opens the window")
SlashCmdList.MILKSUITE_BAGSORT("2"); Run()
check(OBS.IsSorted(2) and Snapshot(2) == "3x1 6x20 - - - -", "/obs 2 sorts bag 2: " .. Snapshot(2))
local eachCheck; for _, c in ipairs(MilkSuite_BagSortWindow.checks) do if c.key == "eachBag" then eachCheck = c end end
check(eachCheck ~= nil, "window has the 'a button for each bag' option")
SlashCmdList.MILKSUITE_BAGSORT("9")
check(CHAT[#CHAT]:find("no bag 9"), "/obs 9: there's no bag 9")
for _, c in ipairs(MilkSuite_BagSortWindow.checks) do if c.key == "buttons" then c:SetChecked(false); c:Click() end end
check(not ContainerFrame1.OneBagSortButton:IsShown() and OBS.db.buttons == false, "turning the bag buttons off hides them")

-- random bags: always ends sorted, nothing lost, other bags untouched
math.randomseed(7)
local bad = 0
for trial = 1, 200 do
  local n = math.random(4, 30); local list = {}
  for s = 1, n do if math.random() < 0.7 then local id = math.random(1, 8); list[s] = { id, math.random(1, ITEMS[id][4]) } end end
  Fill(4, n, list); local tot = Total(4); local o2 = Snapshot(2)
  OBS.db.order = OBS.ORDERS[trial % 3 + 1]; OBS.db.emptyAtEnd = trial % 2 == 0; OBS.db.stack = trial % 4 ~= 0
  OBS.Sort(4); Run(6000)
  if not (OBS.IsSorted(4) and SameTotals(tot, Total(4)) and Snapshot(2) == o2 and not CURSOR and not OBS.IsSorting()) then bad = bad + 1; out("  trial " .. trial .. ": " .. Snapshot(4)) end
end
check(bad == 0, "200 random bags with every option: all sorted, nothing lost (" .. bad .. " bad)")
local before = #CHAT
SlashCmdList.MILKSUITE_BAGSORT("debug")
local saw = false; for k = before + 1, #CHAT do if CHAT[k]:find("ContainerFrame1: bag 0, hooked true") then saw = true end end
check(saw, "/obs debug reports each open bag window: " .. tostring(CHAT[before + 1]))
check(#ERRORS == 0, "no Lua errors" .. (ERRORS[1] and (": " .. ERRORS[1]) or ""))
out(fails == 0 and "ALL GOOD" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
