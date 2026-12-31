-- Stream Dock: the game keys the N4's buttons press. Spare combinations
-- (Ctrl+Shift+F1..F6; never Alt, since Alt+F4 closes WoW) are bound to the game's own actions while the part is on;
-- the app presses one when you press its button and WoW is in front. Bindings can't
-- change in combat, so a change waits for combat to end.
local _, D = ...
local Keys = {}
D.Keys = Keys

Keys.LIST = {
    { key = "CTRL-SHIFT-F1", click = "MilkSuite_DockHearth" },
    { key = "CTRL-SHIFT-F2", action = "TOGGLECHARACTER0" },
    { key = "CTRL-SHIFT-F3", action = "INTERACTTARGET" },
    { key = "CTRL-SHIFT-F4", action = "TOGGLEWORLDMAP" },
    { key = "CTRL-SHIFT-F5", action = "OPENALLBAGS" },
    { key = "CTRL-SHIFT-F6", action = "SCREENSHOT" },
}

-- MilkSuite's own pages, one spare key each: F13-F24 are keys no keyboard has, so none of yours are in the way.
-- The plugin's MilkSuite button presses these (streamdock/propertyInspector/keys.js PARTS: same order).
Keys.PARTS = { "general", "threat", "buffer", "manager", "journey", "meme", "gold", "whatsit", "frametune", "bagsort", "journal", "finder",
    "emotes", "screen", "dock", "milktable", "consumables" }
local function OpenPart(key)
    local Suite = MilkSuite
    if key == "milktable" then
        if SlashCmdList and SlashCmdList.MILKTABLE then SlashCmdList.MILKTABLE("")
        elseif Suite then Suite:Print("MilkTable isn't installed.") end
        return
    end
    if not Suite then return end
    local info = Suite.MODULE_ADDONS and Suite.MODULE_ADDONS[key]
    if info and not (Suite.modules and Suite.modules[key]) and not Suite:ModuleAddonState(key).installed then
        Suite:Print(info.title .. " isn't installed. The MilkSuite Log app can add it.")
        return
    end
    Suite:Toggle(key)
end
for i, key in ipairs(Keys.PARTS) do
    local b = CreateFrame("Button", "MilkSuite_DockPart" .. i, UIParent)
    -- Newer clients send a bound key to a button as a press down (older ones as a release), and some send both:
    -- answer the first and skip its release, so the page opens once instead of opening and shutting.
    if b.RegisterForClicks then b:RegisterForClicks("AnyDown", "AnyUp") end
    local downAt = nil
    b:SetScript("OnClick", function(_, _, down)
        local now = GetTime and GetTime() or 0
        if down then downAt = now
        elseif downAt and now - downAt < 0.5 then downAt = nil; return end
        OpenPart(key)
    end)
    b:Hide()
    Keys.LIST[#Keys.LIST + 1] = { key = (i <= 12 and "CTRL-SHIFT-F" .. (12 + i)) or ("SHIFT-F" .. i), click = "MilkSuite_DockPart" .. i }
end

local owner = CreateFrame("Frame", "MilkSuite_DockKeys")
local hearth = CreateFrame("Button", "MilkSuite_DockHearth", UIParent, "SecureActionButtonTemplate")
hearth:SetAttribute("type", "item")
hearth:SetAttribute("item", "item:6948")
if hearth.RegisterForClicks then hearth:RegisterForClicks("AnyDown", "AnyUp") end
hearth:Hide()

local want, ready = false, false
local function Apply()
    if InCombatLockdown and InCombatLockdown() then return end
    if want and not ready then
        for _, k in ipairs(Keys.LIST) do
            if k.click then SetOverrideBindingClick(owner, true, k.key, k.click)
            else SetOverrideBinding(owner, true, k.key, k.action) end
        end
        ready = true
    elseif not want and ready then
        ClearOverrideBindings(owner)
        ready = false
    end
end

function Keys.Set(on) want = on and true or false; Apply() end
function Keys.Ready() return ready end

owner:RegisterEvent("PLAYER_REGEN_ENABLED")
owner:SetScript("OnEvent", Apply)
