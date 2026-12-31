-- Mini Screen: keeps a copy of the bags, gold and chosen page, and hands the
-- strip a few bytes at a time: the page first, then whatever changed, then a
-- slice of everything (round and round), so an app that starts late, or
-- misses a frame, still catches up.
local _, MS = ...
local St = {}
MS.State = St

local R = MS.Strip.Record
local cur = { page = 1, gold = -1, bags = {}, items = {} }
local order = {}          -- every key, in the order the app should hear them
local queue, queued = {}, {}
local rr, sinceChange = 1, 0

local function Push(key)
    if queued[key] then return end
    queued[key] = true; queue[#queue + 1] = key
    sinceChange = 0
end

local function NumSlots(b)
    if C_Container and C_Container.GetContainerNumSlots then return C_Container.GetContainerNumSlots(b) or 0 end
    return GetContainerNumSlots and GetContainerNumSlots(b) or 0
end
local function ItemAt(b, s)
    if C_Container and C_Container.GetContainerItemInfo then
        local info = C_Container.GetContainerItemInfo(b, s)
        if info then return info.itemID or 0, info.stackCount or 1, info.quality or 0 end
        return 0, 0, 0
    end
    if GetContainerItemInfo then
        local _, count, _, quality, _, _, _, _, _, id = GetContainerItemInfo(b, s)
        if id then return id, count or 1, quality or 0 end
    end
    return 0, 0, 0
end
local function BagItem(b)
    if b == 0 then return 0 end
    local inv = C_Container and C_Container.ContainerIDToInventoryID and C_Container.ContainerIDToInventoryID(b)
        or (ContainerIDToInventoryID and ContainerIDToInventoryID(b))
    return inv and GetInventoryItemID and GetInventoryItemID("player", inv) or 0
end

local function RecordFor(key)
    if key == "G" then return R.gold(math.max(cur.gold, 0)) end
    local kind, b, s = key:match("^(%a)(%d+):?(%d*)$")
    b = tonumber(b)
    if kind == "B" then
        local bag = cur.bags[b]
        return R.bag(b, bag and bag.slots or 0, bag and bag.id or 0)
    end
    s = tonumber(s)
    local it = cur.items[key]
    if not it then return R.slot(b, s, 0, 0, 0) end
    return R.slot(b, s, it.id, it.count, it.q)
end

function St.Scan()
    local last = (NUM_BAG_SLOTS or 4)
    local newOrder = { "G" }
    local gold = GetMoney and GetMoney() or 0
    if gold ~= cur.gold then cur.gold = gold; Push("G") end
    local list = {}
    for b = 0, last do list[#list + 1] = b end
    -- The reagent bag, in games that have one (asked safely: older games don't know it).
    local reagent = (Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag) or 5
    if reagent > last then
        local ok, n = pcall(NumSlots, reagent)
        if ok and (n or 0) > 0 then list[#list + 1] = reagent end
    end
    for _, b in ipairs(list) do
        local okSlots, slots = pcall(NumSlots, b)
        slots = okSlots and slots or 0
        local okId, id = pcall(BagItem, b)
        id = okId and id or 0
        local was = cur.bags[b]
        local bagChanged = not was or was.slots ~= slots or was.id ~= id
        if bagChanged then
            if was then for s = slots + 1, was.slots do cur.items["S" .. b .. ":" .. s] = nil end end
            cur.bags[b] = { slots = slots, id = id }
            Push("B" .. b)
        end
        newOrder[#newOrder + 1] = "B" .. b
        for s = 1, slots do
            local key = "S" .. b .. ":" .. s
            newOrder[#newOrder + 1] = key
            local iid, count, q = ItemAt(b, s)
            local it = cur.items[key]
            if bagChanged or not it or it.id ~= iid or it.count ~= count or it.q ~= q then
                cur.items[key] = { id = iid, count = count, q = q }
                Push(key)
            end
        end
    end
    order = newOrder
    if rr > #order then rr = 1 end
end

function St.SetPage(n)
    n = tonumber(n) or 1
    if n ~= cur.page then cur.page = n; sinceChange = 0 end
end
function St.Page() return cur.page end
function St.Pending() return #queue end
function St.RoundDone() return #queue == 0 and sinceChange >= #order end

local function Add(bytes, rec)
    if #bytes + #rec > MS.Strip.CAPACITY then return false end
    for _, x in ipairs(rec) do bytes[#bytes + 1] = x end
    return true
end

function St.NextPayload()
    local bytes = {}
    Add(bytes, R.page(cur.page))
    while queue[1] do
        local key = queue[1]
        if not Add(bytes, RecordFor(key)) then return bytes end
        table.remove(queue, 1); queued[key] = nil
    end
    for _ = 1, #order do
        if not Add(bytes, RecordFor(order[rr])) then break end
        rr = rr % #order + 1
        sinceChange = sinceChange + 1
    end
    return bytes
end
