-- MilkSuite - GoldTrail module: automatic daily notes
-- For every day, a note is pinned at that day's highest gold. It names the
-- item that made you the most money that day and whether it sold on the
-- auction house or to a vendor. Today's note moves as the high moves.
local _ = ...
local Suite = MilkSuite   -- the core addon (loads first: ## Dependencies)
local GT = Suite:Module("gold")
local DAY = 86400

local SRC_NAME = { auction = "Auction House", sell = "vendor" }

local function ItemName(item)
  if not item then return nil end
  return item:match("%[(.-)%]") or item
end
GT.ItemName = ItemName

-- Items sold between a and b, best first:
-- { name, link, total, qty, count, ah = copper, vendor = copper }
function GT.ItemSales(ch, a, b)
  local by, list = {}, {}
  local ev = ch.events
  for i = GT.FirstIndexAfter(ch, a), #ev do
    local e = ev[i]
    if e[1] >= b then break end
    if e[5] and e[3] and e[3] > 0 then
      local name = ItemName(e[5])
      local r = by[name]
      if not r then
        r = { name = name, link = e[5], total = 0, qty = 0, count = 0, ah = 0, vendor = 0 }
        by[name] = r
        list[#list + 1] = r
      end
      if e[5]:find("|H") then r.link = e[5] end
      r.total = r.total + e[3]
      r.qty = r.qty + (e[6] or 1)
      r.count = r.count + 1
      if e[4] == "auction" then r.ah = r.ah + e[3] else r.vendor = r.vendor + e[3] end
    end
  end
  table.sort(list, function(x, y) return x.total > y.total end)
  return list
end

-- Where an item's money came from, in words
function GT.SaleSource(r)
  if r.ah > 0 and r.vendor > 0 then
    return string.format("Auction House %s + vendor %s",
      GT.Money(r.ah, false, true), GT.Money(r.vendor, false, true))
  end
  return r.ah > 0 and "Auction House" or "vendor"
end

-- Highest balance reached in [a, b): time and amount
local function DayHigh(ch, a, b)
  local bal, idx = GT.BalanceAt(ch, a)
  local hiT, hiG = bal and a or nil, bal
  local ev = ch.events
  for i = (idx or 0) + 1, #ev do
    local e = ev[i]
    if e[1] >= b then break end
    if not hiG or e[2] >= hiG then hiT, hiG = e[1], e[2] end
  end
  return hiT, hiG
end

local function NoteText(high, top)
  local txt = "Daily high: " .. GT.Money(high, false, true)
  if top then
    txt = txt .. string.format(". Top item: %s%s for %s (%s)",
      top.link or top.name, top.qty > 1 and (" x" .. top.qty) or "",
      GT.Money(top.total, false, true), GT.SaleSource(top))
  else
    txt = txt .. ". No items sold."
  end
  return txt
end

local function FindAuto(ch, dayStart)
  for _, n in ipairs(ch.notes) do
    if n.auto and n.day == dayStart then return n end
  end
end

-- Create or move the auto note for one day
local function UpdateDay(ch, a, b)
  local s = GT.db.settings
  ch.autoDismissed = ch.autoDismissed or {}
  if ch.autoDismissed[a] then return end
  local existing = FindAuto(ch, a)
  local sales = GT.ItemSales(ch, a, b)
  local top = sales[1]
  local hiT, hiG = DayHigh(ch, a, b)
  if not hiT or (not top and not s.autoNotesNoSales) or hiT < a then
    if existing then GT.DeleteNote(existing, ch); ch.autoDismissed[a] = nil end
    return
  end
  local n = existing
  if not n then
    n = { auto = true, day = a }
    table.insert(ch.notes, n)
  end
  n.t, n.g = hiT, hiG
  n.text = NoteText(hiG, top)
  n.top = {}
  for i = 1, math.min(3, #sales) do
    local r = sales[i]
    n.top[i] = { name = r.name, link = r.link, total = r.total, qty = r.qty, src = GT.SaleSource(r) }
  end
  table.sort(ch.notes, function(x, y) return x.t < y.t end)
end

-- onlyToday = true just refreshes today's note (cheap, used after each sale)
function GT.UpdateAutoNotes(ch, onlyToday)
  if not GT.db or not GT.db.settings.autoNotes then return end
  ch = ch or GT.char
  local today = GT.DayStart()
  local tNow = GT.Now()
  UpdateDay(ch, today, tNow + 1)
  if onlyToday then return end
  local first = ch.events[1]
  if not first then return end
  local a = today - DAY
  local oldest = math.max(first[1] - DAY, tNow - GT.db.settings.retentionDays * DAY)
  while a + DAY > oldest do
    UpdateDay(ch, a, a + DAY)
    a = a - DAY
  end
end

-- Remove every auto note (when the option is turned off)
function GT.ClearAutoNotes(ch)
  ch = ch or GT.char
  local keep = {}
  for _, n in ipairs(ch.notes) do
    if not n.auto then keep[#keep + 1] = n end
  end
  ch.notes = keep
end

-- When the day changes, finish yesterday's note and start today's
local lastDay
function GT.CheckDayRollover()
  local d = GT.DayStart()
  if lastDay and d ~= lastDay then GT.UpdateAutoNotes(GT.char, false) end
  lastDay = d
end
