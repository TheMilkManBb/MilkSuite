-- MilkTable: board, dice and card games to play with friends.
-- This file: the saved table, the shared number maker, the list of games.
local ADDON_NAME, MT = ...
MilkTable = MT

MT.VERSION = "0.2.1"
MT.Games, MT.GameOrder = {}, {}

-- Every game registers itself here. See docs/plan.md for what a game holds.
function MT.AddGame(G)
    MT.Games[G.key] = G
    MT.GameOrder[#MT.GameOrder + 1] = G.key
end

-- A number maker that gives the same numbers on every copy from the same
-- seed, so dice and shuffles match for all players. (The game's own random
-- can't be seeded.) Park-Miller: exact with Lua's numbers.
function MT.NewRand(seed)
    local x = math.floor(tonumber(seed) or 1) % 2147483646 + 1
    return function(n)
        x = (x * 16807) % 2147483647
        if not n then return x end
        return x % n + 1
    end
end

-- Shuffles a list in place with a number maker.
function MT.Shuffle(list, rand)
    for i = #list, 2, -1 do
        local j = rand(i)
        list[i], list[j] = list[j], list[i]
    end
    return list
end

MT.DEFAULTS = { aiTesting = false, stats = {}, shown = true, level = "normal" }

function MT.SetUpDB()
    local db = type(MilkTableDB) == "table" and MilkTableDB or {}
    MilkTableDB = db
    for k, v in pairs(MT.DEFAULTS) do
        if db[k] == nil then db[k] = type(v) == "table" and {} or v end
    end
    MT.db = db
    return db
end

local boot = CreateFrame("Frame")
boot:RegisterEvent("ADDON_LOADED")
boot:SetScript("OnEvent", function(self, event, name)
    if name ~= ADDON_NAME then return end
    MT.SetUpDB()
    if MT.OnReady then MT.OnReady() end
    self:UnregisterEvent("ADDON_LOADED")
end)
