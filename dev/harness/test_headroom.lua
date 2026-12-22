-- FrameTune: colour by percent, target/cap link, give-back while capped,
-- refresh rate, headroom test, more frames, max quality.
-- lua5.1 test_headroom.lua <AddOns dir> <harness dir> [saved file]
dofile(arg[2] .. "/mockwow.lua")
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end
local Suite = LoadAddon()
local FT = Suite.modules.frametune
for name, it in pairs(FT.ITEMS) do CVARS[name] = tostring(it.min or 0); CVAR_DEFAULTS[name] = CVARS[name] end
CVARS.RAIDsettingsEnabled = "0"
CVARS.vsync = "0"
-- my graphics: middling
local MINE = { graphicsShadowQuality = 2, graphicsSSAO = 1, graphicsParticleDensity = 3, graphicsSpellDensity = 3,
  graphicsLiquidDetail = 2, graphicsComputeEffects = 1, graphicsDepthEffects = 1, graphicsViewDistance = 5,
  graphicsEnvironmentDetail = 5, graphicsGroundClutter = 5, renderScale = 1 }
for k, v in pairs(MINE) do CVARS[k] = tostring(v) end
CVARS.useMaxFPS, CVARS.maxFPS = "1", "120"     -- the user's in-game cap

-- the fake graphics card: every graphics level costs frames
POWER = 330
local function Uncapped()
  local cost = 0
  for k in pairs(MINE) do if k ~= "renderScale" then cost = cost + (tonumber(CVARS[k]) or 0) end end
  return POWER - cost * 3
end
local function FPS()
  local u = Uncapped()
  if CVARS.useMaxFPS == "1" then u = math.min(u, tonumber(CVARS.maxFPS)) end
  return u * 0.992   -- a capped game measures a hair under its cap
end
local function Play(secs, combat)
  for _ = 1, secs do
    local f = FT.Monitor.frame
    local fps = FPS()
    local n = math.floor(fps + 0.5)
    FT.Monitor.ctx.combat = combat or false
    for _ = 1, n do Advance(1 / fps); f._scripts.OnUpdate(f, 1 / fps) end
  end
  FT.Monitor.ctx.combat = false
end
local function Cost()
  local cost = 0
  for k in pairs(MINE) do if k ~= "renderScale" then cost = cost + (tonumber(CVARS[k]) or 0) end end
  return cost * 3
end

Fire("ADDON_LOADED", "MilkSuite_FrameTune")
Fire("PLAYER_LOGIN"); RunTimers()
Fire("PLAYER_ENTERING_WORLD", true, false)
FT.Monitor.pauseUntil = 0
local S = FT.S()

-- 1. target follows the game's cap
check(S.linkCap == true, "cap link is on by default")
check(S.targetFPS == 120, "target picked up the game's 120 cap (" .. S.targetFPS .. ")")
CVARS.maxFPS = "144"; Fire("CVAR_UPDATE", "maxFPS")
check(S.targetFPS == 144, "changing the cap in the game's options moves the target")
FT.SetTarget(120)
check(CVARS.maxFPS == "120" and CVARS.useMaxFPS == "1", "changing the target sets the game's cap")

-- 2. colour: on target at the cap is green
Play(20)
local st = FT.Monitor.Stats(10)
local r, g = FT.FpsColor(st.avg, S.targetFPS)
check(st.avg < 120 and g > 0.85 and r < 0.4, ("%.1f FPS at a 120 cap is green (%d%%)"):format(st.avg, FT.Pct(st.avg, 120)))
local r2, g2 = FT.FpsColor(100, 120)
check(r2 > 0.6 and g2 > 0.8, "100 of 120 (83%) is yellow-green")
local r3, g3 = FT.FpsColor(70, 120)
check(r3 == 1 and g3 < 0.6, "70 of 120 (58%) is red")
Suite:Open("frametune"); FT.UI.SelectTab("monitor"); Tick(0.1)
check(AnyText("%d+ |cff999999%d+%%|r") or AnyText("99%%"), "FPS tiles show the percent")

-- 3. refresh rate
check(FT.RefreshHz() == nil, "no refresh rate reported by this fake client")
CVARS.gxRefresh = "240"
check(select(1, FT.RefreshHz()) == 240, "picks up the game's refresh setting when it has one")
S.refreshHz = 480
local hz, src = FT.RefreshHz()
check(hz == 480 and src == "you", "the number you type wins (480 Hz)")
Slash("/ft hz 0"); check(select(1, FT.RefreshHz()) == 240, "/ft hz 0 goes back to the detected one")
Slash("/ft hz 480")

-- 4. Auto gives settings back while capped
S.auto = true; S.autoDownHold = 3; S.autoUpHold = 15; FT.Auto.state = "watching"
POWER = 160                       -- a heavy scene
Play(40)
check(FT.Auto.Changed() >= 1, "auto lowered something in a heavy scene (" .. FT.Auto.Changed() .. ")")
POWER = 330                       -- back to normal; FPS now sits at the cap
Play(150)
check(FT.Auto.Changed() == 0, "steady at the cap: auto gave everything back (" .. FT.Auto.Changed() .. " left)")
for k, v in pairs(MINE) do if tonumber(CVARS[k]) ~= v then check(false, k .. " back to mine") end end
-- a give-back that can't hold is taken straight back
POWER = 160; Play(40)
local lowered = FT.Auto.Changed()
-- just enough at the lowered settings to sit at the cap, but not with one step more
POWER = Cost() + 117.5
Play(60)
check(FT.Auto.Changed() >= 1, "a give-back that drops FPS is taken back (" .. FT.Auto.Changed() .. " still lowered)")
FT.Auto.SetEnabled(false)
POWER = 330

