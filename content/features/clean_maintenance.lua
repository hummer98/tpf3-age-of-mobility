-- Clean maintenance buildings (decision 2026-11-16): maintenance buildings
-- are not meant to stand by town roads, so the vanilla road / rail / water
-- maintenance building gets a clean type, with less pollution and noise
-- for a higher upkeep. No cargo input, no change to how pollution is
-- computed. From 1970 (D-20261119-10), as its own build menu item with a
-- green leaf badge, like clean_depot's depots. For road and rail it is the
-- woodland type (D-20261227-06): the building in the middle of a 75 m
-- square of trees, of the map's climate. The settings are that type's; the
-- ship building keeps fixed factors (logic.CLEAN_FACTORS). Clean buildings
-- of an older save stay clean.
-- How and why it works: clean_maintenance/logic.lua.
local logic = require "hummer_age_of_mobility::/features/clean_maintenance/logic.lua"
local woodland = require "hummer_age_of_mobility::/features/clean_maintenance/woodland_con.lua"
local layout = require "hummer_age_of_mobility::/features/clean_maintenance/woodland_layout.lua"
local text = require "hummer_age_of_mobility::/core/text.lua"
local number = require "hummer_age_of_mobility::/core/number.lua"

local F = {}

F.id = "clean_maintenance"
F.name = { ja = "低公害型のメンテナンス設備", en = "Clean maintenance buildings" }
F.description = {
	ja = "道路・鉄道・船のメンテナンス設備に、公害と騒音が少なく維持費が高い低公害型を追加する。1970年から建てられ、建設メニューで標準型の隣に並び、アイコンに緑の葉のバッジが付く。道路と鉄道の低公害型は、75m四方の敷地の中央に建物があり、その周りを森が囲む。木は周りの公害も少し減らす。船の低公害型の見た目は標準型と同じ。どれも働きは標準型と同じで、建てた後に型は変えられない。",
	en = "Adds a clean type of the road, rail and water maintenance buildings, with less pollution and noise and a higher upkeep. It can be built from 1970; in the build menu it sits next to the standard one, its icon marked with a green leaf. The clean road and rail buildings stand in the middle of a 75 m by 75 m site, surrounded by trees, which also reduce nearby pollution a little. The clean ship maintenance building looks like the standard one. They all work like the standard buildings, and the type cannot be changed once built.",
}
F.defaultEnabled = true

F.params = {
	{
		key = "emissions",
		name = { ja = "低公害型の公害・騒音", en = "Clean type: pollution and noise" },
		tooltip = {
			ja = "道路と鉄道の低公害型の公害と騒音に掛ける倍率（標準型＝バニラに対して）。船の低公害型は×0.3で変わらない。",
			en = "Multiplier on the pollution and noise of the clean road and rail buildings (against the standard type, which is vanilla). The clean ship building stays at x0.3.",
		},
		values = {
			{ value = 0.5, ja = "×0.5", en = "x0.5" },
			{ value = 0.3, ja = "×0.3", en = "x0.3" },
			{ value = 0.2, ja = "×0.2", en = "x0.2" },
			{ value = 0.1, ja = "×0.1", en = "x0.1" },
		},
		default = 3,
	},
	{
		key = "maintenance",
		name = { ja = "低公害型の維持費", en = "Clean type: upkeep" },
		tooltip = {
			ja = "道路と鉄道の低公害型の維持費に掛ける倍率（標準型＝バニラに対して）。船の低公害型は×3で変わらない。建設費は変わらない。",
			en = "Multiplier on the upkeep of the clean road and rail buildings (against the standard type, which is vanilla). The clean ship building stays at x3. The build cost stays the same.",
		},
		values = {
			{ value = 2, ja = "×2", en = "x2" },
			{ value = 3, ja = "×3", en = "x3" },
			{ value = 5, ja = "×5", en = "x5" },
		},
		default = 1,
	},
}

