-- MilkJournal: reads the quest log, keeps a history of quests you hand in,
-- tracks the quest you pick and sorts the on-screen quest tracker to match.
local ADDON, J = ...
_G.MilkSuite_Journal = J

-- autoUntrack: let go of tracked quests to keep only keepTracked of them (off: never untrack anything)
-- clickTracks: clicking a quest in the book tracks it (off: it only shows it; the Track button tracks)
-- completedOnTop: quests ready to hand in go to the top of the on-screen tracker (2.5.5)
-- keepTracked: 5, 10 or "max" (the most the game allows); keepCompleted: never let go of quests ready to hand in,
-- and don't count them toward keepTracked (2.5.9)
local DEFAULTS = { showLoot = false, sortTracker = true, completedOnTop = false, autoUntrack = false, keepTracked = 10, keepCompleted = false, trackerNewestFirst = true,
    clickTracks = false, trackerButton = true, locked = false, scale = 1,
    sort = "level", desc = false, hsort = "date", hdesc = true }

J.quests, J.known = {}, {}
local DB, CHAR
local scanning, scanAt = false, nil
local quietUntil = 0
local missed, followUp = false, false   -- a log change that came in while we were reading it
local pending

------------------------------------------------------------------------
-- Small helpers
------------------------------------------------------------------------
function J.Print(msg) DEFAULT_CHAT_FRAME:AddMessage("|cffc8a060Quest Journal:|r " .. tostring(msg)) end

local function Copy(t)
    if type(t) ~= "table" then return t end
    local c = {}
    for k, v in pairs(t) do c[k] = Copy(v) end
    return c
end

local function CharKey()
    local name = UnitName and UnitName("player") or "Unknown"
    local realm = GetRealmName and GetRealmName() or ""
    return name .. "-" .. realm
end

-- 2.5.4: characters with the same name (on one realm or across copies of it) each get
-- their own book, told apart by the game's own character ID. An old book with no ID
-- goes to the first of them to log in; the others start their own.
local function PickKey(chars)
    local base = CharKey()
    local guid = UnitGUID and UnitGUID("player")
    if not guid then return base, nil end
    for k, c in pairs(chars) do if c.guid == guid then return k, guid end end
    local c = chars[base]
    if not c or not c.guid then return base, guid end
    local key, n = base .. " #" .. tostring(guid):sub(-6), 2
    while chars[key] and chars[key].guid ~= guid do key = base .. " #" .. tostring(guid):sub(-6) .. "-" .. n; n = n + 1 end
    return key, guid
end

-- One line of the quest log, whichever version of the game this is.
local function LogTitle(i)
    if GetQuestLogTitle then return GetQuestLogTitle(i) end
    local info = C_QuestLog and C_QuestLog.GetInfo and C_QuestLog.GetInfo(i)
    if info then
        return info.title, info.level, info.suggestedGroup, info.isHeader, info.isCollapsed,
            info.isComplete and 1 or nil, info.frequency, info.questID
    end
end
J.LogTitle = LogTitle

-- How many lines the quest log has. Some versions of the game only have the C_QuestLog one.
local function NumEntries()
    if GetNumQuestLogEntries then return GetNumQuestLogEntries() or 0 end
    if C_QuestLog and C_QuestLog.GetNumQuestLogEntries then return C_QuestLog.GetNumQuestLogEntries() or 0 end
    return 0
end
J.NumEntries = NumEntries
local function Selected() return GetQuestLogSelection and GetQuestLogSelection() end
local function Select(i) if SelectQuestLogEntry and i then SelectQuestLogEntry(i) end end

-- Quests under a folded-up zone heading are hidden from addons, so unfold
-- everything for a moment, do the work, then fold those zones back up.
local function WithExpanded(fn)
    local folded = {}
    for i = 1, NumEntries() do
        local t, _, _, header, collapsed = LogTitle(i)
        if header and collapsed then folded[t] = true end
    end
    local any = next(folded) ~= nil
    if any and ExpandQuestHeader then ExpandQuestHeader(0) end
    local sel = Selected()
    local ok, err = pcall(fn)
    if sel and sel > 0 then Select(sel) end
    if any and CollapseQuestHeader then
        for i = NumEntries(), 1, -1 do
            local t, _, _, header = LogTitle(i)
            if header and folded[t] then CollapseQuestHeader(i) end
        end
    end
    quietUntil = GetTime() + 0.6   -- the log changes we just made are not news
    if not ok then J.Print("error: " .. tostring(err)) end
