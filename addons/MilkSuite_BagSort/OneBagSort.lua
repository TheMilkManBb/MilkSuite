--[[
    OneBagSort: sorts ONE bag at a time. The game's own sort button sorts
    every bag together, whether the bags are merged into one or shown apart.

    How a sort works
      1. (optional) Combine part stacks of the same item inside the bag.
      2. Work out the order the bag should be in, then move items one at a
         time with the cursor (pick up, put down), the same way you would by
         hand. After each move it waits until the game unlocks both slots.
    Only slots inside the chosen bag are touched; items never move to
    another bag. It stops if you enter combat, pick something up yourself,
    or a slot stays locked.

    /obs              open the window
    /obs <0-5>        sort that bag (0 = backpack, 1-4 = bags, 5 = reagent bag)
    /obs stop         stop a sort that's running
]]

local ADDON_NAME, OBS = ...
OBS = OBS or {}
_G.MilkSuite_BagSort = OBS

OBS.DEFAULTS = {
    order       = "type",   -- type, quality, name
    emptyAtEnd  = true,     -- free slots at the end of the bag
    junkLast    = true,     -- grey items at the end, before free slots
    stack       = true,     -- combine part stacks first
    buttons     = true,     -- sort button on each bag frame
    eachBag     = true,     -- merged bag: a small button for each bag (false = one button with a list)
}
OBS.ORDERS = { "type", "quality", "name" }
OBS.ORDER_TEXT = { type = "Type, then quality", quality = "Quality, then type", name = "Name (A to Z)" }

local db
local STEP_TIMEOUT = 3      -- seconds a move may stay locked before giving up
local STEP_GAP = 0.05       -- seconds between moves

function OBS.Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cff40c0ffOneBagSort|r: " .. tostring(msg))
end

------------------------------------------------------------------------
-- Bag functions (C_Container on newer clients, the old globals otherwise)
------------------------------------------------------------------------
local C = C_Container

function OBS.NumSlots(bag)
    local n
    if C and C.GetContainerNumSlots then n = C.GetContainerNumSlots(bag)
    elseif GetContainerNumSlots then n = GetContainerNumSlots(bag) end
    return tonumber(n) or 0
end

-- -> nil for an empty slot, else { id, link, count, locked, quality }
function OBS.SlotInfo(bag, slot)
    if C and C.GetContainerItemInfo then
        local i = C.GetContainerItemInfo(bag, slot)
        if not i then return nil end
        return { id = i.itemID, link = i.hyperlink, count = i.stackCount or 1, locked = i.isLocked, quality = i.quality }
    elseif GetContainerItemInfo then
        local tex, count, locked, quality, _, _, link, _, _, id = GetContainerItemInfo(bag, slot)
        if not tex and not link then return nil end
        return { id = id, link = link, count = count or 1, locked = locked, quality = quality }
    end
end

local function Pickup(bag, slot)
    if C and C.PickupContainerItem then C.PickupContainerItem(bag, slot) else PickupContainerItem(bag, slot) end
end

local function ItemInfo(item)
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local name, _, quality, ilvl, _, _, _, maxStack, _, _, _, classID, subID
    if get then name, _, quality, ilvl, _, _, _, maxStack, _, _, _, classID, subID = get(item) end
    if not classID then
        local inst = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
        if inst then
            local _, _, _, _, _, c, s = inst(item)
            classID, subID = c, s
        end
    end
    return name, quality, ilvl, maxStack, classID, subID
end

