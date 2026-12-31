-- MilkSuite - GoldTrail module: core tracking, storage and stats
-- Everything is stored by real time (time()), never by login, so /reload
-- and relogging never reset your numbers.

local _ = ...
local Suite = MilkSuite   -- the core addon (loads first: ## Dependencies)
local GT = Suite:Module("gold", {
  title = "GoldTrail",
  icon  = "Interface\\Icons\\INV_Misc_Coin_01",
})

GT.VERSION = "1.2.0"
local DAY = 86400

---------------------------------------------------------------------------
-- Defaults
---------------------------------------------------------------------------
local DEFAULTS = {
  enabled      = true,      -- MilkSuite: the module's on/off switch
  periodMode   = "rolling", -- "rolling" (last N hours) or "daily" (resets at a set hour)
  periodHours  = 24,
  resetHour    = 0,         -- local hour for "daily" mode
  pauseAFK     = true,      -- AFK time does not count toward played time
  charSort     = "gold",    -- the character list: "gold", "name", "class", "level" or "recent"
  retentionDays = 90,
  clock24      = false,
  compactMoney = false,
  minimap      = false,     -- MilkSuite has its own button; General tab turns module buttons on
  minimapAngle = 215,
  ticker       = false,
  tickerLocked = false,
  tickerShow   = "net",     -- what the mini ticker shows: "net" (profit/loss this period), "gph" (gold per hour), "have" (gold you have)
  goal         = 0,         -- copper, 0 = off
  -- graph
  graphHours   = 24,        -- 0 = everything
  graphPlayedAxis = false,
  graphNotes   = true,
  graphOffline = true,
  lineThickness = 2,
  lineColor    = "gold",
  endIcon      = "Interface\\Icons\\INV_Misc_Coin_01",
  endIconCustom = "partyguy", -- your picture in Media\\partyguy.tga
  endIconSize  = 40,
  endIconPulse = true,
  endIconRound = false,
  -- automatic daily notes
  autoNotes    = true,      -- note at each day's high point naming the top-selling item
  autoNotesNoSales = false, -- also mark the high on days with no item sales
  -- item tooltips
  ahTooltip     = true,     -- "Last sold on AH" line on items one of your characters sold there
  ahTooltipDate = true,     -- ...with the day it sold
  ahTooltipChar = true,     -- ...with which character sold it (when it wasn't this one)
}
GT.DEFAULTS = DEFAULTS

-- Category codes for where money came from / went
GT.CATS = {
  { key = "loot",    name = "Looted",        color = { 1.00, 0.82, 0.00 } },
  { key = "quest",   name = "Quests",        color = { 0.95, 0.85, 0.35 } },
  { key = "sell",    name = "Vendor sales",  color = { 0.40, 0.85, 0.40 } },
  { key = "buy",     name = "Vendor buys",   color = { 0.90, 0.45, 0.30 } },
  { key = "repair",  name = "Repairs",       color = { 0.85, 0.35, 0.35 } },
  { key = "mail",    name = "Mail",          color = { 0.55, 0.75, 1.00 } },
  { key = "auction", name = "Auction house", color = { 0.70, 0.55, 1.00 } },
  { key = "trade",   name = "Trades",        color = { 0.35, 0.90, 0.85 } },
  { key = "taxi",    name = "Flights",       color = { 0.60, 0.80, 0.95 } },
  { key = "train",   name = "Training",      color = { 1.00, 0.60, 0.20 } },
  { key = "gbank",   name = "Guild bank",    color = { 0.40, 1.00, 0.60 } },
  { key = "offline", name = "While offline", color = { 0.60, 0.60, 0.60 } },
  { key = "other",   name = "Other",         color = { 0.80, 0.80, 0.80 } },
}
GT.CAT_BY_KEY = {}
for _, c in ipairs(GT.CATS) do GT.CAT_BY_KEY[c.key] = c end

---------------------------------------------------------------------------
-- Money formatting
---------------------------------------------------------------------------
local GOLD_ICON   = "|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:1:0|t"
local SILVER_ICON = "|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:1:0|t"
local COPPER_ICON = "|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:1:0|t"

local function commas(n)
  local s = tostring(math.floor(n))
  local k
  repeat s, k = s:gsub("^(%d+)(%d%d%d)", "%1,%2") until k == 0
  return s
end
GT.Commas = commas

-- Full money string with coin icons. signed=true adds +/- and color.
function GT.Money(copper, signed, compact)
  copper = math.floor((copper or 0) + 0.5)
  if compact == nil then compact = GT.db and GT.db.settings.compactMoney end
  local neg = copper < 0
  local c = math.abs(copper)
  local g, s, cc = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
  local out
  if compact and g > 0 then
    out = commas(g) .. GOLD_ICON
  else
    local parts = {}
    if g > 0 then parts[#parts + 1] = commas(g) .. GOLD_ICON end
    if s > 0 or (g > 0 and cc > 0) then parts[#parts + 1] = s .. SILVER_ICON end
    if cc > 0 or #parts == 0 then parts[#parts + 1] = cc .. COPPER_ICON end
    out = table.concat(parts, " ")
  end
  if signed then
    if neg then return "|cffff5555-" .. out .. "|r"
    elseif copper > 0 then return "|cff55ff55+" .. out .. "|r"
    else return "|cffaaaaaa" .. out .. "|r" end
  end
  return (neg and "-" or "") .. out
end

-- Short plain text, for graph axes: "12.3k g", "450g", "12s 30c"
function GT.MoneyShort(copper)
  copper = math.floor(copper + 0.5)
  local neg = copper < 0
  local c = math.abs(copper)
  local g = c / 10000
  local s
  if g >= 100000 then s = string.format("%.0fk g", g / 1000)
  elseif g >= 10000 then s = string.format("%.1fk g", g / 1000)
  elseif g >= 100 then s = string.format("%dg", math.floor(g + 0.5))
  elseif g >= 1 then s = string.format("%.1fg", g)
  else s = string.format("%ds %dc", math.floor(c / 100), c % 100) end
  return (neg and "-" or "") .. s
end

function GT.Duration(sec)
  sec = math.max(0, math.floor(sec or 0))
  local d = math.floor(sec / DAY)
  local h = math.floor(sec / 3600) % 24
  local m = math.floor(sec / 60) % 60
  if d > 0 then return string.format("%dd %dh", d, h) end
  if h > 0 then return string.format("%dh %02dm", h, m) end
  return string.format("%dm", m)
end

function GT.TimeText(t, withDate)
  local clock = (GT.db and GT.db.settings.clock24) and "%H:%M" or "%I:%M %p"
  local s = date(withDate and ("%b %d " .. clock) or clock, math.floor(t or time()))
  return (s:gsub(" 0(%d:)", " %1"):gsub("^0(%d:)", "%1"))
end

---------------------------------------------------------------------------
-- Storage
---------------------------------------------------------------------------
local function CopyDefaults(dst, src)
  for k, v in pairs(src) do
    if dst[k] == nil then dst[k] = v end
  end
end

function GT.CharKey()
  local name = UnitName("player") or "Unknown"
  local realm = GetRealmName and GetRealmName() or ""
  return name .. " - " .. realm
end

-- Where this character's history lives. Two of your characters can have the same name and realm
-- (before 2.5.1 they then shared one history), so each record also keeps the game's own id for the
-- character. An older record with no id goes to the first character of that name to log in;
-- another one with the same name gets a record of its own.
function GT.PickKey(chars)
  local base = GT.CharKey()
  local guid = UnitGUID and UnitGUID("player")
  if not guid then return base end
  for k, c in pairs(chars) do if c.guid == guid then return k end end
  local c = chars[base]
  if not c or not c.guid then return base end
  local key, n = base .. " #" .. tostring(guid):sub(-6), 2
  while chars[key] and chars[key].guid ~= guid do key = base .. " #" .. tostring(guid):sub(-6) .. "-" .. n; n = n + 1 end
  return key
end

-- "All characters": one view of everything, added up. Made fresh when asked (never saved).
GT.ALL = "*all*"
local allCache, allAt = nil, -1
function GT.AllChars()
  local t = time()
  if allCache and t - allAt < 2 then return allCache end
  local keys = {}
  for k in pairs(GT.db.chars) do keys[#keys + 1] = k end
  table.sort(keys)
  local ev, segs, notes, owner, money = {}, {}, {}, {}, 0
  for _, k in ipairs(keys) do
    local c = GT.db.chars[k]
    money = money + (c.money or 0)
    for _, e in ipairs(c.events or {}) do ev[#ev + 1] = { e = e, k = k } end
    for _, sg in ipairs(c.segs or {}) do segs[#segs + 1] = { sg[1], sg[2] } end
    for _, n in ipairs(c.notes or {}) do notes[#notes + 1] = n; owner[n] = c end
  end
  table.sort(ev, function(a, b) if a.e[1] ~= b.e[1] then return a.e[1] < b.e[1] end return a.k < b.k end)
  -- the balance after each event: every character's last known balance, added up
  local last, total, merged = {}, 0, {}
  for i, x in ipairs(ev) do
    local e = x.e
    total = total - (last[x.k] or 0) + (e[2] or 0)
    last[x.k] = e[2] or 0
    merged[i] = { e[1], total, e[3], e[4], e[5], e[6] }
  end
  -- played time: when any of them was online
  table.sort(segs, function(a, b) return a[1] < b[1] end)
  local joined = {}
  for _, sg in ipairs(segs) do
    local top = joined[#joined]
    if top and sg[1] <= top[2] then top[2] = math.max(top[2], sg[2]) else joined[#joined + 1] = sg end
  end
  if GT.IsCounting() and joined[#joined] then joined[#joined][2] = math.max(joined[#joined][2], t) end
  table.sort(notes, function(a, b) return a.t < b.t end)
  allCache = { all = true, name = "All characters", realm = "", events = merged, segs = joined, notes = notes, noteOwner = owner, money = money }
  allAt = t
  return allCache
end
function GT.ForgetAll() allCache = nil end

function GT.InitDB()
  MilkSuite_GoldDB = MilkSuite_GoldDB or {}
  local db = MilkSuite_GoldDB
  db.version = 1
  db.settings = db.settings or {}
  CopyDefaults(db.settings, DEFAULTS)
  db.chars = db.chars or {}
  GT.db = db

  local key = GT.PickKey(db.chars)
  local ch = db.chars[key]
  if not ch then
    ch = { events = {}, segs = {}, notes = {} }
    db.chars[key] = ch
  end
  ch.events = ch.events or {}
  ch.segs = ch.segs or {}
  ch.notes = ch.notes or {}
  ch.name = UnitName("player")
  ch.realm = GetRealmName and GetRealmName() or ""
  local _, class = UnitClass("player")
  ch.class = class
  ch.guid = UnitGUID and UnitGUID("player") or ch.guid
  ch.level = UnitLevel and UnitLevel("player") or ch.level
  local race = UnitRace and UnitRace("player")
  if race then ch.race = race end
  ch.faction = UnitFactionGroup and UnitFactionGroup("player") or nil
  GT.char = ch
  GT.charKey = key
  GT.viewKey = key
end

-- The character currently shown in the window (can be an alt)
function GT.ViewChar()
  if GT.viewKey == GT.ALL and GT.db then return GT.AllChars() end
  return (GT.db and GT.db.chars[GT.viewKey]) or GT.char
end

---------------------------------------------------------------------------
-- Played-time segments
-- segs = { {s, e}, ... } each one a stretch of time you were online and
-- (optionally) not AFK. A /reload continues the previous segment.
---------------------------------------------------------------------------
local RELOAD_GAP = 180   -- a gap shorter than this joins segments together
local curSeg

local function now() return time() end
GT.Now = now

local function OpenSegment(t)
  local segs = GT.char.segs
  local last = segs[#segs]
  if last and t - last[2] <= RELOAD_GAP then
    curSeg = last
    last[2] = t
  else
    curSeg = { t, t }
    segs[#segs + 1] = curSeg
  end
end

local function CloseSegment(t)
  if curSeg then
    curSeg[2] = t
    curSeg = nil
  end
end

function GT.IsCounting() return curSeg ~= nil end

-- The game sometimes hides your AFK status from addons (a "secret value").
-- Testing a hidden value is an error, so the last status it did show is used.
local issecret = issecretvalue or function() return false end
local lastAFK = false
local function IsAFK()
  if not UnitIsAFK then return false end
  local v = UnitIsAFK("player")
  if not issecret(v) then lastAFK = v and true or false end
  return lastAFK
end

function GT.Heartbeat()
  if not GT.char or not GT.db.settings.enabled then return end
  local t = now()
  local afk = GT.db.settings.pauseAFK and IsAFK()
  if afk then
    CloseSegment(t)
  else
    if not curSeg then OpenSegment(t) else curSeg[2] = t end
  end
  GT.char.lastSeen = t
  -- A change no money event told us about is recorded like any other (never
  -- written over silently). A 0 read is not trusted here: the game reports 0
  -- while logging out and for a moment after logging in.
  GT.CheckMoney(false)
end

-- Seconds of played time between a and b
function GT.ActiveBetween(ch, a, b)
  local total = 0
  local segs = ch.segs
  local tNow = now()
  for i = #segs, 1, -1 do
    local s, e = segs[i][1], segs[i][2]
    if ch == GT.char and segs[i] == curSeg then e = tNow end
    -- segments are in time order, so everything earlier is outside too
    if e < a then break end
    local lo, hi = math.max(s, a), math.min(e, b)
    if hi > lo then total = total + (hi - lo) end
  end
  return total
end

---------------------------------------------------------------------------
-- Money events: { t, balance, delta, category }
---------------------------------------------------------------------------
local ctxOpen, ctxSeen = {}, {}
local lastQuestTurnIn, lastLootMsg, lastRepair = 0, 0, 0

local function SetCtx(key, open)
  ctxOpen[key] = open or nil
  ctxSeen[key] = GetTime()
end

local function Recent(key, secs)
  return ctxOpen[key] or (ctxSeen[key] and GetTime() - ctxSeen[key] <= (secs or 2))
end

local function Classify(delta)
  local t = GetTime()
  if t - lastQuestTurnIn <= 3 and delta > 0 then return "quest" end
  if Recent("trade", 3) then return "trade" end
  -- The mailbox often stands by the auction house. Mail can only cost postage or a COD payment, so
  -- money going out while the auction house is open (or just closed) is the auction house's.
  if delta < 0 and Recent("auction") then return "auction" end
  if Recent("mail") then return "mail" end
  if Recent("auction") then return "auction" end
  if Recent("gbank") then return "gbank" end
  if delta < 0 and t - lastRepair <= 3 then return "repair" end
  if Recent("merchant") then return delta > 0 and "sell" or "buy" end
  if delta > 0 and (t - lastLootMsg <= 2 or ctxOpen.loot) then return "loot" end
  if Recent("taxi", 5) and delta < 0 then return "taxi" end
  if Recent("trainer") and delta < 0 then return "train" end
  if Recent("quest", 3) and delta > 0 then return "quest" end
  return "other"
end

-- event = { time, balance, delta, category, item (link or name), quantity }
-- soldAt: for an Auction House sale, when it sold (the mail can be taken days later)
function GT.AddEvent(balance, delta, cat, t, item, qty, soldAt)
  local ev = GT.char.events
  ev[#ev + 1] = { t or now(), balance, delta, cat, item, qty, soldAt }
  GT.char.money = balance
  if cat == "auction" and item then GT.NoteAHSale(GT.charKey, ev[#ev]) end
end

---------------------------------------------------------------------------
-- Which item was sold? Vendor sales come from bag clicks / drags while a
-- merchant is open; auction sales come from "Auction successful" mail.
---------------------------------------------------------------------------
local vendorQ, mailQ = {}, {}
local cursorItem

local function PopRecent(q, secs)
  local tNow = GetTime()
  while q[1] and tNow - q[1].at > secs do table.remove(q, 1) end
  return table.remove(q, 1)
end

local function BagItem(bag, slot)
  local link, count
  if C_Container and C_Container.GetContainerItemLink then
    link = C_Container.GetContainerItemLink(bag, slot)
    local info = C_Container.GetContainerItemInfo and C_Container.GetContainerItemInfo(bag, slot)
    count = type(info) == "table" and info.stackCount or nil
  elseif GetContainerItemLink then
    link = GetContainerItemLink(bag, slot)
    local _, c = GetContainerItemInfo(bag, slot)
    count = c
  end
  return link, count or 1
end

local function OnUseBagItem(bag, slot)
  if not ctxOpen.merchant then return end
  local link, count = BagItem(bag, slot)
  if link then vendorQ[#vendorQ + 1] = { item = link, qty = count, at = GetTime() } end
end

local function OnPickupBagItem(bag, slot)
  local link, count = BagItem(bag, slot)
  if link then cursorItem = { item = link, qty = count, at = GetTime() } end
end

local AH_SUBJECT
local function OnTakeMail(index)
  if not index then return end
  local name, qty
  if GetInboxInvoiceInfo then
    local invoiceType, itemName = GetInboxInvoiceInfo(index)
    if invoiceType == "seller" and itemName then name = itemName end
  end
  local subject, daysLeft
  if GetInboxHeaderInfo then
    local _, _, _, subj, _, _, days = GetInboxHeaderInfo(index)
    subject, daysLeft = subj, tonumber(days)
  end
  if subject then
    if not AH_SUBJECT and AUCTION_SOLD_MAIL_SUBJECT then
      AH_SUBJECT = "^" .. AUCTION_SOLD_MAIL_SUBJECT:gsub("([%%%(%)%.%-%+%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", "(.+)") .. "$"
    end
    local fromSubject = AH_SUBJECT and subject:match(AH_SUBJECT)
    if fromSubject then
      local n, q = fromSubject:match("^(.-)%s*%((%d+)%)$")
      if n then name = name or n; qty = tonumber(q) else name = name or fromSubject end
    end
  end
  if name then
    local n, q = name:match("^(.-)%s*%((%d+)%)$")
    if n then name, qty = n, qty or tonumber(q) end
    -- "Auction successful" mail lasts 30 days, so the days left say when it sold
    local soldAt = daysLeft and daysLeft <= 30 and math.floor(now() - (30 - daysLeft) * DAY) or nil
    mailQ[#mailQ + 1] = { item = name, qty = qty or 1, at = GetTime(), soldAt = soldAt }
  end
end

local function HookSaleTracking()
  if not hooksecurefunc then return end
  local function hook(tbl, fname, fn)
    if tbl then
      if tbl[fname] then pcall(hooksecurefunc, tbl, fname, fn) end
    elseif _G[fname] then
      pcall(hooksecurefunc, fname, fn)
    end
  end
  hook(C_Container, "UseContainerItem", OnUseBagItem)
  hook(C_Container, "PickupContainerItem", OnPickupBagItem)
  if not (C_Container and C_Container.UseContainerItem) then hook(nil, "UseContainerItem", OnUseBagItem) end
  if not (C_Container and C_Container.PickupContainerItem) then hook(nil, "PickupContainerItem", OnPickupBagItem) end
  hook(nil, "TakeInboxMoney", OnTakeMail)
  hook(nil, "AutoLootMailItem", OnTakeMail)
end

-- The last balance we recorded (from the history, so a bad value stored by an
-- older version can't cause a jump).
function GT.LastBalance(ch)
  ch = ch or GT.char
  local ev = ch and ch.events
  local last = ev and ev[#ev]
  return (last and last[2]) or (ch and ch.money)
end

local waitingForMoney   -- logged in while the game still said 0 gold

-- fromEvent: PLAYER_MONEY told us it changed, so even 0 is real.
function GT.CheckMoney(fromEvent)
  if not GT.char or not GT.db.settings.enabled then return end
  local m = GetMoney()
  local prev = GT.LastBalance()
  if waitingForMoney then
    if m == 0 and GetTime() - waitingForMoney < 30 then return end
    waitingForMoney = nil
    if prev and m ~= prev then GT.AddEvent(m, m - prev, "offline") end
    GT.char.money = m
    if GT.OnDataChanged then GT.OnDataChanged() end
    return
  end
  if m == 0 and prev and prev > 0 and not fromEvent then return end
  if prev and m ~= prev then GT.OnMoney() end
end

function GT.OnMoney()
  if not GT.char or not GT.db.settings.enabled then return end
  local m = GetMoney()
  local prev = GT.LastBalance() or m
  local d = m - prev
  if d == 0 then return end
  local cat = Classify(d)
  local item, qty, soldAt
  if d > 0 and cat == "sell" then
    local s = PopRecent(vendorQ, 3)
    if not s and cursorItem and GetTime() - cursorItem.at <= 15 then s = cursorItem; cursorItem = nil end
    if s then item, qty = s.item, s.qty end
  elseif d > 0 and cat == "mail" then
    local s = PopRecent(mailQ, 5)
    if s then item, qty, cat, soldAt = s.item, s.qty, "auction", s.soldAt end
  end
  GT.AddEvent(m, d, cat, nil, item, qty, soldAt)
  if item and GT.UpdateAutoNotes then GT.UpdateAutoNotes(GT.char, true) end
  if GT.OnDataChanged then GT.OnDataChanged() end
end

-- Balance just after time t (nil if nothing recorded before t)
function GT.BalanceAt(ch, t)
  local ev = ch.events
  local lo, hi, found = 1, #ev, nil
  while lo <= hi do
    local mid = math.floor((lo + hi) / 2)
    if ev[mid][1] <= t then found = mid; lo = mid + 1 else hi = mid - 1 end
  end
  return found and ev[found][2] or nil, found
end

-- First event index with time >= t
function GT.FirstIndexAfter(ch, t)
  local ev = ch.events
  local lo, hi, ans = 1, #ev, #ev + 1
  while lo <= hi do
    local mid = math.floor((lo + hi) / 2)
    if ev[mid][1] >= t then ans = mid; hi = mid - 1 else lo = mid + 1 end
  end
  return ans
end

---------------------------------------------------------------------------
-- Periods and stats
---------------------------------------------------------------------------
-- Start time of the current tracking period
function GT.PeriodStart(t)
  t = t or now()
  local s = GT.db.settings
  if s.periodMode == "daily" then
    local d = date("*t", t)
    d.hour, d.min, d.sec = s.resetHour, 0, 0
    local r = time(d)
    if r > t then r = r - DAY end
    return r
  end
  return t - s.periodHours * 3600
end

function GT.PeriodLabel()
  local s = GT.db.settings
  if s.periodMode == "daily" then
    return string.format("Since %s reset", GT.TimeText(GT.PeriodStart()))
  end
  return string.format("Last %d hours", s.periodHours)
end

-- Stats between a and b for a character
function GT.Stats(ch, a, b)
  b = b or now()
  local st = { gains = 0, losses = 0, net = 0, count = 0, cats = {}, a = a, b = b }
  local ev = ch.events
  for i = GT.FirstIndexAfter(ch, a), #ev do
    local e = ev[i]
    if e[1] > b then break end
    local d = e[3] or 0
    if d ~= 0 then
      st.count = st.count + 1
      if d > 0 then st.gains = st.gains + d else st.losses = st.losses + d end
      local c = st.cats[e[4] or "other"]
      if not c then c = { gain = 0, loss = 0, n = 0 }; st.cats[e[4] or "other"] = c end
      if d > 0 then c.gain = c.gain + d else c.loss = c.loss + d end
      c.n = c.n + 1
    end
  end
  st.net = st.gains + st.losses
  st.active = GT.ActiveBetween(ch, a, b)
  if st.active >= 60 then
    local hrs = st.active / 3600
    st.gph = st.net / hrs
    st.earnph = st.gains / hrs
  end
  st.startBalance = GT.BalanceAt(ch, a)
  return st
end

-- Session = since you logged in (a /reload keeps the same session)
function GT.SessionStart()
  return (GT.char and GT.char.sessionStart) or now()
end

-- Start of today's day (at the reset hour in daily mode, else midnight)
function GT.DayStart()
  if GT.db.settings.periodMode == "daily" then return GT.PeriodStart() end
  local d = date("*t", now())
  d.hour, d.min, d.sec = 0, 0, 0
  return time(d)
end

-- Per-day rows for the History tab (days split at the reset hour)
function GT.DailyRows(ch, days)
  local rows = {}
  local start = GT.DayStart()
  for i = 0, days - 1 do
    local a = start - i * DAY
    local b = a + DAY
    local st = GT.Stats(ch, a, math.min(b, now()))
    st.dayStart = a
    st.endBalance = GT.BalanceAt(ch, b)
    if st.count > 0 or st.active > 0 then rows[#rows + 1] = st end
  end
  return rows
end

---------------------------------------------------------------------------
-- Notes
---------------------------------------------------------------------------
function GT.AddNote(t, text, ch)
  ch = ch or GT.ViewChar()
  if ch.all then ch = GT.char end            -- a note while viewing everyone goes on the character you're playing
  GT.ForgetAll()
  local n = { t = t or now(), text = text or "" }
  n.g = GT.BalanceAt(ch, n.t) or ch.money
  table.insert(ch.notes, n)
  table.sort(ch.notes, function(x, y) return x.t < y.t end)
  if GT.OnDataChanged then GT.OnDataChanged() end
  return n
end

function GT.DeleteNote(n, ch)
  if not n then return end
  ch = ch or GT.ViewChar()
  if ch.all then ch = ch.noteOwner[n] or GT.char end
  GT.ForgetAll()
  for i, x in ipairs(ch.notes) do
    if x == n then Suite:AllowShrink("MilkSuite_GoldDB"); table.remove(ch.notes, i); break end
  end
  -- a deleted auto note stays deleted
  if n.auto and n.day then
    ch.autoDismissed = ch.autoDismissed or {}
    ch.autoDismissed[n.day] = true
  end
  if GT.OnDataChanged then GT.OnDataChanged() end
end

---------------------------------------------------------------------------
-- Pruning old data (notes are never pruned)
---------------------------------------------------------------------------
function GT.Prune(ch)
  local cutoff = now() - GT.db.settings.retentionDays * DAY
  local ev = ch.events
  local first = GT.FirstIndexAfter(ch, cutoff)
  if first > 2 then
    Suite:AllowShrink("MilkSuite_GoldDB")   -- "Keep history for N days"
    -- keep one event before the cutoff so the graph knows the balance there
    local keep = {}
    for i = first - 1, #ev do keep[#keep + 1] = ev[i] end
    ch.events = keep
  end
  local segs, ks = ch.segs, {}
  for _, s in ipairs(segs) do
    if s[2] >= cutoff then ks[#ks + 1] = s end
  end
  ch.segs = ks
end

function GT.ResetChar(key)
  Suite:AllowShrink("MilkSuite_GoldDB")   -- the player asked for this (clicked twice)
  local ch = GT.db.chars[key]
  if not ch then return end
  GT.ForgetAll()
  if key == GT.charKey then
    ch.events, ch.segs = {}, {}
    curSeg = nil
    OpenSegment(now())
    GT.AddEvent(GetMoney(), 0, "start")
    ch.sessionStart = now()
  else
    GT.db.chars[key] = nil
    if GT.ForgetAHSales then GT.ForgetAHSales() end
    if GT.viewKey == key then GT.viewKey = GT.charKey end
  end
  if GT.OnDataChanged then GT.OnDataChanged() end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
-- Tiny timer helper that works even without C_Timer
function GT.After(sec, fn)
  if C_Timer and C_Timer.After then return C_Timer.After(sec, fn) end
  local fr, el = CreateFrame("Frame"), 0
  fr:SetScript("OnUpdate", function(self, dt)
    el = el + dt
    if el >= sec then self:SetScript("OnUpdate", nil); fn() end
  end)
end

local f = CreateFrame("Frame")
GT.eventFrame = f

local function Reg(ev) pcall(f.RegisterEvent, f, ev) end

local CTX_EVENTS = {
  MERCHANT_SHOW = { "merchant", true },  MERCHANT_CLOSED = { "merchant", false },
  MAIL_SHOW = { "mail", true },          MAIL_CLOSED = { "mail", false },
  AUCTION_HOUSE_SHOW = { "auction", true }, AUCTION_HOUSE_CLOSED = { "auction", false },
  TRADE_SHOW = { "trade", true },        TRADE_CLOSED = { "trade", false },
  TAXIMAP_OPENED = { "taxi", true },     TAXIMAP_CLOSED = { "taxi", false },
  TRAINER_SHOW = { "trainer", true },    TRAINER_CLOSED = { "trainer", false },
  GUILDBANKFRAME_OPENED = { "gbank", true }, GUILDBANKFRAME_CLOSED = { "gbank", false },
  LOOT_OPENED = { "loot", true },        LOOT_CLOSED = { "loot", false },
  QUEST_COMPLETE = { "quest", true },    QUEST_FINISHED = { "quest", false },
}

for ev in pairs(CTX_EVENTS) do Reg(ev) end
Reg("ADDON_LOADED")
Reg("PLAYER_LOGIN")
Reg("PLAYER_ENTERING_WORLD")
Reg("PLAYER_LOGOUT")
Reg("PLAYER_MONEY")
Reg("QUEST_TURNED_IN")
Reg("CHAT_MSG_MONEY")
Reg("PLAYER_FLAGS_CHANGED")

local started = false

local function Start(isReload)
  if started then return end
  started = true
  Suite:Debug("GoldTrail", "starting (" .. (isReload and "reload" or "login") .. ")")
  GT.InitDB()
  local ch, t, m = GT.char, now(), GetMoney()
  GT.Prune(ch)

  -- Is this a /reload (or a quick relog)? Then keep the same session.
  local last = ch.segs[#ch.segs]
  local quick = last and (t - last[2] <= RELOAD_GAP)
  if not (isReload or quick) or not ch.sessionStart then
    ch.sessionStart = t
  end

  GT.RepairOffline()
  local prev = GT.LastBalance(ch)
  if #ch.events == 0 then
    if m == 0 then waitingForMoney = GetTime()   -- record the start balance once it's known
    else GT.AddEvent(m, 0, "start", t) end
  elseif m == 0 and prev and prev > 0 then
    -- the game hasn't loaded our gold yet: check again when it has
    waitingForMoney = GetTime()
  else
    if prev and prev ~= m then
      -- money changed while we were not watching (offline, or mail between characters)
      GT.AddEvent(m, m - prev, "offline", t)
    end
    ch.money = m
  end

  OpenSegment(t)
  GT.Heartbeat()

  if hooksecurefunc and RepairAllItems then
    hooksecurefunc("RepairAllItems", function() lastRepair = GetTime() end)
  end
  HookSaleTracking()
  if GT.UpdateAutoNotes then GT.UpdateAutoNotes(ch, false) end

  if GT.OnStart then GT.OnStart() end
  Suite:Log("GoldTrail", string.format("loaded. %s, %d character(s) tracked.", GT.Money(m, false, true):gsub("|T.-|t", "g"),
    (function() local n = 0 for _ in pairs(GT.db.chars) do n = n + 1 end return n end)()))
end

---------------------------------------------------------------------------
-- MilkSuite hooks
---------------------------------------------------------------------------
-- Settings copied from the old GoldTrail addon land in the same table after
-- we started, so start over on the imported data.
-- Before 1.6.4 a logout could save the balance as 0, and the next login then
-- counted the whole balance as gold earned "while offline". Each offline entry
-- is set to what really changed since the entry before it. Nothing is deleted.
function GT.RepairOffline()
  local db = GT.db
  if not db or (db.offlineFix or 0) >= 1 then return end
  local fixed, amount = 0, 0
  for _, ch in pairs(db.chars or {}) do
    local ev = type(ch) == "table" and ch.events
    if type(ev) == "table" then
      for i = 2, #ev do
        local e, p = ev[i], ev[i - 1]
        if e[4] == "offline" and tonumber(e[2]) and tonumber(p[2]) then
          local real = e[2] - p[2]
          if e[3] ~= real then amount = amount + (e[3] - real); e[3] = real; fixed = fixed + 1 end
        end
      end
      local last = ev[#ev]
      if last and last[2] then ch.money = last[2] end
    end
  end
  db.offlineFix = 1
  if fixed > 0 then
    Suite:Log("GoldTrail", ("fixed %d \"while offline\" entries that counted %s too much (a logout had saved your gold as 0)"):format(
      fixed, (GT.Money(amount, false, true):gsub("|T.-|t", "g"))))
  end
end

function GT.AfterImport()
  local db = MilkSuite_GoldDB
  if type(db) == "table" and type(db.settings) == "table" then
    db.settings.minimap = false   -- the MilkSuite button replaces it (General tab)
    db.settings.pos = nil
  end
  if started then
    started, curSeg = false, nil
    Start(true)
  end
end

function GT.IsEnabled() return not GT.db or GT.db.settings.enabled ~= false end
function GT.SetEnabled(v)
  if not GT.db then return end
  v = v and true or false
  local s = GT.db.settings
  if s.enabled == v then return end
  s.enabled = v
  if started and GT.char then
    local t, m = now(), GetMoney()
    if v then
      -- money that changed while tracking was off counts like time offline
      local prev = GT.LastBalance()
      if prev and prev ~= m and m ~= 0 then GT.AddEvent(m, m - prev, "offline", t) end
      if m ~= 0 then GT.char.money = m end
      OpenSegment(t)
      GT.Heartbeat()
    else
      CloseSegment(t)
    end
  end
  if GT.OnEnabledChanged then GT.OnEnabledChanged() end
  Suite:Log("GoldTrail", v and "turned on" or "turned off")
end

function GT.ResetSettings()
  if not GT.db then return end
  local s = GT.db.settings
  local keep = { enabled = s.enabled, minimap = s.minimap, minimapAngle = s.minimapAngle,
                 tickerPos = s.tickerPos, goal = s.goal }
  for k in pairs(s) do s[k] = nil end
  for k, v in pairs(DEFAULTS) do s[k] = v end
  for k, v in pairs(keep) do s[k] = v end
  if GT.OnEnabledChanged then GT.OnEnabledChanged() end
end

function GT.GetStatusLines()
  if not GT.char then return { "Starts when you enter the world" } end
  local st = GT.Stats(GT.char, GT.PeriodStart(), now())
  local plain = function(c, signed) return (GT.MoneyShort(c):gsub("^(%d)", (signed and c >= 0) and "+%1" or "%1")) end
  return {
    ("Gold: %s   %s: %s   Per hour: %s"):format(plain(GT.char.money or 0), GT.PeriodLabel(), plain(st.net, true),
      st.gph and plain(st.gph, true) or "-"),
    ("Tracking: %s   Played in period: %s   Notes: %d"):format(
      not GT.IsEnabled() and "off" or (GT.IsCounting() and "yes" or "paused (AFK)"), GT.Duration(st.active), #GT.char.notes),
  }
end

f:SetScript("OnEvent", function(self, event, ...)
  local ctx = CTX_EVENTS[event]
  if ctx then SetCtx(ctx[1], ctx[2]); return end

  if event == "PLAYER_MONEY" then
    if started then
      if waitingForMoney and #GT.char.events == 0 then
        waitingForMoney = nil; GT.AddEvent(GetMoney(), 0, "start")
      else GT.CheckMoney(true) end
    end
  elseif event == "CHAT_MSG_MONEY" then
    lastLootMsg = GetTime()
  elseif event == "QUEST_TURNED_IN" then
    lastQuestTurnIn = GetTime()
  elseif event == "PLAYER_FLAGS_CHANGED" then
    if started then GT.Heartbeat() end
  elseif event == "PLAYER_ENTERING_WORLD" then
    local isLogin, isReload = ...
    Start(isReload == true)
  elseif event == "PLAYER_LOGIN" then
    -- Start on PLAYER_ENTERING_WORLD so we know if this is a /reload,
    -- but fall back here in case that event is late or missing.
    GT.After(5, function() Start(false) end)
  elseif event == "PLAYER_LOGOUT" then
    if started then
      CloseSegment(now())
      GT.char.lastSeen = now()
    end
  end
end)

-- Heartbeat every 15 seconds keeps played time right even after a crash
local hb = 0
f:SetScript("OnUpdate", function(self, dt)
  hb = hb + dt
  if hb >= 15 then
    hb = 0
    if started then
      GT.Heartbeat()
      if GT.CheckDayRollover then GT.CheckDayRollover() end
      if GT.OnTick then GT.OnTick() end
    end
  end
end)
