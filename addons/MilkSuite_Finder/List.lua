-- Finder: the list of every item's name, filled gently in the background.
-- Walks item numbers on the player's own computer (cheap: the game already
-- knows which numbers are items and what kind they are), then asks the
-- server for names a few at a time. Saved as it goes, so it fills once.
local _, FD = ...

FD.RATE = 20          -- server asks per second
FD.MAX_ID = 300000    -- always look at least this far
FD.MARGIN = 20000     -- past MAX_ID, keep going while items turn up this close together
FD.STEP = 1000        -- item numbers checked locally per frame
FD.MAX_OPEN = 150     -- asks waiting for an answer at once
FD.WAIT = 12          -- seconds before an ask counts as unanswered
FD.TRIES = 3          -- asks per item each session, if nothing comes back
FD.REFUSALS = 2       -- times the game may say "no such item" before we stop asking

local queue, queued, head = {}, {}, 1  -- items whose name we still need; head = the next one
local open, openCount = {}, 0          -- asked, not answered yet: id -> when
local tries, silent = {}, {}           -- this session: asks per item; items that never answered
local refresh = {}                     -- during Rescan: items to ask about again
local budget, clock, nextSweep = 0, 0, 1
local settled, speed = 0, FD.RATE      -- names a second lately, for the time left
local dirty, counts = true, nil
FD.loading = false

local function Instant(id)
    local f = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not f then return nil end
    local ok, itemID, _, _, _, _, classID = pcall(f, id)
    if ok and itemID then return classID or 15 end
end

local function NameOf(id)
    local f = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not f then return nil end
    local ok, name = pcall(f, id)
    if ok then return name end
end

-- The name only if the game already has it. Asking for an item it hasn't
-- loaded sends a server request, so this never asks.
local function CachedName(id)
    local cached = C_Item and C_Item.IsItemDataCachedByID
    if not cached then return nil end
    local ok, yes = pcall(cached, id)
    if ok and yes then return NameOf(id) end
end
FD.CachedName = CachedName

local function Ask(id)
    local f = (C_Item and C_Item.RequestLoadItemDataByID)
    if f then pcall(f, id) else NameOf(id) end
end

