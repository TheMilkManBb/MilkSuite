-- MilkTable 0.2: playing the computer, its level, nameplates, Rock Paper
-- Scissors on screen, and players telling each other who they are.
-- lua5.1 test_new.lua MilkTable <harness dir>
dofile(arg[2] .. "/mockwow.lua"); dofile("helper.lua")
UnitName = function(u) if u == "player" then return "Ann" end end
UnitRace = function(u) if u == "player" then return "Orc", "Orc" end end
GetGuildInfo = function(u) if u == "player" then return "Milk Run" end end
SENT = {}
C_ChatInfo = { RegisterAddonMessagePrefix = function() return true end,
  SendAddonMessage = function(p, msg, chan, target) SENT[#SENT + 1] = { msg = msg, chan = chan, target = target } end }
do   -- switched-off buttons ignore clicks, like the real game
  local mt = getmetatable(CreateFrame("Button"))
  local old = mt.__index
  local click = old({}, "Click")
  local extra = {
    Enable = function(f) f._off = false end, Disable = function(f) f._off = true end,
    SetEnabled = function(f, v) f._off = not v end, IsEnabled = function(f) return not f._off end,
    Click = function(f, ...) if f._off then return end return click(f, ...) end,
  }
  mt.__index = function(t, k) if extra[k] then return extra[k] end return old(t, k) end
end
local MT = H.Load(arg[1])
Fire("ADDON_LOADED", "MilkTable")
local U = MT.UI
local function Run(sec) for _ = 1, sec do Tick(1) end end
SlashCmdList.MILKTABLE("")
local tiles = U.GameTiles()
local w = U.Widgets()

-- the level
check(w.homeLevel.buttons.normal.mark:IsShown() and not w.homeLevel.buttons.hard.mark:IsShown(), "Normal is picked to start")
w.homeLevel.buttons.hard:Click()
check(MT.db.level == "hard" and w.homeLevel.buttons.hard.mark:IsShown(), "clicking Hard picks it")

-- Play the computer: straight into a game
local rpsTile
for _, tile in ipairs(tiles) do if tile.key == "rps" then rpsTile = tile end end
rpsTile.computer:Click()
local t = MT.table
check(t and t.status == "playing" and t.game == "rps" and t.ai[2] and t.level == "hard", "Play the computer starts a game at once, at your level")
local b = U.Board("rps")
check(b.plates[1]:IsShown() and b.plates[1].name:GetText():find("Ann", 1, true), "your nameplate")
check(b.plates[1].sub:GetText() == "Level 60 Orc Warrior", "with your level, race and class")
check(b.plates[1].guild == "Milk Run", "and your guild when you point at it")
check(b.plates[2].sub:GetText() == "Computer - Hard", "the computer's nameplate says its level")
check(AnyText("Pick rock, paper or scissors"), "it asks you to pick")
check(not w.plates[1]:IsShown(), "this board puts the nameplates where it wants them")
Run(2)
check(t.state.picks[2] ~= nil, "the computer picks")
check(AnyText("has picked. Your turn!") and b.ready:IsShown(), "you're told it has picked, but not what")
b.buttons.r:Click()
check(#t.state.history == 1, "your pick finishes the round")
check(not b.buttons.p:IsEnabled(), "no picking while the hands come down")
check(b.call:GetText() == "Rock..." or b.call:GetText() == "Paper..." or b.call:GetText() == "Scissors...", "Rock... Paper... Scissors...")
Run(2)
check(b.call:GetText() == "Shoot!" and b.result:GetText() ~= "", "then Shoot! and who won the round")
check(b.buttons.p:IsEnabled() or t.state.picks[1], "then you can pick again")
for _ = 1, 80 do
  if t.status ~= "playing" then break end
  Run(2)
  if not t.state.picks[1] and t.status == "playing" then b.buttons[({ "r", "p", "s" })[math.random(3)]]:Click() end
end
Run(3)
check(t.status == "over" and (t.state.wins[1] == 3 or t.state.wins[2] == 3), "first to three wins")
check(AnyText("Rock Paper Scissors: %d+ won") == nil, "(still at the table)")
w.leave:Click()
check(AnyText("Rock Paper Scissors: %d+ won, %d+ lost"), "the result is counted on the games list")

-- every game can be played against the computer to the end, at each level
local levels = { "easy", "normal", "hard" }
for gi, tile in ipairs(tiles) do
  MT.SetLevel(levels[(gi % 3) + 1])
  tile.computer:Click()
  local tt = MT.table
  local G = MT.Games[tile.key]
  for _ = 1, 3000 do
    if tt.status ~= "playing" then break end
    local seats = G.Waiting and G.Waiting(tt.state) or { G.Turn(tt.state) }
    for _, s in ipairs(seats) do if s == 1 then MT.MakeMove(G.AI(tt.state, 1, "normal")) end end
    Tick(1)
  end
  check(tt.status == "over", G.name .. " against the computer (" .. tt.level .. ") plays to the end")
  if tile.key ~= "rps" and tile.key ~= "cards" then
    check(w.plates[1]:IsShown() and w.plates[2]:IsShown() and w.plates[2].sub:GetText():find("^Computer"), G.name .. ": nameplates above the board")
  end
  w.leave:Click()
end
check(#ERRORS == 0, "no errors from any board's drawing")

-- the lobby: level picker for the host, shown to everyone
tiles[1].friends:Click()
check(U.View() == "lobby", "Play friends opens a table")
check(w.lobbyLevel:IsShown() and w.lobbyLevel.buttons.easy:IsShown(), "the host can set the computer level there too")
w.lobbyLevel.buttons.easy:Click()
check(MT.table.level == "easy", "which sets the table's level")
local sent = SENT[#SENT]
w.addComputer:Click()
MT.Leave()
-- a guest is told the level and who everyone is
MT.Receive("MilkTable", "INV~222222~four", "WHISPER", "Bob-TestRealm")
MilkTableInvite.join:Click()
MT.Receive("MilkTable", "SEATS~222222~four~Bob-TestRealm,Ann-TestRealm,Computer 1", "WHISPER", "Bob-TestRealm")
local pro
for _, m in ipairs(SENT) do if m.msg:match("^PRO~222222~") then pro = m.msg end end
check(pro == "PRO~222222~WARRIOR~Orc~60~0~Milk Run", "sitting down, you tell the table who you are")
MT.Receive("MilkTable", "PRO~222222~MAGE~Gnome~42~3~", "WHISPER", "Bob-TestRealm")
MT.Receive("MilkTable", "LVL~222222~hard", "WHISPER", "Bob-TestRealm")
check(MT.Profile("Bob-TestRealm").class == "MAGE" and MT.table.level == "hard", "and hear who they are and the level")
local row = nil
check(AnyText("^Level 42 Gnome Mage"), "the host's nameplate in the lobby")
check(not w.lobbyLevel.buttons.hard:IsShown() and w.lobbyLevel.text:GetText() == "Hard", "a guest sees the level but can't change it")
MT.Receive("MilkTable", "PRO~999999~ROGUE~Human~10~2~", "WHISPER", "Eve-TestRealm")
check(MT.Profile("Eve-TestRealm") == nil, "someone not at the table can't set a profile")
MT.Leave()
H.Finish()
