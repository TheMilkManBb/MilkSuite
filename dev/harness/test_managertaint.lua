-- MilkMan-ager must not write anything onto the game's Cooldown Manager frames
-- (that taints them, and the game then blocks action bar updates in combat).
-- lua5.1 test_managertaint.lua <AddOns dir> <harness dir>
dofile(arg[2] .. "/mockwow.lua")
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end
InCombatLockdown = function() return false end
C_Spell = C_Spell or {}; C_Spell.GetSpellName = function(id) return "Spell" .. id end

-- a fake Cooldown Manager with two icons
local viewer = CreateFrame("Frame", "EssentialCooldownViewer", UIParent)
local items = {}
for i = 1, 2 do
  local it = CreateFrame("Frame", nil, viewer)
  it.Cooldown = CreateFrame("Cooldown", nil, it)
  it.GetSpellID = function() return 100 + i end
  it.GetRect = function() return 100 * i, 100, 40, 40 end
  it.GetEffectiveScale = function() return 1 end
  items[i] = it
end
viewer.GetItemFrames = function() return items end
viewer.RefreshLayout = function() end
local function Keys(t) local k = {} for n in pairs(t) do k[n] = true end return k end
local before = { [viewer] = Keys(viewer) }
for _, it in ipairs(items) do before[it] = Keys(it); before[it.Cooldown] = Keys(it.Cooldown) end

local Suite = LoadAddon()
if not SPLIT then Fire("ADDON_LOADED", "MilkSuite") end
Fire("PLAYER_LOGIN"); RunTimers(); Fire("PLAYER_ENTERING_WORLD", true, false); Tick(0.6); RunTimers()
viewer:RefreshLayout(); RunTimers(); Tick(0.3); RunTimers()
-- a cooldown runs and ends: the "ready" outline plays
items[1].Cooldown:Show(); local s = items[1].Cooldown._scripts
Tick(5); items[1].Cooldown:Hide(); RunTimers(); Tick(0.1)

local added = {}
local function diff(frame, label)
  local nonFunc = {}
  for k, v in pairs(frame) do
    if not before[frame][k] and type(v) ~= "function" then nonFunc[#nonFunc + 1] = label .. "." .. tostring(k) end
  end
  for _, n in ipairs(nonFunc) do added[#added + 1] = n end
end
diff(viewer, "viewer")
for i, it in ipairs(items) do diff(it, "icon" .. i); diff(it.Cooldown, "icon" .. i .. ".Cooldown") end
-- the mock records hooks on its own fields (_scripts, _hooks...): those aren't the addon's
local real = {}
for _, n in ipairs(added) do if not n:find("%._") then real[#real + 1] = n end end
check(#real == 0, "nothing written onto the Cooldown Manager's frames" .. (#real > 0 and (": " .. table.concat(real, ", ")) or ""))
local kids = 0
for _, f in ipairs(AllFrames()) do if f._parent == items[1] or f._parent == items[2] then kids = kids + 1 end end
check(kids == 0, "no frames of ours inside the game's icons (" .. kids .. " found)")
check(#ERRORS == 0, "no Lua errors" .. (ERRORS[1] and (": " .. ERRORS[1]) or ""))
out(fails == 0 and "ALL GOOD" or (fails .. " FAILED"))
