-- MilkJournal: the open book window.
local _, J = ...
local ART = J.Art
local FONT, TITLE = "Fonts\\FRIZQT__.TTF", "Fonts\\MORPHEUS.TTF"
local INK, INK2, RED, PAPER = { 0.23, 0.13, 0.07 }, { 0.43, 0.31, 0.2 }, { 0.55, 0.1, 0.08 }, { 0.98, 0.93, 0.82 }
local GREEN, BLUEXP = { 0.12, 0.48, 0.12 }, { 0.43, 0.24, 0.55 }
local ROW0, ROWH, ROWS = 58, 17, 8
local QUALITY = { [0] = { 0.45, 0.45, 0.45 }, { 0.3, 0.3, 0.3 }, { 0.12, 0.6, 0.1 }, { 0.1, 0.35, 0.85 }, { 0.55, 0.2, 0.8 }, { 0.9, 0.5, 0.1 } }

local win, rows, sorts, tabs, opts = nil, {}, {}, {}, {}
local mode, page, selKey = "active", 1, nil
local list = {}

------------------------------------------------------------------------
-- Building blocks (positions are in the book's pixels, shown twice as big)
------------------------------------------------------------------------
local function At(obj, x, y, point, rel)
    obj:ClearAllPoints()
    obj:SetPoint(point or "TOPLEFT", rel or win, "TOPLEFT", x * 2, -y * 2)
end

local function Part(parent, name, layer)
    local s = ART.parts.sprites[name]
    local t = parent:CreateTexture(nil, layer or "ARTWORK")
    t:SetTexture(ART.path .. ART.parts.file)
    local W, H = ART.parts.w, ART.parts.h
    t._tc = { s[1] / W, (s[1] + s[3]) / W, s[2] / H, (s[2] + s[4]) / H }
    t:SetTexCoord(unpack(t._tc))
    t:SetSize(s[3], s[4])
    return t
end
local function Flip(t, h, v)
    local l, r, tp, b = unpack(t._tc)
    if h then l, r = r, l end
    if v then tp, b = b, tp end
    t:SetTexCoord(l, r, tp, b)
end
local function SetPart(t, name)
    local s = ART.parts.sprites[name]
    local W, H = ART.parts.w, ART.parts.h
    t._tc = { s[1] / W, (s[1] + s[3]) / W, s[2] / H, (s[2] + s[4]) / H }
    t:SetTexCoord(unpack(t._tc))
end

local function Text(parent, size, color, font, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(font or FONT, size, "")
    fs:SetTextColor(color[1], color[2], color[3])
    fs:SetShadowOffset(0, 0)
    fs:SetJustifyH(justify or "LEFT")
    return fs
end

local function Height(fs, size)
    local h = fs.GetStringHeight and fs:GetStringHeight()
    if type(h) == "number" and h > 0 then return h end
    local w = fs._w or 260
    local chars = #(fs:GetText() or "")
    return math.max(1, math.ceil(chars * size * 0.5 / w)) * (size + 3)
end

local function Comma(n)
    local s = tostring(math.floor(n or 0))
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (out:gsub("^,", ""))
end

local function GreyLevel(p)
    if GetQuestGreenRange then return p - GetQuestGreenRange() - 1 end
    if p <= 5 then return 0 elseif p <= 39 then return p - math.floor(p / 10) - 5 elseif p <= 59 then return p - math.floor(p / 5) - 1 end
    return p - 9
end
local function DiffColor(level)
    local p = (UnitLevel and UnitLevel("player")) or 1
    local d = (level or 0) - p
    if d >= 5 then return 0.85, 0.18, 0.13
    elseif d >= 3 then return 0.92, 0.5, 0.15
    elseif d >= -2 then return 0.9, 0.78, 0.15
    elseif (level or 0) > GreyLevel(p) then return 0.25, 0.68, 0.25 end
    return 0.62, 0.62, 0.62
end
J.DiffColor = DiffColor

local function Coins(m)
    m = m or 0
    return math.floor(m / 10000), math.floor(m / 100) % 100, m % 100
end

-- "1,150 xp  1(g) 10(s)" packed tightly, ending at the right edge
local function Reward(row)
    local r = {}
    r.xp = Text(row, 9, BLUEXP)
    r.parts = {}
    for _, k in ipairs({ "g", "s", "c" }) do
        r.parts[#r.parts + 1] = { num = Text(row, 9, INK2), coin = Part(row, "coin_" .. k), kind = k }
    end
    function r.Set(xp, money, rightX, midY)
        local g, s, c = Coins(money)
        local amounts = { g = g, s = s, c = c }
        local anchor
        for i = #r.parts, 1, -1 do
            local p = r.parts[i]
            local v = amounts[p.kind]
            local show = v > 0 and not (p.kind == "c" and g > 0)
            if show then
                p.coin:ClearAllPoints(); p.num:ClearAllPoints()
                if anchor then p.coin:SetPoint("RIGHT", anchor, "LEFT", -5, 0)
                else p.coin:SetPoint("RIGHT", win, "TOPLEFT", rightX * 2, -midY * 2) end
                p.num:SetPoint("RIGHT", p.coin, "LEFT", -1, 0)
                p.num:SetText(v)
                p.coin:Show(); p.num:Show()
                anchor = p.num
            else
                p.coin:Hide(); p.num:Hide()
            end
        end
        r.xp:ClearAllPoints()
        if anchor then r.xp:SetPoint("RIGHT", anchor, "LEFT", -6, 0)
        else r.xp:SetPoint("RIGHT", win, "TOPLEFT", rightX * 2, -midY * 2) end
        r.xp:SetText(xp and (Comma(xp) .. " xp") or "")
    end
    function r.Hide()
        r.xp:SetText("")
        for _, p in ipairs(r.parts) do p.coin:Hide(); p.num:Hide() end
    end
    return r
end

------------------------------------------------------------------------
-- The right-hand page: a scrolling column of lines
------------------------------------------------------------------------
local R = { y = 0, fs = {}, tex = {}, slots = {}, nfs = 0, ntex = 0, nslot = 0 }
local CW = 252   -- column width in screen pixels

function R.Clear()
    for _, f in ipairs(R.fs) do f:Hide() end
    for _, t in ipairs(R.tex) do t:Hide() end
    for _, s in ipairs(R.slots) do s:Hide() end
    R.nfs, R.ntex, R.nslot, R.y = 0, 0, 0, 0
end
local function RText(text, size, color, justify, indent, font)
    R.nfs = R.nfs + 1
    local fs = R.fs[R.nfs]
    if not fs then fs = Text(R.child, size, color); R.fs[R.nfs] = fs end
    fs:SetFont(font or FONT, size, "")
    fs:SetTextColor(color[1], color[2], color[3])
    fs:SetJustifyH(justify or "LEFT")
    fs:ClearAllPoints()
    fs:SetPoint("TOPLEFT", R.child, "TOPLEFT", indent or 0, -R.y)
    fs._w = CW - (indent or 0)
    fs:SetWidth(fs._w)
    fs:SetText(text)
    fs:Show()
    return fs
end
function R.Line(text, size, color, justify, indent, gap, font)
    local fs = RText(text, size, color, justify, indent, font)
    R.y = R.y + Height(fs, size) + (gap or 4)
    return fs
end
local function RTex(name, x, y)
    R.ntex = R.ntex + 1
    local t = R.tex[R.ntex]
    if not t then t = Part(R.child, name); R.tex[R.ntex] = t end
    SetPart(t, name)
    local s = ART.parts.sprites[name]
    t:SetSize(s[3], s[4])
    t:SetVertexColor(1, 1, 1)
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", R.child, "TOPLEFT", x, -y)
    t:Show()
    return t
end
function R.Rule() RTex("rule", (CW - 260) / 2, R.y + 2); R.y = R.y + 20 end
function R.Head(text) R.Line(text, 13, RED, "CENTER", 0, 6, TITLE) end
function R.Check(done, text)
    RTex(done and "check_on" or "check", 2, R.y + 1)
    R.Line(text, 11, done and INK2 or INK, "LEFT", 26, 6)
end
function R.Icon(name, text, color)
    RTex(name, 2, R.y + 1)
    R.Line(text, 11, color or INK, "LEFT", 22, 6)
end
function R.Money(m)
    local g, s, c = Coins(m)
    local x = 4
    for _, part in ipairs({ { g, "g" }, { s, "s" }, { c, "c" } }) do
        if part[1] > 0 then
            RTex("coin_" .. part[2], x, R.y + 2)
            local fs = RText(tostring(part[1]), 11, INK, "LEFT", x + 16)
            fs:SetWidth(40)
            local w = fs.GetStringWidth and fs:GetStringWidth()
            x = x + 16 + ((type(w) == "number" and w > 0) and w or (#tostring(part[1]) * 7)) + 10
        end
    end
    R.y = R.y + 20
end
local function Slot()
    R.nslot = R.nslot + 1
    local b = R.slots[R.nslot]
    if not b then
        b = CreateFrame("Button", nil, R.child)
        b:SetSize(44, 44)
        b.frame = Part(b, "slot", "BACKGROUND"); b.frame:SetAllPoints(b)
        b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetPoint("TOPLEFT", 5, -5); b.icon:SetPoint("BOTTOMRIGHT", -5, 5)
        b.count = Text(b, 10, { 1, 1, 1 }, FONT, "RIGHT"); b.count:SetPoint("BOTTOMRIGHT", -4, 4); b.count:SetShadowOffset(1, -1)
        b.name = Text(b, 9, INK, FONT, "CENTER"); b.name:SetPoint("TOP", b, "BOTTOM", 0, -2); b.name:SetWidth(80)
        b:SetScript("OnEnter", function(self)
            if self.link and GameTooltip then GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetHyperlink(self.link); GameTooltip:Show() end
        end)
        b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        R.slots[R.nslot] = b
    end
    return b
end
function R.Items(items)
    local per, gapX = 3, 84
    for i, it in ipairs(items) do
        local b = Slot()
        local col = (i - 1) % per
        if col == 0 and i > 1 then R.y = R.y + 74 end
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", R.child, "TOPLEFT", 20 + col * gapX, -R.y)
        local q = QUALITY[it.quality or 1] or QUALITY[1]
        b.frame:SetVertexColor(q[1], q[2], q[3])
        b.icon:SetTexture(it.tex)
        b.count:SetText((it.count or 1) > 1 and it.count or "")
        b.name:SetText(it.name or "")
        b.name:SetTextColor(q[1] * 0.85, q[2] * 0.85, q[3] * 0.85)
        b.link = it.link
        b:Show()
    end
    if #items > 0 then R.y = R.y + 76 end
end

function R.Finish()
    R.child:SetHeight(math.max(1, R.y))
    R.top = 0
    R.scroll:SetVerticalScroll(0)
    R.Thumb()
end
function R.Range() return math.max(0, R.y - R.viewH) end
function R.ScrollTo(v)
    R.top = math.max(0, math.min(R.Range(), v))
    R.scroll:SetVerticalScroll(R.top)
    R.Thumb()
end
function R.Thumb()
    local range = R.Range()
    if range <= 0 then R.thumb:Hide(); R.fade:Hide(); return end
    R.thumb:Show()
    local track = 164 * 2 - 60
    At(R.thumb, 316, 40 + (R.top / range) * track / 2)
    if R.top < range - 2 then R.fade:Show() else R.fade:Hide() end
end

------------------------------------------------------------------------
-- What the right-hand page says
------------------------------------------------------------------------
local function ShowQuest(q)
    R.Clear()
    win.rTitle:SetText(q.title)
    local d = J.Detail(q)
    local sub = (q.zone ~= "" and q.zone or "") .. ((q.zone ~= "" and "  -  ") or "") .. "Level " .. (q.level or "?")
    if q.group and q.group > 0 then sub = sub .. "  -  Group (" .. q.group .. ")" end
    R.Line(sub, 10, INK2, "CENTER", 0, 6)
    if J.IsTracked(q) then R.Icon("flag", "Tracked in game", RED) end
    if d.gone then R.Line("This quest is no longer in your log.", 11, RED, "CENTER"); R.Finish(); return end
    if q.complete then R.Line("Ready to hand in!", 12, GREEN, "CENTER", 0, 6) end
    R.Head("Objectives")
    if #d.objectives > 0 then
        for _, o in ipairs(d.objectives) do R.Check(o.done or q.complete, o.text) end
    elseif d.summary and d.summary ~= "" then
        R.Line(d.summary, 11, INK, "LEFT", 4, 6)
    end
    if #d.objectives > 0 and d.summary and d.summary ~= "" then R.Line(d.summary, 10, INK, "LEFT", 4, 6) end
    if d.text and d.text ~= "" then R.Line('"' .. d.text .. '"', 10, INK2, "LEFT", 4, 8) end
    R.Rule()
    R.Head("Rewards")
    local any = false
    if d.xp then R.Icon("xp", Comma(d.xp) .. " experience", BLUEXP); any = true end
    if (d.money or 0) > 0 then R.Money(d.money); any = true end
    local nItems = #d.items + #d.choices
    if J.DB.settings.showLoot then
        if #d.items > 0 then R.Line("You will receive:", 10, INK2, "LEFT", 4, 6); R.Items(d.items); any = true end
        if #d.choices > 0 then R.Line("Choose one:", 10, INK2, "LEFT", 4, 6); R.Items(d.choices); any = true end
    elseif nItems > 0 then
        R.Line(("+ %d item reward%s (switch on item rewards in Options to see them)"):format(nItems, nItems > 1 and "s" or ""), 9, INK2, "LEFT", 4, 6)
        any = true
    end
    if not any then R.Line("No reward but the glory.", 11, INK2, "LEFT", 4) end
    R.Finish()
end

local function ShowHistory(e)
    R.Clear()
    win.rTitle:SetText(e.title)
    local sub = (e.zone ~= "" and (e.zone .. "  -  ") or "") .. ((e.level or 0) > 0 and ("Level " .. e.level) or "")
    if sub ~= "" then R.Line(sub, 10, INK2, "CENTER", 0, 8) end
    R.Line("Handed in " .. date("%B %d, %Y at %H:%M", e.t or 0), 11, INK, "CENTER", 0, 8)
    R.Rule()
    R.Head("Rewards")
    if e.xp then R.Icon("xp", Comma(e.xp) .. " experience", BLUEXP) else R.Line("Experience not recorded", 10, INK2, "LEFT", 4) end
    if (e.money or 0) > 0 then R.Money(e.money) end
    R.Finish()
end

local function ShowHelp()
    R.Clear()
    win.rTitle:SetText("How it works")
    R.Line("Click a quest to open it here. If \"Clicking a quest tracks it\" is on, it also becomes your tracked quest in the game.", 11, INK, "LEFT", 4, 8)
    R.Line("Sort with the buttons at the top of the left page. Click the same button again to flip the order.", 11, INK, "LEFT", 4, 8)
    R.Line("Turn pages with the folded corners, the arrows, or your mouse wheel over the left page. Scroll this page with the mouse wheel or by dragging the bar.", 11, INK, "LEFT", 4, 8)
    R.Line("History starts from when you installed the journal: every quest you hand in is written down with its rewards and the date.", 11, INK, "LEFT", 4, 8)
    R.Rule()
    R.Head("Commands")
    R.Line("/journal or /qj  -  open or close\n/qj scan  -  read your quest log again\n/qj reset  -  move the book back to the middle\n/qj debug  -  what the game tells the journal", 10, INK2, "LEFT", 4, 8)
    R.Finish()
end

------------------------------------------------------------------------
-- The left-hand page
------------------------------------------------------------------------
local SORTS = {
    active = { { "level", "LEVEL", false }, { "zone", "ZONE", false }, { "xp", "XP", true }, { "gold", "GOLD", true } },
    history = { { "date", "DATE", true }, { "zone", "ZONE", false }, { "xp", "XP", true }, { "gold", "GOLD", true } },
}

local function Key(q)
    if q.t then return "h" .. q.t .. (q.title or "") end   -- a history entry
    return q.id or q.title
end

local function Refresh()
    if not win or not win:IsShown() then return end
    local S = J.DB.settings
    local hist = J.History()
    tabs.active.label:SetText("ACTIVE " .. #J.quests)
    tabs.history.label:SetText("HISTORY " .. #hist)
    for name, t in pairs(tabs) do
        local on = name == mode
        SetPart(t.tex, "tab_" .. t.color .. (on and "" or "_off"))
        t.label:SetTextColor(on and 1 or 0.85, on and 0.95 or 0.8, on and 0.85 or 0.7)
    end
    local options = mode == "options"
    for _, o in ipairs(opts) do if options then o:Show() else o:Hide() end end
    for _, b in ipairs(sorts) do if options then b:Hide() else b:Show() end end
    win.footer:SetShown(not options)
    win.empty:SetText("")
    if options then
        win.lTitle:SetText("Options")
        for _, r in ipairs(rows) do r:Hide() end
        win.prev:Hide(); win.next:Hide()
        for _, o in ipairs(opts) do if o.Update then o.Update() end end
        win.actions:Hide()
        ShowHelp()
        return
    end
    -- sort buttons
    local how, desc = S.sort, S.desc
    if mode == "history" then how, desc = S.hsort, S.hdesc end
    for i, b in ipairs(sorts) do
        local def = SORTS[mode][i]
        b.key, b.defDesc = def[1], def[3]
        b.label:SetText(def[2])
        local on = def[1] == how
        SetPart(b.tex, on and "button_on" or "button")
        b.label:SetTextColor(on and PAPER[1] or INK[1], on and PAPER[2] or INK[2], on and PAPER[3] or INK[3])
        if on then b.arrow:Show(); Flip(b.arrow, false, not desc) else b.arrow:Hide() end
    end
    win.lTitle:SetText(mode == "history" and "Quest History" or "Quest Journal")
    list = J.Sorted(mode == "history" and hist or J.quests, how, desc)
    local pages = math.max(1, math.ceil(#list / ROWS))
    page = math.max(1, math.min(page, pages))
    win.pageText:SetText(("Page %d of %d"):format(page, pages))
    if page > 1 then win.prev:Show() else win.prev:Hide() end
    if page < pages then win.next:Show() else win.next:Hide() end
    -- keep a quest picked
    local picked
    for _, q in ipairs(list) do if not q.header and Key(q) == selKey then picked = q end end
    if not picked then
        for i = (page - 1) * ROWS + 1, #list do if not list[i].header then picked = list[i]; break end end
        selKey = picked and Key(picked) or nil
    end
    for i, r in ipairs(rows) do
        local q = list[(page - 1) * ROWS + i]
        r.q = q
        if not q then
            r:Hide()
        else
            r:Show()
            local y = ROW0 + (i - 1) * ROWH
            if q.header then
                r.hl:Hide(); r.bar:Hide(); r.badge:Hide(); r.lvl:SetText(""); r.sub:SetText(""); r.flag:Hide(); r.reward.Hide()
                r.title:ClearAllPoints(); r.title:SetPoint("TOPLEFT", win, "TOPLEFT", 24 * 2, -(y + 3) * 2)
                r.title:SetWidth(134 * 2); r.title:SetJustifyH("CENTER")
                r.title:SetFont(TITLE, 13, ""); r.title:SetTextColor(RED[1], RED[2], RED[3])
                r.title:SetText(q.title)
            else
                local sel = Key(q) == selKey
                if sel then r.hl:Show(); r.bar:Show() else r.hl:Hide(); r.bar:Hide() end
                r.badge:Show(); r.badge:SetVertexColor(DiffColor(q.level))
                r.lvl:SetText((q.level or 0) > 0 and q.level or "?")
                local tracked = mode == "active" and J.IsTracked(q)
                if tracked then r.flag:Show() else r.flag:Hide() end
                r.title:ClearAllPoints(); r.title:SetPoint("TOPLEFT", win, "TOPLEFT", 41 * 2, -(y + 0.5) * 2)
                r.title:SetWidth((tracked and 106 or 116) * 2); r.title:SetJustifyH("LEFT")
                r.title:SetFont(FONT, 11, "")
                local c = sel and RED or INK
                if mode == "active" and q.complete then c = GREEN end
                r.title:SetTextColor(c[1], c[2], c[3])
                r.title:SetText(q.title)
                if mode == "history" then r.sub:SetText(date("%b %d", q.t or 0) .. ((q.zone or "") ~= "" and ("  " .. q.zone) or ""))
                else r.sub:SetText(q.zone ~= "" and q.zone or "") end
                r.reward.Set(q.xp, q.money, 158, y + 11.5)
            end
        end
    end
    if #list == 0 then
        win.empty:SetText(mode == "history" and "Nothing written here yet.\nHand in a quest and it will appear." or "No quests.\nGo find some trouble.")
    end
    if mode == "active" then win.actions:Show() else win.actions:Hide() end
    if picked then
        if mode == "history" then ShowHistory(picked) else ShowQuest(picked) end
        win.trackBtn.label:SetText((mode == "active" and J.IsTracked(picked)) and "Stop tracking" or "Track this quest")
        win.picked = picked
    else
        R.Clear(); win.rTitle:SetText(""); R.Finish(); win.actions:Hide(); win.picked = nil
    end
end
J.Refresh = Refresh

------------------------------------------------------------------------
-- Making the window
------------------------------------------------------------------------
local function TextButton(parent, text, size, color, w, h)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    b.label = Text(b, size, color, FONT, "CENTER")
    b.label:SetPoint("CENTER")
    b.label:SetText(text)
    b:SetScript("OnEnter", function(self) self.label:SetTextColor(0.85, 0.2, 0.12) end)
    b:SetScript("OnLeave", function(self) self.label:SetTextColor(color[1], color[2], color[3]) end)
    return b
end

local function Build()
    local S = J.DB.settings
    win = CreateFrame("Frame", "MilkSuite_JournalFrame", UIParent)
    J.win = win
    win:SetSize(ART.W, ART.H)
    win:SetFrameStrata("HIGH")
    win:SetToplevel(true)
    win:SetScale(S.scale or 1)
    win:SetClampedToScreen(true)
    win:EnableMouse(true)
    win:SetMovable(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", function(self) if not J.DB.settings.locked then self:StartMoving() end end)
    win:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p, _, rp, x, y = self:GetPoint()
        J.DB.settings.point = { p, rp, x, y }
    end)
    function J.ResetPosition()
        win:ClearAllPoints()
        local pt = J.DB.settings.point
        if pt then win:SetPoint(pt[1], UIParent, pt[2], pt[3], pt[4]) else win:SetPoint("CENTER", UIParent, "CENTER", 0, 40) end
    end
    J.ResetPosition()
    -- drag the bottom-right corner to make the book bigger or smaller
    function win:SaveSpot()
        local p, _, rp, x, y = self:GetPoint()
        J.DB.settings.point = { p, rp, x, y }
    end
    if MilkSuite and MilkSuite.W and MilkSuite.W.ScaleGrip then
        local grip = MilkSuite.W.ScaleGrip(win, function() return J.DB.settings.scale or 1 end,
            function(s) J.DB.settings.scale = s end, 0.6, 1.6)
        grip:ClearAllPoints(); grip:SetPoint("BOTTOMRIGHT", -8, 8)
    end
    win:Hide()
    if UISpecialFrames then table.insert(UISpecialFrames, "MilkSuite_JournalFrame") end
    win:SetScript("OnShow", function() if PlaySound then pcall(PlaySound, SOUNDKIT and SOUNDKIT.IG_QUEST_LOG_OPEN or 844) end end)
    win:SetScript("OnHide", function() if PlaySound then pcall(PlaySound, SOUNDKIT and SOUNDKIT.IG_QUEST_LOG_CLOSE or 845) end end)

    local bg = win:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture(ART.path .. ART.book.file)
    bg:SetTexCoord(0, ART.W / ART.book.w, 0, ART.H / ART.book.h)
    bg:SetAllPoints(win)

    local close = TextButton(win, "x", 14, { 0.95, 0.8, 0.4 }, 20, 20)
    At(close, 324, 14)
    close:SetScript("OnClick", function() win:Hide() end)

    -- ribbon tabs
    for i, def in ipairs({ { "active", "red", 20 }, { "history", "blue", 70 }, { "options", "green", 124 } }) do
        local b = CreateFrame("Button", nil, win)
        b:SetSize(47 * 2, 15 * 2)
        At(b, def[3], 0)
        b.tex = Part(b, "tab_" .. def[2]); b.tex:SetAllPoints(b)
        b.color = def[2]
        b.label = Text(b, 10, PAPER, FONT, "CENTER"); b.label:SetPoint("TOP", b, "TOP", 0, -8); b.label:SetWidth(90)
        b.label:SetText(def[1]:upper())
        b:SetScript("OnClick", function() mode = def[1]; page = 1; selKey = nil; Refresh() end)
        tabs[def[1]] = b
    end

    win.lTitle = Text(win, 18, INK, TITLE, "CENTER"); win.lTitle:SetWidth(140 * 2); At(win.lTitle, 90, 22, "TOP")
    win.rTitle = Text(win, 18, INK, TITLE, "CENTER"); win.rTitle:SetWidth(132 * 2); At(win.rTitle, 250, 22, "TOP")
    if win.rTitle.SetWordWrap then win.rTitle:SetWordWrap(false) end

    -- sort buttons
    for i, x in ipairs({ 22, 57, 92, 125 }) do
        local b = CreateFrame("Button", nil, win)
        b:SetSize(32 * 2, 12 * 2)
        At(b, x, 40)
        b.tex = Part(b, "button"); b.tex:SetAllPoints(b)
        b.label = Text(b, 9, INK, FONT, "CENTER"); b.label:SetPoint("CENTER", b, "CENTER", -3, 1)
        b.arrow = Part(b, "arrow", "OVERLAY"); b.arrow:SetPoint("LEFT", b.label, "RIGHT", 3, 0)
        b.arrow:SetVertexColor(PAPER[1], PAPER[2], PAPER[3])
        b:SetScript("OnClick", function(self)
            local S2 = J.DB.settings
            local sk, dk = "sort", "desc"
            if mode == "history" then sk, dk = "hsort", "hdesc" end
            if mode == "active" then J.SetSort(self.key) return end
            if S2[sk] == self.key then S2[dk] = not S2[dk] else S2[sk] = self.key; S2[dk] = self.defDesc end
            page = 1
            Refresh()
        end)
        sorts[i] = b
    end

    -- quest rows
    for i = 1, ROWS do
        local y = ROW0 + (i - 1) * ROWH
        local r = CreateFrame("Button", nil, win)
        r:SetSize(142 * 2, (ROWH - 1) * 2)
        At(r, 20, y - 1)
        r.hl = r:CreateTexture(nil, "BACKGROUND", nil, 1); r.hl:SetAllPoints(r); r.hl:SetColorTexture(0.965, 0.91, 0.77, 0.9)
        r.bar = r:CreateTexture(nil, "ARTWORK"); r.bar:SetPoint("TOPLEFT"); r.bar:SetPoint("BOTTOMLEFT"); r.bar:SetWidth(4)
        r.bar:SetColorTexture(0.59, 0.12, 0.09, 1)
        r.badge = Part(r, "badge"); At(r.badge, 24, y + 1)
        r.lvl = Text(r, 10, { 0.12, 0.07, 0.03 }, FONT, "CENTER"); r.lvl:SetPoint("CENTER", r.badge, "CENTER", 0, 0)
        r.title = Text(r, 11, INK)
        if r.title.SetWordWrap then r.title:SetWordWrap(false) end
        r.sub = Text(r, 9, INK2); At(r.sub, 41, y + 8.5); r.sub:SetWidth(70 * 2)
        if r.sub.SetWordWrap then r.sub:SetWordWrap(false) end
        r.flag = Part(r, "flag", "OVERLAY"); r.flag:SetSize(12, 15); At(r.flag, 152, y + 0.5)
        r.reward = Reward(r)
        r:SetScript("OnClick", function(self)
            local q = self.q
            if not q or q.header then return end
            selKey = Key(q)
            if mode == "active" and J.DB.settings.clickTracks then J.Track(q) end
            if PlaySound then pcall(PlaySound, SOUNDKIT and SOUNDKIT.IG_QUEST_LIST_SELECT or 856) end
            Refresh()
        end)
        rows[i] = r
    end
    win.empty = Text(win, 12, INK2, FONT, "CENTER"); win.empty:SetWidth(130 * 2); At(win.empty, 90, 110, "TOP")

    -- turning pages
    win.footer = CreateFrame("Frame", nil, win)
    win.footer:SetSize(1, 1); At(win.footer, 0, 0)
    win.pageText = Text(win.footer, 11, INK2, FONT, "CENTER"); At(win.pageText, 90, 201, "TOP")
    local function Turn(d)
        page = page + d
        if PlaySound then pcall(PlaySound, SOUNDKIT and SOUNDKIT.IG_ABILITY_PAGE_TURN or 836) end
        Refresh()
    end
    win.prev = CreateFrame("Button", nil, win.footer)
    win.prev:SetSize(16 * 2, 15 * 2); At(win.prev, 12, 199)
    local pt = Part(win.prev, "dogear"); pt:SetAllPoints(win.prev); Flip(pt, true, false)
    win.prev:SetScript("OnClick", function() Turn(-1) end)
    win.next = CreateFrame("Button", nil, win.footer)
    win.next:SetSize(16 * 2, 15 * 2); At(win.next, 153, 199)
    local nt = Part(win.next, "dogear"); nt:SetAllPoints(win.next)
    win.next:SetScript("OnClick", function() Turn(1) end)
    local left = CreateFrame("Frame", nil, win)
    left:SetSize(150 * 2, 160 * 2); At(left, 14, 38)
    left:EnableMouseWheel(true)
    left:SetScript("OnMouseWheel", function(_, delta)
        if mode == "options" then return end
        local pages = math.max(1, math.ceil(#list / ROWS))
        local np = math.max(1, math.min(pages, page - delta))
        if np ~= page then Turn(np - page) end
    end)
    left:SetFrameLevel(win:GetFrameLevel() + 1)
    for _, r in ipairs(rows) do r:SetFrameLevel(win:GetFrameLevel() + 3) end
    for _, r in ipairs(rows) do r:EnableMouseWheel(true); r:SetScript("OnMouseWheel", left:GetScript("OnMouseWheel")) end

    -- the right page's scrolling column
    R.viewH = 164 * 2
    R.scroll = CreateFrame("ScrollFrame", nil, win)
    R.scroll:SetSize(CW, R.viewH)
    At(R.scroll, 186, 38)
    R.child = CreateFrame("Frame", nil, R.scroll)
    R.child:SetSize(CW, 10)
    R.scroll:SetScrollChild(R.child)
    R.scroll:EnableMouseWheel(true)
    R.scroll:SetScript("OnMouseWheel", function(_, delta) R.ScrollTo((R.top or 0) - delta * 36) end)
    R.thumb = CreateFrame("Button", nil, win)
    R.thumb:SetSize(10, 60)
    local tt = Part(R.thumb, "thumb"); tt:SetAllPoints(R.thumb)
    R.thumb:SetScript("OnMouseDown", function(self)
        local _, cy = GetCursorPosition()
        self.drag = { cy = cy, top = R.top or 0 }
    end)
    R.thumb:SetScript("OnMouseUp", function(self) self.drag = nil end)
    R.thumb:SetScript("OnUpdate", function(self)
        if not self.drag then return end
        local _, cy = GetCursorPosition()
        local scale = win:GetEffectiveScale()
        local moved = (self.drag.cy - cy) / scale
        local track = R.viewH - 60
        R.ScrollTo(self.drag.top + moved / track * R.Range())
    end)
    R.thumb:Hide()
    R.fade = win:CreateTexture(nil, "OVERLAY")
    R.fade:SetPoint("BOTTOMLEFT", R.scroll, "BOTTOMLEFT", 0, 0)
    R.fade:SetSize(CW, 18)
    R.fade:SetColorTexture(0.86, 0.78, 0.59, 1)
    if R.fade.SetGradient and CreateColor then
        pcall(R.fade.SetGradient, R.fade, "VERTICAL", CreateColor(0.86, 0.78, 0.59, 1), CreateColor(0.86, 0.78, 0.59, 0))
    elseif R.fade.SetGradientAlpha then
        pcall(R.fade.SetGradientAlpha, R.fade, "VERTICAL", 0.86, 0.78, 0.59, 1, 0.86, 0.78, 0.59, 0)
    end
    R.fade:Hide()

    -- track / share under the right page
    win.actions = CreateFrame("Frame", nil, win)
    win.actions:SetSize(1, 1); At(win.actions, 0, 0)
    win.trackBtn = TextButton(win.actions, "Track this quest", 10, RED, 90, 16)
    At(win.trackBtn, 196, 205)
    win.trackBtn:SetScript("OnClick", function()
        local q = win.picked
        if not q then return end
        if J.IsTracked(q) then J.Untrack(q) else J.Track(q) end
        Refresh()
    end)
    local share = TextButton(win.actions, "Share with group", 10, RED, 110, 16)
    At(share, 250, 205)
    share:SetScript("OnClick", function() if win.picked then J.Share(win.picked) end end)

    -- options (left page)
    local function Check(y, text, key, after)
        local b = CreateFrame("Button", nil, win)
        b:SetSize(140 * 2, 14 * 2)
        At(b, 22, y + 0.5)
        b.box = Part(b, "check"); b.box:SetPoint("LEFT", b, "LEFT", 0, 0)
        b.label = Text(b, 11, INK); b.label:SetPoint("LEFT", b.box, "RIGHT", 8, 0); b.label:SetWidth(124 * 2)
        b.label:SetText(text)
        function b.Update() SetPart(b.box, J.DB.settings[key] and "check_on" or "check") end
        b:SetScript("OnClick", function()
            J.DB.settings[key] = not J.DB.settings[key]
            if after then after() end
            Refresh()
        end)
        opts[#opts + 1] = b
        return b
    end
    -- one option per ruled line of the page
    Check(ROW0, "Show item rewards (loot)", "showLoot")
    Check(ROW0 + ROWH, "Sort the quest tracker to match", "sortTracker", function() J.SortTracker(true) end)
    local keep = Check(ROW0 + ROWH * 2, "", "autoUntrack", function() J.TrackTop() end)
    keep.label:SetWidth(96 * 2)
    local upd = keep.Update
    function keep.Update() upd(); keep.label:SetText("Keep only this many tracked:"); keep.count.label:SetText(J.KeepText()) end
    -- one button: 5, 10, Max
    keep.count = TextButton(keep, "10", 12, RED, 30, 18)
    At(keep.count, 124, ROW0 + ROWH * 2 - 0.5)
    keep.count:SetScript("OnClick", function()
        J.NextKeep()
        if J.DB.settings.autoUntrack then J.TrackTop() end
        Refresh()
    end)
    keep.count:SetScript("OnEnter", function(b)
        GameTooltip:SetOwner(b, "ANCHOR_RIGHT"); GameTooltip:SetText("Click: 5, 10 or Max (as many as the game allows)"); GameTooltip:Show()
    end)
    keep.count:SetScript("OnLeave", function() GameTooltip:Hide() end)
    Check(ROW0 + ROWH * 3, "Tracker order upside down? Flip it", "trackerNewestFirst", function() J.SortTracker(true) end)
    Check(ROW0 + ROWH * 4, "Clicking a quest tracks it", "clickTracks")
    Check(ROW0 + ROWH * 5, "Button beside the quest tracker", "trackerButton", function() if J.PlaceTrackerButton then J.PlaceTrackerButton() end end)
    Check(ROW0 + ROWH * 6, "Lock the book in place", "locked")
    Check(ROW0 + ROWH * 8, "Completed quests on top of the tracker", "completedOnTop", function() J.SortTracker(true) end)
    local keepDone = Check(ROW0 + ROWH * 9, "Never untrack completed", "keepCompleted", function() J.TrackTop() end)
    keepDone.label:SetWidth(72 * 2)
    -- put back the quests let go of to keep the number
    local putBack = TextButton(keepDone, "Put back", 11, RED, 70, 16)
    At(putBack, 112, ROW0 + ROWH * 9)
    putBack:SetScript("OnClick", function() J.Retrack(); Refresh() end)
    putBack:SetScript("OnEnter", function(b)
        local n = #J.Untracked()
        GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
        GameTooltip:SetText(n > 0 and ("Track again the " .. n .. " quest" .. (n == 1 and "" or "s") .. " let go of to keep your number") or "No quests to put back")
        GameTooltip:Show()
    end)
    putBack:SetScript("OnLeave", function() GameTooltip:Hide() end)
    win.putBack = putBack
    local upd2 = keepDone.Update
    function keepDone.Update()
        upd2()
        local n = #J.Untracked()
        putBack.label:SetText(n > 0 and ("Put back (" .. n .. ")") or "Put back")
        local c = n > 0 and RED or INK
        putBack.label:SetTextColor(c[1], c[2], c[3])
    end
    local sizeRow = CreateFrame("Frame", nil, win); sizeRow:SetSize(1, 1); At(sizeRow, 0, 0)
    local sizeLabel = Text(sizeRow, 11, INK); At(sizeLabel, 24, ROW0 + ROWH * 7 + 2)
    sizeLabel:SetText("Book size:")
    local sizes = {}
    for i, def in ipairs({ { "Small", 0.8 }, { "Normal", 1 }, { "Large", 1.2 } }) do
        local b = TextButton(sizeRow, def[1], 11, INK, 44 * 2 / 2 + 20, 16)
        At(b, 66 + (i - 1) * 32, ROW0 + ROWH * 7 + 1)
        b:SetScript("OnClick", function() J.DB.settings.scale = def[2]; win:SetScale(def[2]); Refresh() end)
        sizes[i] = { b = b, v = def[2] }
    end
    function sizeRow.Update()
        for _, s in ipairs(sizes) do
            local on = math.abs((J.DB.settings.scale or 1) - s.v) < 0.01
            local c = on and RED or INK
            s.b.label:SetTextColor(c[1], c[2], c[3])
        end
    end
    opts[#opts + 1] = sizeRow
    for _, o in ipairs(opts) do o:Hide() end
end

function J.Toggle()
    if not J.DB then return end
    if not win then Build() end
    if win:IsShown() then win:Hide() else J.Scan(); win:Show(); Refresh() end
end
J.OnScan = function() if win and win:IsShown() then Refresh() end end
J.OnHistory = J.OnScan

------------------------------------------------------------------------
-- Sorting from outside the book (the button beside the tracker)
------------------------------------------------------------------------
J.SORT_NAMES = { level = "Level", zone = "Zone", xp = "XP", gold = "Gold" }
function J.SetSort(key, desc)
    local S = J.DB.settings
    if desc == nil then
        if S.sort == key then desc = not S.desc
        else
            desc = false
            for _, d in ipairs(SORTS.active) do if d[1] == key then desc = d[3] end end
        end
    end
    S.sort, S.desc = key, desc and true or false
    page = 1
    J.TrackTop()
    if win and win:IsShown() then Refresh() end
end

------------------------------------------------------------------------
-- A small button to the left of the game's quest tracker:
-- left-click picks how to sort, right-click opens the journal.
------------------------------------------------------------------------
local tbtn, tmenu
local TRACKERS = { "QuestWatchFrame", "WatchFrame", "ObjectiveTrackerFrame" }
local function Tracker()
    for _, n in ipairs(TRACKERS) do if _G[n] then return _G[n] end end
end

local function OpenSortMenu()
    if not tmenu then
        tmenu = CreateFrame("Frame", "MilkSuite_JournalSortMenu", UIParent)
        tmenu:SetFrameStrata("FULLSCREEN_DIALOG")
        tmenu:EnableMouse(true)
        -- the dark edge goes under the parchment (it used to be drawn on top and hid it)
        local bg = tmenu:CreateTexture(nil, "BACKGROUND", nil, 1); bg:SetAllPoints(); bg:SetColorTexture(0.96, 0.9, 0.76, 1)
        local edge = tmenu:CreateTexture(nil, "BACKGROUND", nil, 0); edge:SetPoint("TOPLEFT", -2, 2); edge:SetPoint("BOTTOMRIGHT", 2, -2)
        edge:SetColorTexture(0.35, 0.2, 0.1, 1)
        tmenu.title = Text(tmenu, 11, RED, FONT); tmenu.title:SetPoint("TOPLEFT", 8, -6); tmenu.title:SetText("Sort the tracker by")
        tmenu.items = {}
        local keys = { "level", "zone", "xp", "gold" }
        for i, k in ipairs(keys) do
            local b = TextButton(tmenu, "", 12, INK, 150, 18)
            b.label:ClearAllPoints(); b.label:SetPoint("LEFT", 10, 0)
            b:SetPoint("TOPLEFT", 4, -22 - (i - 1) * 19)
            b:SetScript("OnClick", function() tmenu:Hide(); J.SetSort(k) end)
            b.key = k
            tmenu.items[i] = b
        end
        local open = TextButton(tmenu, "Open Quest Journal", 11, RED, 150, 18)
        open.label:ClearAllPoints(); open.label:SetPoint("LEFT", 10, 0)
        open:SetPoint("TOPLEFT", 4, -22 - #keys * 19 - 4)
        open:SetScript("OnClick", function() tmenu:Hide(); J.Toggle() end)
        -- the "completed on top" switch
        local top = TextButton(tmenu, "", 11, INK, 150, 18)
        top.label:ClearAllPoints(); top.label:SetPoint("LEFT", 10, 0)
        top:SetPoint("TOPLEFT", 4, -22 - #keys * 19 - 4)
        top:SetScript("OnClick", function()
            local S = J.DB.settings
            S.completedOnTop = not S.completedOnTop
            J.SortTracker(true)
            tmenu.top.label:SetText((S.completedOnTop and "[x] " or "[  ] ") .. "Completed on top")
            if win and win:IsShown() then Refresh() end
        end)
        tmenu.top = top
        open:ClearAllPoints(); open:SetPoint("TOPLEFT", 4, -22 - #keys * 19 - 4 - 20)
        tmenu:SetSize(158, 22 + #keys * 19 + 48)
        tmenu:SetScript("OnShow", function(self) self.t = 0 end)
        tmenu:SetScript("OnUpdate", function(self, dt)
            self.t = (self.t or 0) + dt
            if self.t > 0.3 and not self:IsMouseOver() and IsMouseButtonDown and IsMouseButtonDown() then self:Hide() end
        end)
        tinsert(UISpecialFrames, "MilkSuite_JournalSortMenu")
    end
    local S = J.DB.settings
    tmenu.top.label:SetText((S.completedOnTop and "[x] " or "[  ] ") .. "Completed on top")
    for _, b in ipairs(tmenu.items) do
        local on = S.sort == b.key
        local arrow = on and (S.desc and "  (high to low)" or "  (low to high)") or ""
        b.label:SetText((on and "> " or "   ") .. J.SORT_NAMES[b.key] .. arrow)
    end
    tmenu:ClearAllPoints()
    tmenu:SetPoint("TOPRIGHT", tbtn, "TOPLEFT", -4, 0)
    tmenu:Show()
end

function J.PlaceTrackerButton()
    if not J.DB then return end
    if not tbtn then
        tbtn = CreateFrame("Button", "MilkSuite_JournalTrackerButton", UIParent)
        tbtn:SetSize(22, 22)
        tbtn:SetFrameStrata("MEDIUM")
        tbtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        local icon = tbtn:CreateTexture(nil, "ARTWORK"); icon:SetAllPoints(); icon:SetTexture("Interface\\Icons\\INV_Misc_Book_09")
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        local hl = tbtn:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.2)
        tbtn:SetScript("OnClick", function(_, button)
            if button == "RightButton" then
                if tmenu then tmenu:Hide() end
                J.Toggle()
            elseif tmenu and tmenu:IsShown() then tmenu:Hide()
            else OpenSortMenu() end
        end)
        tbtn:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:AddLine("Quest Journal")
            GameTooltip:AddLine("Left-click: sort the tracker", 1, 1, 1)
            GameTooltip:AddLine("Right-click: open the journal", 1, 1, 1)
            GameTooltip:Show()
        end)
        tbtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
        local tr = Tracker()
        if tr and tr.HookScript then
            tr:HookScript("OnShow", function() J.PlaceTrackerButton() end)
            tr:HookScript("OnHide", function() J.PlaceTrackerButton() end)
        end
    end
    local tr = Tracker()
    tbtn:ClearAllPoints()
    if tr then tbtn:SetPoint("TOPRIGHT", tr, "TOPLEFT", -4, 0)
    else tbtn:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -230, -260) end
    local show = J.DB.settings.trackerButton and (not tr or tr:IsShown())
    if show then tbtn:Show() else tbtn:Hide(); if tmenu then tmenu:Hide() end end
end
