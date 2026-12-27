-- Records where everything an addon draws sits, so preview.py can paint a
-- picture of it. Load after mockwow.lua and before the addon.
--   REC.Dump(path): writes every visible texture, text and button as JSON lines.
REC = { objs = {} }
local proto = getmetatable(CreateFrame("Frame"))
local oldIndex = proto.__index
local seq = 0
local function Track(o) if not o._id then seq = seq + 1; o._id = seq; REC.objs[#REC.objs + 1] = o end end

local M = {}
function M.SetPoint(o, point, a, b, c, d)
    Track(o)
    o._pts = o._pts or {}
    local rel, relPoint, x, y
    if type(a) == "number" or a == nil then rel, relPoint, x, y = nil, point, a, b
    elseif type(a) == "string" then rel, relPoint, x, y = nil, a, b, c   -- (point, "UIParent"...)
    else rel = a; if type(b) == "string" then relPoint, x, y = b, c, d else relPoint, x, y = point, b, c end end
    o._pts[point] = { rel = rel, relPoint = relPoint or point, x = x or 0, y = y or 0 }
end
function M.ClearAllPoints(o) o._pts = {} end
function M.SetAllPoints(o, rel)
    M.ClearAllPoints(o)
    M.SetPoint(o, "TOPLEFT", rel or o._parent, "TOPLEFT", 0, 0)
    M.SetPoint(o, "BOTTOMRIGHT", rel or o._parent, "BOTTOMRIGHT", 0, 0)
end
function M.SetSize(o, w, h) Track(o); o._w, o._h = w, h end
function M.SetWidth(o, w) Track(o); o._w = w end
function M.SetHeight(o, h) Track(o); o._h = h end
function M.SetTexture(o, f) Track(o); o._tex = f; o._col = nil end
function M.SetColorTexture(o, r, g, b, a) Track(o); o._col = { r, g, b, a or 1 }; o._tex = nil end
function M.SetVertexColor(o, r, g, b, a) o._vc = { r, g, b, a or 1 } end
function M.SetTexCoord(o, ...) o._tc = { ... } end
function M.SetRotation(o, r) o._rot = r end
function M.SetAlpha(o, a) o._alpha = a end
function M.GetAlpha(o) return o._alpha or 1 end
function M.SetDrawLayer(o, l, s) o._layer, o._sub = l, s end
function M.SetTextColor(o, r, g, b, a) o._tcol = { r, g, b, a or 1 } end
function M.SetJustifyH(o, j) o._jh = j end
function M.SetFontObject(o, f) o._font = f end
function M.SetFrameLevel(o, l) o._level = l end
function M.GetFrameLevel(o)
    if o._level then return o._level end
    return o._parent and (M.GetFrameLevel(o._parent) + 1) or 0
end
function M.SetBackdrop(o, b) o._backdrop = b end
function M.SetBackdropColor(o, ...) o._bdcol = { ... } end
function M.GetWidth(o) return o._w or 100 end
function M.GetHeight(o) return o._h or 20 end
function M.SetMask() end

proto.__index = function(t, k)
    if M[k] then return M[k] end
    return oldIndex(t, k)
end

local oldCreateFrame = CreateFrame
function CreateFrame(kind, name, parent, template)
    local f = oldCreateFrame(kind, name, parent, template)
    Track(f)
    f._parent = parent or f._parent
    if template == "UIPanelButtonTemplate" then f._button = true end
    if template == "InputBoxTemplate" then f._input = true end
    if template == "UICheckButtonTemplate" then f._check = true end
    return f
end
local oldTex, oldFS = proto.__index({}, "CreateTexture"), proto.__index({}, "CreateFontString")
M.CreateTexture = function(self, name, layer, inherits, sub)
    local t = oldTex(self); t._parent = self; t._layer = layer or "ARTWORK"; t._sub = sub or 0; Track(t); return t
end
M.CreateFontString = function(self, name, layer, font)
    local t = oldFS(self); t._parent = self; t._layer = layer or "OVERLAY"; t._font = font or "GameFontNormal"; t._fs = true; Track(t); return t
end
M.CreateMaskTexture = M.CreateTexture
UIParent._w, UIParent._h = 1280, 720
UIParent._pts = { TOPLEFT = { abs = { 0, 0 } } }

-- layout -------------------------------------------------------------------
local FX = { LEFT = 0, CENTER = 0.5, RIGHT = 1 }
local function Split(p)
    local v = p:match("^TOP") and 0 or p:match("^BOTTOM") and 1 or 0.5
    local h = p:match("LEFT$") and 0 or p:match("RIGHT$") and 1 or 0.5
    return h, v
end
local cache
local function Rect(o)
    if o == UIParent or not o then return 0, 0, 1280, 720 end
    if cache[o] then return unpack(cache[o]) end
    cache[o] = { 0, 0, 0, 0 }
    local pts = o._pts or {}
    local w, h = o._w, o._h
    local CW = { GameFontNormalLarge = 9.5, GameFontNormalHuge = 12.5, GameFontNormalSmall = 6, GameFontHighlightSmall = 6, GameFontDisableSmall = 6 }
    if o._fs and not w then w = #(tostring(o._text or "")):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") * (CW[o._font] or 7.2) end
    if o._fs and not h then h = 14 end
    local xs, ys = {}, {}
    for point, a in pairs(pts) do
        local rl, rt, rr, rb = Rect(a.rel or o._parent)
        local hx, vy = Split(a.relPoint)
        local px, py = rl + (rr - rl) * hx + a.x, rt + (rb - rt) * vy - a.y
        local mh, mv = Split(point)
        xs[#xs + 1] = { mh, px }; ys[#ys + 1] = { mv, py }
    end
    local function Solve(list, size)
        if #list == 0 then return nil end
        table.sort(list, function(a, b) return a[1] < b[1] end)
        local a, b = list[1], list[#list]
        if a[1] ~= b[1] then
            local s = (b[2] - a[2]) / (b[1] - a[1])
            return a[2] - s * a[1], s
        end
        size = size or 0
        return a[2] - size * a[1], size
    end
    local l, ww = Solve(xs, w)
    local t, hh = Solve(ys, h)
    if not l or not t then cache[o] = { 0, 0, 0, 0 } return 0, 0, 0, 0 end
    cache[o] = { l, t, l + ww, t + hh }
    return l, t, l + ww, t + hh
end

local function Visible(o)
    local f = o
    while f do
        if f._shown == false then return false end
        f = f._parent
    end
    return true
end
local function Alpha(o)
    local a, f = 1, o
    while f do a = a * (f._alpha or 1); f = f._parent end
    return a
end
local LAYERS = { BACKGROUND = 1, BORDER = 2, ARTWORK = 3, OVERLAY = 4, HIGHLIGHT = 5 }
local STRATA = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6, TOOLTIP = 7 }
local function Strata(o) local f = o; while f do if f._strata then return STRATA[f._strata] or 3 end f = f._parent end return 3 end

local function J(v)
    local t = type(v)
    if t == "string" then return '"' .. v:gsub('\\', '\\\\'):gsub('"', '\\"'):gsub("\n", "\\n"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") .. '"' end
    if t == "number" then return tostring(v) end
    if t == "boolean" then return tostring(v) end
    if t == "table" then
        local parts = {}
        if #v > 0 then for _, x in ipairs(v) do parts[#parts + 1] = J(x) end return "[" .. table.concat(parts, ",") .. "]" end
        for k, x in pairs(v) do parts[#parts + 1] = J(tostring(k)) .. ":" .. J(x) end
        return "{" .. table.concat(parts, ",") .. "}"
    end
    return "null"
end

function REC.Dump(path, root)
    cache = {}
    local out = {}
    for _, o in ipairs(REC.objs) do
        if Visible(o) and (not root or (function() local f = o while f do if f == root then return true end f = f._parent end end)()) then
            local isTex = o._kind == "Texture" and (o._tex or o._col) and o._layer ~= "HIGHLIGHT"
            local isFS = o._fs and o._text and tostring(o._text) ~= ""
            local isWidget = o._button or o._input or o._check or o._backdrop
            if isTex or isFS or isWidget then
                local l, t, r, b = Rect(o)
                if r - l > 0.5 and b - t > 0.5 or isFS then
                    local frame = (o._kind == "Texture" or o._fs) and o._parent or o
                    out[#out + 1] = J({ id = o._id, kind = isFS and "text" or isTex and "tex" or "widget",
                        rect = { l, t, r, b }, tex = o._tex, col = o._col, vc = o._vc, tc = o._tc, rot = o._rot,
                        alpha = Alpha(o), text = isFS and tostring(o._text) or (o._button and tostring(o._text or "")) or nil,
                        font = o._font, tcol = o._tcol, jh = o._jh, button = o._button, input = o._input, check = o._check,
                        checked = o._checked, backdrop = o._backdrop and true or nil, bdcol = o._bdcol,
                        enabled = not o._off,
                        order = { Strata(frame), M.GetFrameLevel(frame), isWidget and not isTex and 0 or (LAYERS[o._layer or "ARTWORK"] or 3), o._sub or 0, o._id } })
                end
            end
        end
    end
    local f = io.open(path, "w")
    f:write(table.concat(out, "\n"))
    f:close()
end
