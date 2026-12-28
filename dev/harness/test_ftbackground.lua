-- FrameTune (2.5.4): WoW in the background sits at the background frame limit;
-- auto tuning, busy places and the stats leave those seconds alone.
-- lua5.1 test_ftbackground.lua <AddOns dir> <harness dir>
dofile(arg[2] .. "/mockwow.lua")
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end
local Suite = LoadAddon()
local FT = Suite.modules.frametune
for name, it in pairs(FT.ITEMS) do
  local v = it.max or 1
  CVARS[name] = tostring(v); CVAR_DEFAULTS[name] = tostring(v)
  if it.raid then CVARS[it.raid] = tostring(v) end
end
CVARS.RAIDsettingsEnabled = "0"; CVARS.useMaxFPS = "0"
CVARS.useMaxFPSBk = "1"; CVARS.maxFPSBk = "30"
local mine = {}
for k, v in pairs(CVARS) do mine[k] = v end
Fire("PLAYER_LOGIN"); RunTimers(); Fire("PLAYER_ENTERING_WORLD", true, false)
FT.S().targetFPS = 60
local function Run(secs, fps, jitter)
  for _ = 1, secs do
    for i = 1, fps do
      local dt = 1 / fps
      if jitter and i == 1 then dt = dt * 3 end   -- one long frame: a real, unevenly paced game
      Tick(dt)
    end
  end
end
local function Changed() local n = 0 for k, v in pairs(mine) do if CVARS[k] ~= v then n = n + 1 end end return n end
Run(8, 60)                               -- past the loading pause
FT.Auto.SetEnabled(true)
Run(30, 30)                              -- alt-tabbed: a steady 30
check(FT.Monitor.background, "a steady 30 at the background limit counts as WoW in the background")
check(Changed() == 0, "auto changes nothing while WoW is in the background")
check(FT.Auto.state == "background", "auto says it's paused (" .. tostring(FT.Auto.state) .. ")")
check(FT.Monitor.Stats(20) == nil, "background seconds stay out of the FPS stats")
Run(3, 60)
check(not FT.Monitor.background, "back in front: the first normal second ends it")
-- really at 30 in game, but uneven frames: that's low FPS, auto acts
Run(30, 30, true)
check(not FT.Monitor.background and Changed() > 0, "an uneven 30 is real low FPS: auto lowers settings")
FT.Auto.Restore(false)
-- 25 FPS in game isn't the background limit either
Run(30, 25)
check(not FT.Monitor.background and Changed() > 0, "FPS under the background limit is real low FPS too")
FT.Auto.Restore(false)
-- the check can be turned off (for vsync players who really sit at 30)
FT.S().pauseInBackground = false
Run(30, 30)
check(not FT.Monitor.background and Changed() > 0, "with the box unticked, a steady 30 is treated as low FPS")
FT.Auto.Restore(false); FT.S().pauseInBackground = true
-- background limit off, or not under the target: no guessing
CVARS.useMaxFPSBk = "0"
check(not FT.Monitor.LooksBackground(30, 34), "background limit off: never background")
CVARS.useMaxFPSBk = "1"; CVARS.maxFPSBk = "60"
check(not FT.Monitor.LooksBackground(60, 17), "a background limit at your target: never background")
CVARS.maxFPSBk = "30"
-- busy places: a visit's log ignores background time and the one-shot clock waits
FT.Places.Start("Orgrimmar")
Run(2, 60); Run(40, 30); Run(70, 60)
local v = FT.Places.visit
local avg = v and v.n > 0 and v.sum / v.n or 0
check(v and v.n >= 60 and v.n <= 74 and avg > 58, ("a visit's log skips the background seconds (%d seconds, average %.1f)"):format(v and v.n or 0, avg))
check(v and next(v.lowered) == nil, "nothing was lowered there")

for _, e in ipairs(ERRORS) do out("  " .. e) end
check(#ERRORS == 0, "no errors")
out(fails == 0 and "ALL GOOD" or ("PROBLEMS: " .. fails))
os.exit(fails == 0 and 0 or 1)
