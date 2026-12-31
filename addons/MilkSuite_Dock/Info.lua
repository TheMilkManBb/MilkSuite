-- Stream Dock: gathers what the N4's buttons show and packs it into one frame.
-- Records: 1 flags (bit 0 new mail)  2 gold  3 free/total bag slots  4 level, XP, XP to
-- level, rested  5 this session: seconds, gold made, XP made  6 hearthstone cooldown
-- (65535 = none)  7 lowest durability % (255 = none)  8 latency, FPS  9 friends, guild
-- online  10 text (1 = hearthstone place)  11 keys ready.
local _, D = ...
local S = D.Strip
local B, C = S.Bytes, S.Clamp
local Info = {}
D.Info = Info

local HEARTHSTONE = 6948
local SESSION_GAP = 600   -- a /reload or a short disconnect keeps the session

local function Cat(...)
    local t = {}
    for _, part in ipairs({ ... }) do
        if type(part) == "table" then for _, b in ipairs(part) do t[#t + 1] = b end else t[#t + 1] = part end
    end
    return t
end

local function NumSlots(b)
    if C_Container and C_Container.GetContainerNumSlots then return C_Container.GetContainerNumSlots(b) or 0 end
    return GetContainerNumSlots and GetContainerNumSlots(b) or 0
end
local function Filled(b, s)
    if C_Container and C_Container.GetContainerItemInfo then return C_Container.GetContainerItemInfo(b, s) ~= nil end
    return GetContainerItemInfo and GetContainerItemInfo(b, s) ~= nil
end
local function Bags()
    local free, total = 0, 0
    for b = 0, (NUM_BAG_SLOTS or 4) do
        local n = NumSlots(b)
        total = total + n
        for s = 1, n do if not Filled(b, s) then free = free + 1 end end
    end
    return free, total
end
local function Durability()
    if not GetInventoryItemDurability then return 255 end
    local low
    for slot = 1, 19 do
        local cur, max = GetInventoryItemDurability(slot)
        if cur and max and max > 0 then
            local p = math.floor(cur / max * 100)
            if not low or p < low then low = p end
        end
    end
    return low or 255
end
local function Hearth()
    if not GetItemCount or GetItemCount(HEARTHSTONE) < 1 then return 65535 end
    local cd = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
    local start, dur = 0, 0
    if cd then start, dur = cd(HEARTHSTONE) end
    if not start or start == 0 or not dur then return 0 end
    return math.max(0, math.ceil(start + dur - GetTime()))
end
-- The game only fills in the friend and guild lists after someone asks the server (opening the
-- Social window does), so ask now and every half minute. Battle.net friends online count too.
local lastAsk
local function AskLists()
    local t = GetTime and GetTime() or 0
    if lastAsk and t - lastAsk < 30 then return end
    lastAsk = t
    if C_FriendList and C_FriendList.ShowFriends then pcall(C_FriendList.ShowFriends)
    elseif ShowFriends then pcall(ShowFriends) end
    if IsInGuild and IsInGuild() then
        if C_GuildInfo and C_GuildInfo.GuildRoster then pcall(C_GuildInfo.GuildRoster)
        elseif GuildRoster then pcall(GuildRoster) end
    end
end
local function Online()
    AskLists()
    local friends = C_FriendList and C_FriendList.GetNumOnlineFriends and C_FriendList.GetNumOnlineFriends()
        or (GetNumFriends and select(2, GetNumFriends())) or 0
    if BNGetNumFriends then
        local ok, _, bn = pcall(BNGetNumFriends)
        if ok and type(bn) == "number" then friends = (friends or 0) + bn end
    end
    local guild = 0
    if IsInGuild and IsInGuild() and GetNumGuildMembers then guild = select(2, GetNumGuildMembers()) or 0 end
    return math.min(255, friends or 0), math.min(255, guild)
end

-- This session's start, per character, kept in the saved table for a /reload.
local sess
local function CharKey() return (UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "?") end
function Info.StartSession(db)
    db.sessions = type(db.sessions) == "table" and db.sessions or {}
    local key, nowT = CharKey(), time()
    local s = db.sessions[key]
    if type(s) ~= "table" or not s.last or nowT - s.last > SESSION_GAP then
        s = { start = nowT, gold = GetMoney and GetMoney() or 0, xp = 0 }
        db.sessions[key] = s
    end
    s.last = nowT
    s.lastXp, s.lastMax = UnitXP and UnitXP("player") or 0, UnitXPMax and UnitXPMax("player") or 0
    sess = s
end
-- XP made since the last look, across a level up.
function Info.CountXP()
    if not sess or not UnitXP then return end
    local xp, max = UnitXP("player") or 0, UnitXPMax("player") or 0
    local d = xp - (sess.lastXp or xp)
    if d < 0 then d = ((sess.lastMax or 0) - (sess.lastXp or 0)) + xp end
    sess.xp = (sess.xp or 0) + math.max(0, d)
    sess.lastXp, sess.lastMax = xp, max
end

-- `still` leaves the session clock out, to tell whether anything else changed.
function Info.Payload(keysReady, still)
    local gold = GetMoney and GetMoney() or 0
    local free, total = Bags()
    local friends, guild = Online()
    local fps = GetFramerate and GetFramerate() or 0
    local _, _, home, world = 0, 0, 0, 0
    if GetNetStats then _, _, home, world = GetNetStats() end
    local secs, gdelta, xpm = 0, 0, 0
    if sess then
        sess.last = time()
        secs, gdelta, xpm = still and 0 or time() - sess.start, gold - sess.gold, sess.xp or 0
    end
    local level = UnitLevel and UnitLevel("player") or 0
    local xp, xpMax = UnitXP and UnitXP("player") or 0, UnitXPMax and UnitXPMax("player") or 0
    if GetMaxPlayerLevel and level >= GetMaxPlayerLevel() then xp, xpMax = 0, 0 end   -- max level: nothing to go
    local place = (GetBindLocation and GetBindLocation() or ""):sub(1, 30)
    local text = { 10, 1, #place }
    for i = 1, #place do text[#text + 1] = place:byte(i) end
    return Cat(
        { 1, (HasNewMail and HasNewMail()) and 1 or 0 },
        2, B(C(gold, 4294967295), 4),
        3, B(C(free, 65535), 2), B(C(total, 65535), 2),
        4, C(level, 255), B(C(xp, 4294967295), 4), B(C(xpMax, 4294967295), 4), B(C(GetXPExhaustion and GetXPExhaustion() or 0, 4294967295), 4),
        5, B(C(secs, 16777215), 3), B(C(gdelta + 2147483648, 4294967295), 4), B(C(xpm, 4294967295), 4),
        6, B(C(Hearth(), 65535), 2),
        7, C(Durability(), 255),
        8, B(C(math.max(home or 0, world or 0), 65535), 2), C(math.floor(fps + 0.5), 255),
        9, C(friends, 255), C(guild, 255),
        text,
        { 11, keysReady and 1 or 0 })
end
