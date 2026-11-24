-- Towns keep gaining demanded cargo types past Lv11: base stops adding
-- demand stages at Lv11, so late in a game there is nothing new to carry
-- (overhaul idea 9). Stages are added to every economy's
-- townLevels2CargoInfos at load; base town growth then picks the cargo
-- itself on the town's next level-up (details in late_level_demands/plan.lua).
--
-- Mechanics probe D1 (2026-11-15): loadEconomy modifiers work, the stages
-- reach the economy the game uses, and towns levelling into an added stage
-- gained a demand. Towns already past a stage get it at their next level-up
-- (the base loop counts all stages up to the new level). Base only adds
-- demand to towns that have received some cargo.
local plan = require "hummer_age_of_mobility::/features/late_level_demands/plan.lua"

local F = {}

F.id = "late_level_demands"
F.name = { ja = "Lv12 以降も需要を増やす", en = "Demands past level 11" }
F.description = {
	ja = "バニラでは町の需要の種類が Lv11 で増えなくなります。Lv12 以降も一定のレベルごとに商業・工業の需要を交互に1種ずつ足します。気候の貨物の種類が尽きるか、「止めるレベル」に達したら止まります（止めても、すでに足した需要は町から消えません）。すでにそのレベルを過ぎた町は次のレベルアップで需要を得ます。",
	en = "In vanilla, towns stop gaining demand types at level 11. This adds one commercial or industrial demand (taking turns) every few levels from level 12, until the climate's cargo types run out or the \"Last level\" is reached (demands towns already have are kept). Towns already past a level get it at their next level-up.",
}
F.defaultEnabled = true

F.params = {
	{
		key = "first",
		name = { ja = "最初のレベル", en = "First level" },
		tooltip = { ja = "需要を足し始める町のレベル。", en = "Town level of the first added demand." },
		values = {
			{ value = 12, ja = "Lv12", en = "Lv12" },
			{ value = 13, ja = "Lv13", en = "Lv13" },
			{ value = 14, ja = "Lv14", en = "Lv14" },
			{ value = 16, ja = "Lv16", en = "Lv16" },
		},
		default = 1,
	},
	{
		key = "step",
		name = { ja = "間隔", en = "Interval" },
		tooltip = { ja = "何レベルごとに1種足すか。", en = "Levels between added demands." },
		values = {
			{ value = 1, ja = "1レベル", en = "1 level" },
			{ value = 2, ja = "2レベル", en = "2 levels" },
			{ value = 3, ja = "3レベル", en = "3 levels" },
			{ value = 4, ja = "4レベル", en = "4 levels" },
		},
		default = 2,
	},
	-- Lv16 is the highest "first level", so every choice is reachable. Lv24 is
	-- where the default (Lv12, every 2) runs out with the tests' synthetic
	-- 6 com / 7 ind economy; real climates' counts are to be checked in game. Only new
	-- stages are held back: demands a save's towns already have stay (base
	-- keeps them in the town; removing them would break existing supply).
	{
		key = "last",
		name = { ja = "止めるレベル", en = "Last level" },
		tooltip = {
			ja = "このレベルまで需要を足し、それより上には足しません。「尽きるまで」は気候の貨物が尽きるまで足します。最初のレベルより低いと何も足しません。すでに町が持つ需要は消えません。",
			en = "Demands are added up to this level, none above it. \"Until exhausted\" adds until the climate's cargo types run out. Below the first level nothing is added. Demands towns already have are kept.",
		},
		values = {
			{ value = 0, ja = "尽きるまで", en = "Until exhausted" },
			{ value = 16, ja = "Lv16", en = "Lv16" },
			{ value = 20, ja = "Lv20", en = "Lv20" },
			{ value = 24, ja = "Lv24", en = "Lv24" },
		},
		default = 1,
	},
}

local function describe(added)
	local parts = {}
	for _, a in ipairs(added) do
		parts[#parts + 1] = tostring(a.level) .. "=" .. (a.landUse == plan.COMMERCIAL and "COM" or "IND")
	end
	return #parts > 0 and table.concat(parts, ",") or "none"
end

F.modifiers = {
	-- no api calls in here: data carries everything needed
	loadEconomy = function(fileName, data, ctx)
		local added, left = plan.apply(data, ctx.options.first, ctx.options.step, ctx.options.last)
		if added == nil then
			ctx.log.warn("nothing added (" .. tostring(left) .. "): " .. tostring(fileName))
			return data
		end
		-- once per economy file per load (a handful of lines): shows in
		-- stdout.txt which levels each climate got
		ctx.log.info(tostring(fileName) .. ": levels " .. describe(added) ..
			" (left com " .. left[plan.COMMERCIAL] .. ", ind " .. left[plan.INDUSTRIAL] .. ")")
		return data
	end,
}

return F
