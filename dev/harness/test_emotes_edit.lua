-- Emote bar: the Edit window, the tab, and Reset.
-- lua5.1 test_emotes_edit.lua <AddOns dir> <harness dir>
dofile(arg[2] .. "/mockwow.lua")
dofile(arg[2] .. "/emotes_fake.lua")
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end

local Suite = LoadAddon()
Fire("PLAYER_LOGIN"); RunTimers(); Fire("PLAYER_ENTERING_WORLD", true, false)
local EM = MilkSuite_EmoteBar
local db = MilkSuite_EmotesDB
local chosenRef = db.chosen
check(EM.OpenEdit and EM.EditRows and EM.SetEditFilter and EM.Move and EM.EditWidgets, "Edit's parts are there")
if not EM.EditRows then out(fails .. " FAILED"); os.exit(1) end

EM.OpenEdit()
local win = MilkSuite_EmoteEdit
check(win and win:IsShown(), "Edit opens")
local function Shown()
  local l = {}
  for _, r in ipairs(EM.EditRows()) do if r:IsShown() then l[#l + 1] = r end end
  return l
end
local function Find(token) for _, r in ipairs(Shown()) do if r.token == token then return r end end end
check(#Shown() >= 12, "it lists the game's emotes (" .. #Shown() .. " rows)")
local first = Shown()[1]
check(first.token == "APPLAUD" and first.icon._tex, "A-Z, each with a picture")
check(Find("WAVE").check:GetChecked() == true and Find("APPLAUD").check:GetChecked() ~= true, "ticks show what's on your bar")

-- tick / untick
local applaud = Find("APPLAUD")
applaud.check:SetChecked(true); applaud.check:Click()
check(db.chosen[9] == "APPLAUD", "ticking adds it at the end")
local shrinkCalled = false
local realShrink = Suite.AllowShrink
Suite.AllowShrink = function(self, v) if v == "MilkSuite_EmotesDB" then shrinkCalled = true end return realShrink(self, v) end
local wave = Find("WAVE")
wave.check:SetChecked(false); wave.check:Click()
local has = false
for _, t in ipairs(db.chosen) do if t == "WAVE" then has = true end end
check(not has, "unticking takes it off")
check(shrinkCalled, "and tells the data guard it's on purpose")
check(db.chosen == chosenRef, "the saved list is edited in place")

-- search
EM.SetEditFilter("da")
local rows = Shown()
check(#rows == 1 and rows[1].token == "DANCE", "searching \"da\" finds Dance")
EM.SetEditFilter("")

-- order
EM.Move("HUG", 1)
check(db.chosen[1] == "HUG", "moving Hug to the top")
local w = EM.EditWidgets()
check(w.up and w.down, "up and down buttons for your list")

-- per row, style
w.perRow:SetValue(6)
check(db.perRow == 6, "the per-row slider sets 6")
w.perRow:SetValue(12)
check(db.perRow == 8, "and stops at 8")
w.wheel:Click()
check(db.style == "wheel", "Wheel button picks the wheel")
check((w.note:GetText() or "") == "", "no note with 12 or fewer")
for _, t in ipairs({ "BURP", "CRY", "FLEX", "KISS", "ROAR" }) do EM.SetChosen(t, true) end
EM.RefreshEdit()
check(#EM.Chosen() == 13 and (w.note:GetText() or ""):find("12", 1, true), "with 13, a note says only the first 12 show")
w.bar:Click()
check(db.style == "bar" and (w.note:GetText() or "") == "", "Bar button picks the bar; the note goes")

-- the tab
Slash("/milk emotes")
check(AnyText("^Show the emote button$") ~= nil, "the tab has \"Show the emote button\"")
local t = EM.tabWidgets or {}
check(t.edit ~= nil, "and an Open Edit button")
win:Hide()
if t.edit then t.edit:Click() end
check(win:IsShown(), "which opens Edit")
local ns = Suite.modules.emotes
ns.SetEnabled(false)
check(not MilkSuite_EmoteButton:IsShown() and db.shown == false, "the switch hides the button")
ns.SetEnabled(true)

-- Reset all settings
shrinkCalled = false
Suite:ResetAllSettings()
local want = { "WAVE", "DANCE", "BOW", "LAUGH", "CHEER", "THANK", "SALUTE", "HUG" }
local same = #db.chosen == 8
for i, tk in ipairs(want) do if db.chosen[i] ~= tk then same = false end end
check(same and db.style == "bar" and db.perRow == 4, "Reset brings back the default eight, bar, 4 a row")
check(shrinkCalled and db.chosen == chosenRef, "in place, with the guard told")
Suite.AllowShrink = realShrink

check(#ERRORS == 0, "no Lua errors" .. (ERRORS[1] and (": " .. ERRORS[1]) or ""))
out(fails == 0 and "ALL GOOD" or (fails .. " FAILED"))
os.exit(fails == 0 and 0 or 1)
