dofile(arg[2] .. "/mockwow.lua")
LEGACY_LOADED.Whatsit4 = true
WhatsitDB = { settings = { requireShift = true, maxRecipes = 5, showMinimap = true, minimapAngle = 100 },
  reagents = { [2589] = { [2996] = true } }, outputs = { [2996] = "Bolt of Linen Cloth" },
  known = { ["Milkman-Test Realm"] = { [2996] = true }, ["Alt-Test Realm"] = { [1] = true } } }
UnitName = function() return "Milkman" end
local TIPCB
TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) TIPCB = fn end }
Enum = Enum or {}; Enum.TooltipDataType = { Item = 0 }
SHIFT = true
IsShiftKeyDown = function() return SHIFT end
GetItemInfo = function(id) return "Item" .. id, "|cffffffff|Hitem:" .. id .. "|h[Item" .. id .. "]|h|r", 1 end
POPUPS = {}
StaticPopup_Show = function(n) POPUPS[#POPUPS + 1] = n end

local Suite = LoadAddon()
if not SPLIT then Fire("ADDON_LOADED", "MilkSuite") end
Fire("PLAYER_LOGIN")
RunTimers()
Fire("PLAYER_ENTERING_WORLD", true, false)
Tick(0.6)

local fails = 0
local out = function(s) io.stdout:write(s .. "\n") end
local function check(c, w) if not c then fails = fails + 1; out("FAIL: " .. w) else out("ok:   " .. w) end end
local ns = Suite.modules.whatsit
local db = MilkSuite_WhatsitDB
check(db.settings.maxRecipes == 5 and db.reagents[2589][2996] and db.known["Alt-Test Realm"], "imported settings, scans and known recipes")
check(db.settings.showMinimap == false and db.settings.enabled == true, "own button off, enabled default filled")
check(ns.Data and ns.Data.reagents[2589], "built-in data loaded")

local lines = {}
local tip = { AddLine = function(_, t) lines[#lines + 1] = t end, Show = function() end }
TIPCB(tip, { id = 2589 })
check(#lines > 2 and lines[2]:find("Used in recipes"), "tooltip lists recipes (" .. #lines .. " lines)")
local known = false
for _, l in ipairs(lines) do if l:find("Item2996") then known = true end end
check(known, "scanned recipe included")
check(_G.MilkSuite_WhatsitList and MilkSuite_WhatsitList:IsShown(), "recipe panel shown")
lines = {}; SHIFT = false; TIPCB(tip, { id = 2589 }); check(#lines == 0, "nothing without Shift"); SHIFT = true
ns.SetEnabled(false); lines = {}; TIPCB(tip, { id = 2589 }); check(#lines == 0, "nothing while off"); ns.SetEnabled(true)

for _, c in ipairs({ "/whatsit", "/whatsit scan", "/whatsit help", "/wsit", "/whatsit off", "/whatsit on", "/milk whatsit", "/milk recipes", "/whatsit clear" }) do Slash(c); Tick(0.6) end
check(POPUPS[#POPUPS] == "MILKSUITE_WHATSIT_CLEAR" and db.known["Alt-Test Realm"], "clear asks first, nothing cleared yet")
Suite:ResetAllSettings()
check(db.known["Alt-Test Realm"] and db.reagents[2589] and db.settings.maxRecipes == 8, "reset all: options reset, data kept")
StaticPopupDialogs.MILKSUITE_WHATSIT_CLEAR.OnAccept()
check(db.known["Alt-Test Realm"] == nil and next(db.reagents) == nil, "clear after OK")
local sl = ns.GetStatusLines(); out("  status: " .. sl[1])

-- every visible button
Suite:Open("whatsit"); Tick(0.6)
for _, f in ipairs(AllFrames()) do
  local fn = f._scripts.OnClick
  if fn and f:IsVisible() then local ok, err = pcall(fn, f, "LeftButton"); if not ok then ERRORS[#ERRORS + 1] = "click: " .. err end end
end
out("Suite errors:"); for k, v in pairs(Suite.errors) do out("  " .. k .. " = " .. v) end
for _, l in ipairs(Suite.log) do if l:find("Whatsit") or l:find("rror") then out("  " .. l:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end end
out("Harness errors: " .. #ERRORS); for _, e in ipairs(ERRORS) do out("  " .. e) end
out(fails == 0 and #ERRORS == 0 and next(Suite.errors) == nil and "ALL GOOD" or ("PROBLEMS: " .. fails))
