-- MilkTable: one table of players. The player who opens the table is the
-- host and the referee: other players send their moves to the host, the host
-- checks each one and passes it on, numbered, to everybody. Every copy starts
-- from the same seed and applies the same moves, so everyone sees the same game.
-- Messages are short (the game allows 255 characters) and separated by "~".
local _, MT = ...

MT.PREFIX = "MilkTable"
local HEARTBEAT, QUIET_LIMIT, AI_PAUSE = 10, 60, 0.8
local MAX_BUDGET = 8          -- messages that can go at once; one more each second

-- names -------------------------------------------------------------------
local function Realm()
    local r = GetNormalizedRealmName and GetNormalizedRealmName()
    if (not r or r == "") and GetRealmName then r = (GetRealmName() or ""):gsub("[%s%-]", "") end
    return r or ""
end
-- Some games give no realm name: then names have no "-Realm" at all (a dangling "Name-" can't be
-- whispered to).
function MT.Me()
    local r = Realm()
    return (UnitName("player") or "?") .. (r ~= "" and ("-" .. r) or "")
end
local function Norm(n)
    n = tostring(n or "")
    if n == "" then return n end
    n = n:sub(1, 1):upper() .. n:sub(2)
    n = n:gsub("%-$", "")
    local r = Realm()
    if r ~= "" and not n:find("[%- ]") then n = n .. "-" .. r end
    return n
end
function MT.Short(n) return (tostring(n or ""):match("^[^-]+")) end
-- 0.2.2: is this name me? Realm names can come written different ways ("Test Realm",
-- "TestRealm", or left off), so only the parts that matter are compared.
local function LooseRealm(r) return (tostring(r or ""):gsub("[%s%-']", ""):lower()) end
-- Some games sign messages "Name Realm" (a space, not "-"), while UnitName gives just "Name".
function MT.IsMe(n)
    n = tostring(n or "")
    local name, realm = n:match("^([^%- ]+)[%- ]?(.*)$")
    local mine = tostring(UnitName("player") or ""):match("^[^%- ]+") or ""
    if not name or name:lower() ~= mine:lower() then return false end
    if realm == "" then return true end
    local mine = LooseRealm(Realm())
    return mine == "" or LooseRealm(realm) == mine
end
function MT.IsComputer(name) return tostring(name):match("^Computer") ~= nil end

