-- Sharing arcade high scores between the app and WoW's saved file.
-- lua5.1 app/test/test_score_sync.lua <repo root>
local root = arg[1] or "."
dofile(root .. "/app/ui/games/sync.lua")
local fails = 0
local function check(c, w) io.write((c and "ok:   " or "FAIL: ") .. w .. "\n") if not c then fails = fails + 1 end end

-- a saved file the way WoW writes it, with other parts' data around the arcade's
local WOWFILE = [[

MilkSuiteDB = {
	["version"] = 3,
	["note"] = "a \"quoted\" line\nand a second line with MilkSuite_ArcadeDB = { nope }",
	["scale"] = 1.15,
}
MilkSuite_GoldDB = {
	["chars"] = {
		["Milkman-Realm"] = {
			1234567, -- [1]
			0.5, -- [2]
		},
	},
}
MilkSuite_ArcadeDB = {
	["settings"] = {
		["scale"] = 1.35,
		["sound"] = true,
	},
	["scores"] = {
		["murloc"] = {
			{
				["s"] = 9000,
				["who"] = "Milkman-Realm",
				["d"] = "2026-12-20",
			}, -- [1]
			{
				["s"] = 500,
				["who"] = "Milkman-Realm",
				["d"] = "2026-12-19",
			}, -- [2]
		},
	},
}
MilkSuite_FinderDB = {
	["recent"] = {
		"Linen Cloth", -- [1]
	},
}
]]

-- reading
local env = SYNC.Read(WOWFILE)
check(env and env.MilkSuite_ArcadeDB.scores.murloc[1].s == 9000, "reads WoW's saved file")
check(SYNC.Read("x = = 1") == nil, "a broken file reads as nothing")
check(SYNC.Read("os.exit(1)") == nil, "the file can't reach anything while it is read")

-- merging
local app = { scores = { murloc = { { s = 12000, who = "Milkman-Realm", d = "2026-12-25" } }, undead = {} },
    undead = { best = 0, by = "Hunter", on = "2026-12-25" }, settings = { scale = 2 } }
local wow = SYNC.Copy(env.MilkSuite_ArcadeDB)
check(SYNC.Merge(wow, app) == true, "merging the app's scores into WoW's changes them")
check(wow.scores.murloc[1].s == 12000 and wow.scores.murloc[2].s == 9000 and wow.scores.murloc[3].s == 500, "one list, best first")
check(wow.undead and wow.undead.by == "Hunter", "the Night of the Undead unlock goes across")
check(wow.settings.scale == 1.35, "WoW's own settings are left alone")
check(SYNC.Merge(wow, app) == false, "merging again changes nothing")
local many = { scores = { murloc = {} } }
for i = 1, 9 do many.scores.murloc[i] = { s = i * 100, who = "X", d = "d" .. i } end
SYNC.Merge(wow, many)
check(#wow.scores.murloc == 5 and wow.scores.murloc[5].s == 700, "only the top 5 are kept")
local dup = { scores = { murloc = { { s = 12000, who = "Milkman-Realm", d = "2026-12-25" } } } }
local before = #wow.scores.murloc
SYNC.Merge(wow, dup)
check(#wow.scores.murloc == before and wow.scores.murloc[2].s ~= 12000, "the same score is never listed twice")

-- writing back: only the arcade's part changes
local new = assert(SYNC.Replace(WOWFILE, wow))
local back = SYNC.Read(new)
check(SYNC.Same(back.MilkSuite_ArcadeDB, wow), "the arcade's part reads back as merged")
check(SYNC.Same(back.MilkSuiteDB, env.MilkSuiteDB) and SYNC.Same(back.MilkSuite_GoldDB, env.MilkSuite_GoldDB)
    and SYNC.Same(back.MilkSuite_FinderDB, env.MilkSuite_FinderDB), "every other part's data is untouched")
check(new:find(WOWFILE:match("(MilkSuiteDB = {.-\n}\n)"), 1, true) and new:find(WOWFILE:match("(MilkSuite_FinderDB = {.-\n}\n)"), 1, true),
    "and is still written exactly as WoW wrote it")
-- arcade last in the file, and missing from it
local last = WOWFILE:gsub("\nMilkSuite_FinderDB = {.-\n}\n", "\n")
check(SYNC.Read(assert(SYNC.Replace(last, wow))).MilkSuite_ArcadeDB.scores.murloc[1].s == 12000, "works when the arcade's part is last")
local none = WOWFILE:gsub("\nMilkSuite_ArcadeDB = {.-\n}\n", "\n")
local added = assert(SYNC.Replace(none, wow))
check(SYNC.Read(added).MilkSuite_ArcadeDB ~= nil and SYNC.Same(SYNC.Read(added).MilkSuiteDB, env.MilkSuiteDB), "adds the arcade's part when WoW has none yet")
check(SYNC.Replace("x = = 1", wow) == nil, "a broken file is never written")
-- Windows line ends
local crlf = WOWFILE:gsub("\n", "\r\n")
check(SYNC.Replace(crlf, wow) ~= nil, "files with Windows line ends work")

-- the whole job: two accounts and the app
local A2 = [[
MilkSuiteDB = {
	["version"] = 3,
}
MilkSuite_ArcadeDB = {
	["scores"] = {
		["murloc"] = {
			{
				["s"] = 15000,
				["who"] = "Alt-Realm",
				["d"] = "2026-12-24",
			}, -- [1]
		},
	},
	["undead"] = {
		["best"] = 4,
		["by"] = "Mage",
		["on"] = "2026-12-01",
	},
}
]]
local appDB = { scores = { murloc = { { s = 12000, who = "Milkman-Realm", d = "2026-12-25" } } } }
local merged, writes, problems = SYNC.All(appDB, { { key = "ONE", text = WOWFILE }, { key = "TWO", text = A2 }, { key = "BAD", text = "x = = 1" } })
check(merged.scores.murloc[1].s == 15000 and merged.scores.murloc[2].s == 12000 and merged.scores.murloc[3].s == 9000, "the app gets every account's scores")
check(merged.undead and merged.undead.by == "Mage", "and the unlock from either")
check(#writes == 2 and #problems == 0, "both good files get the merged list; the broken one is skipped")
for _, w in ipairs(writes) do
    local e = SYNC.Read(w.text)
    check(e.MilkSuite_ArcadeDB.scores.murloc[1].s == 15000, w.key .. " has the combined list")
end
local _, again = SYNC.All(merged, { { key = "ONE", text = writes[1].text }, { key = "TWO", text = writes[2].text } })
check(#again == 0, "once in step, nothing needs writing")
io.write(fails == 0 and "ALL GOOD\n" or (fails .. " FAILED\n"))
os.exit(fails == 0 and 0 or 1)
