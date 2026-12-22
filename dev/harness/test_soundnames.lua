-- MemeBoard finds sound files whose names differ a little from the library entry.
dofile(arg[2] .. "/mockwow.lua")
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end
local D = "interface\\addons\\milksuite\\media\\memeboard\\sounds\\"
-- the user's real folder
SOUND_FILES = {}
for _, f in ipairs({ "air horn.ogg", "bruh_moment.ogg", "oh yeah x2.ogg", "oh no.wav", "tada.ogg",
                     "tab_recording_1.ogg", "test.ogg", "big wow.wav", "witnessme.ogg" }) do SOUND_FILES[D .. f] = true end
local Suite = LoadAddon()
Fire("PLAYER_LOGIN"); RunTimers()
local MB = Suite.modules.meme.MB
local function last() return (SOUNDS_PLAYED[#SOUNDS_PLAYED] or ""):lower() end
for lib, file in pairs({ ["air_horn.ogg"] = "air horn.ogg", ["oh_yeah_x2.ogg"] = "oh yeah x2.ogg",
                         ["oh_no.ogg"] = "oh no.wav", ["test.ogg"] = "test.ogg", ["witnessme"] = "witnessme.ogg" }) do
    local ok = MB:PlaySound(lib, "Master")
    check(ok and last() == D .. file, lib .. " -> plays " .. file)
end
check(MilkSuite_MemeDB.soundFix["air_horn.ogg"] == "air horn.ogg", "remembers the file that worked")
local n = #SOUNDS_PLAYED
MB:PlaySound("air_horn.ogg")
check(#SOUNDS_PLAYED == n + 1 and last() == D .. "air horn.ogg", "next time goes straight to it")
local chat0 = #CHAT
check(MB:PlaySound("nothere.ogg") == false, "a missing file reports failure")
local logged
for _, e in ipairs(MilkSuite_Log.entries) do if e.lv == "error" and e.msg:find("nothere.ogg") then logged = e.msg end end
check(logged and logged:find("Media\\MemeBoard\\Sounds"), "failure logged as an error with the folder: " .. tostring(logged))
local said = 0
for i = chat0 + 1, #CHAT do if CHAT[i]:find("nothere") then said = said + 1 end end
MB:PlaySound("nothere.ogg")
local said2 = 0
for i = chat0 + 1, #CHAT do if CHAT[i]:find("nothere") then said2 = said2 + 1 end end
check(said == 1 and said2 == 1, "the chat warning shows once per sound per session")
out("Harness errors: " .. #ERRORS)
if #ERRORS > 0 then fails = fails + 1 end
out(fails == 0 and "ALL GOOD" or ("PROBLEMS: " .. fails))
