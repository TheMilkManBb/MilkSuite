-- Where zones and dungeons are, roughly, so the book can sort quests by how far
-- away they are. Positions are the middle of each zone on its continent's map
-- (0 to 1 across and down); a dungeon is placed at its entrance.
local _, J = ...

local EK, KA = "Eastern Kingdoms", "Kalimdor"
local Z = {
    -- Eastern Kingdoms
    ["Tirisfal Glades"] = { EK, 0.44, 0.22 }, ["Undercity"] = { EK, 0.43, 0.25 }, ["Ruins of Lordaeron"] = { EK, 0.43, 0.25 },
    ["Western Plaguelands"] = { EK, 0.52, 0.22 }, ["Eastern Plaguelands"] = { EK, 0.62, 0.20 },
    ["Silverpine Forest"] = { EK, 0.40, 0.32 }, ["Hillsbrad Foothills"] = { EK, 0.48, 0.35 },
    ["Alterac Mountains"] = { EK, 0.50, 0.30 }, ["The Hinterlands"] = { EK, 0.60, 0.30 },
    ["Arathi Highlands"] = { EK, 0.56, 0.38 }, ["Wetlands"] = { EK, 0.53, 0.47 },
    ["Loch Modan"] = { EK, 0.59, 0.53 }, ["Dun Morogh"] = { EK, 0.48, 0.55 }, ["Ironforge"] = { EK, 0.50, 0.53 },
    ["Searing Gorge"] = { EK, 0.47, 0.62 }, ["Badlands"] = { EK, 0.56, 0.62 }, ["Burning Steppes"] = { EK, 0.49, 0.68 },
    ["Redridge Mountains"] = { EK, 0.53, 0.73 }, ["Elwynn Forest"] = { EK, 0.45, 0.75 }, ["Stormwind City"] = { EK, 0.42, 0.74 },
    ["Westfall"] = { EK, 0.40, 0.80 }, ["Duskwood"] = { EK, 0.46, 0.81 }, ["Deadwind Pass"] = { EK, 0.52, 0.82 },
    ["Swamp of Sorrows"] = { EK, 0.57, 0.79 }, ["Blasted Lands"] = { EK, 0.57, 0.86 },
    ["Stranglethorn Vale"] = { EK, 0.45, 0.90 }, ["Booty Bay"] = { EK, 0.43, 0.95 },
    -- Kalimdor
    ["Teldrassil"] = { KA, 0.42, 0.12 }, ["Darnassus"] = { KA, 0.40, 0.12 }, ["Moonglade"] = { KA, 0.53, 0.18 },
    ["Winterspring"] = { KA, 0.62, 0.20 }, ["Darkshore"] = { KA, 0.47, 0.24 }, ["Felwood"] = { KA, 0.52, 0.30 },
    ["Ashenvale"] = { KA, 0.48, 0.38 }, ["Azshara"] = { KA, 0.70, 0.33 }, ["Stonetalon Mountains"] = { KA, 0.38, 0.45 },
    ["Durotar"] = { KA, 0.63, 0.47 }, ["Orgrimmar"] = { KA, 0.62, 0.42 }, ["The Barrens"] = { KA, 0.55, 0.55 },
    ["Ratchet"] = { KA, 0.61, 0.54 }, ["Desolace"] = { KA, 0.33, 0.57 }, ["Mulgore"] = { KA, 0.43, 0.65 },
    ["Thunder Bluff"] = { KA, 0.40, 0.63 }, ["Dustwallow Marsh"] = { KA, 0.62, 0.68 }, ["Feralas"] = { KA, 0.33, 0.72 },
    ["Thousand Needles"] = { KA, 0.53, 0.75 }, ["Tanaris"] = { KA, 0.60, 0.85 }, ["Un'Goro Crater"] = { KA, 0.50, 0.85 },
    ["Silithus"] = { KA, 0.37, 0.85 },
}
-- dungeons and raids, at their entrances
local D = {
    ["Ragefire Chasm"] = "Orgrimmar", ["Wailing Caverns"] = { KA, 0.53, 0.52 }, ["The Deadmines"] = { EK, 0.39, 0.84 },
    ["Deadmines"] = { EK, 0.39, 0.84 }, ["Shadowfang Keep"] = { EK, 0.41, 0.35 }, ["Blackfathom Deeps"] = { KA, 0.43, 0.35 },
    ["The Stockade"] = "Stormwind City", ["Stormwind Stockade"] = "Stormwind City", ["Gnomeregan"] = { EK, 0.45, 0.54 },
    ["Razorfen Kraul"] = { KA, 0.50, 0.66 }, ["Scarlet Monastery"] = { EK, 0.49, 0.20 }, ["Razorfen Downs"] = { KA, 0.53, 0.70 },
    ["Uldaman"] = { EK, 0.56, 0.60 }, ["Zul'Farrak"] = { KA, 0.57, 0.80 }, ["Maraudon"] = { KA, 0.30, 0.60 },
    ["Sunken Temple"] = { EK, 0.58, 0.80 }, ["The Temple of Atal'Hakkar"] = { EK, 0.58, 0.80 },
    ["Blackrock Depths"] = { EK, 0.48, 0.65 }, ["Blackrock Spire"] = { EK, 0.48, 0.65 },
    ["Lower Blackrock Spire"] = { EK, 0.48, 0.65 }, ["Upper Blackrock Spire"] = { EK, 0.48, 0.65 },
    ["Blackrock Mountain"] = { EK, 0.48, 0.65 }, ["Molten Core"] = { EK, 0.48, 0.65 }, ["Blackwing Lair"] = { EK, 0.48, 0.65 },
    ["Dire Maul"] = { KA, 0.36, 0.70 }, ["Scholomance"] = { EK, 0.55, 0.26 }, ["Stratholme"] = { EK, 0.62, 0.16 },
    ["Onyxia's Lair"] = { KA, 0.63, 0.72 }, ["Zul'Gurub"] = { EK, 0.50, 0.86 }, ["Naxxramas"] = { EK, 0.65, 0.20 },
    ["Ruins of Ahn'Qiraj"] = { KA, 0.35, 0.92 }, ["Temple of Ahn'Qiraj"] = { KA, 0.35, 0.92 },
}
for name, v in pairs(D) do if type(v) == "string" then D[name] = Z[v] end end

-- Where a zone (or dungeon) is: continent, x, y, and whether it's a dungeon. nil if unknown
-- (Seasonal, class and profession headings, and places this list doesn't have).
function J.ZonePos(name)
    if not name then return end
    local p = Z[name]
    if p then return p[1], p[2], p[3], false end
    p = D[name]
    if p then return p[1], p[2], p[3], true end
end

function J.IsDungeon(name) return D[name] ~= nil end

-- Where you are now: your zone, or the dungeon you're in.
function J.HereZone()
    local z = GetRealZoneText and GetRealZoneText()
    if z and J.ZonePos(z) then return z end
    z = GetZoneText and GetZoneText()
    if z and J.ZonePos(z) then return z end
end

-- How far a zone is from where you stand. Another continent counts as farther than
-- anywhere on this one.
function J.ZoneDistance(name, here)
    local c, x, y = J.ZonePos(name)
    if not c then return nil end
    local hc, hx, hy = J.ZonePos(here)
    if not hc then return 0 end
    local d = math.sqrt((x - hx) ^ 2 + (y - hy) ^ 2)
    if c ~= hc then d = d + 3 end
    return d
end