-- the build menu's texts ({1}: the vanilla name / description; {2}, {3}:
-- the type's factors). template_name: every clean type's;
-- template_description: the one without a wood (ship); "woodland" is a
-- name of the code only, the player reads "clean type" (D-20261227-06)
F.strings = {
	woodland_description = {
		ja = "{1}\n\n低公害型：公害と騒音が標準型の{2}倍、維持費が{3}倍。周りの森が、近くの公害も少し減らす。",
		en = "{1}\n\nClean type: {2} times the standard type's pollution and noise for {3} times its upkeep. The trees around it cut nearby pollution a little.",
	},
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

-- which: "template" or "woodland" (the F.strings of the description)
local function texts(which, factors, lang)
	local function get(key) return text.get(F.id, key, F.strings[key], lang) end
	local e, m = factors.emissions, factors.maintenance
	return {
		name = function(std) return fill(get("template_name"), std, e, m, lang) end,
		description = function(std) return fill(get(which .. "_description"), std, e, m, lang) end,
		paramName = get("param_name"),
		value = get("param_value"),
		tooltip = fill(get("param_tooltip"), nil, e, m, lang),
	}
end

-- one line per .con and install (a few Lua states load the .con files)
local logged = setmetatable({}, { __mode = "k" })

local function firstTime(ctx, key)
	logged[ctx] = logged[ctx] or {}
	if logged[ctx][key] then return false end
	logged[ctx][key] = true
	return true
end

local function loadWoodland(fileName, data, ctx, kind)
	if type(data) ~= "table" then return data end
	local factors = { emissions = ctx.options.emissions, maintenance = ctx.options.maintenance }
	local standard = woodland.templates(kind, type(data.description) == "table" and data.description or {})
	-- the config dict of this load, as era_and_region's region is read
	local ref = type(ctx.configDict) == "table" and ctx.configDict.climate or nil
	local climate, known = layout.climateOf(ref)
	if not known and firstTime(ctx, "climate") then
		ctx.log.warn("woodland maintenance buildings: no trees for the climate " .. tostring(ref) .. ", temperate ones used")
	end
	local done, detail = logic.patchWoodland(fileName, data, factors, texts("woodland", factors, text.language()), standard, climate)
	if not firstTime(ctx, "woodland " .. kind) then return data end
	if not done then
		ctx.log.warn("maintenance building left as it is (" .. tostring(detail) .. "): " .. tostring(fileName))
	else
		ctx.log.info(kind .. " woodland maintenance building: " .. detail .. " template(s) from " .. logic.YEAR_FROM ..
			" (pollution/noise x" .. factor(factors.emissions) .. ", upkeep x" .. factor(factors.maintenance) ..
			"), " .. climate .. " trees (config dict: " .. tostring(ref) .. ")")
	end
	return data
end

F.modifiers = {
	loadConstruction = function(fileName, data, ctx)
		local own = logic.woodlandKindOf(fileName)
		if own then return loadWoodland(fileName, data, ctx, own) end
		if not logic.kindOf(fileName) then return data end
		local factors = logic.CLEAN_FACTORS
		local kind, detail, n = logic.patchCon(fileName, data, factors, texts("template", factors, text.language()))
		if not firstTime(ctx, kind or tostring(fileName)) then return data end
		if not kind then
			ctx.log.warn("maintenance building left as it is (" .. tostring(detail) .. "): " .. tostring(fileName))
		else
			ctx.log.info(kind .. " maintenance building: " .. n .. " clean template(s) added " .. (logic.WOODLAND[kind] and "for buildings of older saves, not in the menu" or "from " .. logic.YEAR_FROM) ..
				" (pollution/noise x" .. factor(factors.emissions) .. ", upkeep x" .. factor(factors.maintenance) ..
				"), updateFn " .. tostring(detail) .. ": " .. tostring(fileName))
		end
		return data
	end,
}

return F
