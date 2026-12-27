-- Emote bar: the game's emote list (from its numbered emote globals, so it
-- matches this client and its language), the chosen list, doing an emote.
local _, EM = ...

local cache, byToken

local function Build()
    cache, byToken = {}, {}
    local last = MAXEMOTEINDEX or 1000
    for i = 1, last do
        local token, cmd = _G["EMOTE" .. i .. "_TOKEN"], _G["EMOTE" .. i .. "_CMD1"]
        if type(token) == "string" and type(cmd) == "string" and not byToken[token] then
            local word = cmd:gsub("^/", "")
            local e = { token = token, cmd = cmd, name = word:sub(1, 1):upper() .. word:sub(2) }
            cache[#cache + 1] = e
            byToken[token] = e
        end
    end
    table.sort(cache, function(a, b) return a.name:lower() < b.name:lower() end)
end

function EM.All()
    if not cache then Build() end
    return cache
end

function EM.Info(token)
    if not byToken then Build() end
    return byToken[token]
end

function EM.Name(token)
    local e = EM.Info(token)
    return e and e.name or tostring(token)
end

-- Does the emote at your target, if you have one (the same as typing it).
function EM.Do(token)
    if not EM.Info(token) then return false end
    if DoEmote then DoEmote(token) end
    return true
end

-- The chosen emotes this game has, in order. The saved list keeps the rest.
function EM.Chosen()
    local list = {}
    for _, t in ipairs(EM.db and EM.db.chosen or {}) do
        if EM.Info(t) then list[#list + 1] = t end
    end
    return list
end

-- file, left, right, top, bottom, drawn. Not drawn = the speech bubble.
function EM.Picture(token)
    local P = EM.PICTURES
    local c = P[token]
    if c then return P.file, c[1], c[2], c[3], c[4], true end
    c = P.BUBBLE
    return P.file, c[1], c[2], c[3], c[4], false
end

function EM.Letter(token)
    return (EM.Name(token):sub(1, 1):upper())
end

-- Show an emote's picture on a texture, with the letter on bubbles.
function EM.ShowPicture(tex, letter, token)
    local file, l, r, t, b, drawn = EM.Picture(token)
    tex:SetTexture(file)
    tex:SetTexCoord(l, r, t, b)
    if letter then letter:SetText(drawn and "" or EM.Letter(token)) end
end
