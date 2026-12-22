-- MemeBoard: the Shuffle choice plays a random library sound.
dofile(arg[2] .. "/mockwow.lua")
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end
local D = "interface\\addons\\milksuite\\media\\memeboard\\sounds\\"
SOUND_FILES = {}
for _, f in ipairs({ "a.ogg", "b.ogg", "c.ogg", "test.ogg" }) do SOUND_FILES[D .. f] = true end
local Suite = LoadAddon()
Fire("PLAYER_LOGIN"); RunTimers()
local MB = Suite.modules.meme.MB
local db = MilkSuite_MemeDB
db.lib.sounds = { "test.ogg", "a.ogg", "b.ogg", "gone.ogg", "c.ogg" }
local function last() return (SOUNDS_PLAYED[#SOUNDS_PLAYED] or ""):lower():match("[^\\]+$") end
local chat0, log0 = #CHAT, #MilkSuite_Log.entries
local trig = MB.NewTrigger({ name = "s", type = "SLASH", param = "s", sound = MB.SHUFFLE, cooldown = 0 })
db.triggers = { trig }
local seen, prev, twice, bad = {}, nil, false, false
for _ = 1, 300 do
  Slash("/mb play s")
  local l = last(); if not l or not SOUND_FILES[D .. l] then bad = true else seen[l] = (seen[l] or 0) + 1 end
  if l == prev then twice = true end; prev = l
end
check(seen["a.ogg"] and seen["b.ogg"] and seen["c.ogg"], ("all sounds come up (a %s, b %s, c %s)"):format(tostring(seen["a.ogg"]), tostring(seen["b.ogg"]), tostring(seen["c.ogg"])))
check(math.min(seen["a.ogg"] or 0, seen["b.ogg"] or 0, seen["c.ogg"] or 0) > 60, "about equally often")
check(not twice, "never the same one twice in a row")
check(not bad, "a missing file is skipped")
check(not seen["test.ogg"], "the test beep is left out")
local complained = false
for i = chat0 + 1, #CHAT do if CHAT[i]:find("play") then complained = true end end
for i = log0 + 1, #MilkSuite_Log.entries do if MilkSuite_Log.entries[i].lv == "error" then complained = true end end
check(not complained, "no complaints about the missing file")
db.lib.sounds = { "a.ogg" }
check(MB:PlaySound(MB.SHUFFLE) and last() == "a.ogg" and MB:PlaySound(MB.SHUFFLE) and last() == "a.ogg", "one sound: plays it every time")
db.lib.sounds = { "test.ogg" }
check(MB:PlaySound(MB.SHUFFLE) and last() == "test.ogg", "only the test beep: plays it")
db.lib.sounds = {}
local c1 = #CHAT
check(MB:PlaySound(MB.SHUFFLE) == false and MB:PlaySound(MB.SHUFFLE) == false, "empty library: reports failure")
check(#CHAT == c1 + 1, "and says so once")
MB:PlaySound("gone.ogg")
check(#CHAT == c1 + 2, "a named missing sound still gets its warning")

-- the picker: open it and click Shuffle
db.lib.sounds = { "a.ogg", "b.ogg" }; trig.sound = "a.ogg"
Suite:Open("meme"); RunTimers(); Tick(0.6)
local function button(find)
  for _, f in ipairs(AllFrames()) do
    local r = rawget(f, "text")
    local t = type(r) == "table" and r._text or f._text
    if type(t) == "string" and t:find(find, 1, true) and f._scripts and f._scripts.OnClick and (not f.IsVisible or f:IsVisible()) then return f end
  end
end
local p = button("a.ogg"); check(p, "the sound button shows the picked sound")
if p then
  p._scripts.OnClick(p)
  local s = button("Shuffle"); check(s, "Shuffle is in the list")
  if s then
    s._scripts.OnClick(s)
    check(trig.sound == MB.SHUFFLE, "clicking it picks Shuffle")
    local b = button("Shuffle"); check(b and not tostring(b._text):find("missing"), "the button says Shuffle, not missing")
  end
end
out("Harness errors: " .. #ERRORS)
for _, e in ipairs(ERRORS) do out("  " .. e) end
if #ERRORS > 0 then fails = fails + 1 end
out(fails == 0 and "ALL GOOD" or ("PROBLEMS: " .. fails))