-- 5. headroom test
local before = { CVARS.useMaxFPS, CVARS.maxFPS }
local ok = FT.Headroom.Start()
check(ok and CVARS.useMaxFPS == "0", "test lifts the cap")
Play(20)
check(not FT.Headroom.Running(), "test finished by itself")
check(CVARS.useMaxFPS == before[1] and CVARS.maxFPS == before[2], "cap put back after the test")
local res = FT.Headroom.Results().open
check(res and res.avg > 150 and res.avg <= Uncapped(), "measured uncapped " .. (res and res.avg or -1) .. " FPS (card does " .. math.floor(Uncapped()) .. ")")
-- cut short by combat
FT.Headroom.Start(); Play(5); Play(2, true)
check(not FT.Headroom.Running() and CVARS.useMaxFPS == "1", "combat stops the test and puts the cap back")
-- cut short by a reload: the saved copy puts the cap back at login
FT.Headroom.Start(); Play(4)
check(MilkSuite_FrameTuneDB.headroomPending ~= nil, "the cap is saved while the test runs")
FT.Headroom.OnLogin()
check(CVARS.useMaxFPS == "1" and CVARS.maxFPS == "120" and not MilkSuite_FrameTuneDB.headroomPending, "after a reload mid-test the cap comes back")

-- 6. more frames
local fps, why = FT.Headroom.SuggestFrames()
check(fps and fps > 120 and fps <= 480, "suggests more frames: " .. tostring(fps) .. " (" .. tostring(why) .. ")")
S.refreshHz = 144
check(select(1, FT.Headroom.SuggestFrames()) == 144, "never more than the monitor's refresh rate")
S.refreshHz = 480
FT.SetTarget(fps)
check(S.targetFPS == fps and tonumber(CVARS.maxFPS) == fps, "Use it sets target and cap to " .. fps)
FT.SetTarget(120)

-- 7. max quality at 60
local mine = {}
for k in pairs(MINE) do mine[k] = CVARS[k] end
check(FT.Quality.Start(60), "max quality started at 60")
check(CVARS.maxFPS == "60" and S.targetFPS == 60, "cap and target at 60")
Play(12 + 11 * 6 * 25)
check(not FT.Quality.Searching(), "the search finished")
local raised, total = 0, 0
for k, v in pairs(MINE) do if tonumber(CVARS[k]) > v then raised = raised + 1 end; total = total + (tonumber(CVARS[k]) or 0) end
check(raised >= 3, raised .. " settings raised above mine")
st = FT.Monitor.Stats(20)
check(st.low >= 60 * 0.97, ("still holding 60 (slowest %.1f)"):format(st.low))
local cvarsHigh = {}
for k in pairs(MINE) do cvarsHigh[k] = CVARS[k] end
check(FT.Quality.StatusText():find("Done at 60"), "status: " .. FT.Quality.StatusText():gsub("|c%x+", ""):gsub("|r", ""):sub(1, 90))
FT.Quality.Restore(true)
local same = true
for k, v in pairs(mine) do if CVARS[k] ~= v then same = false; out("   " .. k .. " " .. CVARS[k] .. " vs " .. v) end end
check(same and CVARS.maxFPS == "120" and S.targetFPS == 120, "Put my settings back: every setting, cap and target are mine again")
-- keep
FT.Quality.Start(60); Play(12 + 11 * 6 * 25); FT.Quality.Keep()
check(not FT.Quality.Active() and CVARS.maxFPS == "60" and tonumber(CVARS.graphicsShadowQuality) >= 2, "Keep these leaves the new settings and the 60 cap")
for k, v in pairs(mine) do CVARS[k] = v end
FT.SetTarget(120)
-- a cap it can't hold at all
POWER = 100
FT.Quality.Start(60); Play(15)
check(not FT.Quality.Active() and CVARS.maxFPS == "120", "can't hold 60 even at my settings: stops and puts everything back")
POWER = 330
-- the Headroom tab builds and shows the results
Suite:Open("frametune"); FT.UI.SelectTab("headroom"); Tick(0.1)
check(FT.UI.pages[7] and FT.UI.pages[7]:IsVisible(), "Headroom sub-tab opens")
check(AnyText("Open world: |cffffffff%d+"), "Headroom tab shows the open-world result")
check(AnyText("Using |cffffffff480 Hz|r"), "and the refresh rate in use")
local mf = FT.Headroom.SuggestFrames()
local mfText
for _, o in ipairs(AllFrames()) do
  local t = o._kind == "Button" and (o._text ~= "" and o._text or (o.text and o.text._text)) or ""
  if tostring(t):find("^Use") then mfText = t end
end
check(mf and mfText == ("Use " .. mf .. " FPS"), "and the More frames button: " .. tostring(mfText))
out("Harness errors: " .. #ERRORS)
for _, e in ipairs(ERRORS) do out("  " .. e) end
local errs = {}
for _, e in ipairs(MilkSuite_Log.entries) do if e.lv == "error" and not e.msg:find("old addons") then errs[#errs + 1] = e.msg end end
for _, e in ipairs(errs) do out("  suite error: " .. e) end
if #ERRORS + #errs > 0 then fails = fails + 1 end
out(fails == 0 and "ALL GOOD" or ("PROBLEMS: " .. fails))
