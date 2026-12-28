-- FrameTune busy places (2.5.4): logs visits while auto is on, learns a one-shot,
-- uses it when FPS dips after arriving, and puts it back on leaving.
-- lua5.1 test_ftplaces.lua <AddOns dir> <harness dir>
dofile(arg[2] .. "/mockwow.lua")
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end
local CHAT = {}
local Suite = LoadAddon()
local FT = Suite.modules.frametune
for name, it in pairs(FT.ITEMS) do
  local v = it.max or 1
  CVARS[name] = tostring(v); CVAR_DEFAULTS[name] = tostring(v)
  if it.raid then CVARS[it.raid] = tostring(v) end
end
CVARS.RAIDsettingsEnabled = "0"; CVARS.useMaxFPS = "0"
local mine = {}
for k, v in pairs(CVARS) do mine[k] = v end
local ZONE = "Elwynn Forest"
GetRealZoneText = function() return ZONE end
GetZoneText = GetRealZoneText
local oldAdd = DEFAULT_CHAT_FRAME.AddMessage
DEFAULT_CHAT_FRAME.AddMessage = function(self, m) CHAT[#CHAT + 1] = m end
Fire("PLAYER_LOGIN"); RunTimers(); Fire("PLAYER_ENTERING_WORLD", true, false)
FT.Monitor.Stop()   -- the test feeds the frame rate itself
FT.S().targetFPS = 60

-- the world: FPS is FPS(t) where t is seconds since arriving
local FPS = function() return 60 end
local arrived = GetTime()
FT.Monitor.Stats = function(secs) local f = FPS(GetTime() - arrived); return { n = 10, avg = f, low = f, stutters = 0 } end
local function Play(secs)
  for _ = 1, secs do
    Tick(1)
    local t = GetTime() - arrived
    FT.Auto.Tick({ t = GetTime(), fps = FPS(t), skip = t < 2, combat = false })
  end
end
local function Go(zone) ZONE = zone; arrived = GetTime(); Fire("ZONE_CHANGED_NEW_AREA") end
local function Stack() return #(MilkSuite_FrameTuneDB.auto and MilkSuite_FrameTuneDB.auto.stack or {}) end
local function Mine() for k, v in pairs(mine) do if CVARS[k] ~= v then return false end end return true end

-- nothing is logged while auto is off
Go("Orgrimmar"); Play(70); Go("Durotar")
check(not (MilkSuite_FrameTuneDB.places and MilkSuite_FrameTuneDB.places.Orgrimmar), "auto off: nothing logged")

FT.Auto.SetEnabled(true)
-- Orgrimmar is busy: 30 FPS until auto has lowered two settings
local function Busy() FPS = function(t) if t < 2 then return 60 end return Stack() >= 2 and 62 or 30 end end
for visit = 1, 3 do
  Go("Orgrimmar"); Busy(); Play(90)
  FPS = function() return 60 end
  Go("Durotar"); FT.Auto.Restore(false)
  Play(5)
end
local org = MilkSuite_FrameTuneDB.places.Orgrimmar
check(org and #org.visits == 3, "three Orgrimmar visits logged")
local n = 0 for _ in pairs(org.visits[1].lowered) do n = n + 1 end
check(n >= 1, "each visit notes what auto lowered and how low (" .. n .. " setting(s))")
check(org.shot ~= nil, "after 3 visits Orgrimmar has a one-shot: " .. FT.Places.Describe(org.shot))
local learned = false
for _, m in ipairs(CHAT) do if m:find("Learned a one%-shot for Orgrimmar") then learned = true end end
check(learned, "it says so in chat")
check(Mine(), "back in Durotar, your own settings")

-- visit 4: FPS dips 5 seconds in; the one-shot goes on at once
Go("Orgrimmar")
FPS = function(t) if t < 5 then return 60 end return Stack() >= 1 and 62 or 30 end
Play(4)
check(Stack() == 0, "nothing changes while FPS is fine")
Play(4)
local all = true
for cvar, val in pairs(org.shot) do if tonumber(CVARS[cvar]) ~= val then all = false end end
check(all and Stack() >= 1, "within 3 seconds of the dip every setting is at the one-shot")
for _, m in ipairs(CHAT) do if m:find("one%-shot") then out("   chat: " .. m) end end
local used = false
for _, m in ipairs(CHAT) do if m:find("Orgrimmar: FPS 30, used its one%-shot") then used = true end end
check(used, "it says so in chat")
check(org.used == 1, "counted as used once")
Play(60)
Go("Durotar")
check(Mine() and Stack() == 0, "leaving Orgrimmar puts the one-shot settings back")
-- if auto lowered a one-shot setting further, leaving keeps track of it so it still comes back
Go("Orgrimmar"); FPS = function(t) if t < 4 then return 60 end return 30 end
Play(40)
Go("Durotar")
check(Stack() > 0, "lowered further: still on auto's list after leaving")
FT.Auto.Restore(false)
check(Mine(), "and Restore brings it all back")

-- a quiet place never gets one
for _ = 1, 3 do Go("Mulgore"); FPS = function() return 61 end; Play(70); Go("Durotar"); Play(2) end
local mul = MilkSuite_FrameTuneDB.places.Mulgore
check(mul and #mul.visits == 3 and mul.shot == nil and mul.why == "FPS holds up here", "a place where FPS holds up gets no one-shot")
-- short stops don't count
Go("Thunder Bluff"); Play(20); Go("Durotar")
check(not (MilkSuite_FrameTuneDB.places["Thunder Bluff"] and #MilkSuite_FrameTuneDB.places["Thunder Bluff"].visits > 0), "a stop under a minute isn't logged")

-- floors still apply; turned off places aren't used
FT.Auto.Restore(false)
local someCvar = next(org.shot)
FT.S().floors[someCvar] = org.shot[someCvar] + 1
Go("Orgrimmar"); FPS = function(t) if t < 4 then return 60 end return 30 end
Play(10)
check(tonumber(CVARS[FT.Effective(someCvar)]) >= org.shot[someCvar] + 1, "the floor on the Auto tab wins over the one-shot")
Go("Durotar"); FT.Auto.Restore(false); FT.S().floors[someCvar] = nil
FT.Places.SetUse("Orgrimmar", false)
Go("Orgrimmar"); Play(8)
check(Stack() == 0, "a one-shot turned off isn't used")
Go("Durotar"); FT.Auto.Restore(false); FT.Places.SetUse("Orgrimmar", true)

-- the Places tab and /ft places
Slash("/ft places")
local listed = false
for _, m in ipairs(CHAT) do if m:find("Orgrimmar: %d+ visit") then listed = true end end
check(listed, "/ft places lists Orgrimmar")
Suite:Open("frametune")
for i, b in ipairs(FT.UI.tabs) do if b.text._text == "Places" then FT.UI.SelectTab(i) end end
local row
for _, f in ipairs(AllFrames()) do if f.zone == "Orgrimmar" and f:IsVisible() then row = f end end
check(row and row.shot._text:find("one%-shot"), "the Places tab shows Orgrimmar's one-shot")
row.forget:Click()
check(MilkSuite_FrameTuneDB.places.Orgrimmar == nil, "Forget clears it")
Fire("PLAYER_LOGOUT")
check(not (MilkSuiteDB.guardEvents and #MilkSuiteDB.guardEvents > 0), "the saved-data guard is fine with Forget")

DEFAULT_CHAT_FRAME.AddMessage = oldAdd
for _, e in ipairs(ERRORS) do out("  " .. e) end
local errs = {}
for _, e in ipairs(MilkSuite_Log.entries) do if e.lv == "error" then errs[#errs + 1] = e.src .. ": " .. e.msg end end
check(#ERRORS == 0 and #errs == 0, "no errors " .. table.concat(errs, " | "))
out(fails == 0 and "ALL GOOD" or ("PROBLEMS: " .. fails))
os.exit(fails == 0 and 0 or 1)
