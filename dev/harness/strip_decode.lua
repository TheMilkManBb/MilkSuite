-- A decoder for the Mini Screen strip written from the format notes, kept apart
-- from the addon's encoder so the tests check one against the other.
-- Decode(blocks) -> seq, bytes, ok   (blocks: 192 entries of {r, g, b} levels 0-3)
return function(blocks)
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
    local ok = len <= 136 and (sum * 7 + len * 13 + seq) % 4096 == v[190] * 64 + v[191]
    return seq, bytes, ok
end
