-- Emote bar: a small button that opens your favourite emotes.
-- This file: the saved table, start-up and /emotes.
local ADDON_NAME, EM = ...
_G.MilkSuite_EmoteBar = EM

EM.DEFAULT_CHOSEN = { "WAVE", "DANCE", "BOW", "LAUGH", "CHEER", "THANK", "SALUTE", "HUG" }
EM.DEFAULTS = { style = "bar", perRow = 4, shown = true }

-- Fill in anything missing, in place, so the core's data guard keeps
-- seeing the same table.
function EM.SetUpDB()
    local db = type(MilkSuite_EmotesDB) == "table" and MilkSuite_EmotesDB or {}
    MilkSuite_EmotesDB = db
    if type(db.chosen) ~= "table" then
        db.chosen = {}
        for i, t in ipairs(EM.DEFAULT_CHOSEN) do db.chosen[i] = t end
    end
    for k, v in pairs(EM.DEFAULTS) do if db[k] == nil then db[k] = v end end
    if db.style ~= "bar" and db.style ~= "wheel" then db.style = "bar" end
    if type(db.perRow) ~= "number" then db.perRow = 4 end
    db.perRow = math.max(2, math.min(8, math.floor(db.perRow)))
    EM.db = db
    return db
end

local boot = CreateFrame("Frame")
boot:RegisterEvent("ADDON_LOADED")
boot:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        EM.SetUpDB()
        if EM.BuildButton then EM.BuildButton() end
        self:UnregisterEvent("ADDON_LOADED")
    end
end)

SLASH_MILKSUITE_EMOTES1 = "/emotes"
SLASH_MILKSUITE_EMOTES2 = "/emotebar"
SlashCmdList.MILKSUITE_EMOTES = function(msg)
    msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if msg == "edit" and EM.OpenEdit then EM.OpenEdit()
    elseif MilkSuite and MilkSuite.Open then MilkSuite:Open("emotes") end
end
