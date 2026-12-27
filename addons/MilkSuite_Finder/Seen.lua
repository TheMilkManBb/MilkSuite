-- Finder: remembers the items you come across (bags, bank, loot, pointing
-- at one), for the "Only items I've seen" setting.
local _, FD = ...

function FD.Saw(id, name)
    id = tonumber(id)
    local db = FD.db
    if not (db and id and id > 0) then return end
    db.seen[id] = true
    if db.names[id] then return end
    name = name or FD.CachedName(id)
    if name then FD.Store(id, name) else FD.Want(id) end
end

local function SlotID(bag, slot)
    if C_Container and C_Container.GetContainerItemID then return C_Container.GetContainerItemID(bag, slot) end
    if C_Container and C_Container.GetContainerItemInfo then
        local info = C_Container.GetContainerItemInfo(bag, slot)
        return info and info.itemID
    end
    if GetContainerItemID then return GetContainerItemID(bag, slot) end
end

local function Slots(bag)
    if C_Container and C_Container.GetContainerNumSlots then return C_Container.GetContainerNumSlots(bag) or 0 end
    return GetContainerNumSlots and GetContainerNumSlots(bag) or 0
end

local function ScanBags(list)
    for _, bag in ipairs(list) do
        for slot = 1, Slots(bag) do
            local id = SlotID(bag, slot)
            if id then FD.Saw(id) end
        end
    end
end

local BAGS = { 0, 1, 2, 3, 4, 5 }
local BANK = { -1, 5, 6, 7, 8, 9, 10, 11, 12 }

local function OnTooltip(tt, data)
    if data and data.id then FD.Saw(data.id) return end
    if tt and tt.GetItem then
        local _, link = tt:GetItem()
        local id = link and link:match("item:(%d+)")
        if id then FD.Saw(id) end
    end
end

if TooltipDataProcessor and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, OnTooltip)
else
    pcall(function()
        for _, tt in ipairs({ GameTooltip, ItemRefTooltip }) do
            if tt then tt:HookScript("OnTooltipSetItem", function(self) OnTooltip(self) end) end
        end
    end)
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("BAG_UPDATE_DELAYED")
f:RegisterEvent("BANKFRAME_OPENED")
f:RegisterEvent("CHAT_MSG_LOOT")
f:SetScript("OnEvent", function(_, event, a1, a2)
    if not FD.db then return end
    if event == "PLAYER_ENTERING_WORLD" then
        if a1 then ScanBags(BAGS) end      -- the first time in, not every loading screen
    elseif event == "BAG_UPDATE_DELAYED" then
        ScanBags(BAGS)
    elseif event == "BANKFRAME_OPENED" then
        ScanBags(BANK)
    elseif event == "CHAT_MSG_LOOT" and type(a1) == "string" then
        for id, name in a1:gmatch("|Hitem:(%d+)[^|]*|h%[(.-)%]|h") do FD.Saw(id, name) end
    end
end)
