-- FrameTune: recommendation engine
-- Looks at the last 90 seconds and suggests specific changes. Each tip can be
-- applied with one click; nothing changes until you press Apply.

local _ = ...
local Suite = MilkSuite   -- the core addon (loads first: ## Dependencies)
local FT = Suite:Module("frametune")
local A = {}
FT.Advisor = A

A.WINDOW = 90

local function item(name) return FT.ITEMS[name] end

local function LevelName(name, v)
  local it = item(name)
  if it and it.names and it.names[v] then return it.names[v] end
  if it and it.pct then return string.format("%d%%", v * 100 + 0.5) end
  if it and it.kind == "check" then return v == 1 and "On" or "Off" end
  return FT.FmtValue(v)
end
A.LevelName = LevelName

-- A tip that lowers (or raises) one setting by `steps`
local function StepTip(list, name, steps, why, sev, floor)
  local eff = FT.Effective(name)
  if not FT.Exists(eff) or FT.Locked(eff) then return end
  local cur = FT.GetNum(eff)
  if not cur then return end
  local it = item(name) or {}
  local stepBy = it.kind == "slider" and (it.step or 1) or 1
  if name == "renderScale" then stepBy = 0.05 end
  local lo, hi = it.min or 0, it.max or cur
  local new = cur + steps * stepBy
  if floor then new = math.max(new, floor) end
  new = math.max(lo, math.min(hi, new))
  if math.abs(new - cur) < 1e-6 then return end
  local label = it.label or name
  if eff ~= name then label = label .. " (raid)" end
  list[#list + 1] = {
    key = "step:" .. eff, sev = sev or 2,
    title = string.format("%s: %s to %s", label, LevelName(name, cur), LevelName(name, new)),
    text = why,
    changes = { { eff, new } },
  }
  return true
end

function A.Build()
  local tips = {}
  local S = FT.S()
  local st = FT.Monitor.Stats(A.WINDOW)
  if not st or st.n < 15 then
    tips[1] = { key = "wait", sev = 0, title = "Collecting data...",
      text = "Play for a minute or two (ideally where FPS bothers you) and the tips will appear here." }
    return tips, st
  end
  local target = S.targetFPS
  local low = target * (1 - S.autoMargin / 100)
  local busy = st.plates >= 15 or st.raidShare > 0.5 or (st.combatShare > 0.4 and (FT.Monitor.ctx.group or 0) > 5)
  local city = FT.Monitor.ctx.resting

  -- 1. Network: graphics can't fix lag
  if st.world > 200 or st.home > 200 then
    tips[#tips + 1] = { key = "net", sev = 3,
      title = string.format("High latency: %d ms world, %d ms home", st.world, st.home),
      text = "This is your connection or the server, not your graphics settings. Pause downloads and streams, use a wired connection if you can. Lowering graphics will not help this." }
  end

  -- 2. A frame cap below your target
  if FT.Get("useMaxFPS") == "1" and (FT.GetNum("maxFPS") or 999) < target then
    tips[#tips + 1] = { key = "cap", sev = 3,
      title = string.format("Your FPS cap (%d) is below your target (%d)", FT.GetNum("maxFPS"), target),
      text = "The game will never go faster than the cap. Raise it to your target.",
      changes = { { "maxFPS", target } } }
  end

  -- 3. Vertical sync dropping you in big steps
  if FT.Get("vsync") == "1" and st.avg < low then
    local ch = { { "vsync", 0 } }
    tips[#tips + 1] = { key = "vsync", sev = 2,
      title = "Vertical sync is on while FPS is under target",
      text = "When the game can't hold your monitor's refresh rate, vertical sync can halve the frame rate. Turn it off (or use a frame cap instead).",
      changes = ch }
  end

  local deficit = st.avg < low
  if deficit then
    local need = 1 - st.avg / target
    local steps = need > 0.25 and -2 or -1
    local why = string.format("Average %d FPS, slowest moments %d FPS, target %d.", st.avg + 0.5, st.low + 0.5, target)

    local rs = FT.GetNum("renderScale")
    if rs and rs > 1.001 then
      tips[#tips + 1] = { key = "rs", sev = 3,
        title = string.format("Render scale is %d%% (above native)", rs * 100 + 0.5),
        text = why .. " Drawing above your screen's resolution is very expensive. 100% is native.",
        changes = { { "renderScale", 1 } } }
    end

    -- Raid without the raid profile
    if st.raidShare > 0.5 and FT.Get("RAIDsettingsEnabled") ~= "1" and FT.Exists("RAIDsettingsEnabled") then
      local ch = { { "RAIDsettingsEnabled", 1 } }
      for _, n in ipairs({ "SpellDensity", "ParticleDensity", "ShadowQuality", "SSAO" }) do
        local base = FT.GetNum("graphics" .. n)
        if base and FT.Exists("raidGraphics" .. n) then
          ch[#ch + 1] = { "raidGraphics" .. n, math.max(0, math.min(base, n == "SSAO" and 0 or 2)) }
        end
      end
      tips[#tips + 1] = { key = "raidprof", sev = 3,
        title = "Use separate raid & battleground settings",
        text = why .. " Turns on the game's raid profile with lighter shadows, particles and spell effects, so the open world keeps your normal look.",
        changes = ch }
    end

    -- Ordered by where the time is probably going
    local order
    if busy or city then
      order = { "graphicsSpellDensity", "graphicsParticleDensity", "graphicsShadowQuality", "graphicsViewDistance", "graphicsEnvironmentDetail", "graphicsSSAO", "graphicsGroundClutter" }
      why = why .. (city and " You are in a city: lots of players and objects load the CPU more than the graphics card." or " Lots of players and effects around you: that load is mostly on the CPU.")
    else
      order = { "graphicsSSAO", "graphicsShadowQuality", "graphicsLiquidDetail", "graphicsComputeEffects", "graphicsViewDistance", "graphicsGroundClutter", "graphicsDepthEffects", "graphicsEnvironmentDetail" }
    end
    local added = 0
    for _, name in ipairs(order) do
      if added >= 4 then break end
      local floor = FT.S().floors[name]
      local ladder
      for _, l in ipairs(FT.LADDER) do if l.cvar == name then ladder = l end end
      floor = floor or (ladder and ladder.floor) or 0
      local cost = (item(name) or {}).cost or 1
      local sev = cost >= 3 and 3 or 2
      if StepTip(tips, name, steps, why, sev, floor) then added = added + 1 end
    end

    if not busy and not city and rs and math.abs(rs - 1) < 0.001 and need > 0.2 and FT.Exists("renderScale") then
      tips[#tips + 1] = { key = "rs85", sev = 2,
        title = "Render scale: 100% to 85%",
        text = why .. " A small render scale drop is the biggest single gain when the graphics card is the limit. The UI stays sharp.",
        changes = { { "renderScale", 0.85 } } }
    end

    if (FT.GetNum("weatherDensity") or 0) >= 2 and st.raidShare < 0.5 then
      StepTip(tips, "weatherDensity", -1, "Rain and snow cost frames in stormy zones.", 1)
    end
  end

  -- 4. Hitches
  if st.stutters >= math.max(3, st.n * 0.08) then
    tips[#tips + 1] = { key = "stutter", sev = 2,
      title = string.format("%d hitches in the last %d seconds (worst frame %d ms)", st.stutters, st.n, st.worstMs),
      text = "Short freezes usually come from loading (textures, new areas) or from addons doing heavy work. If texture resolution is High and your card has under 6 GB of memory, lower it one step. Use 'Scan addon memory' on the Monitor tab to find a heavy addon." }
    StepTip(tips, "graphicsTextureResolution", -1, "Less video memory, fewer loading hitches.", 1, 1)
  end

  -- 5. Addon memory
  local mem = FT.Monitor.mem or 0
  if mem > 400 then
    tips[#tips + 1] = { key = "mem", sev = 2,
      title = string.format("Addons are using %d MB of memory", mem),
      text = "That's a lot of addon work. Scan addon memory on the Monitor tab and consider disabling the biggest ones you don't need." }
  end

  -- 6. Background cap
  if FT.Exists("maxFPSBk") and (FT.Get("useMaxFPSBk") ~= "1" or (FT.GetNum("maxFPSBk") or 0) > 60) then
    local ch = { { "maxFPSBk", 30 } }
    if FT.Exists("useMaxFPSBk") then table.insert(ch, 1, { "useMaxFPSBk", 1 }) end
    tips[#tips + 1] = { key = "bk", sev = 1,
      title = "Cap the frame rate when tabbed out (30 FPS)",
      text = "Saves power, heat and fan noise while the game is in the background. No effect while you play.",
      changes = ch }
  end

  -- 7. Headroom: spend spare frames on looks
  if not deficit and st.low > target * (1 + S.autoHeadroom / 100) and st.stutters < 3 then
    local why = string.format("Your slowest moments are still %d FPS, well over your %d target.", st.low + 0.5, target)
    local added = 0
    if (FT.GetNum("textureFilteringMode") or 5) < 5 then
      tips[#tips + 1] = { key = "aniso", sev = 1, title = "Texture filtering to 16x Anisotropic",
        text = why .. " Sharper ground textures, almost free.", changes = { { "textureFilteringMode", 5 } } }
      added = added + 1
    end
    for _, name in ipairs({ "graphicsGroundClutter", "graphicsViewDistance", "graphicsEnvironmentDetail", "graphicsShadowQuality", "graphicsSSAO" }) do
      if added >= 3 then break end
      if StepTip(tips, name, 1, why, 1) then added = added + 1 end
    end
    if added < 3 and (FT.GetNum("groundEffectDensity") or 256) < 256 then
      tips[#tips + 1] = { key = "grass", sev = 1, title = "Thicker grass (hidden setting)",
        text = why .. " Raises grass density past what the menu offers.",
        changes = { { "groundEffectDensity", math.min(256, (FT.GetNum("groundEffectDensity") or 64) + 64) } } }
    end
  end

  if #tips == 0 then
    tips[1] = { key = "ok", sev = 0, title = "Looking good",
      text = string.format("Average %d FPS (slowest %d), %d ms world latency. Nothing to change right now.", st.avg + 0.5, st.low + 0.5, st.world) }
  end
  table.sort(tips, function(a, b) return a.sev > b.sev end)
  return tips, st
end

function A.Apply(tip)
  local n = 0
  for _, c in ipairs(tip.changes or {}) do
    if FT.Set(c[1], c[2], "advice") then n = n + 1 end
  end
  return n
end
