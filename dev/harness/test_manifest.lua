-- The saved-data rules, checked against the files.
-- lua5.1 test_manifest.lua <AddOns dir> <harness dir> <history file>
dofile(arg[2] .. "/mockwow.lua")
local out = function(s) io.stdout:write(s .. "\n") end
local fails = 0
local function check(c, w) if c then out("ok:   " .. w) else fails = fails + 1; out("FAIL: " .. w) end end
local function split(s) local t = {} for v in (s or ""):gmatch("[^,%s]+") do t[v] = true end return t end

check(SPLIT, "split layout")
local core = ReadToc("MilkSuite")
local acct, perChar = split(core.fields.SavedVariables), split(core.fields.SavedVariablesPerCharacter)

-- 1. nothing ever shipped is dropped or renamed, and kinds never change
for line in io.lines(arg[3]) do
    local name, kind = line:match("^(%S+)%s+(%S+)")
    if name and not line:match("^#") then
        local inToc = (kind == "character") and perChar[name] or (kind == "account" and acct[name])
        check(inToc, ("history: %s is still in MilkSuite.toc as %s data"):format(name, kind))
    end
end

-- 2. module addons never declare saved data; all depend on the core
for _, folder in ipairs(ListAddonFolders()) do
    if folder ~= "MilkSuite" then
        local toc = ReadToc(folder)
        check(not toc.fields.SavedVariables and not toc.fields.SavedVariablesPerCharacter,
            folder .. ": declares no SavedVariables")
        check(toc.fields.Dependencies == "MilkSuite", folder .. ": ## Dependencies: MilkSuite")
        check(toc.fields.Group == "MilkSuite", folder .. ": ## Group: MilkSuite")
        check(toc.fields.Version == core.fields.Version, folder .. ": same version as the core")
        check(toc.fields.Interface == core.fields.Interface, folder .. ": same Interface as the core")
    end
end

-- the core lists exactly the part folders that exist (the app checks updates against it)
local listed = split(core.fields["X-MilkSuite-Parts"])
for _, folder in ipairs(ListAddonFolders()) do
    if folder ~= "MilkSuite" then check(listed[folder], "X-MilkSuite-Parts lists " .. folder) end
end
for name in pairs(listed) do
    local found = false
    for _, folder in ipairs(ListAddonFolders()) do if folder == name then found = true end end
    check(found, "X-MilkSuite-Parts entry " .. name .. " has a folder")
end

-- 3. the TOC and the in-game list of guarded data agree
local Suite = LoadAddon()
local inData = {}
for _, d in ipairs(Suite.DATA) do
    inData[d.var] = true
    check(d.perChar and perChar[d.var] or (not d.perChar and acct[d.var]), "DATA " .. d.var .. " is in the TOC (same kind)")
end
for v in pairs(acct) do check(inData[v], "TOC " .. v .. " is in Suite.DATA") end
for v in pairs(perChar) do check(inData[v], "TOC " .. v .. " is in Suite.DATA") end

-- the pictures that ship with MilkSuite are in the core folder
for _, name in ipairs(Suite.TAB_PICTURES or {}) do
    local f = io.open(arg[1] .. "/MilkSuite/Media/MemeBoard/Images/" .. name, "rb")
    local head = f and f:read(18); if f then f:close() end
    check(head and head:byte(3) == 2 and head:byte(17) == 32, "picture " .. name .. " is there (32-bit TGA)")
end

-- 4. every global table a module saves to is declared
local p = io.popen('grep -rhoE "MilkSuite_[A-Za-z]+(DB|Players|Log)\\b" "' .. arg[1] .. '" --include=*.lua | sort -u')
for name in p:lines() do check(inData[name], "code uses " .. name .. ": declared") end
p:close()

out(fails == 0 and "ALL GOOD" or ("PROBLEMS: " .. fails .. " failed checks"))
