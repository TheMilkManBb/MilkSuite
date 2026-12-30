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
