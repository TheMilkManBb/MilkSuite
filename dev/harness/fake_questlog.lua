-- A pretend quest log for the Quest Journal tests (folding zone headings, a watch list).
LOG = {
  { header = true, title = "The Barrens", collapsed = false },
  { title = "Raptor Teeth", level = 14, id = 101, xp = 1150, money = 11000, text = "Bring me teeth.", summary = "Collect 8 teeth.",
    obj = { { "Raptor Tooth: 3/8", false } }, items = { { "Fang Necklace", "tex1", 1, 2 } }, choices = {} },
  { title = "The Burning Caravan", level = 15, id = 102, xp = 1400, money = 9500, text = string.rep("The smoke can be seen from afar. ", 40),
    summary = "Find the caravan.", obj = { { "Find the caravan", true }, { "Kolkar Raider slain: 4/8", false } },
    items = {}, choices = { { "Raider's Edge", "t1", 1, 2 }, { "Trail Vest", "t2", 1, 2 }, { "Signet of Ash", "t3", 1, 3 } } },
  { header = true, title = "Ashenvale", collapsed = true },
  { title = "Into the Blackfathom", level = 19, id = 103, xp = 2650, money = 30000, obj = {}, items = {}, choices = {} },
  { header = true, title = "Durotar", collapsed = false },
  { title = "Wolves at the Old Mill", level = 11, id = 104, xp = 650, money = 4500, obj = {}, items = {}, choices = {}, complete = true },
  { title = "A Letter", level = 13, id = 105, xp = 900, money = 8000, obj = {}, items = {}, choices = {} },
  { title = "Kolkar Leaders", level = 16, id = 106, xp = 1750, money = 17500, obj = {}, items = {}, choices = {} },
  { title = "Echoes", level = 17, id = 107, xp = 2100, money = 21000, obj = {}, items = {}, choices = {} },
  { title = "Lost Caverns", level = 15, id = 108, xp = 1550, money = 15000, obj = {}, items = {}, choices = {} },
  { title = "Barrens Oasis", level = 12, id = 109, xp = 800, money = 0, obj = {}, items = {}, choices = {} },
}
local function Visible()
  local v, hide = {}, false
  for _, e in ipairs(LOG) do
    if e.header then hide = e.collapsed; v[#v + 1] = e elseif not hide then v[#v + 1] = e end
  end
  return v
end
local sel = 0
WATCH = {}
local expandCalls = 0
GetNumQuestLogEntries = function() local n = 0; for _, e in ipairs(Visible()) do if not e.header then n = n + 1 end end; return #Visible(), n end
GetQuestLogTitle = function(i)
  local e = Visible()[i]; if not e then return end
  if e.header then return e.title, 0, 0, true, e.collapsed end
  return e.title, e.level, 0, false, false, e.complete and 1 or nil, 0, e.id
end
ExpandQuestHeader = function(i) expandCalls = expandCalls + 1; if i == 0 then for _, e in ipairs(LOG) do if e.header then e.collapsed = false end end else Visible()[i].collapsed = false end end
CollapseQuestHeader = function(i) local e = Visible()[i]; if e and e.header then e.collapsed = true end end
GetQuestLogSelection = function() return sel end
SelectQuestLogEntry = function(i) sel = i end
local function S() return Visible()[sel] or {} end
GetQuestLogRewardMoney = function() return S().money or 0 end
GetQuestLogRewardXP = function() return S().xp or 0 end
GetQuestLogQuestText = function() return S().text or "", S().summary or "" end
GetNumQuestLeaderBoards = function(i) return #(Visible()[i].obj or {}) end
GetQuestLogLeaderBoard = function(j, i) local o = Visible()[i].obj[j]; return o[1], "monster", o[2] end
GetNumQuestLogRewards = function() return #(S().items or {}) end
GetQuestLogRewardInfo = function(j) return unpack(S().items[j]) end
GetNumQuestLogChoices = function() return #(S().choices or {}) end
GetQuestLogChoiceInfo = function(j) return unpack(S().choices[j]) end
GetQuestLogItemLink = function(kind, j) return "|Hitem:" .. j .. "|h[" .. kind .. "]|h" end
MAX_WATCHABLE_QUESTS = 5
local function IdAt(i) local e = Visible()[i]; return e and e.id end
IsQuestWatched = function(i) local id = IdAt(i); for _, w in ipairs(WATCH) do if w == id then return true end end; return false end
AddQuestWatch = function(i) local id = IdAt(i); assert(id, "watching a heading"); if not IsQuestWatched(i) then WATCH[#WATCH + 1] = id end end
RemoveQuestWatch = function(i) local id = IdAt(i); for k, w in ipairs(WATCH) do if w == id then table.remove(WATCH, k); return end end end
GetQuestIndexForWatch = function(w) local id = WATCH[w]; for i, e in ipairs(Visible()) do if e.id == id then return i end end end
local pushed
QuestLogPushQuest = function() pushed = S().id end

