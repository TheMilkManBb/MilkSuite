-- Finder: search every item in the game by name, with real tooltips.
-- This file: the saved table, start-up, the key binding and /find.
local ADDON_NAME, FD = ...
_G.MilkSuite_Finder = FD

FD.SETTINGS = { onlySeen = false, w = 420, h = 360 }

function FD.Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cff40c0ffFinder:|r " .. tostring(msg))
end

-- Fill in anything missing, in place, so the core's data guard always sees
-- the same table.
function FD.SetUpDB()
    local db = type(MilkSuite_FinderDB) == "table" and MilkSuite_FinderDB or {}
    MilkSuite_FinderDB = db
    for _, k in ipairs({ "names", "kinds", "seen", "none" }) do
        if type(db[k]) ~= "table" then db[k] = {} end
    end
    if type(db.fill) ~= "table" then db.fill = {} end
    if type(db.fill.next) ~= "number" then db.fill.next = 1 end
    if db.fill.done == nil then db.fill.done = false end
    if db.fill.rescan == nil then db.fill.rescan = false end
    if type(db.settings) ~= "table" then db.settings = {} end
    for k, v in pairs(FD.SETTINGS) do if db.settings[k] == nil then db.settings[k] = v end end
    FD.db = db
    return db
end

-- The starter list (Starter.lua) goes into your list once per new starter list: only
-- items you don't have a name for yet are added, so nothing of yours is changed.
-- Returns how many were added.
function FD.AddStarter(db)
    local text, ver = FD.STARTER, FD.STARTER_VERSION
    FD.STARTER = nil   -- not needed again: let the game free it
    if type(text) ~= "string" or not ver or db.starter == ver then return 0 end
    local names, kinds, added = db.names, db.kinds, 0
    for id, kind, name in text:gmatch("(%d+)\t(%-?%d+)\t([^\n]+)") do
        id = tonumber(id)
        if id and not names[id] then
            names[id] = name
            if kinds[id] == nil then kinds[id] = tonumber(kind) or 15 end
            added = added + 1
        end
    end
    db.starter = ver
    return added
end

local boot = CreateFrame("Frame")
boot:RegisterEvent("ADDON_LOADED")
boot:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        FD.AddStarter(FD.SetUpDB())
        if FD.OnReady then FD.OnReady() end
        self:UnregisterEvent("ADDON_LOADED")
    end
end)

BINDING_HEADER_MILKSUITE_FINDER = "MilkSuite Finder"
BINDING_NAME_MILKSUITE_FINDER_TOGGLE = "Open Finder"
function MilkSuite_FinderToggle() if FD.ToggleWindow then FD.ToggleWindow() end end

SLASH_MILKSUITE_FINDER1 = "/find"
SLASH_MILKSUITE_FINDER2 = "/finder"
SlashCmdList.MILKSUITE_FINDER = function(msg)
    msg = (msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if not FD.db then return end
    FD.ToggleWindow(msg ~= "" and msg or nil)
end
