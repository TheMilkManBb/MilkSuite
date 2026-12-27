-- MilkTable: the window, the lobby, the invite pop-up, the four boards.
-- lua5.1 test/test_window.lua MilkTable <harness dir>
dofile(arg[2] .. "/mockwow.lua"); dofile("helper.lua")
UnitName = function(u) if u == "player" then return "Ann" end end
SENT = {}
C_ChatInfo = { RegisterAddonMessagePrefix = function() return true end,
  SendAddonMessage = function(p, msg, chan, target) SENT[#SENT + 1] = { msg = msg, chan = chan, target = target } end }
-- buttons that can be switched off, like the real game (a switched-off button ignores clicks)
do
  local mt = getmetatable(CreateFrame("Button"))
  local old = mt.__index
  local click = old({}, "Click")
  local extra = {
    Enable = function(f) f._off = false end,
    Disable = function(f) f._off = true end,
    SetEnabled = function(f, v) f._off = not v end,
    IsEnabled = function(f) return not f._off end,
    Click = function(f, ...) if f._off then return end return click(f, ...) end,
  }
  mt.__index = function(t, k) if extra[k] then return extra[k] end return old(t, k) end
end
local MT = H.Load(arg[1])
Fire("ADDON_LOADED", "MilkTable")
local U = MT.UI
check(U, "the window code loads")
local function Run(sec) for _ = 1, sec do Tick(1) end end

-- the button and opening
local b = MilkTableButton
check(b and b:IsShown(), "a small button on screen")
b:Click()
local win = MilkTableWindow
check(win and win:IsShown(), "clicking it opens the window")
check(U.View() == "home", "the four games to pick from")
local tiles = U.GameTiles()
check(#tiles == 5, "five game tiles")
check(AnyText("^Four in a Row$") and AnyText("^Five Dice$") and AnyText("^Wild Cards$") and AnyText("^Tic%-tac%-toe$")
  and AnyText("^Rock Paper Scissors$"), "named")
check(tiles[1].computer and tiles[1].friends, "each has Play the computer and Play friends")
win:Hide()
SlashCmdList.MILKTABLE("")
check(win:IsShown(), "/table opens it too")

-- the lobby
check(not U.Widgets().testing:GetChecked(), "computers don't take over a leaver's seat unless you tick it")
check(MT.db.level == "normal", "computers start on Normal")
tiles[1]:Click()                                      -- Four in a Row
check(U.View() == "lobby" and MT.table.game == "four", "picking a game opens a table")
local w = U.Widgets()
check(w.addComputer:IsShown(), "a computer button")
check(not w.start:IsEnabled(), "Start waits for enough players")
w.inviteBox:SetText("bob")
w.invite:Click()
check(SENT[#SENT].msg:match("^INV~") and SENT[#SENT].target == "Bob-TestRealm", "inviting by name")
w.addComputer:Click()
check(#MT.table.seats == 2 and w.start:IsEnabled(), "a computer seat; Start is ready")
check(AnyText("Computer 1"), "the seat list shows it")
w.start:Click()
check(U.View() == "game" and MT.table.status == "playing", "the game starts")

-- Four in a Row board
local board = U.Board("four")
check(board and #board.cols == 7, "seven columns to click")
check(AnyText("^Your turn$"), "it says it's your turn")

board.cols[4]:GetScript("OnEnter")(board.cols[4])
check(board.ghost:IsShown() and board.landing:IsShown(), "pointing at a column shows your piece above it and where it lands")
board.cols[4]:Click()
check(MT.table.state.board[4][1] == 1, "clicking a column drops a piece")
check(board.faller:IsShown() and not board.cells[4][1].piece:IsShown(), "it falls in first")
Tick(0.2)
check(board.faller:IsShown(), "still falling a moment later")
Tick(0.5)
check(not board.faller:IsShown() and board.cells[4][1].piece:IsShown(), "then it sits in its hole")
check(AnyText("Computer 1's turn"), "then the computer's turn")
Run(2)
check(MT.table.state.moves == 2, "the computer moves after a short pause")
local G = MT.Games.four
for _ = 1, 60 do
  if MT.table.status ~= "playing" then break end
  if G.Turn(MT.table.state) == 1 then board.cols[tonumber(G.AI(MT.table.state, 1))]:Click() end
  Run(1)
end
check(MT.table.status == "over", "played to the end")
check(w.rematch:IsShown(), "a Rematch button for the host")
check(AnyText("You win!") or AnyText("won%.") or AnyText("A draw%."), "the result is shown")
w.rematch:Click()
check(MT.table.status == "playing" and MT.table.state.moves == 0, "Rematch starts again")
w.leave:Click()
check(U.View() == "home" and MT.table == nil, "Leave goes back to the games")
check(AnyText("Four in a Row: %d+ won"), "the games list shows your wins and losses")

-- Tic-tac-toe board
tiles[2]:Click(); w.addComputer:Click(); w.start:Click()
board = U.Board("ttt")
board.squares[5]:Click()
check(MT.table.state.board[5] == 1 and board.squares[5].mark:GetText() == "X", "clicking a square marks X")
w.leave:Click()

-- Five Dice board
tiles[3]:Click(); w.addComputer:Click(); w.start:Click()
board = U.Board("dice")
check(#board.dice == 5 and board.roll:IsEnabled(), "five dice and a Roll button")
check(not board.boxes.chance[1]:IsEnabled(), "can't score before rolling")
board.roll:Click()
check(MT.table.state.rolls == 1, "Roll rolls")
check(board.rolling and not board.roll:IsEnabled(), "the dice tumble out of the cup first")
Tick(0.3)
check(board.rolling, "still rolling a moment later")
Tick(1)
check(not board.rolling and board.dice[1]:IsShown(), "then they land")
local before = MT.table.state.dice[2]
board.dice[2]:Click()
check(board.keep[2] and board.dice[2].kept:IsShown(), "clicking a die keeps it")
board.roll:Click()
check(MT.table.state.dice[2] == before and MT.table.state.rolls == 2, "a kept die stays on the next roll")
check(board.dice[2]:IsShown(), "and doesn't go back in the cup")
Tick(1.5)
check(board.boxes.chance[1]:IsEnabled() and board.boxes.chance[1].text:GetText():match("%d"), "your empty boxes show what they'd score")
local pts = MT.Games.dice.ScoreFor("chance", MT.table.state.dice)
board.boxes.chance[1]:Click()
check(MT.table.state.scores[1].chance == pts, "clicking a box scores it")
check(not board.keep[2], "keeps clear for the next turn")
Run(16)
check(MT.table.state.turn == 1 and MT.table.state.scores[2] and next(MT.table.state.scores[2]), "the computer takes its turn")
check(AnyText("^Total$"), "a total row")
w.leave:Click()

-- Wild Cards board
tiles[4]:Click(); w.addComputer:Click(); w.addComputer:Click(); w.start:Click()
board = U.Board("cards")
local t = MT.table
check(#board.hand == 7 and board.hand[7]:IsShown(), "your seven cards")
check(#board.others >= 2 and AnyText("Computer 1: 7"), "the others and how many cards they hold")
-- give Ann a known hand
t.state.hands[1] = { "WW", t.state.colour .. "S", "Y1" }
t.state.discard[#t.state.discard + 1] = t.state.colour .. "5"
U.Refresh()
check(board.hand[2].card == t.state.colour .. "S" and board.hand[2]:IsEnabled(), "a card that fits can be clicked")
local wildBtn = board.hand[1]
wildBtn:Click()
check(board.picker:IsShown() and t.state.hands[1][1] == "WW", "a wild asks for a colour first")
board.pickers.G:Click()
check(t.state.colour == "G" and not board.picker:IsShown(), "picking green plays it")
Run(4)
for _ = 1, 400 do
  if t.status ~= "playing" then break end
  if MT.Games.cards.Turn(t.state) == 1 then MT.MakeMove(MT.Games.cards.AI(t.state, 1)) end
  Run(1)
end
check(t.status == "over", "a game of Wild Cards with two computers ends")
w.leave:Click()

-- the invite pop-up
MT.Receive("MilkTable", "INV~123456~dice", "WHISPER", "Bob-TestRealm")
local pop = MilkTableInvite
check(pop and pop:IsShown() and AnyText("Bob invites you to Five Dice"), "an invite pop-up")
pop.join:Click()
check(not pop:IsShown() and MT.table and MT.table.status == "joining", "Join sends you to Bob's table")
check(SENT[#SENT].msg == "JOIN~123456", "and tells Bob")
check(U.View() == "joining" and win:IsShown(), "the window says it's joining")
MT.Leave()
MT.Receive("MilkTable", "INV~654321~four", "WHISPER", "Cat-TestRealm")
pop.no:Click()
check(SENT[#SENT].msg == "NO~654321" and not pop:IsShown(), "No thanks says so")

-- a dungeon-finder group talks on instance chat
LE_PARTY_CATEGORY_HOME, LE_PARTY_CATEGORY_INSTANCE = 1, 2
local oldInGroup = IsInGroup
IsInGroup = function(c) return c == nil or c == 2 end
MT.Host("ttt")
MT.InviteParty()
check(SENT[#SENT].chan == "INSTANCE_CHAT", "a dungeon-finder group is invited on instance chat")
MT.Leave()
IsInGroup = oldInGroup

-- /table hide / show
SlashCmdList.MILKTABLE("hide")
check(not b:IsShown(), "/table hide hides the button")
SlashCmdList.MILKTABLE("show")
check(b:IsShown(), "/table show brings it back")
H.Finish()