local function Queue(id)
    if not queued[id] and not open[id] then
        queued[id] = true
        queue[#queue + 1] = id
        silent[id] = nil
        dirty = true
    end
end

local function Close(id)
    if open[id] then open[id] = nil; openCount = openCount - 1 end
end

local function Waiting() return #queue - head + 1 + openCount end

-- Has the game said, often enough, that it has no such item?
local function Refused(id) return (FD.db.none[id] or 0) >= FD.REFUSALS end

FD.NameOf = NameOf
FD.Want = Queue   -- ask for this item's name soon

function FD.Store(id, name)
    local db = FD.db
    if not (db and id and name and name ~= "") then return end
    if open[id] or not db.names[id] then settled = settled + 1 end
    Close(id)
    silent[id] = nil
    db.none[id] = nil
    db.names[id] = name
    if db.kinds[id] == nil then db.kinds[id] = Instant(id) or 15 end
    dirty = true
    if FD.OnNameAdded then FD.OnNameAdded(id) end
end

-- Items found before a reload but not named yet go back in the queue.
function FD.RebuildQueue()
    wipe(queue); wipe(queued); wipe(open); wipe(tries); wipe(silent)
    head, openCount, dirty = 1, 0, true
    local ids = {}
    for id in pairs(FD.db.kinds) do
        if not FD.db.names[id] and not Refused(id) then ids[#ids + 1] = id end
    end
    table.sort(ids)
    for _, id in ipairs(ids) do Queue(id) end
end

local function Highest()
    local h = 0
    for id in pairs(FD.db.kinds) do if id > h then h = id end end
    return h
end

local function InCombat() return InCombatLockdown and InCombatLockdown() and true or false end
local function Paused() return FD.loading or InCombat() end
local function WalkEnd() return math.max(FD.MAX_ID, (FD.highest or 0) + FD.MARGIN) end

local function Count()
    if dirty or not counts then
        local db, named, found, none, quiet = FD.db, 0, 0, 0, 0
        for id in pairs(db.kinds) do
            found = found + 1
            if db.names[id] then named = named + 1
            elseif Refused(id) then none = none + 1
            elseif silent[id] then quiet = quiet + 1 end
        end
        counts = { named = named, found = found, none = none, quiet = quiet }
        dirty = false
    end
    return counts
end

function FD.FillState()
    local db = FD.db
    if not db then return 0, false, false end
    return Count().named, db.fill.done and Waiting() == 0, db.fill.rescan and true or false
end

-- Where the list has got to: part (0 to 1), have, total, left, secs (or nil),
-- walking, rescan, done, paused, quiet
function FD.Progress()
    local db = FD.db
    if not db then return { part = 0, have = 0, total = 0, left = 0 } end
    local c, fill = Count(), db.fill
    local p = { rescan = fill.rescan and true or false, paused = InCombat(), quiet = c.quiet, none = c.none }
    p.total = c.found - c.none
    p.left = Waiting()
    p.have = p.rescan and math.max(0, p.total - p.left) or c.named
    if not fill.done then
        p.walking = true
        p.part = math.min(1, (fill.next - 1) / WalkEnd())
        return p
    end
    p.part = p.total > 0 and math.min(1, p.have / p.total) or 1
    p.done = p.left == 0
    if not p.done then p.secs = p.left / math.max(0.5, speed) end
    return p
end

local function Commas(n)
    local s = tostring(math.floor(n or 0)):reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (s:gsub("^,", ""))
end
FD.Commas = Commas

local function Percent(p)
    if p.done and p.quiet == 0 then return 100 end
    return math.min(99, math.floor(p.part * 100))   -- 100% only once it really is
end

local function TimeLeft(secs)
    local m = math.ceil(secs / 60)
    if m <= 1 then return "about a minute left" end
    if m < 90 then return "about " .. m .. " min left" end
    return ("about %.1f hours left"):format(m / 60)
end

-- The progress in words: the text on the bar, then the line above it.
function FD.ProgressText()
    local p = FD.Progress()
    local pct = Percent(p) .. "%"
    if p.walking then return pct, "Counting the game's items: " .. Commas(p.total) .. " so far" end
    if p.done then
        if p.quiet > 0 then
            return pct, Commas(p.have) .. " of " .. Commas(p.total) .. " item names. The game didn't answer for " ..
                Commas(p.quiet) .. "; Finder asks again next time you log in."
        end
        return pct, "Finished: " .. Commas(p.have) .. " items ready to search"
    end
    return pct, (p.rescan and "Checking again: " or "Getting item names: ") .. Commas(p.have) .. " of " .. Commas(p.total) ..
        (p.paused and ", paused while you fight" or ", " .. TimeLeft(p.secs))
end

-- The game answered: ok = it has the item, false or nil = it doesn't.
function FD.Answer(id, ok)
    id = tonumber(id)
    local db = FD.db
    if not (id and db) then return end
    if ok then
        local name = CachedName(id) or NameOf(id)
        if name then FD.Store(id, name) end   -- if not, Sweep looks again
    elseif open[id] then
        Close(id)
        db.none[id] = (db.none[id] or 0) + 1
        settled = settled + 1
        dirty = true
        if not db.names[id] and not Refused(id) then Queue(id) end
    end
end

-- Once a second: pick up names that arrived without the game saying so, and
-- ask again (later) for the ones that never came.
local function Sweep()
    local late
    for id, at in pairs(open) do
        local name = CachedName(id)
        if name or clock - at >= FD.WAIT then
            late = late or {}
            late[#late + 1] = { id, name }
        end
    end
    for _, l in ipairs(late or {}) do
        local id, name = l[1], l[2]
        if name then FD.Store(id, name)
        else
            Close(id)
            dirty = true
            if (tries[id] or 0) < FD.TRIES then Queue(id)
            elseif not FD.db.names[id] then silent[id] = true end
        end
    end
    speed = speed * 0.95 + settled * 0.05
    settled = 0
end

function FD.Tick(elapsed)
    local db = FD.db
    if not db or Paused() then return end
    local fill = db.fill
    -- 1. walk item numbers on this computer
    if not fill.done then
        local last = math.min(fill.next + FD.STEP - 1, WalkEnd())
        for id = fill.next, last do
            local kind = Instant(id)
            if kind then
                if db.kinds[id] ~= kind then db.kinds[id] = kind; dirty = true end
                if id > (FD.highest or 0) then FD.highest = id end
                if fill.rescan and db.names[id] then refresh[id] = true end
                if not db.names[id] or refresh[id] then
                    local name = CachedName(id)
                    if name then refresh[id] = nil; FD.Store(id, name)
                    elseif not Refused(id) then Queue(id) end
                end
            elseif fill.rescan and (db.names[id] or db.kinds[id]) then
                FD.Remove(id)
            end
        end
        fill.next = last + 1
        settled = 0   -- names found on this computer say nothing about the server's speed
        if fill.next > WalkEnd() then
            fill.done = true
            if FD.OnWalkDone then FD.OnWalkDone() end
        end
    end
    -- 2. ask the server for names, gently
    if Waiting() == 0 then
        budget = 0
        if head > 1 then wipe(queue); head = 1 end
        if fill.done and fill.rescan then fill.rescan = false; dirty = true end
        return
    end
    clock = clock + (elapsed or 0)
    if clock >= nextSweep then nextSweep = clock + 1; Sweep() end
    budget = math.min(budget + (elapsed or 0) * FD.RATE, FD.RATE)
    while budget >= 1 and head <= #queue and openCount < FD.MAX_OPEN do
        local id = queue[head]
        head = head + 1
        queued[id] = nil
        if not db.names[id] or refresh[id] or tries[id] then
            refresh[id] = nil
            local name = CachedName(id)
            if name then FD.Store(id, name)
            else
                tries[id] = (tries[id] or 0) + 1
                open[id] = clock
                openCount = openCount + 1
                Ask(id)
                budget = budget - 1
            end
        end
    end
    -- drop the used front of the queue now and then
    if head > 5000 then
        local rest = {}
        for i = head, #queue do rest[#rest + 1] = queue[i] end
        queue, head = rest, 1
    end
end

-- Rescan found that this number is no longer an item. Tell the core's data
-- guard first: the list getting shorter is on purpose.
function FD.Remove(id)
    local db = FD.db
    if MilkSuite and MilkSuite.AllowShrink then MilkSuite:AllowShrink("MilkSuite_FinderDB") end
    db.names[id] = nil
    db.kinds[id] = nil
    db.seen[id] = nil
    db.none[id] = nil
    dirty = true
    if FD.OnNameRemoved then FD.OnNameRemoved(id) end
end

function FD.StartRescan()
    local db = FD.db
    if not db then return end
    db.fill.next = 1
    db.fill.done = false
    db.fill.rescan = true
    wipe(refresh); wipe(tries); wipe(silent); wipe(db.none)
    dirty = true
end

function FD.OnReady()
    FD.highest = Highest()
    FD.RebuildQueue()
end

local runner = CreateFrame("Frame")
runner:RegisterEvent("PLAYER_LEAVING_WORLD")
runner:RegisterEvent("PLAYER_ENTERING_WORLD")
-- The answer to C_Item.RequestLoadItemDataByID is ITEM_DATA_LOAD_RESULT;
-- GET_ITEM_INFO_RECEIVED only answers GetItemInfo. Listen for both.
pcall(runner.RegisterEvent, runner, "ITEM_DATA_LOAD_RESULT")
pcall(runner.RegisterEvent, runner, "GET_ITEM_INFO_RECEIVED")
runner:SetScript("OnEvent", function(_, event, id, ok)
    if event == "PLAYER_LEAVING_WORLD" then
        FD.loading = true
    elseif event == "PLAYER_ENTERING_WORLD" then
        FD.loading = false
    else
        FD.Answer(id, ok)
    end
end)
runner:SetScript("OnUpdate", function(_, elapsed) FD.Tick(elapsed) end)
