-- Clean maintenance buildings (decision 2026-11-16): maintenance buildings
-- are not meant to stand by town roads, so instead of anything elaborate
-- the vanilla road / rail / water maintenance building gets a clean type,
-- with less pollution and noise for a higher upkeep. A town-centre site
-- simply costs more to run. No cargo input, no change to how pollution is
-- computed. From 1970 (D-20261119-10), as its own build menu item with a
-- green leaf badge, like clean_depot's depots; buildings an older save
-- built as the clean option stay clean.
-- How and why it works: clean_maintenance/logic.lua.
local logic = require "hummer_age_of_mobility::/features/clean_maintenance/logic.lua"
local text = require "hummer_age_of_mobility::/core/text.lua"
local number = require "hummer_age_of_mobility::/core/number.lua"

local F = {}

F.id = "clean_maintenance"
F.name = { ja = "低公害型のメンテナンス設備", en = "Clean maintenance buildings" }
F.description = {
	ja = "道路・鉄道・船のメンテナンス設備に、低公害型を追加する。1970年から建てられ、建設メニューで標準型の隣に並び、アイコンに緑の葉のバッジが付く。見た目と働きは標準型と同じで、公害と騒音が少なく、維持費が高い。標準型と、すでに建っている設備はそのまま。建てた後に型は変えられない。",
	en = "Adds a clean type of the road, rail and water maintenance buildings. It can be built from 1970; in the build menu it sits next to the standard one, its icon marked with a green leaf. It looks and works like the standard building but makes less pollution and noise and costs more upkeep. The standard type, and buildings already built, stay as they are. The type cannot be changed once built.",
}
F.defaultEnabled = true

F.params = {
	{
		key = "emissions",
		name = { ja = "低公害型の公害・騒音", en = "Clean type: pollution and noise" },
		tooltip = {
			ja = "低公害型の公害と騒音に掛ける倍率（標準型＝バニラに対して）。",
			en = "Multiplier on the clean type's pollution and noise (against the standard type, which is vanilla).",
		},
		values = {
			{ value = 0.5, ja = "×0.5", en = "x0.5" },
			{ value = 0.3, ja = "×0.3", en = "x0.3" },
			{ value = 0.2, ja = "×0.2", en = "x0.2" },
			{ value = 0.1, ja = "×0.1", en = "x0.1" },
		},
		default = 2,
	},
	{
		key = "maintenance",
		name = { ja = "低公害型の維持費", en = "Clean type: upkeep" },
		tooltip = {
			ja = "低公害型の維持費に掛ける倍率（標準型＝バニラに対して）。建設費は変わらない。",
			en = "Multiplier on the clean type's upkeep (against the standard type, which is vanilla). The build cost stays the same.",
		},
		values = {
			{ value = 2, ja = "×2", en = "x2" },
			{ value = 3, ja = "×3", en = "x3" },
			{ value = 5, ja = "×5", en = "x5" },
		},
		default = 2,
	},
}

-- the build menu's texts ({1}: the vanilla name / description; {2}, {3}:
-- the factors as set)
F.strings = {
	template_name = { ja = "{1}（低公害型）", en = "{1} (clean)" },
	template_description = {
		ja = "{1}\n\n低公害型：公害と騒音が標準型の{2}倍、維持費が{3}倍。見た目と働きは標準型と同じ。",
		en = "{1}\n\nClean type: {2} times the standard type's pollution and noise for {3} times its upkeep. It looks and works like the standard one.",
	},
	param_name = { ja = "型", en = "Type" },
	param_value = { ja = "低公害（維持費が高い）", en = "Clean (higher upkeep)" },
	param_tooltip = {
		ja = "公害と騒音が標準型の{2}倍、維持費が{3}倍。建てた後には変えられない。",
		en = "{2} times the standard type's pollution and noise for {3} times its upkeep. Cannot be changed once built.",
	},
}

-- 0.3, not 0.29999999999999999 (lang nil: the logs')
local function factor(v, lang) return number.short(v, 2, lang) end

-- {1} first would put a % or a {2} out of a vanilla text into play; the
-- factors go in first, the vanilla text last and as a function result
local function fill(s, first, e, m, lang)
	s = s:gsub("{2}", factor(e, lang)):gsub("{3}", factor(m, lang))
	return (s:gsub("{1}", function() return tostring(first or "") end))
end

local function texts(options, lang)
	local function get(key) return text.get(F.id, key, F.strings[key], lang) end
	local e, m = options.emissions, options.maintenance
	return {
		name = function(std) return fill(get("template_name"), std, e, m, lang) end,
		description = function(std) return fill(get("template_description"), std, e, m, lang) end,
		paramName = get("param_name"),
		value = get("param_value"),
		tooltip = fill(get("param_tooltip"), nil, e, m, lang),
	}
end

-- one line per .con and install (a few Lua states load the .con files)
local logged = setmetatable({}, { __mode = "k" })

F.modifiers = {
	loadConstruction = function(fileName, data, ctx)
		if not logic.kindOf(fileName) then return data end
		local factors = { emissions = ctx.options.emissions, maintenance = ctx.options.maintenance }
		local kind, detail, n = logic.patchCon(fileName, data, factors, texts(ctx.options, text.language()))
		logged[ctx] = logged[ctx] or {}
		local key = kind or tostring(fileName)
		if logged[ctx][key] then return data end
		logged[ctx][key] = true
		if not kind then
			ctx.log.warn("maintenance building left as it is (" .. tostring(detail) .. "): " .. tostring(fileName))
		else
			ctx.log.info(kind .. " maintenance building: " .. n .. " clean template(s) added from " .. logic.YEAR_FROM ..
				" (pollution/noise x" .. factor(factors.emissions) .. ", upkeep x" .. factor(factors.maintenance) ..
				"), updateFn " .. tostring(detail) .. ": " .. tostring(fileName))
		end
		return data
	end,
}

return F
