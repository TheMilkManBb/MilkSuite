-- Stream Dock: the dot strip's code (the same format as Mini Screen's, with its own
-- sync colours so the app tells the two apart). Turns a few bytes into 192 blocks.
--   blocks 0-3 sync (values 15, 48, 12, 51)   4-5 frame counter   6-7 length
--   8-189 payload bits, high bit first         190-191 checksum
-- Only the figures listed in Info.lua go in: nothing about combat or targets.
local _, D = ...
local Strip = {}
D.Strip = Strip

Strip.COLS, Strip.ROWS, Strip.BLOCKS, Strip.CAPACITY = 48, 4, 192, 136
local floor = math.floor

function Strip.Bytes(n, count)
    local t = {}
    for i = count, 1, -1 do t[i] = n % 256; n = floor(n / 256) end
    return t
end
function Strip.Clamp(n, max) n = floor(tonumber(n) or 0); if n < 0 then return 0 elseif n > max then return max end return n end

local function Block(v) return { floor(v / 16) % 4, floor(v / 4) % 4, v % 4 } end

function Strip.Frame(seq, bytes)
    local len = #bytes
    if len > Strip.CAPACITY then error("Stream Dock: frame too long (" .. len .. ")") end
    seq = seq % 4096
    local v, sum = {}, 0
    v[0], v[1], v[2], v[3] = 15, 48, 12, 51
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
