-- Price Check: auction house prices on every tooltip. Its data kept safe, the usual price, the scan,
-- the tooltip lines.
-- lua5.1 test_prices_part.lua <AddOns dir> <harness dir>
dofile(arg[2] .. "/mockwow.lua")
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end

NOW = 1767200000
time = function() return NOW end
function GetRealmName() return "Forever" end
function UnitFactionGroup() return "Horde", "Horde" end

local Suite = LoadAddon()
Fire("PLAYER_LOGIN"); RunTimers(); Fire("PLAYER_ENTERING_WORLD", true, false); Tick(0.1)
check(#ERRORS == 0, "loads with no errors" .. (ERRORS[1] and (": " .. ERRORS[1]) or ""))
local P = _G.MilkSuite_Prices

-- A part like every other, its data kept safe.
check(type(MilkSuite_PricesDB) == "table" and type(MilkSuite_PricesDB.realms) == "table", "MilkSuite_PricesDB exists")
check(Suite.MODULE_ADDONS.prices and Suite.MODULE_ADDONS.prices.addon == "MilkSuite_Prices", "the core lists the part")
local inOrder = false
for _, k in ipairs(Suite.MODULE_ORDER) do if k == "prices" then inOrder = true end end
check(inOrder, "Price Check has its own tab")
local declared
for _, d in ipairs(Suite.DATA) do if d.var == "MilkSuite_PricesDB" and d.module == "prices" then declared = d end end
check(declared and declared.count, "the core keeps its data safe (Suite.DATA, with a count)")
local toc, core = ReadToc("MilkSuite_Prices"), ReadToc("MilkSuite")
check(toc.fields.SavedVariables == nil and core.fields.SavedVariables:find("MilkSuite_PricesDB", 1, true)
    and core.fields["X-MilkSuite-Parts"]:find("MilkSuite_Prices", 1, true), "only the core TOC declares its table, and lists the part")
check(toc.fields.Version == core.fields.Version, "same version as the core")

-- The usual price: the middle of the last scans within two weeks.
local function scan(at, list) NOW = at; P.Record(list, at) end
scan(NOW - 3 * 86400, { [2589] = { p = 100, q = 20 }, [4306] = { p = 900, q = 5 } })
scan(NOW + 3600, { [2589] = { p = 5, q = 1 }, [4306] = { p = 1000, q = 4 } })          -- someone's silly listing
scan(NOW + 3600, { [2589] = { p = 120, q = 30 }, [4306] = { p = 950, q = 6 } })
local usual, age, count = P.Usual(2589)
check(usual == 100 and age == 0 and count == 30, "usual: the middle of recent scans, not one silly listing: " .. tostring(usual) .. " " .. tostring(age) .. " " .. tostring(count))
for i = 1, 6 do scan(NOW + 60, { [2589] = { p = 200 + i, q = 1 } }) end
local raw = MilkSuite_PricesDB.realms["Forever-Horde"].items[2589]
local n = 0; for _ in raw:gmatch("[^;]+") do n = n + 1 end
check(n == 5, "each item keeps its last 5 scans: " .. n)
check(P.Seen(2589) == "listed" and P.Seen(4306) == "gone", "an item the last scan didn't see is gone from the AH")
check(P.Seen(12345) == nil and P.Usual(12345) == nil, "never seen: nothing")
NOW = NOW + 20 * 86400
local u2, a2 = P.Usual(4306)
check(u2 == 950 and a2 >= 20 * 86400 - 3700, "older than two weeks: the last price, with its age")
local items = 0; for _ in pairs(MilkSuite_PricesDB.realms["Forever-Horde"].items) do items = items + 1 end
check(declared.count(MilkSuite_PricesDB) == items, "the safeguard counts the items priced")

out(fails == 0 and "ALL GOOD" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
