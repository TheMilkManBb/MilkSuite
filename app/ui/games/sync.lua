-- Sharing the arcade's high scores between the app and WoW.
-- WoW keeps the arcade's data in the account's SavedVariables\MilkSuite.lua, a file of
-- Lua lines like "MilkSuite_ArcadeDB = { ... }" next to every other MilkSuite part's data.
-- This reads that file by running it in an empty sandbox (the way WoW reads it), merges
-- the scores, and writes back only the arcade's part: everything else stays exactly as
-- it was, and that is checked before anything is handed back for writing.
local SYNC = {}
_G.SYNC = SYNC
local NAME = "MilkSuite_ArcadeDB"
local KEEP = 5                     -- the arcade keeps the top 5 for each game

------------------------------------------------------------------------
-- Writing Lua tables the way WoW does
------------------------------------------------------------------------
local function Num(v)
    if v == math.floor(v) and v > -1e15 and v < 1e15 then return string.format("%d", v) end
    return string.format("%.17g", v)
end
local function Str(s) return string.format("%q", s):gsub("\\\n", "\\n") end
local function Key(k)
    if type(k) == "number" then return "[" .. Num(k) .. "]" end
    return "[" .. Str(k) .. "]"
end
local function Order(a, b)
    local ta, tb = type(a), type(b)
    if ta ~= tb then return ta == "number" end
    return a < b
