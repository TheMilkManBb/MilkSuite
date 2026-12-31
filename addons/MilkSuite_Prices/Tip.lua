-- Price Check: the lines on every item's tooltip. Short on purpose:
--   AH        1g 20s usual (2 h ago, 14 up)
--   Vendor    35s - Auction it
local _, P = ...

P.CUT = 0.05          -- the auction house's cut of a sale
P.BETTER = 1.2        -- the auction must beat the vendor by a fifth to be worth the trouble

-- Money with the game's gold, silver and copper coins, like its own price lines.
local COIN = "|TInterface\\MoneyFrame\\UI-%sIcon:0:0:2:0|t"
local GOLD, SILVER, COPPER = COIN:format("Gold"), COIN:format("Silver"), COIN:format("Copper")
function P.Money(c)
    c = math.floor((c or 0) + 0.5)
    local g, s, cp = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
    local parts = {}
    if g > 0 then parts[#parts + 1] = g .. GOLD end
    if s > 0 then parts[#parts + 1] = s .. SILVER end
    if cp > 0 or #parts == 0 then parts[#parts + 1] = cp .. COPPER end
    return table.concat(parts, " ")
end
function P.Age(sec)
    if sec < 3600 then return math.max(1, math.floor(sec / 60)) .. " min ago" end
    if sec < 86400 then return math.floor(sec / 3600) .. " h ago" end
    return math.floor(sec / 86400) .. " d ago"
end

-- Soulbound and account-bound items can't go on the auction house.
local function Bound(tip)
    local name = tip.GetName and tip:GetName()
    if not name then return false end
    local bound = { ITEM_SOULBOUND or "Soulbound", ITEM_ACCOUNTBOUND or "Account Bound", ITEM_BNETACCOUNTBOUND or "Battle.net Account Bound",
        ITEM_BIND_QUEST or "Quest Item" }
    for i = 2, math.min(6, tip.NumLines and tip:NumLines() or 0) do
        local fs = _G[name .. "TextLeft" .. i]
        local t = fs and fs.GetText and fs:GetText()
        if t then for _, b in ipairs(bound) do if t == b then return true end end end
    end
    return false
end

-- The hint: what's left after the cut, against what a vendor pays.
function P.Hint(ah, vendor)
    if not ah or not vendor or vendor <= 0 then return nil end
    return (ah * (1 - P.CUT) > vendor * P.BETTER) and "Auction it" or "Vendor it"
end

function P.AddToTooltip(tip, id)
    local db = P.db
    id = tonumber(id)
    if not db or not db.show.tip or not id or not tip then return end
    if Bound(tip) then return end
    local info = GetItemInfo or (C_Item and C_Item.GetItemInfo)
    local vendor = info and select(11, info(id))
    vendor = tonumber(vendor) or 0
    local usual, age, count = P.Usual(id)
    local seen = P.Seen(id)
    local gold, grey = 1, 0.82
    if usual then
        if seen == "listed" then
            local lo = select(4, P.Usual(id))
            local cheapest = (lo and lo < usual) and (", cheapest " .. P.Money(lo)) or ""
            tip:AddDoubleLine("AH", P.Money(usual) .. " usual" .. cheapest .. " (" .. P.Age(age) .. ", " .. tostring(count or 0) .. " up)", gold, grey, 0, 1, 1, 1)
        else
            tip:AddDoubleLine("AH", "not listed in the last scan (went for " .. P.Money(usual) .. ")", gold, grey, 0, 0.7, 0.7, 0.7)
        end
    end
    if vendor > 0 and (usual or db.show.vendor) then
        local hint = db.show.hint and P.Hint(usual, vendor)
        tip:AddDoubleLine("Vendor", P.Money(vendor) .. (hint and (" - " .. hint) or ""), gold, grey, 0, 1, 1, 1)
    end
    if tip.Show and (usual or vendor > 0) then tip:Show() end
end

if TooltipDataProcessor and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt, data)
        if data and data.id then pcall(P.AddToTooltip, tt, data.id) end
    end)
else
    pcall(function()
        local function Hook(tt)
            tt:HookScript("OnTooltipSetItem", function(t)
                local _, link = t:GetItem()
                local id = link and tonumber(link:match("item:(%d+)"))
                if id then pcall(P.AddToTooltip, t, id) end
            end)
        end
        Hook(GameTooltip)
        if ItemRefTooltip then Hook(ItemRefTooltip) end
    end)
end
