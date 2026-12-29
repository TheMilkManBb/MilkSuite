-- Mini Screen: the dot strip's code. Turns a few bytes into 192 coloured
-- blocks (48 x 4) that the MilkSuite Log app reads off the screen.
--   blocks 0-3   sync colours
--   blocks 4-5   frame counter (12 bits)      blocks 6-7  payload length (12 bits)
--   blocks 8-189 payload bits, high bit first  blocks 190-191 checksum (12 bits)
-- Each block's red, green and blue are levels 0-3 (drawn as 0, 85, 170, 255),
-- so one block holds 6 bits. Only bags, gold and the chosen page are sent:
-- nothing about combat ever goes in here.
local _, MS = ...
local Strip = {}
MS.Strip = Strip

Strip.COLS, Strip.ROWS, Strip.BLOCKS = 48, 4, 192
Strip.CAPACITY = 136
local SYNC = { { 3, 0, 3 }, { 0, 3, 0 }, { 3, 3, 0 }, { 0, 0, 3 } }
Strip.SYNC = SYNC

local floor = math.floor
local function Bytes(n, count)
    local t = {}
    for i = count, 1, -1 do t[i] = n % 256; n = floor(n / 256) end
    return t
end
local function Cat(head, ...)
    local t = { head }
    for _, part in ipairs({ ... }) do
        if type(part) == "table" then for _, b in ipairs(part) do t[#t + 1] = b end else t[#t + 1] = part end
    end
    return t
end
local function Clamp(n, max) n = floor(tonumber(n) or 0); if n < 0 then return 0 elseif n > max then return max end return n end

Strip.Record = {
    page = function(n) return Cat(1, Clamp(n, 255)) end,
    gold = function(copper) return Cat(2, Bytes(Clamp(copper, 4294967295), 4)) end,
    bag  = function(bag, slots, id) return Cat(3, Clamp(bag, 255), Clamp(slots, 255), Bytes(Clamp(id, 16777215), 3)) end,
    slot = function(bag, slot, id, count, quality)
        return Cat(4, Clamp(bag, 255), Clamp(slot, 255), Bytes(Clamp(id, 16777215), 3), Bytes(Clamp(count, 65535), 2), Clamp(quality, 255))
    end,
}
Strip.RECORD_SIZE = { 2, 5, 6, 9 }

local function Block(v) return { floor(v / 16) % 4, floor(v / 4) % 4, v % 4 } end

function Strip.Frame(seq, bytes)
    local len = #bytes
    if len > Strip.CAPACITY then error("Mini Screen: frame too long (" .. len .. ")") end
    seq = seq % 4096
    local v, sum = {}, 0
    v[0], v[1], v[2], v[3] = 51, 12, 60, 3   -- the sync colours as 6-bit values
    v[4], v[5] = floor(seq / 64), seq % 64
    v[6], v[7] = floor(len / 64), len % 64
    local acc, nbits, i = 0, 0, 8
    for n = 1, len do
        local b = bytes[n]; sum = sum + b
        acc = acc * 256 + b; nbits = nbits + 8
        while nbits >= 6 do
            nbits = nbits - 6
            local d = 2 ^ nbits
            v[i] = floor(acc / d); acc = acc % d; i = i + 1
        end
    end
    if nbits > 0 then v[i] = acc * 2 ^ (6 - nbits); i = i + 1 end
    for k = i, 189 do v[k] = 0 end
    local check = (sum * 7 + len * 13 + seq) % 4096
    v[190], v[191] = floor(check / 64), check % 64
    local blocks = {}
    for k = 0, 191 do blocks[k + 1] = Block(v[k]) end
    return blocks
end
