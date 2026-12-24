-- Journey path line: thickness and style (solid, dotted, gradient).
-- lua5.1 test_journeyline.lua <AddOns dir> <harness dir>
dofile(arg[2] .. "/mockwow.lua")
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end
local Suite = LoadAddon()
if not SPLIT then Fire("ADDON_LOADED", "MilkSuite") end
Fire("PLAYER_LOGIN"); RunTimers(); Fire("PLAYER_ENTERING_WORLD", true, false); Tick(0.6)
local db = MilkSuite_JourneyDB
check(db.lineWidth == 3 and db.lineStyle == "solid", "defaults: 3 px, solid")
-- a walk across the map
db.points = {}
for i = 1, 200 do db.points[i] = { 1429, 0.1 + i * 0.003, 0.2 + (i % 20) * 0.01, 1000 + i } end
local ns = Suite.modules.journey
local OV = ns.Overlay
check(OV ~= nil, "found the map drawing")
WorldMapFrame.GetMapID = function() return 1429 end
WorldMapFrame:Show()
local function draw() for _ = 1, 4 do local f = OV.frame; if f and f._scripts.OnUpdate then f._scripts.OnUpdate(f, 0.1) end end end
draw()
check(OV.numSegs > 10 and not OV.dotMode, "solid: drawn as lines (" .. OV.numSegs .. " pieces)")
local r, g, b = OV.ColorAt(1); local r2, g2, b2 = OV.ColorAt(200)
check(r == r2 and g == g2 and b == b2, "solid: one colour from start to end")
local thin = OV.thickness

db.lineWidth = 8; draw()
check(math.abs(OV.thickness - thin * 8 / 3) < 1e-6 and OV.shadowThickness > OV.thickness, "thickness 8: line is 8/3 as thick, shadow thicker still")

db.lineStyle = "gradient"; draw()
r, g, b = OV.ColorAt(1); r2, g2, b2 = OV.ColorAt(200)
check(b > b2 and g < g2, ("gradient: oldest step blue (%.2f %.2f %.2f), newest green (%.2f %.2f %.2f)"):format(r, g, b, r2, g2, b2))
local mr, mg, mb = OV.ColorAt(100)
check(mg > g and mg < g2, "gradient: halfway is in between")
check(not OV.dotMode and OV.numSegs > 10, "gradient: still lines")

db.lineStyle = "dotted"; db.lineWidth = 3; draw()
local dottedDots = OV.numDots
check(OV.dotMode and dottedDots > 0, "dotted: drawn as dots (" .. dottedDots .. ")")
db.lineStyle = "solid"; db.drawMode = "dots"; draw()
check(OV.dotMode and OV.numDots > dottedDots * 2, "dotted has gaps: fewer dots than the solid dot trail (" .. dottedDots .. " vs " .. OV.numDots .. ")")
db.drawMode = "lines"; draw()
check(not OV.dotMode, "back to solid lines")
db.lineWidth = 99; draw()
check(OV.LinePixels() == 10, "thickness is kept between 1 and 10")
db.lineStyle = "zigzag"
check(OV.Style() == "solid", "an unknown style draws solid")

-- settings page: buttons and the Defaults button
Suite:Open("journey"); Tick(0.6)
local grad
for _, f in ipairs(AllFrames()) do if tostring(f._text):find("Gradient") then grad = f end end
check(grad ~= nil, "Journey tab has the style buttons")
check(AnyText("^Thickness: ") ~= nil, "Journey tab has the thickness slider")
db.lineWidth, db.lineStyle = 6, "dotted"
ns.ResetSettings()
check(db.lineWidth == 3 and db.lineStyle == "solid" and #db.points == 200, "Defaults resets the line, keeps the journey")
check(#ERRORS == 0, "no Lua errors" .. (ERRORS[1] and (": " .. ERRORS[1]) or ""))
for _, l in ipairs(MilkSuite_Log and MilkSuite_Log.entries or {}) do if l.lv == "error" then out("  logged: " .. l.src .. ": " .. l.msg) end end
out(fails == 0 and "ALL GOOD" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
