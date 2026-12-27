-- Sets MilkTable up in each screen and records it for preview.py.
--   lua5.1 milktable_scenes.lua <MilkTable dir> <harness dir> <out dir>
dofile(arg[2] .. "/mockwow.lua")
dofile(arg[2] .. "/../preview/record.lua")
local OUT = arg[3]
UnitName = function(u) if u == "player" then return "Ann" end end
UnitRace = function() return "Orc", "Orc" end
GetGuildInfo = function() return "Milk Run" end
C_ChatInfo = { RegisterAddonMessagePrefix = function() return true end, SendAddonMessage = function() end }
package.path = arg[1] .. "/../MilkTable-tests/?.lua;" .. package.path
local here = arg[1] .. "/../MilkTable-tests/"
local function lf(p) return dofile(p) end
H = {}
function check() end
local ns = {}
for line in io.lines(arg[1] .. "/MilkTable.toc") do
  line = line:gsub("\r", "")
  if not line:match("^##") and line:match("%S") then
    local chunk = assert(loadfile(arg[1] .. "/" .. line:gsub("\\", "/")))
    chunk("MilkTable", ns)
  end
end
local MT = MilkTable
Fire("ADDON_LOADED", "MilkTable")
math.randomseed(3)
SlashCmdList.MILKTABLE("")
local U = MT.UI
local function Shot(name) REC.Dump(OUT .. "/" .. name .. ".jsonl") end
Shot("home")
MT.Host("cards"); MT.AddComputer(); MT.AddComputer(); MT.Refresh()
Shot("lobby")
MT.Leave()
-- four in a row, partway
MT.SetLevel("hard"); MT.QuickPlay("four")
local G = MT.Games.four
for _, c in ipairs({ 4, 4, 3, 5, 3, 2, 5 }) do
  if G.Turn(MT.table.state) == 1 then MT.MakeMove(tostring(c)) end
  for _ = 1, 3 do Tick(1) end
end
local b = U.Board("four")
b.cols[6]:GetScript("OnEnter")(b.cols[6])
Shot("four")
MT.MakeMove("6"); Tick(0.18)
Shot("four_falling")
for _ = 1, 3 do Tick(1) end
MT.Leave()
-- tic-tac-toe with a winning line
MT.QuickPlay("ttt")
local s = MT.table.state
s.board = { 1, 1, 1, 2, 2, nil, nil, nil, nil }; s.moves = 5; s.result = { winners = { 1 }, line = { 1, 2, 3 } }
MT.table.status = "over"; MT.Refresh(); Tick(0.1)
Shot("ttt")
MT.Leave()
-- five dice: mid roll, then landed
MT.QuickPlay("dice")
local d = U.Board("dice")
d.roll:Click(); Tick(0.2)
Shot("dice_shake")
Tick(0.4)
Shot("dice_rolling")
Tick(1)
d.dice[1]:Click(); d.dice[3]:Click()
MT.table.state.scores[1] = { ones = 3, fours = 12, house = 25 }
MT.table.state.scores[2] = { sixes = 18, chance = 21 }
MT.Refresh()
Shot("dice")
MT.Leave()
-- wild cards with three computers
MT.Host("cards"); MT.AddComputer(); MT.AddComputer(); MT.AddComputer(); MT.Start()
local t = MT.table
t.state.hands[1] = { "R3", "R7", "GS", "B5", "YD", "WW", "G9", "W4", "B1" }
t.state.discard[#t.state.discard + 1] = "R5"; t.state.colour = "R"
MT.Refresh()
Shot("cards")
U.Board("cards").hand[6]:Click()
Shot("cards_wild")
MT.Leave()
-- rock paper scissors after a round
MT.QuickPlay("rps")
for _ = 1, 3 do Tick(1) end
U.Board("rps").buttons.p:Click(); Tick(0.5)
Shot("rps_shoot")
for _ = 1, 3 do Tick(1) end
Shot("rps")
