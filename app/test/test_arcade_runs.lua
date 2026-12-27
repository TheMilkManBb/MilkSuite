-- The arcade, and Murloc Massacre in it, run in the app's WoW imitation.
-- lua5.1 app/test/test_arcade_runs.lua <repo root>
local root = arg[1] or "."
local fails = 0
local function check(c, w) io.write((c and "ok:   " or "FAIL: ") .. w .. "\n") if not c then fails = fails + 1 end end
local A = dofile(root .. "/app/test/arcade_env.lua")(root)
local function Has(text) for _, t in ipairs(WOW.Texts()) do if t:find(text, 1, true) then return true end end end
local function Run(sec) local d for _ = 1, math.floor(sec * 30) do d = WOW.Frame(1 / 30) end return d end

check(MilkSuite_ArcadeDB and MilkSuite_ArcadeDB.settings, "the arcade set up its saved data")
A.Toggle()
check(MilkSuite_ArcadeWindow:IsVisible(), "the arcade window opens")
local d = Run(0.2)
check(Has("Pick a game") and Has("Murloc Massacre"), "the game picker lists Murloc Massacre")
check(d:find("\tS\t", 1, true) or d:sub(1, 2) == "S\t", "the draw list has text in it")

-- click Murloc Massacre in the picker, with the mouse
local target
for _, f in ipairs(WOW.All) do if f.id == "murloc" and f:IsVisible() then target = f end end
check(target ~= nil, "found the Murloc Massacre button")
local x, y = target:GetCenter()
local s = target:GetEffectiveScale()
WOW.Mouse("move", x * s, 768 - y * s, 0); WOW.Mouse("down", x * s, 768 - y * s, 0); WOW.Mouse("up", x * s, 768 - y * s, 0)
check(A.State() == "play", "clicking it starts the game (" .. tostring(A.State()) .. ")")
d = Run(1)
check(#WOW.errors == 0, "no Lua errors so far" .. (WOW.errors[1] and (": " .. WOW.errors[1]) or ""))
-- pick the first class with the keyboard, then play a bit
WOW.Key(true, "1"); WOW.Key(false, "1")
Run(0.5)
WOW.Key(true, "SPACE"); WOW.Key(false, "SPACE")
Run(1)
WOW.Key(true, "UP"); Run(2); WOW.Key(false, "UP")
WOW.Key(true, "LEFT"); Run(1); WOW.Key(false, "LEFT")
d = Run(1)
local walls = 0
for _ in d:gmatch("\tT\t") do walls = walls + 1 end
check(walls > 100, "the 3D view draws lots of pictures (" .. walls .. ")")
check(#WOW.errors == 0, "no Lua errors while playing" .. (WOW.errors[1] and (": " .. WOW.errors[1]) or ""))
local missing = {}
for k in pairs(WOW.missing) do missing[#missing + 1] = k end
table.sort(missing)
io.write("note: WoW features not imitated (do nothing): " .. table.concat(missing, ", ") .. "\n")
io.write(fails == 0 and "ALL GOOD\n" or (fails .. " FAILED\n"))
os.exit(fails == 0 and 0 or 1)
