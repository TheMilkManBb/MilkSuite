-- Mini Screen: what the strip carries (bags, gold, page) and that nothing is lost.
-- lua5.1 test_screenstate.lua <MilkSuite_MiniScreen dir> <harness dir>
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end

-- Fake bags: BAGS[bag] = { size = n, id = bagItemID, [slot] = { itemID, stackCount, quality } }
BAGS = { [0] = { size = 16, id = 0 }, [1] = { size = 6, id = 4238 }, [2] = { size = 10, id = 4245 } }
MONEY, COMBAT = 5000, false
C_Container = {
    GetContainerNumSlots = function(b) return BAGS[b] and BAGS[b].size or 0 end,
    GetContainerItemInfo = function(b, s)
        local it = BAGS[b] and BAGS[b][s]
        if it then return { itemID = it[1], stackCount = it[2], quality = it[3] } end
    end,
    ContainerIDToInventoryID = function(b) return 30 + b end,
}
function GetInventoryItemID(_, slot) local b = BAGS[slot - 30]; return b and b.id ~= 0 and b.id or nil end
function GetMoney() return MONEY end
function InCombatLockdown() return COMBAT end
BAGS[0][1] = { 6948, 1, 1 }; BAGS[0][3] = { 2287, 12, 1 }; BAGS[1][2] = { 4306, 20, 1 }; BAGS[2][5] = { 9999, 1, 3 }

local MS = {}
assert(loadfile(arg[1] .. "/Strip.lua"))("MilkSuite_MiniScreen", MS)
assert(loadfile(arg[1] .. "/State.lua"))("MilkSuite_MiniScreen", MS)
local St = MS.State

local SIZE = { 2, 5, 6, 9 }
local function Records(bytes)
    local recs, i = {}, 1
    while i <= #bytes do
        local t = bytes[i]
        local n = SIZE[t]
        if not n then return recs, "unknown record type " .. tostring(t) end
        local b = function(k) return bytes[i + k] end
        if t == 1 then recs[#recs + 1] = { t = 1, page = b(1) }
        elseif t == 2 then recs[#recs + 1] = { t = 2, copper = ((b(1) * 256 + b(2)) * 256 + b(3)) * 256 + b(4) }
        elseif t == 3 then recs[#recs + 1] = { t = 3, bag = b(1), slots = b(2), id = (b(3) * 256 + b(4)) * 256 + b(5) }
        else recs[#recs + 1] = { t = 4, bag = b(1), slot = b(2), id = (b(3) * 256 + b(4)) * 256 + b(5), count = b(6) * 256 + b(7), q = b(8) } end
        i = i + n
    end
    return recs
end
-- What an app would know after reading every payload so far.
local seen = { slots = {}, bags = {} }
local function Take(n)
    local all = {}
    for _ = 1, n do
        local p = St.NextPayload()
        assert(#p <= MS.Strip.CAPACITY, "payload too big")
        local recs, err = Records(p)
        if err then return nil, err end
        for _, r in ipairs(recs) do
            all[#all + 1] = r
            if r.t == 4 then seen.slots[r.bag .. ":" .. r.slot] = r
            elseif r.t == 3 then seen.bags[r.bag] = r
            elseif r.t == 2 then seen.copper = r.copper
            elseif r.t == 1 then seen.page = r.page end
        end
    end
    return all
end

St.Scan()
Take(30)
local every = true
for b = 0, 2 do for s = 1, BAGS[b].size do if not seen.slots[b .. ":" .. s] then every = false end end end
check(every, "every slot is sent, empty ones too")
check(seen.slots["0:3"] and seen.slots["0:3"].id == 2287 and seen.slots["0:3"].count == 12, "a stack of 12 in backpack slot 3")
check(seen.slots["2:5"].q == 3, "item quality is sent")
check(seen.slots["0:2"].id == 0, "an empty slot is item 0")
check(seen.bags[1] and seen.bags[1].slots == 6 and seen.bags[1].id == 4238, "bag 1: 6 slots and its own item")
check(seen.bags[0].slots == 16 and seen.bags[0].id == 0, "backpack: 16 slots")
check(seen.bags[3] and seen.bags[3].slots == 0, "an empty bag place says 0 slots")
check(seen.copper == 5000, "gold is sent")
check(St.Pending() == 0 and St.RoundDone(), "nothing left waiting after a full round")

-- Move the stack from slot 3 to slot 9.
BAGS[0][9], BAGS[0][3] = BAGS[0][3], nil
St.Scan()
check(St.Pending() == 2, "moving one item queues exactly 2 slots (got " .. St.Pending() .. ")")
check(not St.RoundDone(), "a change starts a new round")
local recs = Take(1)
check(recs[2] and recs[2].t == 4 and recs[3] and recs[3].t == 4, "the changes come right after the page")
check(seen.slots["0:9"].id == 2287 and seen.slots["0:3"].id == 0, "the app sees the move")

-- Swap bag 2 (10 slots) for a smaller bag (4 slots).
BAGS[2] = { size = 4, id = 828, [1] = { 2589, 5, 1 } }
St.Scan()
check(St.Pending() == 5, "swapping a bag queues the bag and its 4 slots (got " .. St.Pending() .. ")")
Take(1)
check(seen.bags[2].slots == 4 and seen.bags[2].id == 828, "the app sees the new bag")
check(seen.slots["2:1"].id == 2589, "and what's in it")

-- 100 changes at once (selling, logging in): none lost.
BAGS[3] = { size = 20, id = 1 }; BAGS[4] = { size = 20, id = 2 }; BAGS[1].size = 20
BAGS[0].size = 36
local want = {}
for b = 0, 4 do
    for s = 1, BAGS[b].size do
        if #want < 100 then BAGS[b][s] = { 3000 + #want, 2, 2 }; want[#want + 1] = { b, s, 3000 + #want } end
    end
end
St.Scan()
local frames = 0
while St.Pending() > 0 and frames < 50 do Take(1); frames = frames + 1 end
local allThere = true
for _, w in ipairs(want) do local r = seen.slots[w[1] .. ":" .. w[2]]; if not r or r.id ~= w[3] then allThere = false end end
check(allThere, "100 changed slots all arrive (" .. frames .. " frames)")
check(frames <= 10, "and quickly")

-- Gold and page.
MONEY = 123456; St.Scan(); Take(1)
check(seen.copper == 123456, "gold change is sent")
St.SetPage(2)
recs = Take(1)
check(recs[1].t == 1 and recs[1].page == 2, "the chosen page leads the next frame")

-- In combat: still sending, and only these four kinds of record.
COMBAT = true
BAGS[0][1] = nil; St.Scan()
local ok, err = Take(20)
check(ok ~= nil, "in combat only the four record kinds appear" .. (err and (": " .. err) or ""))
check(seen.slots["0:1"].id == 0, "bags still update in combat")

-- The reagent bag (bag 5 in games that have one) is sent too.
BAGS[5] = { size = 12, id = 194019, [2] = { 2589, 40, 1 } }
St.Scan()
Take(60)
check(seen.bags[5] and seen.bags[5].slots == 12 and seen.bags[5].id == 194019, "the reagent bag is sent")
check(seen.slots["5:2"] and seen.slots["5:2"].id == 2589 and seen.slots["5:2"].count == 40, "and what's in it")

out(fails == 0 and "ALL GOOD" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
