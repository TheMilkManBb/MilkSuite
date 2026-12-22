--[[
    MilkSuite - MilkMans Buffer module (core)
    Watches every member of your party/raid, tracks class buffs, self-buffs,
    dispellable debuffs and key debuffs on your elite/boss target, and calls
    out the player responsible (whisper, party/raid chat, or local-only).

    It also remembers every player you group with (and your friends list):
    their class, which buffs/debuffs they've been seen providing, which spell
    variant they use (e.g. Frost Armor), and which paladin/druid normally
    buffs whom. Next time you group with them it already knows what to expect.

    /mmb            open the settings (MilkSuite window, Buffer tab)
    /mmb help       list chat commands
]]

local ADDON_NAME = ...
local Suite = MilkSuite   -- the core addon (loads first: ## Dependencies)
local ns = Suite:Module("buffer", {
    title = "MilkMans Buffer",
    icon  = "Interface\\Icons\\Ability_Warrior_BattleShout",
})
local VERSION = "1.2.0"
ns.VERSION = VERSION

local PREFIX           = "MMBUFFER"   -- addon-message prefix (coordination between users)
local SCAN_INTERVAL    = 1.0         -- seconds between evaluations (cheap: uses cached auras)
local REFRESH_FALLBACK = 15          -- re-read a member's auras at least this often
local SEND_INTERVAL    = 1.2         -- min seconds between outgoing chat messages
local RECEIVED_TTL     = 30 * 86400  -- "X usually blesses Y" memory lasts 30 days

------------------------------------------------------------------------
-- Defaults / saved variables
------------------------------------------------------------------------
local DEFAULTS = {
    enabled          = true,
    whisper          = true,       -- callout outputs: any combination can be on
    partyChat        = false,      -- party/raid chat, "@Name ..."
    sayChat          = false,      -- /say (the game only allows this inside dungeons/raids)
    showOnScreen     = false,      -- also list other players' callouts in my chat window
    nearOnly         = true,       -- only call out players in raid-frame range (~40 yd)
    delay            = 8,
    cooldown         = 60,
    dispelDelay      = 2,
    dispelCooldown   = 20,
    targetDelay      = 10,
    buffs            = true,
    dispels          = true,
    targetDebuffs    = true,
    onlyInCombat     = false,
    quietWhenResting = true,
    solo             = true,
    coordinate       = true,
    screenAlert      = true,
    sound            = true,
    useKnowledge     = true,       -- use remembered player info
    recordFriends    = true,       -- add your friends list to the player memory
    minimap          = true,
    minimapAngle     = 200,
    disabled         = { demo = true },
}
ns.DEFAULTS = DEFAULTS

local DB    -- MilkSuite_BufferDB      (settings)
local PDB   -- MilkSuite_BufferPlayers (player memory, keyed "Name-Realm")
local myName

------------------------------------------------------------------------
-- What we track
--   scope "self"   : buff the class puts on itself
--   scope "group"  : buff the class puts on others
--   mode "always"  : call out whenever missing and a provider is present
--   mode "seen"    : only once we know the player has/uses it
--   perTarget      : the caster picks who gets it (blessings, Thorns):
--                    remembered per receiving player
--   exclusive      : only one of this group per caster on a target
------------------------------------------------------------------------
local BUFFS = {
    -- Self buffs
    { key="battleshout", label="Battle Shout",  class="WARRIOR", scope="self", mode="always", combatOnly=true,
      names={"Battle Shout"} },
    { key="palaura",     label="Aura",          class="PALADIN", scope="self", mode="always",
      names={"Devotion Aura","Retribution Aura","Concentration Aura","Shadow Resistance Aura",
             "Frost Resistance Aura","Fire Resistance Aura","Sanctity Aura","Crusader Aura"} },
    { key="rfury",       label="Righteous Fury", class="PALADIN", scope="self", mode="seen",
      names={"Righteous Fury"} },
    { key="innerfire",   label="Inner Fire",    class="PRIEST",  scope="self", mode="seen",
      names={"Inner Fire"} },
    { key="magearmor",   label="Armor spell",   class="MAGE",    scope="self", mode="always",
      names={"Frost Armor","Ice Armor","Mage Armor","Molten Armor"} },
    { key="lockarmor",   label="Demon Armor",   class="WARLOCK", scope="self", mode="always",
      names={"Demon Skin","Demon Armor","Fel Armor"} },
    { key="aspect",      label="Aspect",        class="HUNTER",  scope="self", mode="seen", combatOnly=true,
      names={"Aspect of the Hawk","Aspect of the Monkey","Aspect of the Wild","Aspect of the Beast",
             "Aspect of the Pack","Aspect of the Cheetah","Aspect of the Viper","Aspect of the Dragonhawk"} },
    { key="trueshot",    label="Trueshot Aura", class="HUNTER",  scope="self", mode="seen",
      names={"Trueshot Aura"} },
    { key="shamanshield",label="Lightning/Water Shield", class="SHAMAN", scope="self", mode="seen",
      names={"Lightning Shield","Water Shield"} },

    -- Group buffs
    { key="fort",       label="Power Word: Fortitude", class="PRIEST", scope="group", mode="always",
      names={"Power Word: Fortitude","Prayer of Fortitude"} },
    { key="spirit",     label="Divine Spirit",     class="PRIEST", scope="group", mode="seen", manaOnly=true,
      names={"Divine Spirit","Prayer of Spirit"} },
    { key="shadowprot", label="Shadow Protection", class="PRIEST", scope="group", mode="seen",
      names={"Shadow Protection","Prayer of Shadow Protection"} },
    { key="motw",       label="Mark of the Wild",  class="DRUID",  scope="group", mode="always",
      names={"Mark of the Wild","Gift of the Wild"} },
    { key="thorns",     label="Thorns",            class="DRUID",  scope="group", mode="seen", perTarget=true,
      names={"Thorns"} },
    { key="int",        label="Arcane Intellect",  class="MAGE",   scope="group", mode="always", manaOnly=true,
      names={"Arcane Intellect","Arcane Brilliance"} },

    -- Paladin blessings
    { key="might",     label="Blessing of Might",     class="PALADIN", scope="group", mode="seen", perTarget=true, exclusive="BLESSING",
      names={"Blessing of Might","Greater Blessing of Might"} },
    { key="wisdom",    label="Blessing of Wisdom",    class="PALADIN", scope="group", mode="seen", perTarget=true, exclusive="BLESSING",
      names={"Blessing of Wisdom","Greater Blessing of Wisdom"} },
    { key="kings",     label="Blessing of Kings",     class="PALADIN", scope="group", mode="seen", perTarget=true, exclusive="BLESSING",
      names={"Blessing of Kings","Greater Blessing of Kings"} },
    { key="salvation", label="Blessing of Salvation", class="PALADIN", scope="group", mode="seen", perTarget=true, exclusive="BLESSING",
      names={"Blessing of Salvation","Greater Blessing of Salvation"} },
    { key="light",     label="Blessing of Light",     class="PALADIN", scope="group", mode="seen", perTarget=true, exclusive="BLESSING",
      names={"Blessing of Light","Greater Blessing of Light"} },
    { key="sanctuary", label="Blessing of Sanctuary", class="PALADIN", scope="group", mode="seen", perTarget=true, exclusive="BLESSING",
      names={"Blessing of Sanctuary","Greater Blessing of Sanctuary"} },
}

local TARGET_DEBUFFS = {
    { key="sunder",      label="Sunder Armor",  classes={"WARRIOR"}, names={"Sunder Armor","Expose Armor"} },
    { key="faeriefire",  label="Faerie Fire",   classes={"DRUID"},   names={"Faerie Fire","Faerie Fire (Feral)"} },
    { key="huntersmark", label="Hunter's Mark", classes={"HUNTER"},  names={"Hunter's Mark"} },
    { key="demo",        label="Demoralizing Shout/Roar", classes={"WARRIOR","DRUID"},
      names={"Demoralizing Shout","Demoralizing Roar"} },
    { key="curse",       label="Curse",         classes={"WARLOCK"},
      names={"Curse of Recklessness","Curse of the Elements","Curse of Shadow","Curse of Weakness",
             "Curse of Agony","Curse of Doom","Curse of Tongues","Curse of Exhaustion"} },
}

local DISPELLERS = {
    Magic   = { "PRIEST", "PALADIN" },
    Curse   = { "MAGE", "DRUID" },
    Poison  = { "DRUID", "PALADIN", "SHAMAN" },
    Disease = { "PRIEST", "PALADIN", "SHAMAN" },
}

local DISPEL_IGNORE = {
    ["Weakened Soul"] = true, ["Forbearance"] = true, ["Recently Bandaged"] = true,
    ["Resurrection Sickness"] = true, ["Hypothermia"] = true, ["Mind Vision"] = true,
}

local MANA_CLASSES = {
    PRIEST=true, MAGE=true, WARLOCK=true, DRUID=true, PALADIN=true, SHAMAN=true, HUNTER=true,
}

local EXCL_NAMES, EXCL_KEYS, FAMILY_BY_KEY = {}, {}, {}
for _, fam in ipairs(BUFFS) do
    FAMILY_BY_KEY[fam.key] = fam
    if fam.exclusive then
        local g = fam.exclusive
        EXCL_NAMES[g] = EXCL_NAMES[g] or {}
        EXCL_KEYS[g]  = EXCL_KEYS[g] or {}
        EXCL_KEYS[g][fam.key] = true
        for _, n in ipairs(fam.names) do EXCL_NAMES[g][n] = true end
    end
end
for _, td in ipairs(TARGET_DEBUFFS) do FAMILY_BY_KEY[td.key] = td end

ns.BUFFS, ns.TARGET_DEBUFFS, ns.FAMILY_BY_KEY = BUFFS, TARGET_DEBUFFS, FAMILY_BY_KEY

------------------------------------------------------------------------
-- Utilities
------------------------------------------------------------------------
local SendChat = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage

local function Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cffff7f00MilkMans Buffer:|r " .. tostring(msg))
end
ns.Print = Print

local function Debug(msg)
    Suite:Debug("Buffer", msg)
end

local realm
local function Realm()
    if realm and realm ~= "" then return realm end
    local r = GetNormalizedRealmName and GetNormalizedRealmName()
    if not r or r == "" then r = ((GetRealmName and GetRealmName()) or ""):gsub("[%s%-]", "") end
    realm = r
    return r
end

-- Internal player names are always "Name-Realm".
local function PKey(name)
    if not name then return nil end
    if name:find("-", 1, true) then return name end
    return name .. "-" .. Realm()
end
ns.PKey = PKey

local function FullName(unit)
    local n, r = UnitName(unit)
    if not n or n == "" or n == UNKNOWNOBJECT then return nil end
    if r and r ~= "" then return n .. "-" .. r:gsub("%s", "") end
    return n .. "-" .. Realm()
end

local function Short(name)
    if not name then return "?" end
    return (name:gsub("%-.*$", ""))
end
ns.Short = Short

local function WhisperName(name)
    local suffix = "-" .. Realm()
    if name:sub(-#suffix) == suffix then return name:sub(1, -#suffix - 1) end
    return name
end

local function GroupChannel()
    if LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE)
       and not IsInGroup(LE_PARTY_CATEGORY_HOME) then
        return "INSTANCE_CHAT"
    end
    if IsInRaid() then return "RAID" end
    if IsInGroup() then return "PARTY" end
    return nil
end

-- Returns: name, sourceUnit, dispelType, expirationTime, duration
local function GetAura(unit, index, filter)
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        local a = C_UnitAuras.GetAuraDataByIndex(unit, index, filter)
        if not a then return nil end
        return a.name, a.sourceUnit, a.dispelName, a.expirationTime, a.duration
    elseif UnitAura then
        local name, _, _, dtype, duration, expires, source = UnitAura(unit, index, filter)
        return name, source, dtype, expires, duration
    end
end

-- The same check raid frames use to dim far-away members (about 40 yards).
local function Near(unit)
    if not unit then return false end
    if UnitIsUnit(unit, "player") then return true end
    if UnitInRange then
        local ok, inRange, checked = pcall(UnitInRange, unit)
        if ok and (checked or (checked == nil and inRange ~= nil)) then
            return inRange and true or false
        end
    end
    if CheckInteractDistance then
        local ok, r = pcall(CheckInteractDistance, unit, 4)   -- ~28 yd fallback
        if ok and r ~= nil then return r and true or false end
    end
    return UnitIsVisible(unit) and true or false
end
ns.Near = Near

local function Usable(unit)
    return unit and UnitExists(unit) and UnitIsConnected(unit) and not UnitIsDeadOrGhost(unit)
       and UnitIsVisible(unit) and not UnitOnTaxi(unit)
       and (not DB.nearOnly or Near(unit))
end

------------------------------------------------------------------------
-- Player memory
------------------------------------------------------------------------
local function GetPlayer(name, create)
    if not PDB or not name then return nil end
    local p = PDB[name]
    if not p then
        if not create then return nil end
        p = {}
        PDB[name] = p
        ns.playersChanged = true
    end
    p.provides = p.provides or {}
    p.variant  = p.variant  or {}
    p.received = p.received or {}
    return p
end
ns.GetPlayer = GetPlayer

local function Known(name, key)
    if not DB.useKnowledge then return false end
    local p = PDB and PDB[name]
    return p and p.provides and p.provides[key] or false
end

local function Learn(name, key, variant)
    if not PDB or not name then return end
    local p = GetPlayer(name, true)
    if not p.provides[key] then p.provides[key] = true; ns.playersChanged = true end
    if variant and p.variant[key] ~= variant then p.variant[key] = variant; ns.playersChanged = true end
end

function ns.ForgetPlayer(name)
    if PDB then Suite:AllowShrink("MilkSuite_BufferPlayers"); PDB[name] = nil; ns.playersChanged = true end
end

function ns.ClearPlayers()
    if PDB then Suite:AllowShrink("MilkSuite_BufferPlayers"); wipe(PDB); ns.playersChanged = true end
end

function ns.ImportFriends()
    if not PDB or not DB.recordFriends then return 0 end
    local rev = {}
    for tok, loc in pairs(LOCALIZED_CLASS_NAMES_MALE or {}) do rev[loc] = tok end
    for tok, loc in pairs(LOCALIZED_CLASS_NAMES_FEMALE or {}) do rev[loc] = tok end
    local n = 0
    if C_FriendList and C_FriendList.GetNumFriends then
        n = C_FriendList.GetNumFriends() or 0
    elseif GetNumFriends then
        n = GetNumFriends() or 0
    end
    local added = 0
    for i = 1, n do
        local name, level, className
        if C_FriendList and C_FriendList.GetFriendInfoByIndex then
            local info = C_FriendList.GetFriendInfoByIndex(i)
            if info then name, level, className = info.name, info.level, info.className end
        elseif GetFriendInfo then
            name, level, className = GetFriendInfo(i)
        end
        if name and name ~= "" then
            local key = PKey(name)
            if not PDB[key] then added = added + 1 end
            local p = GetPlayer(key, true)
            p.friend = true
            if className and rev[className] then p.class = rev[className] end
            if level and level > 0 then p.level = level end
        end
    end
    if added > 0 then ns.playersChanged = true end
    return added
end

------------------------------------------------------------------------
-- Roster
------------------------------------------------------------------------
local roster, nameToUnit, sessionSeen = {}, {}, {}

local function RecordMember(m)
    if not PDB then return end
    local p = GetPlayer(m.name, true)
    if m.class then p.class = m.class end
    local lvl = UnitLevel(m.unit)
    if lvl and lvl > 0 then p.level = lvl end
    p.lastSeen = time()
    if not sessionSeen[m.name] then
        sessionSeen[m.name] = true
        if m.name ~= myName and IsInGroup() then p.timesGrouped = (p.timesGrouped or 0) + 1 end
        ns.playersChanged = true
    end
end

local function BuildRoster()
    wipe(roster); wipe(nameToUnit)
    local function add(u)
        if UnitExists(u) then
            local name = FullName(u)
            local guid = UnitGUID(u)
            if name and guid then
                local _, class = UnitClass(u)
                local m = { unit = u, name = name, guid = guid, class = class }
                roster[#roster + 1] = m
                nameToUnit[name] = u
                RecordMember(m)
            end
        end
    end
    if IsInRaid() then
        for i = 1, GetNumGroupMembers() do add("raid" .. i) end
    else
        add("player")
        for i = 1, 4 do add("party" .. i) end
    end
end

-- First usable member of the class, preferring someone known to provide `key`.
local function FindProvider(class, key, knownOnly)
    local any
    for _, m in ipairs(roster) do
        if m.class == class and Usable(m.unit) then
            if key and Known(m.name, key) then return m.name end
            any = any or m.name
        end
    end
    if knownOnly then return nil end
    return any
end

local function FindDispeller(classes)
    for _, class in ipairs(classes) do
        for _, m in ipairs(roster) do
            if m.class == class and Usable(m.unit) then return m.name end
        end
    end
end

------------------------------------------------------------------------
-- Coordination between addon users
------------------------------------------------------------------------
local users = {}

local function SendAddon(msg)
    local ch = GroupChannel()
    if not ch then return end
    if C_ChatInfo and C_ChatInfo.SendAddonMessage then
        pcall(C_ChatInfo.SendAddonMessage, PREFIX, msg, ch)
    elseif SendAddonMessage then
        pcall(SendAddonMessage, PREFIX, msg, ch)
    end
end

local function IsAddonUser(name)
    local t = users[name]
    return t and (GetTime() - t) < 150
end

local function IsAnnouncer()
    if not DB.coordinate or not IsInGroup() or not myName then return true end
    local best = myName
    for name in pairs(users) do
        if IsAddonUser(name) and nameToUnit[name] and name < best then best = name end
    end
    return best == myName
end
ns.IsAnnouncer = IsAnnouncer

function ns.CountUsers()
    local n = 0
    for name in pairs(users) do if IsAddonUser(name) and nameToUnit[name] then n = n + 1 end end
    return n
end

------------------------------------------------------------------------
-- Output
------------------------------------------------------------------------
local queue, lastSend = {}, 0
local lastCall = {}

local function Queue(chatType, target, msg)
    if #queue >= 20 then return end
    queue[#queue + 1] = { chatType, target, msg }
end
ns.Queue = Queue

local function ProcessQueue(now)
    if #queue == 0 or (now - lastSend) < SEND_INTERVAL then return end
    local q = table.remove(queue, 1)
    lastSend = now
    local ok, err = pcall(SendChat, q[3]:sub(1, 255), q[1], nil, q[2])
    if not ok then Debug("send failed: " .. tostring(err)) end
end

local function LocalAlert(text)
    Print("|cffff4040>>|r " .. text)
    if DB.screenAlert and RaidNotice_AddMessage and RaidWarningFrame and ChatTypeInfo then
        pcall(RaidNotice_AddMessage, RaidWarningFrame, "MilkMans Buffer: " .. text, ChatTypeInfo["RAID_WARNING"])
    end
    if DB.sound and PlaySound then
        pcall(PlaySound, (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959)
    end
end
ns.LocalAlert = LocalAlert

local function Callout(provider, cdKey, text, cooldown)
    local now = GetTime()
    local key = provider .. "|" .. cdKey
    if lastCall[key] and (now - lastCall[key]) < (cooldown or DB.cooldown) then return end
    lastCall[key] = now

    if provider == myName then
        LocalAlert(text)
        return
    end

    if not IsInGroup() then
        LocalAlert("[" .. Short(provider) .. "] " .. text)
        return
    end
    if DB.showOnScreen then
        Print("|cffff4040>>|r [" .. Short(provider) .. "] " .. text)
    end
    if not IsAnnouncer() then return end

    local tagged = "[MMB] @" .. Short(provider) .. " " .. text
    if DB.whisper and not (DB.coordinate and IsAddonUser(provider)) then
        Queue("WHISPER", WhisperName(provider), "[MilkMans Buffer] " .. text)
    end
    if DB.partyChat then
        local gch = GroupChannel()
        if gch then Queue(gch, nil, tagged) end
    end
    if DB.sayChat then
        if IsInInstance() then
            Queue("SAY", nil, tagged)
        else
            Debug("/say skipped: the game only lets addons use /say inside dungeons and raids")
        end
    end
end

function ns.TestCallout()
    LocalAlert("test callout - this is what an alert aimed at you looks like.")
    if IsInGroup() and DB.whisper and myName then
        Queue("WHISPER", WhisperName(myName), "[MilkMans Buffer] test whisper - chat output works.")
    end
end

------------------------------------------------------------------------
-- Aura cache (event driven: only re-read a member when UNIT_AURA fires)
------------------------------------------------------------------------
local cache  = {}   -- [guid] = { buffs = {name -> caster|false}, debuffs = {...}, readAt, unit, visible }
local dirty  = {}   -- [guid] = true when auras changed
local tcache = { buffs = {}, debuffs = {}, readAt = 0 }

local function ReadAuras(unit, c)
    wipe(c.buffs)
    for i = 1, 40 do
        local name, source = GetAura(unit, i, "HELPFUL")
        if not name then break end
        if not c.buffs[name] then c.buffs[name] = (source and FullName(source)) or false end
    end
    local n = 0
    for i = 1, 40 do
        local name, source, dtype, expires, duration = GetAura(unit, i, "HARMFUL")
        if not name then break end
        n = n + 1
        local d = c.debuffs[n] or {}
        c.debuffs[n] = d
        d.name, d.caster, d.dtype, d.expires, d.duration =
            name, (source and FullName(source)) or false, dtype, expires, duration
    end
    for i = #c.debuffs, n + 1, -1 do c.debuffs[i] = nil end
    c.readAt = GetTime()
end

-- Record what we can learn from a member's buffs into the player memory.
local function LearnFromMember(m, buffs)
    if not PDB then return end
    for _, fam in ipairs(BUFFS) do
        for _, n in ipairs(fam.names) do
            local c = buffs[n]
            if c ~= nil then
                if fam.scope == "self" then
                    if m.class == fam.class and (c == false or c == m.name) then
                        Learn(m.name, fam.key, n)
                    end
                elseif c and nameToUnit[c] then
                    local _, cclass = UnitClass(nameToUnit[c])
                    if cclass == fam.class then
                        Learn(c, fam.key)
                        if fam.perTarget then
                            local mp = GetPlayer(m.name, true)
                            if fam.exclusive then
                                for k2, r in pairs(mp.received) do
                                    if k2 ~= fam.key and EXCL_KEYS[fam.exclusive][k2] and r.by == c then
                                        mp.received[k2] = nil
                                    end
                                end
                            end
                            local r = mp.received[fam.key]
                            if not r or r.by ~= c then ns.playersChanged = true end
                            mp.received[fam.key] = { by = c, t = time() }
                        end
                    end
                end
                break
            end
        end
    end
end

------------------------------------------------------------------------
-- Evaluation
------------------------------------------------------------------------
local state       = {}   -- [guid][famKey] = { seen, caster, since }
local dispelSince = {}
local targetState = {}
local pending     = {}
local scanGen     = 0

local function CanCallout()
    if not DB.enabled then return false end
    if UnitOnTaxi("player") then return false end
    if DB.quietWhenResting and IsResting() then return false end
    if DB.onlyInCombat and not UnitAffectingCombat("player") then return false end
    if not IsInGroup() and not DB.solo then return false end
    return true
end

local function AddPending(provider, fam, memberName)
    local p = pending[provider]
    if not p then p = {}; pending[provider] = p end
    local e = p[fam.key]
    if not e then e = { fam = fam, members = {} }; p[fam.key] = e end
    e.members[#e.members + 1] = memberName
end

local function CheckMissing(m, fam, fs, buffs, now, allow)
    if not allow or DB.disabled[fam.key] then fs.since = nil; return end
    if fam.combatOnly and not UnitAffectingCombat(m.unit) then fs.since = nil; return end

    local provider
    if fam.scope == "self" then
        if fam.mode == "seen" and not fs.seen and not Known(m.name, fam.key) then return end
        provider = m.name
    else
        local caster = fs.caster
        -- Who normally gives this person this buff? (remembered from earlier sessions)
        if not caster and fam.perTarget and DB.useKnowledge then
            local mp = PDB and PDB[m.name]
            local r = mp and mp.received and mp.received[fam.key]
            if r and (time() - (r.t or 0)) < RECEIVED_TTL then caster = r.by end
        end

        -- The caster switched this person to another blessing: not a drop.
        if fam.exclusive and caster then
            local set = EXCL_NAMES[fam.exclusive]
            for bname, bc in pairs(buffs) do
                if bc == caster and set[bname] then
                    fs.seen, fs.since, fs.caster = false, nil, nil
                    return
                end
            end
        end

        if caster then
            local cu = nameToUnit[caster]
            if cu then
                if Usable(cu) then provider = caster end
            elseif fam.mode == "always" then
                provider = FindProvider(fam.class, fam.key)
            end
        elseif fam.mode == "always" then
            provider = FindProvider(fam.class, fam.key)
        elseif fs.seen then
            provider = FindProvider(fam.class, fam.key)
        elseif not fam.perTarget then
            -- e.g. Divine Spirit: only if a priest we KNOW has it is here
            provider = FindProvider(fam.class, fam.key, true)
        end
    end
    if not provider then fs.since = nil; return end

    fs.since = fs.since or now
    if (now - fs.since) >= DB.delay then AddPending(provider, fam, m.name) end
end

local function CheckDispels(m, debuffs, now, allow)
    for i = 1, #debuffs do
        local d = debuffs[i]
        local classes = d.dtype and DISPELLERS[d.dtype]
        if classes and not DISPEL_IGNORE[d.name] then
            local remaining = (d.expires and d.expires > 0) and (d.expires - now) or 999
            if remaining > 3 then
                local k = m.guid .. "|" .. d.name
                local ds = dispelSince[k]
                if not ds then ds = { t = now }; dispelSince[k] = ds end
                ds.gen = scanGen
                if allow and (now - ds.t) >= DB.dispelDelay then
                    local provider = FindDispeller(classes)
                    if provider then
                        local text
                        if provider == m.name then
                            text = ("you have %s (%s) - dispel yourself!"):format(d.name, d.dtype)
                        else
                            text = ("%s has %s (%s) - please dispel."):format(Short(m.name), d.name, d.dtype)
                        end
                        Callout(provider, "dsp:" .. m.name .. "|" .. d.name, text, DB.dispelCooldown)
                    end
                end
            end
        end
    end
end

local function Evaluate(m, c, now, allow)
    local st = state[m.guid]
    if not st then st = {}; state[m.guid] = st end

    if not UnitIsConnected(m.unit) or UnitIsDeadOrGhost(m.unit) or not UnitIsVisible(m.unit)
       or (DB.nearOnly and not Near(m.unit)) then
        -- dead, offline or far away: don't count their missing buffs; the
        -- wait starts over when they come back
        for _, fs in pairs(st) do fs.since = nil end
        return
    end

    if DB.buffs then
        for _, fam in ipairs(BUFFS) do
            local relevant
            if fam.scope == "self" then
                relevant = (m.class == fam.class)
            else
                relevant = (not fam.manaOnly) or MANA_CLASSES[m.class]
            end
            if relevant then
                local fs = st[fam.key]
                if not fs then fs = {}; st[fam.key] = fs end
                local present, caster = false, nil
                for _, n in ipairs(fam.names) do
                    local cs = c.buffs[n]
                    if cs ~= nil then present = true; caster = cs or nil; break end
                end
                if present then
                    fs.seen, fs.since = true, nil
                    if caster then fs.caster = caster end
                else
                    CheckMissing(m, fam, fs, c.buffs, now, allow)
                end
            end
        end
    end

    if DB.dispels then CheckDispels(m, c.debuffs, now, allow) end
end

local function FlushPending()
    for provider, fams in pairs(pending) do
        local pp = PDB and PDB[provider]
        for key, e in pairs(fams) do
            local text
            if e.fam.scope == "self" then
                local label = (pp and pp.variant and pp.variant[key]) or e.fam.label
                text = ("your %s is down - please recast it."):format(label)
            else
                local list = {}
                for i, n in ipairs(e.members) do
                    if i <= 6 then list[#list + 1] = (n == provider) and "yourself" or Short(n) end
                end
                if #e.members > 6 then list[#list + 1] = ("+%d more"):format(#e.members - 6) end
                text = ("your %s is missing on %s - please rebuff."):format(e.fam.label, table.concat(list, ", "))
            end
            Callout(provider, "buff:" .. key, text, DB.cooldown)
        end
        pending[provider] = nil
    end
end

local function ScanTarget(now, allow)
    if not DB.targetDebuffs or not allow or not UnitAffectingCombat("player") then
        wipe(targetState)
        return
    end
    local t = "target"
    if not UnitExists(t) or UnitIsDeadOrGhost(t) or not UnitCanAttack("player", t)
       or not UnitAffectingCombat(t) then
        return
    end
    local cls = UnitClassification(t)
    if not (cls == "elite" or cls == "rareelite" or cls == "worldboss" or UnitLevel(t) == -1) then return end

    local tguid = UnitGUID(t)
    local tname = UnitName(t) or "target"
    ReadAuras(t, tcache)
    local have = {}
    for i = 1, #tcache.debuffs do
        local d = tcache.debuffs[i]
        have[d.name] = true
        -- learn who applies what
        if d.caster and nameToUnit[d.caster] then
            for _, td in ipairs(TARGET_DEBUFFS) do
                for _, n in ipairs(td.names) do
                    if n == d.name then Learn(d.caster, td.key) end
                end
            end
        end
    end

    for _, td in ipairs(TARGET_DEBUFFS) do
        local k = tguid .. "|" .. td.key
        local present = false
        for _, n in ipairs(td.names) do if have[n] then present = true; break end end

        if present or DB.disabled[td.key] then
            targetState[k] = nil
        else
            local provider, fallback
            for _, class in ipairs(td.classes) do
                for _, m in ipairs(roster) do
                    if m.class == class and Usable(m.unit) and UnitIsUnit(m.unit .. "target", t) then
                        if Known(m.name, td.key) then provider = m.name; break end
                        fallback = fallback or m.name
                    end
                end
                if provider then break end
            end
            provider = provider or fallback
            if provider then
                targetState[k] = targetState[k] or now
                if (now - targetState[k]) >= DB.targetDelay then
                    Callout(provider, "td:" .. td.key,
                        ("%s is missing on %s - please apply it."):format(td.label, tname), DB.cooldown)
                end
            else
                targetState[k] = nil
            end
        end
    end
end

local lastPrune = 0
local function Scan()
    scanGen = scanGen + 1
    local now = GetTime()
    BuildRoster()
    local allow = CanCallout()

    for _, m in ipairs(roster) do
        local c = cache[m.guid]
        if not c then c = { buffs = {}, debuffs = {}, readAt = 0 }; cache[m.guid] = c end
        local visible = UnitIsConnected(m.unit) and UnitIsVisible(m.unit)
        if visible and (dirty[m.guid] or c.unit ~= m.unit or not c.visible
                        or (now - c.readAt) > REFRESH_FALLBACK) then
            ReadAuras(m.unit, c)
            dirty[m.guid] = nil
            LearnFromMember(m, c.buffs)
        end
        c.unit, c.visible = m.unit, visible
        Evaluate(m, c, now, allow)
    end

    for k, v in pairs(dispelSince) do
        if v.gen ~= scanGen then dispelSince[k] = nil end
    end

    FlushPending()
    ScanTarget(now, allow)

    if now - lastPrune > 30 then
        lastPrune = now
        local inGroup = {}
        for _, m in ipairs(roster) do inGroup[m.guid] = true end
        for guid in pairs(state) do if not inGroup[guid] then state[guid] = nil end end
        for guid in pairs(cache) do if not inGroup[guid] then cache[guid] = nil end end
        for key, t in pairs(lastCall) do if now - t > 600 then lastCall[key] = nil end end
    end
end

------------------------------------------------------------------------
-- Settings helpers (used by the UI)
------------------------------------------------------------------------
-- settings from 1.1 (and the standalone addon before 1.2) had a single channel choice
local function MigrateChannel()
    if DB.channel ~= nil and DB.whisper == nil then
        DB.whisper      = (DB.channel == "WHISPER")
        DB.partyChat    = (DB.channel == "PARTY")
        DB.showOnScreen = (DB.channel == "SELF")
    end
    DB.channel = nil
end

local function FillDefaults()
    MigrateChannel()
    for k, v in pairs(DEFAULTS) do
        if DB[k] == nil then
            if type(v) == "table" then
                local copy = {}
                for k2, v2 in pairs(v) do copy[k2] = v2 end
                DB[k] = copy
            else
                DB[k] = v
            end
        end
    end
end

function ns.ResetSettings()
    local keepAngle, keepMinimap = DB.minimapAngle, DB.minimap
    for k in pairs(DB) do DB[k] = nil end
    FillDefaults()
    DB.minimapAngle = keepAngle or DEFAULTS.minimapAngle
    DB.minimap = keepMinimap  -- controlled by the General tab
end

local function InitDB()
    MilkSuite_BufferDB = MilkSuite_BufferDB or {}
    MilkSuite_BufferPlayers = MilkSuite_BufferPlayers or {}
    DB, PDB = MilkSuite_BufferDB, MilkSuite_BufferPlayers
    ns.DB, ns.PDB = DB, PDB
    FillDefaults()
end

-- MilkSuite hooks ------------------------------------------------------
function ns.IsEnabled() return DB and DB.enabled end
function ns.SetEnabled(v) if DB then DB.enabled = v and true or false end end
function ns.FillDefaults() FillDefaults() end
function ns.AfterImport()
    FillDefaults()
    DB.uiPos, DB.debug = nil, nil
    ns.playersChanged = true
end
function ns.CountPlayers()
    local n = 0
    for _ in pairs(PDB or {}) do n = n + 1 end
    return n
end
function ns.OutputsText()
    local t = {}
    if DB.whisper then t[#t + 1] = "whisper" end
    if DB.partyChat then t[#t + 1] = "party/raid" end
    if DB.sayChat then t[#t + 1] = "/say" end
    if DB.showOnScreen then t[#t + 1] = "my chat window" end
    return #t > 0 and table.concat(t, ", ") or "nothing (only alerts for me)"
end
function ns.GetStatusLines()
    return {
        ("Send by: %s   Near only: %s"):format(ns.OutputsText(), DB.nearOnly and "on" or "off"),
        ("Delay %ds   Repeat %ds   Remembered players: %d"):format(DB.delay, DB.cooldown, ns.CountPlayers()),
        ("Other addon users in group: %d   You %s"):format(
            ns.CountUsers(), IsAnnouncer() and "announce" or "do NOT announce (another user does)"),
    }
end

------------------------------------------------------------------------
-- Slash commands
------------------------------------------------------------------------
local function onoff(v) return v and "|cff00ff00on|r" or "|cffff0000off|r" end

local function Help()
    Print("/mmb - open the settings window. Chat commands:")
    Print("  /mmb on | off | status | test | list")
    Print("  /mmb whisper | party | say | screen - turn each callout output on/off")
    Print("  /mmb near         - only call out players near you on/off")
    Print("  /mmb delay <sec>, /mmb cooldown <sec>, /mmb targetdelay <sec>")
    Print("  /mmb toggle <key>  - turn one check on/off (keys in /mmb list)")
    Print("  /mmb who <name>    - show what the addon remembers about a player")
    Print("  /mmb forget <name> - forget a player")
    Print("  /mmb debug         - turn MilkSuite debug logging on/off")
end

SLASH_MILKSUITE_MMB1 = "/mmb"
SLASH_MILKSUITE_MMB2 = "/milkmansbuffer"
SlashCmdList["MILKSUITE_MMB"] = function(msg)
    if not DB then return end
    local rawArg
    local cmd, arg = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
    cmd, rawArg, arg = cmd:lower(), arg, arg:lower()
    local num = tonumber(arg)

    if cmd == "" or cmd == "config" or cmd == "ui" or cmd == "options" then
        Suite:Toggle("buffer")
    elseif cmd == "help" then Help()
    elseif cmd == "debug" then
        Suite.db.debug = not Suite.db.debug
        Print("debug logging " .. onoff(Suite.db.debug) .. " (see the MilkSuite Debug tab)")
    elseif cmd == "on"  then DB.enabled = true;  Print("enabled")
    elseif cmd == "off" then DB.enabled = false; Print("disabled")
    elseif cmd == "whisper" or cmd == "party" or cmd == "say" or cmd == "screen" or cmd == "near" then
        local map = { whisper = "whisper", party = "partyChat", say = "sayChat", screen = "showOnScreen", near = "nearOnly" }
        local k = map[cmd]
        DB[k] = not DB[k]
        Print(cmd .. " " .. onoff(DB[k]))
    elseif cmd == "delay" and num then DB.delay = math.max(1, num); Print("delay: " .. DB.delay .. "s")
    elseif cmd == "cooldown" and num then DB.cooldown = math.max(5, num); Print("cooldown: " .. DB.cooldown .. "s")
    elseif cmd == "targetdelay" and num then DB.targetDelay = math.max(1, num); Print("target delay: " .. DB.targetDelay .. "s")
    elseif cmd == "list" then
        for _, f in ipairs(BUFFS) do
            Print(("  %s - %s [%s] %s"):format(f.key, f.label, f.class, onoff(not DB.disabled[f.key])))
        end
        for _, f in ipairs(TARGET_DEBUFFS) do
            Print(("  %s - %s [%s] %s"):format(f.key, f.label, table.concat(f.classes, "/"), onoff(not DB.disabled[f.key])))
        end
    elseif cmd == "toggle" and arg ~= "" then
        if FAMILY_BY_KEY[arg] then
            DB.disabled[arg] = not DB.disabled[arg] or nil
            Print(arg .. " " .. onoff(not DB.disabled[arg]))
        else
            Print("unknown key '" .. arg .. "' - see /mmb list")
        end
    elseif (cmd == "who" or cmd == "forget") and rawArg ~= "" then
        local want = rawArg:sub(1, 1):upper() .. rawArg:sub(2):lower()
        local key = PKey(want)
        local p = PDB[key]
        if not p then Print("no memory of " .. want) return end
        if cmd == "forget" then ns.ForgetPlayer(key); Print("forgot " .. want) return end
        local known = {}
        for k in pairs(p.provides) do
            local f = FAMILY_BY_KEY[k]
            known[#known + 1] = (p.variant[k] or (f and f.label) or k)
        end
        Print(("%s: level %s %s, grouped %d times. Knows: %s"):format(
            want, tostring(p.level or "?"), p.class or "?", p.timesGrouped or 0,
            #known > 0 and table.concat(known, ", ") or "nothing yet"))
    elseif cmd == "status" then
        Print(("v%s enabled:%s whisper:%s party:%s say:%s screen:%s near only:%s"):format(
            VERSION, onoff(DB.enabled), onoff(DB.whisper), onoff(DB.partyChat), onoff(DB.sayChat),
            onoff(DB.showOnScreen), onoff(DB.nearOnly)))
        Print(("delay:%ds cooldown:%ds  remembered players:%d"):format(DB.delay, DB.cooldown,
            (function() local n = 0 for _ in pairs(PDB) do n = n + 1 end return n end)()))
        Print(("Other addon users in group: %d - you are %s"):format(ns.CountUsers(),
            IsAnnouncer() and "the announcer" or "NOT the announcer"))
    elseif cmd == "test" then ns.TestCallout()
    else Help() end

    Suite:RefreshWindow()
end

------------------------------------------------------------------------
-- Events
------------------------------------------------------------------------
local frame = CreateFrame("Frame", "MilkSuite_BufferEvents")
local helloAt, nextHello = nil, 0

frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("GROUP_ROSTER_UPDATE")
frame:RegisterEvent("CHAT_MSG_ADDON")
frame:RegisterEvent("PLAYER_REGEN_ENABLED")
frame:RegisterEvent("UNIT_AURA")
frame:RegisterEvent("FRIENDLIST_UPDATE")

frame:SetScript("OnEvent", function(self, event, ...)
    if event == "UNIT_AURA" then
        local unit = ...
        local g = unit and UnitGUID(unit)
        if g then dirty[g] = true end
    elseif event == "ADDON_LOADED" then
        if ... == ADDON_NAME then InitDB() end
    elseif event == "PLAYER_LOGIN" then
        if not DB then InitDB() end
        myName = FullName("player")
        ns.myName = myName
        if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
            C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
        elseif RegisterAddonMessagePrefix then
            RegisterAddonMessagePrefix(PREFIX)
        end
        if C_FriendList and C_FriendList.ShowFriends then pcall(C_FriendList.ShowFriends)
        elseif ShowFriends then pcall(ShowFriends) end
        if ns.UI and ns.UI.Init then Suite:SafeCall("Buffer", ns.UI.Init) end
        Suite:Log("Buffer", "v" .. VERSION .. " loaded")
    elseif event == "PLAYER_ENTERING_WORLD" or event == "GROUP_ROSTER_UPDATE" then
        myName = myName or FullName("player")
        ns.myName = myName
        helloAt = GetTime() + 2
    elseif event == "FRIENDLIST_UPDATE" then
        if DB then pcall(ns.ImportFriends) end
    elseif event == "CHAT_MSG_ADDON" then
        local prefix, msg, _, sender = ...
        if prefix ~= PREFIX or not sender then return end
        local who = PKey(sender)
        if who == myName then return end
        users[who] = GetTime()
        if msg and msg:find("^HELLO") then SendAddon("HI:" .. VERSION) end
    elseif event == "PLAYER_REGEN_ENABLED" then
        wipe(targetState)
    end
end)

local acc = 0
frame:SetScript("OnUpdate", function(self, elapsed)
    if not DB or not myName then return end
    local now = GetTime()

    ProcessQueue(now)

    if (helloAt and now >= helloAt) or (now >= nextHello and IsInGroup()) then
        helloAt = nil
        nextHello = now + 60
        SendAddon("HELLO:" .. VERSION)
    end

    acc = acc + elapsed
    if acc < SCAN_INTERVAL then return end
    acc = 0
    if not DB.enabled then return end

    local ok, err = pcall(Scan)
    if not ok then Suite:Error("Buffer", "scan: " .. tostring(err)) end
end)
