-- Mini Screen: the dot strip's code round-trips, and the shared sample is written.
-- lua5.1 test_screenstrip.lua <MilkSuite_MiniScreen dir> <harness dir> [fixture out]
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end

local MS = {}
assert(loadfile(arg[1] .. "/Strip.lua"))("MilkSuite_MiniScreen", MS)
local S = MS.Strip

-- A decoder written separately from the encoder, straight from the format notes.
local function Decode(blocks)
    local v = {}
    for i = 1, 192 do local b = blocks[i]; v[i - 1] = b[1] * 16 + b[2] * 4 + b[3] end
    local seq = v[4] * 64 + v[5]
    local len = v[6] * 64 + v[7]
    local bits = {}
    for i = 8, 189 do for k = 5, 0, -1 do bits[#bits + 1] = math.floor(v[i] / 2 ^ k) % 2 end end
    local bytes, sum = {}, 0
    for n = 0, len - 1 do
        local x = 0
        for k = 1, 8 do x = x * 2 + (bits[n * 8 + k] or 0) end
        bytes[#bytes + 1] = x; sum = sum + x
    end
    local ok = (sum * 7 + len * 13 + seq) % 4096 == v[190] * 64 + v[191]
    return seq, bytes, ok
end
MS_TEST_DECODE = Decode

local function Join(...)
    local t = {}
    for _, r in ipairs({ ... }) do for _, b in ipairs(r) do t[#t + 1] = b end end
    return t
end
local function Same(a, b)
    if #a ~= #b then return false end
    for i = 1, #a do if a[i] ~= b[i] then return false end end
    return true
end

check(S and S.CAPACITY == 136, "capacity is 136 bytes")
local R = S.Record
check(Same(R.page(1), { 1, 1 }), "PAGE record")
check(Same(R.gold(123456789), { 2, 7, 91, 205, 21 }), "GOLD record, 4 bytes big-endian")
check(Same(R.bag(2, 16, 4245), { 3, 2, 16, 0, 16, 149 }), "BAG record")
check(Same(R.slot(0, 3, 2287, 12, 1), { 4, 0, 3, 0, 8, 239, 0, 12, 1 }), "SLOT record")

local payload = Join(R.page(1), R.gold(123456789), R.bag(0, 16, 0), R.slot(0, 3, 2287, 12, 1))
local blocks = S.Frame(77, payload)
check(#blocks == 192, "192 blocks")
local sync = { { 3, 0, 3 }, { 0, 3, 0 }, { 3, 3, 0 }, { 0, 0, 3 } }
local syncOk = true
for i = 1, 4 do for c = 1, 3 do if blocks[i][c] ~= sync[i][c] then syncOk = false end end end
check(syncOk, "starts with the sync pattern")
local seq, got, ok = Decode(blocks)
check(seq == 77 and ok and Same(got, payload), "round trip")

local full = {}
for i = 1, 136 do full[i] = (i * 37) % 256 end
seq, got, ok = Decode(S.Frame(5, full))
check(ok and Same(got, full), "a full 136-byte payload round-trips")
local big = {}
for i = 1, 137 do big[i] = 1 end
check(not pcall(S.Frame, 1, big), "137 bytes is refused")

local bad = S.Frame(77, payload)
bad[20] = { (bad[20][1] + 1) % 4, bad[20][2], bad[20][3] }
seq, got, ok = Decode(bad)
check(not ok, "one changed block fails the checksum")

seq = Decode(S.Frame(4095, payload)); check(seq == 4095, "seq 4095")
seq, got, ok = Decode(S.Frame(0, payload)); check(seq == 0 and ok, "seq 0")
seq, got, ok = Decode(S.Frame(1, {})); check(ok and #got == 0, "an empty frame")

if arg[3] then
    local f = assert(io.open(arg[3], "w"))
    local hex = {}
    for _, b in ipairs(payload) do hex[#hex + 1] = string.format("%02x", b) end
    f:write("77\n", table.concat(hex), "\n")
    for row = 0, 3 do
        local line = {}
        for col = 1, 48 do local b = blocks[row * 48 + col]; line[#line + 1] = b[1] .. b[2] .. b[3] end
        f:write(table.concat(line, " "), "\n")
    end
    f:close()
end

out(fails == 0 and "ALL GOOD" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
