-- MilkSuite - GoldTrail module: "Last sold on AH" on item tooltips
-- Uses the Auction House sales GoldTrail already records from "Auction
-- successful" mail, from all your characters. Items never sold there get nothing.
local _ = ...
local Suite = MilkSuite   -- the core addon (loads first: ## Dependencies)
local GT = Suite:Module("gold")

-- The mail only gives the item's name; older records may hold a link.
local function NameOf(item)
  if type(item) ~= "string" then return nil end
  return item:match("|h%[(.-)%]|h") or item
end

-- name -> { when, each, key } for the newest sale of each item
local index

local function Better(cur, when) return not cur or when > cur.when end

local function Add(key, e)
  local name, delta, qty = NameOf(e[5]), e[3], tonumber(e[6]) or 1
  if not name or not delta or delta <= 0 or qty < 1 then return end
  local when = e[7] or e[1]
  if Better(index[name], when) then
    index[name] = { when = when, each = delta / qty, key = key }
  end
end

local function Build()
  index = {}
  for key, ch in pairs(GT.db and GT.db.chars or {}) do
    for _, e in ipairs(ch.events or {}) do
      if e[4] == "auction" then Add(key, e) end
    end
  end
end

-- Called by GT.AddEvent for each new sale (and the index is rebuilt when needed).
function GT.NoteAHSale(key, e)
  if index then Add(key, e) end
end

function GT.ForgetAHSales() index = nil end

-- The newest sale of an item by name: when, price each (copper), character key.
function GT.LastAHSale(name)
  if not name or not GT.db then return nil end
  if not index then Build() end
  return index[name]
end

local function CharName(key)
  local ch = GT.db.chars[key]
  return (ch and ch.name) or (key and key:match("^(.-) %- ")) or key
end

function GT.AHSaleLine(name)
  local s = GT.db and GT.db.settings
  if not s or not s.enabled or not s.ahTooltip then return nil end
  local sale = GT.LastAHSale(name)
  if not sale then return nil end
  local text = "|cffffd100Last sold on AH:|r "
  if s.ahTooltipDate then text = text .. date("%b %d", sale.when) .. ", " end
  text = text .. GT.Money(sale.each) .. " each"
  if s.ahTooltipChar and sale.key ~= GT.charKey then
    text = text .. " |cffaaaaaa(" .. tostring(CharName(sale.key)) .. ")|r"
  end
  return text
end

local function AddLine(tooltip, name)
  local ok, line = pcall(GT.AHSaleLine, name)
  if not ok then Suite:Error("GoldTrail", "tooltip: " .. tostring(line)); return end
  if line then
    tooltip:AddLine(line, 1, 1, 1)
    tooltip:Show()
  end
end

local function NameFromTooltip(tooltip, id)
  local info = (C_Item and C_Item.GetItemInfo) or GetItemInfo   -- this client only has C_Item's
  local name = id and info and info(id)
  if not name and tooltip.GetItem then name = tooltip:GetItem() end
  return name
end

-- Newer clients use the tooltip data processor; older ones OnTooltipSetItem.
if TooltipDataProcessor and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
  TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt, data)
    if data and data.id then AddLine(tt, NameFromTooltip(tt, data.id)) end
  end)
else
  pcall(function()
    for _, tt in ipairs({ GameTooltip, ItemRefTooltip }) do
      if tt then tt:HookScript("OnTooltipSetItem", function(self) AddLine(self, NameFromTooltip(self)) end) end
    end
  end)
end
