-- MemeBoard kill switch: key binding, stop everything, off/on.
-- lua5.1 test_killswitch.lua <AddOns dir> <harness dir>
dofile(arg[2] .. "/mockwow.lua")
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end
local Suite = LoadAddon()
Fire("PLAYER_LOGIN"); RunTimers()
Fire("PLAYER_ENTERING_WORLD", true, false)
local MB = Suite.modules.meme.MB

-- Bindings.xml: right names, and the functions it calls exist
local f = assert(io.open(arg[1] .. "/MilkSuite_MemeBoard/Bindings.xml")); local xml = f:read("*a"); f:close()
for name, fn in xml:gmatch('<Binding name="([%w_]+)".->%s*([%w_]+)%(%)') do
    check(_G["BINDING_NAME_" .. name] and type(_G[fn]) == "function", "binding " .. name .. " has a name and calls " .. fn .. "()")
end
check(BINDING_HEADER_MILKSUITE == "MilkSuite", "Key Bindings header: MilkSuite")

-- something playing
Slash("/mb play test")
local shown = function()
    for _, o in ipairs(AllFrames()) do
        if o:IsShown() and o.tex and tostring(o.tex._tex):find("MemeBoard\\Images\\smiley") then return true end
    end
end
check(#SOUNDS_PLAYED >= 1 and shown(), "/mb play test: sound and picture")
local before = #SOUNDS_PLAYED

-- the key binding presses the kill switch
MilkSuite_MemeBoardKillSwitch()
check(#STOPPED >= 1 and STOPPED[#STOPPED] == SOUND_HANDLE, "kill switch stops the sound")
check(not shown(), "and hides the picture")
check(MilkSuite_MemeDB.enabled == false, "and turns MemeBoard off")
Slash("/mb play test")
Fire("PLAYER_LEVEL_UP")
check(#SOUNDS_PLAYED == before, "nothing fires while it's off")
MilkSuite_MemeBoardKillSwitch()
check(MilkSuite_MemeDB.enabled == true, "pressing it again turns MemeBoard back on")
Slash("/mb play test")
check(#SOUNDS_PLAYED == before + 1, "and triggers fire again")
MilkSuite_MemeBoardStopAll()
check(not shown() and MilkSuite_MemeDB.enabled == true, "stop key: stops what's playing, stays on")
Slash("/mb kill"); check(MilkSuite_MemeDB.enabled == false, "/mb kill works too")
Slash("/mb kill"); check(MilkSuite_MemeDB.enabled == true, "/mb kill again turns it on")

-- setting the key from the MemeBoard tab
Suite:Open("meme"); Tick(0.1)
local function btn(pat)
    for _, o in ipairs(AllFrames()) do if o._kind == "Button" and o:IsVisible() and tostring(o._text):find(pat) then return o end end
end
local keyB = btn("Set a key")
check(keyB, "tab shows 'Set a key...'")
keyB:Click()
check(tostring(keyB._text):find("Press a key"), "click: waits for a key")
CTRL_DOWN = true
keyB._scripts.OnKeyDown(keyB, "LCTRL")
check(keyB.capturing, "a modifier alone doesn't count")
keyB._scripts.OnKeyDown(keyB, "K")
CTRL_DOWN = false
check(BINDINGS["CTRL-K"] == "MILKSUITE_MEMEBOARD_KILL" and BINDINGS_SAVED >= 1, "Ctrl+K bound to the kill switch and saved")
check(tostring(keyB._text):find("Ctrl%-K"), "button shows the key: " .. tostring(keyB._text))
BINDINGS.J = "TOGGLEQUESTLOG"
keyB:Click(); keyB._scripts.OnKeyDown(keyB, "J")
check(BINDINGS.J == "MILKSUITE_MEMEBOARD_KILL" and BINDINGS["CTRL-K"] == nil, "a new key replaces the old one")
keyB:Click(); keyB._scripts.OnKeyDown(keyB, "ESCAPE")
check(BINDINGS.J == "MILKSUITE_MEMEBOARD_KILL" and not keyB.capturing, "Esc cancels without changing it")
COMBAT = true
keyB:Click()
check(not keyB.capturing, "can't start setting a key in combat")
COMBAT = false
local killB = btn("Kill now")
killB:Click()
check(MilkSuite_MemeDB.enabled == false and btn("Turn back on"), "Kill now button, then it says Turn back on")
btn("Turn back on"):Click()
check(MilkSuite_MemeDB.enabled == true, "Turn back on works")
btn("Unbind"):Click()
check(next(BINDINGS) == nil or not GetBindingKey("MILKSUITE_MEMEBOARD_KILL"), "Unbind clears the key")

out("Harness errors: " .. #ERRORS)
for _, e in ipairs(ERRORS) do out("  " .. e) end
if #ERRORS > 0 then fails = fails + 1 end
out(fails == 0 and "ALL GOOD" or ("PROBLEMS: " .. fails))