-- troubleshooting: the last messages sent and heard, and errors caught ------
MT.log, MT.errors = {}, {}
local LOG_MAX, ERR_MAX = 80, 10
local function Clock() return date and date("%H:%M:%S") or tostring(math.floor(GetTime())) end
function MT.Log(line)
    MT.log[#MT.log + 1] = Clock() .. " " .. line
    while #MT.log > LOG_MAX do table.remove(MT.log, 1) end
end
function MT.Caught(where, err)
    local e = where .. ": " .. tostring(err)
    for _, x in ipairs(MT.errors) do if x:sub(10) == e then return false end end   -- said once
    MT.errors[#MT.errors + 1] = Clock() .. " " .. e
    while #MT.errors > ERR_MAX do table.remove(MT.errors, 1) end
    MT.Log("ERROR " .. e)
    return true
end
-- What the game said about a send: newer games answer with a code (0 = sent), older ones true/false.
local function SendResult(ok, res)
    if not ok then return false, "error: " .. tostring(res) end
    if res == nil or res == true or res == 0 then return true end
    if res == false then return false, "refused" end
    local names = Enum and Enum.SendAddonMessageResult
    if names then for k, v in pairs(names) do if v == res then return false, "refused: " .. k end end end
    return false, "refused: code " .. tostring(res)
end

-- talking ------------------------------------------------------------------
local queue, budget, budgetAt = {}, MAX_BUDGET, 0

local function Flush()
    local now = GetTime()
    budget = math.min(MAX_BUDGET, budget + (now - budgetAt))
    budgetAt = now
    while #queue > 0 and budget >= 1 do
        local m = table.remove(queue, 1)
        budget = budget - 1
        local to = m[2] .. (m[3] and (" " .. m[3]) or "")
        if C_ChatInfo and C_ChatInfo.SendAddonMessage then
            local sent, why = SendResult(pcall(C_ChatInfo.SendAddonMessage, MT.PREFIX, m[1], m[2], m[3]))
            m.sent = sent
            if sent then MT.Log("sent  " .. to .. ": " .. m[1])
            else
                MT.Log("NOT sent (" .. why .. ") " .. to .. ": " .. m[1])
                local cmd = m[1]:match("^(%u+)")
                if cmd == "INV" or cmd == "JOIN" or cmd == "START" then
                    MT.Notice("The game wouldn't send that to " .. (m[3] and MT.Short(m[3]) or m[2]:lower()) .. " (" .. why .. "). /table debug shows more.")
                end
            end
        else
            MT.Log("NOT sent (this game has no addon messages) " .. to .. ": " .. m[1])
        end
    end
end

-- Returns false if the game refused it straight away (true if sent, nil if it waits its turn).
local function Put(msg, chan, target)
    local m = { msg, chan, target }
    queue[#queue + 1] = m
    Flush()
    return m.sent
end

local function UnitArg(n) return (Ambiguate and Ambiguate(n, "none")) or n end
local function InMyGroup(n)
    if not (IsInGroup and IsInGroup()) then return false end
    local u = UnitArg(n)
    return (UnitInParty and UnitInParty(u)) or (UnitInRaid and UnitInRaid(u)) and true or false
end
local function GroupChannel()
    -- a group made by the dungeon finder only hears instance chat
    if LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE)
       and not IsInGroup(LE_PARTY_CATEGORY_HOME) then
        return "INSTANCE_CHAT"
    end
    return (IsInRaid and IsInRaid()) and "RAID" or "PARTY"
end

-- To a list of players: once to the group if they're all in it, else whispers.
local function SendTo(names, ...)
    local msg = table.concat({ ... }, "~")
    local list = {}
    for _, n in ipairs(names) do if not MT.IsMe(n) and not MT.IsComputer(n) then list[#list + 1] = n end end
    if #list == 0 then return end
    local all = true
    for _, n in ipairs(list) do if not InMyGroup(n) then all = false end end
    if all then Put(msg, GroupChannel())
    else for _, n in ipairs(list) do Put(msg, "WHISPER", n) end end
end
local function Whisper(name, ...) return Put(table.concat({ ... }, "~"), "WHISPER", name) end

local function Split(msg, n)
    local out, pos = {}, 1
    while #out < n - 1 do
        local a = msg:find("~", pos, true)
        if not a then break end
        out[#out + 1] = msg:sub(pos, a - 1)
        pos = a + 1
    end
    out[#out + 1] = msg:sub(pos)
    return out
end

-- notices -----------------------------------------------------------------
function MT.Notice(text)
    MT.lastNotice = text
    if print then print("|cff40c0ffMilkTable|r: " .. text) end
    if MT.OnNotice then MT.OnNotice(text) end
end
local function Changed() if MT.Refresh then MT.Refresh() end end

-- the table ---------------------------------------------------------------
local function T() return MT.table end
function MT.Game() return T() and MT.Games[T().game] end
function MT.SeatOf(name)
    local t = T()
    if not t then return nil end
    for i, n in ipairs(t.seats) do if n == name then return i end end
end
function MT.MySeat()
    local t = T()
    if not t then return nil end
    for i, n in ipairs(t.seats) do if MT.IsMe(n) then return i end end
end
function MT.IsHost() return T() ~= nil and MT.IsMe(T().host) end
function MT.Busy() return T() ~= nil and T().status ~= "over" end
local function Others(t) return t.seats end
local function SeatList(t) return table.concat(t.seats, ",") end
local function ParseSeats(s)
    local list = {}
    for n in tostring(s):gmatch("[^,]+") do list[#list + 1] = n end
    return list
end
local function Heard(t, name) t.heard[name] = GetTime() end

local function NewTable(id, game, host, status)
    return { id = id, game = game, host = host, status = status, seats = {}, ai = {}, heard = {},
        log = {}, buffer = {}, seq = 0, gone = {}, prof = {}, level = MT.db and MT.db.level or "normal" }
end

local function RecordResult(t)
    local seat = MT.MySeat()
    if not seat then return end
    local r = t.state.result
    local st = MT.db.stats[t.game] or { w = 0, l = 0, d = 0 }
    MT.db.stats[t.game] = st
    local won = false
    for _, w in ipairs(r.winners) do if w == seat then won = true end end
    if #r.winners == 0 then st.d = st.d + 1; MT.Notice("A draw.")
    elseif won then st.w = st.w + 1; MT.Notice(#r.winners > 1 and "You share the win!" or "You win!")
    else
        st.l = st.l + 1
        local names = {}
        for _, w in ipairs(r.winners) do names[#names + 1] = MT.Short(t.seats[w]) end
        MT.Notice(table.concat(names, " and ") .. " won.")
    end
end

-- profiles: each player's class, race, level and guild, for the nameplates --
local function Clean(v) return (tostring(v or ""):gsub("[~,|]", "")) end
function MT.MyProfile()
    local class
    if UnitClass then class = select(2, UnitClass("player")) end
    local race = UnitRace and UnitRace("player")
    local guild = GetGuildInfo and GetGuildInfo("player")
    return { class = class or "", race = race or "", level = (UnitLevel and UnitLevel("player")) or 0,
        sex = (UnitSex and UnitSex("player")) or 0, guild = guild or "" }
end
-- What we know about the player in a seat (nil for an older MilkTable that doesn't say).
function MT.Profile(name)
    if MT.IsMe(name) then return MT.MyProfile() end
    local t = T()
    return t and t.prof and t.prof[name]
end
local function SendProfile(t)
    local p = MT.MyProfile()
    SendTo(Others(t), "PRO", t.id, Clean(p.class), Clean(p.race), tostring(p.level), tostring(p.sex), Clean(p.guild))
end

local function ApplyMove(t, move)
    local G = MT.Games[t.game]
    -- in a game where both pick at once the move names its seat
    local seat = (G.Mover and G.Mover(t.state, move)) or G.Turn(t.state)
    G.Apply(t.state, seat, move)
    t.seq = t.seq + 1
    MT.Log("move " .. t.seq .. ": seat " .. tostring(seat) .. (t.ai[seat] and " (computer)" or "") .. " " .. tostring(move))
    t.lastMove = { seat = seat, move = move }
    t.aiAt = nil
    if G.Result(t.state) then
        MT.Log("game over")
        t.status = "over"
        RecordResult(t)
    end
end

local function HostApply(t, move)
    t.log[#t.log + 1] = move
    ApplyMove(t, move)
    SendTo(Others(t), "ACT", t.id, t.seq, move)
    Changed()
end

local function Begin(t, seed, seats)
    t.seats, t.seed = seats, seed
    t.ai = {}
    for i, n in ipairs(seats) do if MT.IsComputer(n) then t.ai[i] = true end end
    t.state = MT.Games[t.game].New(seats, seed)
    t.seq, t.log, t.buffer, t.gone, t.aiAt = 0, {}, {}, {}, nil
    t.status = "playing"
    for _, n in ipairs(seats) do Heard(t, n) end
    Changed()
end

-- the host ends the game for everybody
local function EndGame(t, reason)
    t.status = "over"
    t.ended = reason
    SendTo(Others(t), "END", t.id, reason)
    MT.Notice(reason)
    Changed()
end

local function SeatGone(t, seat, why)
    local name = t.seats[seat]
    if not name or t.ai[seat] then return end
    if t.status == "lobby" then
        table.remove(t.seats, seat)
        SendTo(Others(t), "SEATS", t.id, t.game, SeatList(t))
        MT.Notice(MT.Short(name) .. " " .. why .. ".")
        Changed()
    elseif t.status == "playing" then
        t.gone[name] = true
        if MT.db.aiTesting then   -- "a computer takes over if someone leaves"
            t.ai[seat] = true
            SendTo(Others(t), "SEAT", t.id, seat, "AI")
            MT.Notice(MT.Short(name) .. " " .. why .. ". A computer plays their seat.")
            Changed()
        else
            EndGame(t, MT.Short(name) .. " " .. why .. ". The game is over.")
        end
    end
end

-- what you can do -----------------------------------------------------------
function MT.Host(game)
    if not MT.Games[game] then return false end
    if T() then MT.Leave(true) end
    local id = tostring(math.random(100000, 999999))
    local t = NewTable(id, game, MT.Me(), "lobby")
    t.seats[1] = MT.Me()
    MT.table = t
    Changed()
    return true
end

-- How well the computers play: "easy", "normal" or "hard". The host's choice;
-- the others are told, for the nameplates.
MT.LEVELS = { "easy", "normal", "hard" }
MT.LEVEL_NAMES = { easy = "Easy", normal = "Normal", hard = "Hard" }
function MT.SetLevel(level)
    if not MT.LEVEL_NAMES[level] then return false end
    MT.db.level = level
    local t = T()
    if t and MT.IsHost() then
        t.level = level
        SendTo(Others(t), "LVL", t.id, level)
    end
    Changed()
    return true
end

-- A game against the computer, straight away.
function MT.QuickPlay(game)
    if not MT.Host(game) then return false end
    for _ = 1, (game == "cards" and 2 or 1) do MT.AddComputer() end
    return MT.Start()
end

function MT.Invite(name)
    local t = T()
    if not (t and MT.IsHost() and t.status == "lobby") then return false end
    name = Norm(strtrim and strtrim(name) or name)
    if name == "" or MT.IsMe(name) then return false end
    if Whisper(name, "INV", t.id, t.game) == false then return false end   -- already said why
    MT.Notice("Invited " .. MT.Short(name) .. " to " .. MT.Games[t.game].name .. ". No answer in a minute? They may not have MilkTable, or /table debug shows what happened.")
    return true
end

function MT.InviteParty()
    local t = T()
    if not (t and MT.IsHost() and t.status == "lobby") then return false end
    if not (IsInGroup and IsInGroup()) then MT.Notice("You're not in a group.") return false end
    -- each person in the group by name, so the window can say who was asked
    local names, n = {}, (GetNumGroupMembers and GetNumGroupMembers()) or 0
    local raid = IsInRaid and IsInRaid()
    for i = 1, raid and n or (n - 1) do
        local unit = (raid and "raid" or "party") .. i
        local name, realm = UnitName(unit)
        if name and name ~= "" and name ~= UNKNOWNOBJECT and not (UnitIsUnit and UnitIsUnit(unit, "player")) then
            local full = Norm((realm and realm ~= "") and (name .. "-" .. realm) or name)
            if not MT.IsMe(full) and not MT.SeatOf(full) then names[#names + 1] = full end
        end
    end
    if #names == 0 then
        -- couldn't read the group: ask everyone on the group channel instead
        Put(table.concat({ "INV", t.id, t.game }, "~"), GroupChannel())
        MT.Notice("Invited your group to " .. MT.Games[t.game].name .. ".")
        return true
    end
    local short = {}
    for _, full in ipairs(names) do Whisper(full, "INV", t.id, t.game); short[#short + 1] = MT.Short(full) end
    MT.Notice("Invited " .. table.concat(short, ", ") .. " to " .. MT.Games[t.game].name
        .. ". They need MilkTable too: no answer in a minute means they may not have it.")
    return true
end

function MT.AcceptInvite()
    local inv = MT.invite
    if not inv then return false end
    MT.invite = nil
    if T() then MT.Leave(true) end
    local t = NewTable(inv.id, inv.game, inv.host, "joining")
    Heard(t, inv.host)
    MT.table = t
    Whisper(inv.host, "JOIN", inv.id)
    Changed()
    return true
end

function MT.DeclineInvite()
    local inv = MT.invite
    if not inv then return end
    MT.invite = nil
    Whisper(inv.host, "NO", inv.id)
    Changed()
end

-- Says why a computer couldn't sit down, instead of quietly doing nothing.
function MT.AddComputer()
    local t = T()
    if not t then MT.Notice("Open a table first, then add a computer.") return false end
    if not MT.IsHost() then MT.Notice("Only the table's host can add computers.") return false end
    if t.status ~= "lobby" then MT.Notice("Computers can only sit down before the game starts.") return false end
    local G = MT.Games[t.game]
    if #t.seats >= G.maxP then
        MT.Notice(G.name .. " has room for " .. G.maxP .. " players, and the table is full.")
        return false
    end
    -- a name no one at the table has yet ("Computer 2" can be taken after a removal)
    local taken = {}
    for _, s in ipairs(t.seats) do taken[s] = true end
    local n = 1
    while taken["Computer " .. n] do n = n + 1 end
    t.seats[#t.seats + 1] = "Computer " .. n
    t.ai[#t.seats] = true
    SendTo(Others(t), "SEATS", t.id, t.game, SeatList(t))
    Changed()
    return true
end

function MT.RemoveSeat(i)
    local t = T()
    if not (t and MT.IsHost() and t.status == "lobby") or i == 1 or not t.seats[i] then return false end
    local name = t.seats[i]
    table.remove(t.seats, i)
    -- the seats after it move up one: so do their computer marks
    t.ai = {}
    for k, n in ipairs(t.seats) do if MT.IsComputer(n) then t.ai[k] = true end end
    if not MT.IsComputer(name) then Whisper(name, "END", t.id, "The host took you off the table.") end
    SendTo(Others(t), "SEATS", t.id, t.game, SeatList(t))
    Changed()
    return true
end

function MT.CanStart()
    local t = T()
    if not (t and MT.IsHost() and t.status == "lobby") then return false end
    return #t.seats >= MT.Games[t.game].minP
end

function MT.Start()
    local t = T()
    if not MT.CanStart() then return false end
    local seed = math.random(1, 2147483000)
    Begin(t, seed, t.seats)
    SendTo(Others(t), "START", t.id, t.game, seed, SeatList(t))
    return true
end

function MT.CanRematch()
    local t = T()
    return t ~= nil and MT.IsHost() and t.status == "over" and t.state ~= nil and next(t.gone) == nil and not t.ended
end

function MT.Rematch()
    local t = T()
    if not MT.CanRematch() then return false end
    for i in pairs(t.ai) do
        if not MT.IsComputer(t.seats[i]) then return false end
    end
    local seed = math.random(1, 2147483000)
    Begin(t, seed, t.seats)
    SendTo(Others(t), "START", t.id, t.game, seed, SeatList(t))
    return true
end

function MT.MakeMove(move)
    local t = T()
    if not (t and t.status == "playing") then return false end
    local G, seat = MT.Games[t.game], MT.MySeat()
    if not (seat and G.Legal(t.state, seat, move)) then
        MT.Log("my move refused: " .. tostring(move) .. (seat and "" or " (I have no seat)"))
        return false
    end
    if MT.IsHost() then HostApply(t, move)
    else
        t.waiting = true
        Whisper(t.host, "WANT", t.id, t.seq, move)
    end
    return true
end

function MT.Leave(quiet)
    local t = T()
    if not t then return end
    if MT.IsHost() then
        if t.status ~= "over" then SendTo(Others(t), "END", t.id, MT.Short(MT.Me()) .. " closed the table.") end
    else
        Whisper(t.host, "BYE", t.id)
    end
    MT.table = nil
    Changed()
end

-- what comes in ----------------------------------------------------------
local H = {}
local AskFor

function H.INV(sender, f)
    -- only a game being played makes us busy: a table still waiting (or one we joined and walked away
    -- from) doesn't, and accepting the invite leaves it
    local t = T()
    if t and t.id ~= f[2] and t.status == "playing" then Whisper(sender, "BUSY", f[2]) return end
    if not MT.Games[f[3]] then return end
    MT.invite = { id = f[2], game = f[3], host = sender }
    if MT.ShowInvite then MT.ShowInvite(MT.invite) end
end

function H.BUSY(sender, f)
    local t = T()
    if t and MT.IsHost() and t.id == f[2] then MT.Notice(MT.Short(sender) .. " is busy at another table.") end
end

function H.NO(sender, f)
    local t = T()
    if t and MT.IsHost() and t.id == f[2] then MT.Notice(MT.Short(sender) .. " said no thanks.") end
end

function H.JOIN(sender, f)
    local t = T()
    if not (t and MT.IsHost() and t.id == f[2]) then return end
    if MT.SeatOf(sender) then return end
    if t.status ~= "lobby" or #t.seats >= MT.Games[t.game].maxP then Whisper(sender, "FULL", t.id) return end
    t.seats[#t.seats + 1] = sender
    Heard(t, sender)
    SendTo(Others(t), "SEATS", t.id, t.game, SeatList(t))
    SendProfile(t)
    SendTo(Others(t), "LVL", t.id, t.level or "normal")
    MT.Notice(MT.Short(sender) .. " sat down.")
    Changed()
end

function H.FULL(sender, f)
    local t = T()
    if t and t.id == f[2] and t.host == sender then
        MT.table = nil
        MT.Notice("That table is full, or the game already started.")
        Changed()
    end
end

local function FromHost(sender, f)
    local t = T()
    return t and t.id == f[2] and t.host == sender and not MT.IsHost() and t
end

function H.SEATS(sender, f)
    local t = FromHost(sender, f)
    if not t then return end
    local seats = ParseSeats(f[4])
    local mine = false
    for _, n in ipairs(seats) do if MT.IsMe(n) then mine = true end end
    if not mine then return end
    local new = #seats ~= #t.seats
    for i, n in ipairs(seats) do if t.seats[i] ~= n then new = true end end
    t.seats, t.game, t.status = seats, f[3], "lobby"
    t.ai = {}
    for i, n in ipairs(seats) do if MT.IsComputer(n) then t.ai[i] = true end end
    if new then SendProfile(t) end   -- whoever just sat down needs to know who we are
    Changed()
end

function H.PRO(sender, f)
    local t = T()
    if not (t and t.id == f[2] and (MT.SeatOf(sender) or sender == t.host)) then return end
    t.prof[sender] = { class = f[3] or "", race = f[4] or "", level = tonumber(f[5]) or 0,
        sex = tonumber(f[6]) or 0, guild = f[7] or "" }
    Changed()
end

function H.LVL(sender, f)
    local t = FromHost(sender, f)
    if t and MT.LEVEL_NAMES[f[3]] then t.level = f[3]; Changed() end
end

function H.START(sender, f)
    local t = FromHost(sender, f)
    if not t then return end
    local seats = ParseSeats(f[5])
    local mine = false
    for _, n in ipairs(seats) do if MT.IsMe(n) then mine = true end end
    if not mine or not MT.Games[f[3]] then return end
    t.game = f[3]
    Begin(t, tonumber(f[4]), seats)
end

function H.WANT(sender, f)
    local t = T()
    if not (t and MT.IsHost() and t.id == f[2] and t.status == "playing") then return end
    Heard(t, sender)
    local seat = MT.SeatOf(sender)
    local move = f[4]
    if seat and not t.ai[seat] and MT.Games[t.game].Legal(t.state, seat, move) then HostApply(t, move) end
end

AskFor = function(t, from)
    local now = GetTime()
    if t.askedAt and now - t.askedAt < 2 then return end
    t.askedAt = now
    Whisper(t.host, "WHAT", t.id, from)
end

function H.ACT(sender, f)
    local t = FromHost(sender, f)
    if not (t and t.state) then return end
    local seq = tonumber(f[3])
    if not seq or seq <= t.seq then return end
    t.buffer[seq] = f[4]
    while t.buffer[t.seq + 1] and t.status == "playing" do
        local move = t.buffer[t.seq + 1]
        t.buffer[t.seq + 1] = nil
        ApplyMove(t, move)
    end
    t.waiting = false
    if next(t.buffer) and t.status == "playing" then AskFor(t, t.seq + 1) end
    Changed()
end

function H.WHAT(sender, f)
    local t = T()
    if not (t and MT.IsHost() and t.id == f[2] and MT.SeatOf(sender)) then return end
    local from = tonumber(f[3]) or 1
    for i = from, #t.log do Whisper(sender, "ACT", t.id, i, t.log[i]) end
end

function H.HB(sender, f)
    local t = T()
    if not (t and t.id == f[2]) then return end
    Heard(t, sender)
    -- the host's heartbeat says how many moves there are: catch up if behind
    local seq = tonumber(f[3])
    if seq and sender == t.host and t.state and t.status == "playing" and seq > t.seq then AskFor(t, t.seq + 1) end
end

function H.BYE(sender, f)
    local t = T()
    if not (t and t.id == f[2]) then return end
    if MT.IsHost() then
        local seat = MT.SeatOf(sender)
        if seat then
            if t.status == "over" then
                t.gone[sender] = true
                MT.Notice(MT.Short(sender) .. " left the table.")
                Changed()
            else
                SeatGone(t, seat, "left")
            end
        end
    end
end

function H.END(sender, f)
    local t = FromHost(sender, f)
    if not t then return end
    if t.status == "joining" or t.status == "lobby" then MT.table = nil
    else t.status = "over"; t.ended = f[3] end
    MT.Notice(f[3] or "The table closed.")
    Changed()
end

function H.SEAT(sender, f)
    local t = FromHost(sender, f)
    if not t then return end
    local i = tonumber(f[3])
    if i and t.seats[i] then t.ai[i] = true; t.gone[t.seats[i]] = true end
    Changed()
end

function MT.Receive(prefix, msg, channel, sender)
    if prefix ~= MT.PREFIX or type(msg) ~= "string" then return end
    if MT.IsMe(sender) then return end   -- our own message, heard back on the group channel
    MT.Log("heard " .. tostring(channel) .. " " .. tostring(sender) .. ": " .. msg)
    sender = Norm(sender)
    local cmd = msg:match("^(%u+)~")
    local handler = cmd and H[cmd]
    if not handler then return end
    local n = (cmd == "PRO" and 7) or (cmd == "START" and 5) or ((cmd == "ACT" or cmd == "WANT" or cmd == "SEATS") and 4) or 3
    local ok, err = pcall(handler, sender, Split(msg, n))
    if not ok and MT.Caught("message " .. cmd, err) then MT.Notice("Something went wrong with a message from " .. MT.Short(sender) .. ". /table debug shows it.") end
end

-- heartbeat, quiet players, computer turns ----------------------------------
local hbAt = 0
local function Watch()
    Flush()
    local t = T()
    if not t then return end
    local now = GetTime()
    -- keeps going after the end, so a player who missed the last move still sees the result
    if now - hbAt >= HEARTBEAT and (t.status ~= "over" or MT.IsHost()) then
        hbAt = now
        if MT.IsHost() then SendTo(Others(t), "HB", t.id, t.seq) else Whisper(t.host, "HB", t.id) end
    end
    if t.status == "over" then return end
    if MT.IsHost() then
        for i, n in ipairs(t.seats) do
            if not MT.IsMe(n) and not t.ai[i] and now - (t.heard[n] or now) > QUIET_LIMIT then
                SeatGone(t, i, "went quiet")
                break
            end
        end
        if t.status == "playing" then
            local G = MT.Games[t.game]
            local seat
            for _, s in ipairs(G.Waiting and G.Waiting(t.state) or { G.Turn(t.state) }) do
                if t.ai[s] then seat = s break end
            end
            if seat then
                if not t.aiAt then t.aiAt = now + (G.PAUSE or AI_PAUSE)
                elseif now >= t.aiAt then
                    t.aiAt = nil
                    local ok, move = pcall(G.AI, t.state, seat, t.level or "normal")
                    if not ok then
                        t.aiAt = now + 2   -- try again in a bit rather than stopping for good
                        if MT.Caught("computer (" .. t.game .. ")", move) then MT.Notice("The computer couldn't make its move. /table debug shows why.") end
                    elseif move and G.Legal(t.state, seat, move) then HostApply(t, move)
                    else
                        t.aiAt = now + 2
                        if MT.Caught("computer (" .. t.game .. ")", "chose a move the rules refuse: " .. tostring(move)) then
                            MT.Notice("The computer couldn't make its move. /table debug shows why.")
                        end
                    end
                end
            end
        end
    elseif now - (t.heard[t.host] or now) > QUIET_LIMIT then
        if t.status == "joining" or t.status == "lobby" then MT.table = nil else t.status = "over" end
        MT.Notice("Lost touch with " .. MT.Short(t.host) .. ". The game is over.")
        Changed()
    end
end

local driver = CreateFrame("Frame")
driver:SetScript("OnUpdate", function()
    local ok, err = pcall(Watch)
    if not ok and MT.Caught("timer", err) then MT.Notice("Something went wrong at the table. /table debug shows it.") end
end)
driver:RegisterEvent("CHAT_MSG_ADDON")
driver:SetScript("OnEvent", function(_, event, prefix, msg, channel, sender)
    if event == "CHAT_MSG_ADDON" then MT.Receive(prefix, msg, channel, sender) end
end)

MT.prefixState = "not yet"
local oldReady = MT.OnReady
function MT.OnReady()
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        local ok, res = pcall(C_ChatInfo.RegisterAddonMessagePrefix, MT.PREFIX)
        -- true or 0 (success); some games say false/1 when it's already registered, which still works
        MT.prefixState = (ok and (res == true or res == 0 or res == nil)) and "yes"
            or (ok and ("game said " .. tostring(res))) or ("error: " .. tostring(res))
        MT.Log("prefix " .. MT.PREFIX .. ": " .. MT.prefixState)
    else
        MT.prefixState = "no (this game has no addon messages)"
    end
    if oldReady then oldReady() end
end

-- Everything above, as text to copy and send.
function MT.DebugText()
    local L = {}
    local function A(s) L[#L + 1] = s end
    local ver = (C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata)
    ver = ver and ver("MilkTable", "Version") or "?"
    local build = GetBuildInfo and table.concat({ GetBuildInfo() }, " ", 1, 2) or "?"
    A("MilkTable " .. tostring(ver) .. ", game " .. build .. ", me: " .. MT.Me())
    A("Prefix registered: " .. tostring(MT.prefixState))
    A("In a group: " .. ((IsInGroup and IsInGroup()) and (GroupChannel()) or "no"))
    local t = T()
    if t then
        local seats = {}
        for i, n in ipairs(t.seats) do seats[#seats + 1] = i .. "=" .. n .. (t.ai[i] and "(cpu)" or "") end
        A("Table: " .. t.game .. " #" .. t.id .. ", " .. t.status .. ", host " .. t.host .. (MT.IsHost() and " (me)" or ""))
        A("Seats: " .. table.concat(seats, " "))
        if t.state and t.status == "playing" then
            local G = MT.Games[t.game]
            local turn = G.Waiting and table.concat(G.Waiting(t.state), ",") or tostring(G.Turn(t.state))
            A("Moves: " .. t.seq .. ", waiting on seat " .. turn .. (t.aiAt and " (computer thinking)" or "") .. (t.waiting and ", my move sent, no answer yet" or ""))
        end
        for n, at in pairs(t.heard) do if not MT.IsMe(n) and not MT.IsComputer(n) then A("Last heard from " .. n .. ": " .. math.floor(now - at) .. "s ago") end end
    else
        A("Table: none")
    end
    if MT.invite then A("Invite waiting from " .. MT.invite.host .. " (" .. MT.invite.game .. ")") end
    local now = GetTime()
    local ck = MT.Kit and MT.Kit.clock
    if ck then A("Animation timer: " .. (ck.at and (ck.ticks .. " ticks, last " .. string.format("%.1f", now - ck.at) .. "s ago") or "never ticked") .. ", " .. ck.running() .. " animations running") end
    if MT.lastDraw then A("Last drawing: the " .. MT.lastDraw.what .. ", " .. string.format("%.1f", now - MT.lastDraw.at) .. "s ago, " .. (MT.lastDraw.ok and "fine" or "FAILED")) end
    A("Errors: " .. (#MT.errors == 0 and "none" or ""))
    for _, e in ipairs(MT.errors) do A("  " .. e) end
    A("Messages (newest last):")
    for _, l in ipairs(MT.log) do A("  " .. l) end
    return table.concat(L, "\n")
end