end

local function FindIndex(q)
    for i = 1, NumEntries() do
        local title, _, _, header, _, _, _, id = LogTitle(i)
        if not header and ((q.id and id == q.id) or (not q.id and title == q.title)) then return i end
    end
end

------------------------------------------------------------------------
-- Reading the quest log
------------------------------------------------------------------------
-- Ready to hand in? The game's own flag misses quests like "Speak with Mura Runetotem"
-- (nothing to collect or kill), so also: every objective done, or none to do. A failed
-- quest (-1) is never ready.
function J.IsReady(i, id, flag)
    if flag == -1 then return false end
    if flag == 1 or flag == true then return true end
    if id and C_QuestLog and C_QuestLog.IsComplete then
        local ok, yes = pcall(C_QuestLog.IsComplete, id)
        if ok and yes then return true end
    end
    if id and IsQuestComplete then
        local ok, yes = pcall(IsQuestComplete, id)
        if ok and yes then return true end
    end
    local n = GetNumQuestLeaderBoards and GetNumQuestLeaderBoards(i)
    if not n then return false end
    for j = 1, n do
        local _, _, done = GetQuestLogLeaderBoard(j, i)
        if not done then return false end
    end
    return true
end

function J.Scan()
    if scanning then return end
    scanning = true
    local quests = {}
    WithExpanded(function()
        local zone
        for i = 1, NumEntries() do
            local title, level, group, header, _, complete, _, id = LogTitle(i)
            if header then
                zone = title
            elseif title then
                Select(i)
                local q = { id = id, title = title, level = level or 0, zone = zone or "", group = group,
                    complete = J.IsReady(i, id, complete) }
                q.money = (GetQuestLogRewardMoney and GetQuestLogRewardMoney(id)) or 0
                local xp = GetQuestLogRewardXP and GetQuestLogRewardXP(id)
                if (not xp or xp == 0) and id and DB.xp[id] then xp = DB.xp[id] end
                q.xp = (xp and xp > 0) and xp or nil
                quests[#quests + 1] = q
            end
        end
    end)
    scanning = false
    quietUntil = GetTime() + 0.6
    J.quests = quests
    for _, q in ipairs(quests) do J.known[q.id or q.title] = q end
    -- a quest just became ready to hand in (or stopped being): move it on the tracker
    local done = {}
    for _, q in ipairs(quests) do if q.complete then done[#done + 1] = tostring(q.id or q.title) end end
    done = table.concat(done, ",")
    if DB.settings.completedOnTop and J.doneList ~= nil and done ~= J.doneList then J.SortTracker(true) end
    J.doneList = done
    -- a quest handed in on a game without the hand-in event: it has left the log
    if pending and GetTime() - pending.t < 15 then
        local still = false
        for _, q in ipairs(quests) do if q.title == pending.title then still = true end end
        if not still then J.Record(pending.id, pending.xp, pending.money, pending.title) end
    end
    if J.OnScan then J.OnScan() end
end

-- Everything the right-hand page shows about one quest.
function J.Detail(q)
    local d = { objectives = {}, items = {}, choices = {} }
    WithExpanded(function()
        local i = FindIndex(q)
        if not i then d.gone = true; return end
        Select(i)
        d.index = i
        if GetQuestLogQuestText then d.text, d.summary = GetQuestLogQuestText() end
        for j = 1, (GetNumQuestLeaderBoards and GetNumQuestLeaderBoards(i)) or 0 do
            local text, _, done = GetQuestLogLeaderBoard(j, i)
            d.objectives[j] = { text = text or "", done = done and true or false }
        end
        -- Name the quest when asking about its rewards: some versions of the game answer
        -- for whichever quest they last looked at otherwise (older ones ignore the extra).
        local id = q.id
        for j = 1, (GetNumQuestLogRewards and GetNumQuestLogRewards(id)) or 0 do
            local name, tex, count, quality = GetQuestLogRewardInfo(j, id)
            d.items[j] = { name = name, tex = tex, count = count, quality = quality,
                link = GetQuestLogItemLink and GetQuestLogItemLink("reward", j, id) }
        end
        for j = 1, (GetNumQuestLogChoices and GetNumQuestLogChoices(id, true)) or 0 do
            local name, tex, count, quality = GetQuestLogChoiceInfo(j, id)
            d.choices[j] = { name = name, tex = tex, count = count, quality = quality,
                link = GetQuestLogItemLink and GetQuestLogItemLink("choice", j, id) }
        end
        d.money = (GetQuestLogRewardMoney and GetQuestLogRewardMoney(id)) or 0
        local xp = GetQuestLogRewardXP and GetQuestLogRewardXP(id)
        if (not xp or xp == 0) and q.id and DB.xp[q.id] then xp = DB.xp[q.id] end
        d.xp = (xp and xp > 0) and xp or nil
    end)
    return d
end

------------------------------------------------------------------------
-- Sorting
------------------------------------------------------------------------
local function ByTitle(a, b) return (a.title or "") < (b.title or "") end
local KEYS = {
    level = function(q) return q.level or 0 end,
    xp = function(q) return q.xp or -1 end,
    gold = function(q) return q.money or 0 end,
    date = function(q) return q.t or 0 end,
}

-- Sort a list the way the journal shows it. With zone, headings are put in.
function J.Sorted(list, how, desc)
    local out = {}
    for _, q in ipairs(list) do out[#out + 1] = q end
    if how == "zone" then
        -- Nearest zone first, then the next nearest, and so on. Low-to-high puts the
        -- outdoor zones first and dungeons after them; the other way puts dungeons
        -- first. Headings that aren't places (Seasonal, a class) go last.
        local here = J.HereZone and J.HereZone()
        local rank, dist = {}, {}
        for _, q in ipairs(out) do
            local z = q.zone or ""
            if rank[z] == nil then
                local d = J.ZoneDistance and J.ZoneDistance(z, here)
                if not d then rank[z], dist[z] = 3, 0
                else
                    local dungeon = J.IsDungeon(z)
                    rank[z] = (dungeon ~= (desc and true or false)) and 2 or 1
                    dist[z] = d
                end
            end
        end
        table.sort(out, function(a, b)
            local za, zb = a.zone or "", b.zone or ""
            if za ~= zb then
                if rank[za] ~= rank[zb] then return rank[za] < rank[zb] end
                if dist[za] ~= dist[zb] then return dist[za] < dist[zb] end
                return za < zb
            end
            if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) < (b.level or 0) end
            return ByTitle(a, b)
        end)
        local rows, last = {}, nil
        for _, q in ipairs(out) do
            if q.zone ~= last then rows[#rows + 1] = { header = true, title = (q.zone ~= "" and q.zone) or "Other" }; last = q.zone end
            rows[#rows + 1] = q
        end
        return rows
    end
    local key = KEYS[how] or KEYS.level
    table.sort(out, function(a, b)
        local x, y = key(a), key(b)
        if x ~= y then if desc then return x > y end return x < y end
        return ByTitle(a, b)
    end)
    return out
end

-- The active quests in the journal's current order (no headings).
function J.ActiveOrder()
    local list = {}
    for _, q in ipairs(J.Sorted(J.quests, DB.settings.sort, DB.settings.desc)) do
        if not q.header then list[#list + 1] = q end
    end
    return list
end

------------------------------------------------------------------------
-- Tracking
------------------------------------------------------------------------
local function IsWatched(i, q)
    if IsQuestWatched then return IsQuestWatched(i) and true or false end
    if C_QuestLog and C_QuestLog.GetQuestWatchType and q.id then return C_QuestLog.GetQuestWatchType(q.id) ~= nil end
    return false
end
local function Watch(i, q)
    if AddQuestWatch then AddQuestWatch(i)
    elseif C_QuestLog and C_QuestLog.AddQuestWatch and q.id then C_QuestLog.AddQuestWatch(q.id) end
end
local function Unwatch(i, q)
    if RemoveQuestWatch then RemoveQuestWatch(i)
    elseif C_QuestLog and C_QuestLog.RemoveQuestWatch and q.id then C_QuestLog.RemoveQuestWatch(q.id) end
end
-- Finished quests stay tracked when that box is ticked.
local function KeepAnyway(q) return DB and DB.settings.keepCompleted and q.complete end
-- Untrack a quest to keep the number, remembering it for "Put back".
local function LetGo(i, q)
    Unwatch(i, q)
    if not CHAR then return end
    CHAR.untracked = CHAR.untracked or {}
    local key = q.id or q.title
    for n = #CHAR.untracked, 1, -1 do if CHAR.untracked[n] == key then table.remove(CHAR.untracked, n) end end
    table.insert(CHAR.untracked, key)   -- the newest last
    while #CHAR.untracked > 50 do table.remove(CHAR.untracked, 1) end
end
local function RefreshTracker()
    if QuestWatch_Update then pcall(QuestWatch_Update) end
    if ObjectiveTracker_Update then pcall(ObjectiveTracker_Update) end
end

function J.IsTracked(q)
    return DB and CHAR.tracked ~= nil and CHAR.tracked == (q.id or q.title)
end

local afterCombat
function J.Track(q)
    if InCombatLockdown and InCombatLockdown() then afterCombat = q; return end
    WithExpanded(function()
        local i = FindIndex(q)
        if not i then return end
        if C_SuperTrack and C_SuperTrack.SetSuperTrackedQuestID and q.id then pcall(C_SuperTrack.SetSuperTrackedQuestID, q.id) end
        if not IsWatched(i, q) then
            -- only if you asked for it: keep the tracker to your number by letting go of
            -- the quests that are last in the journal
            if DB.settings.autoUntrack then
                local max = J.Keep()
                local watched = {}
                for _, o in ipairs(J.ActiveOrder()) do
                    local oi = FindIndex(o)
                    if oi and IsWatched(oi, o) and not KeepAnyway(o) then watched[#watched + 1] = o end
                end
                for n = #watched, max, -1 do
                    local drop = watched[n]
                    if drop then LetGo(FindIndex(drop), drop) end
                end
            end
            Watch(FindIndex(q), q)
        end
    end)
    CHAR.tracked = q.id or q.title
    J.SortTracker(true)
    RefreshTracker()
end

-- After you change the sort: put the tracked quests in the book's order. With "let go
-- of extra quests" on, the top quests of the book (your number of them) become the tracked ones.
-- How many quests to keep tracked when "let go of extra quests" is on
local KEEPS = { 5, 10, "max" }
function J.Keep()
    local v = DB and DB.settings.keepTracked
    if v == "max" then return math.max(25, tonumber(MAX_WATCHABLE_QUESTS) or 0) end
    local n = tonumber(v) or 10
    return math.max(1, math.min(25, math.floor(n)))
end
function J.KeepText()
    return (DB and DB.settings.keepTracked == "max") and "Max" or tostring(J.Keep())
end
-- The button cycles 5, 10, Max.
function J.NextKeep()
    local v, nextv = DB.settings.keepTracked, nil
    for i, k in ipairs(KEEPS) do if k == v then nextv = KEEPS[i % #KEEPS + 1] end end
    if not nextv then   -- a number from an older version: the next choice up
        local n = tonumber(v) or 10
        nextv = n < 5 and 5 or n < 10 and 10 or "max"
    end
    DB.settings.keepTracked = nextv
    return nextv
end

-- Quests let go of to keep the number, to put back with one click (kept for this character).
function J.Untracked()
    local list = {}
    for _, key in ipairs(CHAR and CHAR.untracked or {}) do
        for _, q in ipairs(J.quests) do
            if (q.id or q.title) == key then list[#list + 1] = q; break end
        end
    end
    return list
end
function J.Retrack()
    if not CHAR or not CHAR.untracked or #CHAR.untracked == 0 then return 0 end
    if InCombatLockdown and InCombatLockdown() then return 0 end
    local list = J.Untracked()
    WithExpanded(function()
        for _, q in ipairs(list) do
            local i = FindIndex(q)
            if i and not IsWatched(i, q) then Watch(i, q) end
        end
    end)
    CHAR.untracked = {}
    J.SortTracker(true)
    RefreshTracker()
    return #list
end

local topQueued
function J.TrackTop()
    if not DB or not DB.settings.sortTracker then return end
    if not DB.settings.autoUntrack then return J.SortTracker(true) end   -- just put them in order
    if InCombatLockdown and InCombatLockdown() then topQueued = true; return end
    local max = J.Keep()
    WithExpanded(function()
        local order = {}
        for _, q in ipairs(J.ActiveOrder()) do
            local i = FindIndex(q)
            if not (i and IsWatched(i, q) and KeepAnyway(q)) then order[#order + 1] = q end
        end
        for n = #order, max + 1, -1 do
            local q = order[n]; local i = FindIndex(q)
            if i and IsWatched(i, q) then LetGo(i, q) end
        end
        for n = 1, math.min(max, #order) do
            local q = order[n]; local i = FindIndex(q)
            if i and not IsWatched(i, q) then Watch(i, q) end
        end
    end)
    J.SortTracker(true)
end

function J.Untrack(q)
    WithExpanded(function()
        local i = FindIndex(q)
        if i and IsWatched(i, q) then Unwatch(i, q) end
    end)
    if J.IsTracked(q) then CHAR.tracked = nil end
    RefreshTracker()
end

function J.Share(q)
    WithExpanded(function()
        local i = FindIndex(q)
        if i and QuestLogPushQuest then Select(i); QuestLogPushQuest() end
    end)
end

-- Put the quests on the on-screen tracker in the journal's order. The tracker
-- lists quests in the order they were added, so take them off and add them back.
local sortQueued
-- The tracked quests as the tracker shows them now, top first (for "completed on top"
-- without "sort to match": keep your own order, only lift the finished ones).
local function TrackerOrder()
    local list = {}
    if GetQuestIndexForWatch and GetNumQuestWatches then
        local byIndex = {}
        for _, q in ipairs(J.quests) do local i = FindIndex(q); if i then byIndex[i] = q end end
        for w = 1, GetNumQuestWatches() or 0 do
            local q = byIndex[GetQuestIndexForWatch(w)]
            if q then list[#list + 1] = q end
        end
        if DB.settings.trackerNewestFirst then
            local r = {}
            for k = #list, 1, -1 do r[#r + 1] = list[k] end
            list = r
        end
        return list
    end
    return J.quests
end

function J.SortTracker(force)
    if not DB then return end
    local S = DB.settings
    if not (S.sortTracker or S.completedOnTop) then return end
    if InCombatLockdown and InCombatLockdown() then sortQueued = true; return end
    WithExpanded(function()
        local want = {}
        for _, q in ipairs(S.sortTracker and J.ActiveOrder() or TrackerOrder()) do
            local i = FindIndex(q)
            if i and IsWatched(i, q) then want[#want + 1] = q end
        end
        if #want < 2 then return end
        -- ready to hand in: to the top, keeping their order among themselves
        if S.completedOnTop then
            local done, rest = {}, {}
            for _, q in ipairs(want) do if q.complete then done[#done + 1] = q else rest[#rest + 1] = q end end
            for _, q in ipairs(rest) do done[#done + 1] = q end
            want = done
        end
        -- The game's tracker shows the quest added last at the top, so add them
        -- bottom-up to get the book's order on screen (an option flips this, for
        -- a tracker that lists them the other way round).
        local order = want
        if DB.settings.trackerNewestFirst then
            order = {}
            for k = #want, 1, -1 do order[#order + 1] = want[k] end
        end
        -- already in order? then leave it alone
        if GetQuestIndexForWatch and not force then
            local same = true
            for w, q in ipairs(order) do if GetQuestIndexForWatch(w) ~= FindIndex(q) then same = false end end
            if same then return end
        end
        for _, q in ipairs(order) do Unwatch(FindIndex(q), q) end
        for _, q in ipairs(order) do Watch(FindIndex(q), q) end
    end)
    RefreshTracker()
end

------------------------------------------------------------------------
-- History: every quest you hand in from now on
------------------------------------------------------------------------
function J.History() return CHAR and CHAR.history or {} end

function J.Record(id, xp, money, title)
    local k = (id and J.known[id]) or (title and J.known[title])
    if not k and title then
        for _, q in pairs(J.known) do if q.title == title then k = q end end
    end
    local e = { id = id or (k and k.id), title = title or (k and k.title) or (pending and pending.title) or ("Quest " .. tostring(id)),
        zone = k and k.zone or "", level = k and k.level or 0, xp = (xp and xp > 0) and xp or nil,
        money = money or 0, t = time() }
    local h = CHAR.history
    local last = h[#h]
    if last and last.title == e.title and math.abs((last.t or 0) - e.t) < 15 then
        -- the same hand-in seen twice: keep whichever knows more
        last.xp = last.xp or e.xp; last.money = math.max(last.money or 0, e.money)
        last.id = last.id or e.id
    else
        h[#h + 1] = e
        CHAR.count = #h
    end
    if e.id and e.xp then DB.xp[e.id] = e.xp end
    if CHAR.tracked and (CHAR.tracked == e.id or CHAR.tracked == e.title) then CHAR.tracked = nil end
    pending = nil
    if J.OnHistory then J.OnHistory() end
end

------------------------------------------------------------------------
-- Saved data, kept safe
------------------------------------------------------------------------
function J.LoadDB()
    MilkSuite_JournalDB = MilkSuite_JournalDB or {}
    DB = MilkSuite_JournalDB
    DB.version = 1
    DB.chars = DB.chars or {}
    DB.backup = DB.backup or {}
    DB.xp = DB.xp or {}
    DB.settings = DB.settings or {}
    -- 2.5.3: clicking a quest only shows it now, and nothing is untracked unless you turn that on
    if not DB.settings.v253 then
        DB.settings.v253 = true
        DB.settings.clickTracks = false
        DB.settings.trackTop = nil
    end
    for k, v in pairs(DEFAULTS) do if DB.settings[k] == nil then DB.settings[k] = v end end
    local key, guid = PickKey(DB.chars)
    DB.chars[key] = DB.chars[key] or { history = {}, count = 0 }
    CHAR = DB.chars[key]
    if guid then CHAR.guid = CHAR.guid or guid end
    J.key, J.noGuid = key, guid == nil
    CHAR.history = CHAR.history or {}
    -- if the history somehow came back shorter than it was, put the backup back
    local bk = DB.backup[key]
    if bk and #bk > #CHAR.history and #CHAR.history < (CHAR.count or 0) then
        CHAR.history = Copy(bk)
        J.Print(("history restored from its backup (%d quests)."):format(#CHAR.history))
    end
    CHAR.count = math.max(CHAR.count or 0, #CHAR.history)
    J.DB, J.CHAR = DB, CHAR
end

local function SaveBackup()
    local key = J.key or CharKey()
    if CHAR and #CHAR.history >= #(DB.backup[key] or {}) then DB.backup[key] = Copy(CHAR.history) end
end

function J.CompletedEver()
    if C_QuestLog and C_QuestLog.GetAllCompletedQuestIDs then
        local ok, t = pcall(C_QuestLog.GetAllCompletedQuestIDs)
        if ok and type(t) == "table" then return #t end
    end
    if GetQuestsCompleted then
        local t = {}
        local ok = pcall(GetQuestsCompleted, t)
        if ok then local n = 0; for _ in pairs(t) do n = n + 1 end; return n end
    end
end

------------------------------------------------------------------------
-- Events
------------------------------------------------------------------------
local ev = CreateFrame("Frame")
J.events = ev
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_LOGOUT")
ev:RegisterEvent("QUEST_LOG_UPDATE")
ev:RegisterEvent("QUEST_TURNED_IN")
ev:RegisterEvent("QUEST_COMPLETE")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:RegisterEvent("PLAYER_LEVEL_UP")

ev:SetScript("OnEvent", function(_, event, a1, a2, a3)
    if event == "ADDON_LOADED" and a1 == ADDON then
        J.LoadDB()
    elseif event == "PLAYER_LOGIN" then
        scanAt = GetTime() + 1
        -- the character ID can be missing this early in loading: pick the book again now
        if J.noGuid then J.LoadDB() end
        if J.PlaceTrackerButton then J.PlaceTrackerButton() end
    elseif event == "PLAYER_LOGOUT" then
        SaveBackup()
    elseif event == "QUEST_LOG_UPDATE" or event == "PLAYER_LEVEL_UP" then
        if scanning or GetTime() < quietUntil then missed = true   -- look again once we're done
        else scanAt = scanAt or (GetTime() + 0.3); followUp = false end
    elseif event == "QUEST_COMPLETE" then
        pending = { title = GetTitleText and GetTitleText(), t = GetTime(),
            xp = GetRewardXP and GetRewardXP(), money = GetRewardMoney and GetRewardMoney() }
        for _, q in ipairs(J.quests) do if q.title == pending.title then pending.id = q.id end end
        if pending.id and pending.xp and pending.xp > 0 then DB.xp[pending.id] = pending.xp end
    elseif event == "QUEST_TURNED_IN" then
        J.sawTurnIn = true
        local xp, money = a2, a3
        if pending and pending.id == a1 then xp = (xp and xp > 0) and xp or pending.xp; money = money or pending.money end
        J.Record(a1, xp, money, pending and pending.id == a1 and pending.title or nil)
        scanAt = GetTime() + 0.5
    elseif event == "PLAYER_REGEN_ENABLED" then
        if afterCombat then local q = afterCombat; afterCombat = nil; J.Track(q) end
        if topQueued then topQueued = false; sortQueued = false; J.TrackTop()
        elseif sortQueued then sortQueued = false; J.SortTracker(true) end
    end
end)

ev:SetScript("OnUpdate", function()
    if scanAt and GetTime() >= scanAt and DB then
        scanAt = nil
        J.Scan()
    elseif missed and DB and not scanning and GetTime() >= quietUntil then
        -- something changed while we were reading the log: read it once more (only once,
        -- so our own reading doesn't keep setting this off)
        missed = false
        if not followUp then followUp = true; J.Scan() end
    end
end)

------------------------------------------------------------------------
-- Slash commands
------------------------------------------------------------------------
SLASH_MILKSUITE_JOURNAL1, SLASH_MILKSUITE_JOURNAL2, SLASH_MILKSUITE_JOURNAL3 = "/journal", "/qj", "/questjournal"
SlashCmdList.MILKSUITE_JOURNAL = function(msg)
    msg = strtrim((msg or ""):lower())
    if msg == "debug" then
        local function has(f) return f and "yes" or "no" end
        J.Print(("quests in log: %d (log lines: %d), history: %d, completed ever: %s"):format(#J.quests, NumEntries(), #J.History(), tostring(J.CompletedEver() or "unknown")))
        J.Print("line count: " .. (GetNumQuestLogEntries and "GetNumQuestLogEntries" or (C_QuestLog and C_QuestLog.GetNumQuestLogEntries) and "C_QuestLog" or "none") ..
            ", lines: " .. (GetQuestLogTitle and "GetQuestLogTitle" or (C_QuestLog and C_QuestLog.GetInfo) and "C_QuestLog" or "none"))
        J.Print("quest list: " .. has(GetQuestLogTitle or (C_QuestLog and C_QuestLog.GetInfo)) ..
            ", reward XP: " .. has(GetQuestLogRewardXP) .. ", reward gold: " .. has(GetQuestLogRewardMoney) ..
            ", hand-in event: " .. (J.sawTurnIn and "seen" or "not seen yet"))
        J.Print("tracking: " .. has(AddQuestWatch or (C_QuestLog and C_QuestLog.AddQuestWatch)) ..
            ", tracker order check: " .. has(GetQuestIndexForWatch) .. ", focus quest: " .. has(C_SuperTrack and C_SuperTrack.SetSuperTrackedQuestID))
        local q = J.quests[1]
        if q then J.Print(("first quest: %s (level %s, %s, xp %s, money %s)"):format(q.title, tostring(q.level), q.zone, tostring(q.xp), tostring(q.money))) end
    elseif msg == "scan" or msg == "refresh" then
        J.Scan()
        if J.Refresh then J.Refresh() end
        J.Print(("read your quest log again: %d quests."):format(#J.quests))
    elseif msg == "reset" then
        DB.settings.point = nil
        if J.ResetPosition then J.ResetPosition() end
        J.Print("window moved back to the middle.")
    else
        if J.Toggle then J.Toggle() end
    end
end

