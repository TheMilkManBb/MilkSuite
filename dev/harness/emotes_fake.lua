-- Shared by the Emote bar tests: a game with these emotes, DoEmote recorded.
local LIST = { "WAVE", "DANCE", "BOW", "LAUGH", "CHEER", "THANK", "SALUTE", "HUG",
  "APPLAUD", "BURP", "CRY", "FLEX", "KISS", "ROAR", "SLEEP", "BEG" }
for i, t in ipairs(LIST) do
  _G["EMOTE" .. i .. "_TOKEN"] = t
  _G["EMOTE" .. i .. "_CMD1"] = "/" .. t:lower()
end
EMOTES_DONE = {}
DoEmote = function(t) EMOTES_DONE[#EMOTES_DONE + 1] = t end
-- frames remember size, points and textures (the mock forgets them otherwise)
do
  local probe = CreateFrame("Frame"):CreateTexture()
  local mt = getmetatable(probe)
  local old = mt.__index
  mt.__index = function(t, k)
    if k == "SetTexture" then return function(s, v) s._tex = v end end
    if k == "SetSize" then return function(s, w, h) s._w, s._h = w, h end end
    if k == "SetWidth" then return function(s, w) s._w = w end end
    if k == "SetHeight" then return function(s, h) s._h = h end end
    if k == "GetWidth" then return function(s) return s._w or 100 end end
    if k == "GetHeight" then return function(s) return s._h or 20 end end
    if k == "SetPoint" then return function(s, ...) s._point = { ... } end end
    if k == "GetPoint" then return function(s) local p = s._point or { "CENTER" }; return p[1], p[2], p[3], p[4], p[5] end end
    return old(t, k)
  end
end