end
local function Write(v, indent, out)
    local t = type(v)
    if t == "number" then out[#out + 1] = Num(v)
    elseif t == "string" then out[#out + 1] = Str(v)
    elseif t == "boolean" then out[#out + 1] = tostring(v)
    elseif t == "table" then
        local keys = {}
        for k, x in pairs(v) do
            local tk, tx = type(k), type(x)
            if (tk == "string" or tk == "number") and (tx == "table" or tx == "string" or tx == "number" or tx == "boolean") then keys[#keys + 1] = k end
        end
        table.sort(keys, Order)
        out[#out + 1] = "{\n"
        for _, k in ipairs(keys) do
            out[#out + 1] = indent .. "\t" .. Key(k) .. " = "
            Write(v[k], indent .. "\t", out)
            out[#out + 1] = ",\n"
        end
        out[#out + 1] = indent .. "}"
    else out[#out + 1] = "nil" end
end
function SYNC.Serialize(v)
    local out = {}
    Write(v, "", out)
    return table.concat(out)
end
function SYNC.Text(name, v) return name .. " = " .. SYNC.Serialize(v) .. "\n" end

------------------------------------------------------------------------
-- Reading: run the file with nothing in reach; only its variables come out
------------------------------------------------------------------------
function SYNC.Read(text)
    if type(text) ~= "string" then return nil, "no text" end
    local chunk, err = loadstring(text, "=saved file")
    if not chunk then return nil, err end
    local env = {}
    setfenv(chunk, env)
    local ok, e = pcall(chunk)
    if not ok then return nil, e end
    return env
end

local function Same(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then return a == b end
    for k, v in pairs(a) do if not Same(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end
SYNC.Same = Same
local function Copy(v)
    if type(v) ~= "table" then return v end
    local t = {}
    for k, x in pairs(v) do t[k] = Copy(x) end
    return t
end
SYNC.Copy = Copy

------------------------------------------------------------------------
-- Merging: one high score list, and the Night of the Undead unlock
------------------------------------------------------------------------
local function Entry(e) return type(e) == "table" and type(e.s) == "number" end
-- puts the scores and unlock from "from" into "into"; true if "into" changed
function SYNC.Merge(into, from)
    if type(from) ~= "table" then return false end
    local before = SYNC.Serialize({ into.scores, into.undead })
    into.scores = type(into.scores) == "table" and into.scores or {}
    for id, list in pairs(type(from.scores) == "table" and from.scores or {}) do
        if type(list) == "table" then
            local mine = type(into.scores[id]) == "table" and into.scores[id] or {}
            local all, seen = {}, {}
            for _, src in ipairs({ mine, list }) do
                for _, e in ipairs(src) do
                    if Entry(e) then
                        local key = Num(e.s) .. "\1" .. tostring(e.who) .. "\1" .. tostring(e.d)
                        if not seen[key] then seen[key] = true; all[#all + 1] = Copy(e) end
                    end
                end
            end
            table.sort(all, function(a, b) return a.s > b.s end)
            for i = #all, KEEP + 1, -1 do all[i] = nil end
            into.scores[id] = all
        end
    end
    local u = from.undead
    if type(u) == "table" then
        if type(into.undead) ~= "table" then into.undead = Copy(u)
        elseif (tonumber(u.best) or 0) > (tonumber(into.undead.best) or 0) then
            into.undead.best, into.undead.by = u.best, u.by
        end
    end
    return SYNC.Serialize({ into.scores, into.undead }) ~= before
end

------------------------------------------------------------------------
-- Writing back: replace only the arcade's lines, then prove nothing else moved
------------------------------------------------------------------------
-- returns the new file text, or nil and why
function SYNC.Replace(text, value, name)
    name = name or NAME
    local old, err = SYNC.Read(text)
    if not old then return nil, "could not read the file: " .. tostring(err) end
    local lines, start, stop = {}, nil, nil
    for line in (text:gsub("\r\n", "\n") .. (text:sub(-1) == "\n" and "" or "\n")):gmatch("(.-)\n") do lines[#lines + 1] = line end
    for i, line in ipairs(lines) do
        if not start then
            if line:sub(1, #name + 3) == name .. " = " then start = i end
        elseif line:match("^[%a_][%w_]* = ") then stop = i - 1 break end
    end
    local block = (SYNC.Text(name, value)):gsub("\n$", "")
    local new
    if start then
        stop = stop or #lines
        local keep = {}
        for i = 1, start - 1 do keep[#keep + 1] = lines[i] end
        keep[#keep + 1] = block
        for i = stop + 1, #lines do keep[#keep + 1] = lines[i] end
        new = table.concat(keep, "\n") .. "\n"
    else
        new = text:gsub("\r\n", "\n")
        if new ~= "" and new:sub(-1) ~= "\n" then new = new .. "\n" end
        new = new .. block .. "\n"
    end
    -- the check: read it back; the arcade's part is what we meant, the rest is untouched
    local back, e2 = SYNC.Read(new)
    if not back then return nil, "the new file would not read back: " .. tostring(e2) end
    if not Same(back[name], value) then return nil, "the arcade's data did not read back the same" end
    for k, v in pairs(old) do
        if k ~= name and not Same(v, back[k]) then return nil, "would have changed " .. tostring(k) end
    end
    for k in pairs(back) do
        if k ~= name and old[k] == nil then return nil, "would have added " .. tostring(k) end
    end
    return new
end

------------------------------------------------------------------------
-- The whole job, for the page: the app's data and every account's file in, what to write out
------------------------------------------------------------------------
-- app: the app's own arcade table. files: { { key = ..., text = ... }, ... }
-- Returns the merged app table, and the files whose text should change: { { key, text } }
function SYNC.All(app, files)
    app = type(app) == "table" and app or {}
    local reads = {}
    for _, f in ipairs(files or {}) do
        local env = SYNC.Read(f.text)
        if env then
            reads[#reads + 1] = { f = f, env = env }
            SYNC.Merge(app, env[NAME])
        end
    end
    local writes, problems = {}, {}
    for _, r in ipairs(reads) do
        local theirs = type(r.env[NAME]) == "table" and Copy(r.env[NAME]) or {}
        if SYNC.Merge(theirs, app) or r.env[NAME] == nil then
            local new, err = SYNC.Replace(r.f.text, theirs)
            if new then writes[#writes + 1] = { key = r.f.key, text = new }
            else problems[#problems + 1] = tostring(r.f.key) .. ": " .. tostring(err) end
        end
    end
    return app, writes, problems
end

return SYNC