-- Bags this client has, in order: backpack, bags 1-4, reagent bag.
function OBS.Bags()
    local list = {}
    local last = NUM_BAG_SLOTS or 4
    local reagent = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
    for bag = 0, last do list[#list + 1] = bag end
    if reagent and reagent > last then list[#list + 1] = reagent end
    return list
end

function OBS.BagName(bag)
    if bag == 0 then return "Backpack" end
    local reagent = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
    local name
    if C_Container and C_Container.GetBagName then name = C_Container.GetBagName(bag)
    elseif GetBagName then name = GetBagName(bag) end
    if name and name ~= "" then return name end
    return bag == reagent and "Reagent bag" or ("Bag " .. bag)
end

------------------------------------------------------------------------
-- The order
------------------------------------------------------------------------
-- Item class order (classID): consumables first, then gear, then trade
-- goods and recipes, quest items and the rest.
local CLASS_RANK = { [0] = 1, [2] = 2, [4] = 3, [3] = 4, [8] = 5, [16] = 6, [7] = 7, [19] = 8,
    [9] = 9, [5] = 10, [1] = 11, [11] = 12, [6] = 13, [17] = 14, [13] = 15, [12] = 16, [15] = 17 }

local function NameOf(link, name)
    if name then return name end
    return link and link:match("%[(.-)%]") or ""
end

-- Same "what" means the two slots hold the same kind of item: the sort never
-- has to put one on the other, so stacks never merge by accident.
local function What(info) return tostring(info.link or info.id) end

function OBS.Key(info)
    local name, quality, ilvl, maxStack, classID, subID = ItemInfo(info.link or info.id)
    return {
        what = What(info),
        id = info.id or 0,
        name = NameOf(info.link, name):lower(),
        quality = info.quality or quality or 1,
        ilvl = ilvl or 0,
        class = CLASS_RANK[classID or -1] or 50,
        sub = subID or 0,
        maxStack = maxStack,
    }
end

local function Less(a, b)
    if db.junkLast and (a.quality == 0) ~= (b.quality == 0) then return b.quality == 0 end
    local function by(list)
        for _, f in ipairs(list) do
            local x, y = a[f[1]], b[f[1]]
            if x ~= y then if f[2] then return x > y else return x < y end end
        end
        return a.what < b.what
    end
    if db.order == "name" then
        return by({ { "name" }, { "quality", true }, { "id" } })
    elseif db.order == "quality" then
        return by({ { "quality", true }, { "class" }, { "sub" }, { "ilvl", true }, { "name" }, { "id" } })
    end
    return by({ { "class" }, { "sub" }, { "quality", true }, { "ilvl", true }, { "name" }, { "id" } })
end

-- Reads the bag: slots[i] = key or false (empty), plus whether anything is locked.
local function ReadBag(bag)
    local n, slots, locked = OBS.NumSlots(bag), {}, false
    for i = 1, n do
        local info = OBS.SlotInfo(bag, i)
        if info then
            if info.locked then locked = true end
            local k = OBS.Key(info)
            k.count = info.count
            slots[i] = k
        else
            slots[i] = false
        end
    end
    return slots, n, locked
end

-- What should be in each slot: a list of keys (false = empty).
function OBS.Plan(slots, n)
    local items = {}
    for i = 1, n do if slots[i] then items[#items + 1] = slots[i] end end
    table.sort(items, Less)
    local want, empty = {}, n - #items
    if db.emptyAtEnd then
        for i = 1, n do want[i] = items[i] or false end
    else
        for i = 1, n do want[i] = i > empty and items[i - empty] or false end
    end
    return want
end

local function Same(a, b)
    if not a or not b then return a == b end
    return a.what == b.what
end

-- The next move to make, or nil when the bag is in order.
--   -> from, to, why
function OBS.NextMove(bag)
    local slots, n = ReadBag(bag)
    if db.stack then
        -- the smallest part stack goes onto the biggest part stack of the same item
        local parts = {}
        for i = 1, n do
            local s = slots[i]
            if s and s.maxStack and s.maxStack > 1 and s.count < s.maxStack then
                parts[s.what] = parts[s.what] or {}
                table.insert(parts[s.what], i)
            end
        end
        local whats = {}
        for w, list in pairs(parts) do if #list > 1 then whats[#whats + 1] = w end end
        table.sort(whats)
        local w = whats[1]
        if w then
            local list = parts[w]
            table.sort(list, function(x, y)
                if slots[x].count ~= slots[y].count then return slots[x].count < slots[y].count end
                return x > y
            end)
            return list[1], list[#list], "stack"
        end
    end
    local want = OBS.Plan(slots, n)
    for p = 1, n do
        if not Same(slots[p], want[p]) and want[p] then
            -- take it from a slot that isn't already right, ideally one that wants what p has now
            local best
            for s = 1, n do
                if s ~= p and Same(slots[s], want[p]) and not Same(slots[s], want[s]) then
                    if Same(want[s], slots[p]) then return s, p, "order" end
                    best = best or s
                end
            end
            if best then return best, p, "order" end
        end
    end
    return nil
end

function OBS.IsSorted(bag)
    local saved = db.stack
    db.stack = false
    local from = OBS.NextMove(bag)
    db.stack = saved
    return from == nil
end

------------------------------------------------------------------------
-- Running a sort, one move at a time
------------------------------------------------------------------------
local runner = CreateFrame("Frame")
local job      -- { bag, moves, maxMoves, wait, waited, from, to }

local function Finish(msg)
    local bag = job and job.bag
    job = nil
    runner:SetScript("OnUpdate", nil)
    if msg then OBS.Print(msg) end
    if OBS.OnSortChanged then OBS.OnSortChanged(bag) end
end

function OBS.IsSorting(bag)
    if not job then return false end
    return bag == nil or job.bag == bag
end

local function Busy(bag, a, b)
    local x, y = OBS.SlotInfo(bag, a), OBS.SlotInfo(bag, b)
    return (x and x.locked) or (y and y.locked)
end

local function Step(_, elapsed)
    if not job then return end
    job.wait = job.wait - (elapsed or 0)
    if job.wait > 0 then return end
    if InCombatLockdown and InCombatLockdown() then return Finish("stopped: you're in combat.") end
    if job.from then
        -- waiting for the last move to finish
        if Busy(job.bag, job.from, job.to) or (CursorHasItem and CursorHasItem()) then
            job.waited = job.waited + math.max(elapsed or 0, STEP_GAP)
            if job.waited > STEP_TIMEOUT then
                if CursorHasItem and CursorHasItem() and ClearCursor then ClearCursor() end
                return Finish("stopped: a slot stayed locked. Try again in a moment.")
            end
            return
        end
        job.from, job.to = nil, nil
    end
    if CursorHasItem and CursorHasItem() then return Finish("stopped: you're holding an item.") end
    local from, to = OBS.NextMove(job.bag)
    if not from then
        local n = job.moves
        return Finish(OBS.BagName(job.bag) .. " sorted" .. (n > 0 and (" (" .. n .. " move" .. (n == 1 and "" or "s") .. ").") or ": it was already in order."))
    end
    if job.moves >= job.maxMoves then return Finish("stopped after " .. job.moves .. " moves; the bag kept changing.") end
    Pickup(job.bag, from)
    Pickup(job.bag, to)
    job.moves = job.moves + 1
    job.from, job.to, job.waited, job.wait = from, to, 0, STEP_GAP
end

function OBS.Sort(bag)
    bag = tonumber(bag)
    if not bag or OBS.NumSlots(bag) == 0 then
        OBS.Print("there's no bag " .. tostring(bag) .. ".")
        return false
    end
    if job then OBS.Print("already sorting " .. OBS.BagName(job.bag) .. ".") return false end
    if InCombatLockdown and InCombatLockdown() then OBS.Print("can't sort in combat.") return false end
    if CursorHasItem and CursorHasItem() then OBS.Print("put down the item you're holding first.") return false end
    local n = OBS.NumSlots(bag)
    job = { bag = bag, moves = 0, maxMoves = n * 3 + 20, wait = 0, waited = 0 }
    runner:SetScript("OnUpdate", Step)
    if OBS.OnSortChanged then OBS.OnSortChanged(bag) end
    return true
end

function OBS.Stop()
    if job then Finish("stopped.") end
end

------------------------------------------------------------------------
-- Start-up and the slash command
------------------------------------------------------------------------
runner:RegisterEvent("ADDON_LOADED")
runner:RegisterEvent("PLAYER_REGEN_DISABLED")
runner:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        MilkSuite_BagSortDB = type(MilkSuite_BagSortDB) == "table" and MilkSuite_BagSortDB or {}
        for k, v in pairs(OBS.DEFAULTS) do if MilkSuite_BagSortDB[k] == nil then MilkSuite_BagSortDB[k] = v end end
        if not OBS.ORDER_TEXT[MilkSuite_BagSortDB.order] then MilkSuite_BagSortDB.order = "type" end
        db = MilkSuite_BagSortDB
        OBS.db = db
        if OBS.SetUpUI then OBS.SetUpUI() end
    elseif event == "PLAYER_REGEN_DISABLED" and job then
        Finish("stopped: you're in combat.")
    end
end)

SLASH_MILKSUITE_BAGSORT1 = "/obs"
SLASH_MILKSUITE_BAGSORT2 = "/bagsort"
SlashCmdList.MILKSUITE_BAGSORT = function(msg)
    msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if msg == "stop" then OBS.Stop()
    elseif tonumber(msg) then OBS.Sort(tonumber(msg))
    elseif msg == "debug" then
        if OBS.Debug then OBS.Debug() end
    elseif msg == "help" then
        OBS.Print("/obs opens the window. /obs 0 sorts the backpack, /obs 1-4 a bag, /obs 5 the reagent bag. /obs stop stops. /obs debug reports what it sees on your bag windows.")
    elseif OBS.ToggleWindow then OBS.ToggleWindow()
    end
end
