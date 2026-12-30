-- The tooltips of the mod's settings: the game draws them without wrapping,
-- and a line wider than the screen loses its beginning off the left edge
-- (in-game check 2026-12-29), so every line has to be short by itself:
-- broken by hand, or by tools/tip_wrap.lua as strings.json is written.
local T = ...
local G = dofile(T.root .. "/tools/generate.lua")
local l10n = require "hummer_age_of_mobility::/core/l10n.lua"
local width = require "hummer_age_of_mobility::/features/aom_window/text_width.lua"

-- the tooltip's font at the text size "large", and the widest line allowed
-- there: 45 Japanese characters, 44% of a 1920 px screen (D-20261229-01)
local SIZE, WIDEST = 18.7, 842

local list = T.registry.loadIndex().list

local function linesOf(s)
	local out = {}
	for l in (s .. "\n"):gmatch("(.-)\n") do out[#out + 1] = l end
	return out
end

local wrap = dofile(T.root .. "/tools/tip_wrap.lua").wrap

-- strings.json as written, { lang = { key = text } }: what the game reads,
-- the English in place of a missing or stale translation
local function written()
	local out = {}
	for lang, body in G.stringsJson(list):gmatch('\n\t"([%a_]+)": {\n(.-)\n\t}') do
		local t = {}
		for k, v in body:gmatch('\t\t"([^"]+)": "(.-)",?\n') do t[k] = v end
		-- (the last row has no line break after it in body)
		local k, v = body:match('\t\t"([^"\n]+)": "([^\n]*)"$')
		if k then t[k] = v end
		out[lang] = t
	end
	return out
end

local function unescape(s)
	return (s:gsub("\\(.)", function(c) return c == "n" and "\n" or c == "t" and "\t" or c end))
end

T.test("settings tooltips: no line wider than the screen has room for, in every language", function()
	local sj, seen = written(), 0
	for _, p in ipairs(G.params(list, true)) do
		if p.tooltip then
			for _, lang in ipairs(l10n.LANGS) do
				local s = sj[lang] and sj[lang][G.STRING_PREFIX .. p.key .. "_tip"]
				T.truthy(s, lang .. ": " .. p.key)
				seen = seen + 1
				for _, l in ipairs(linesOf(unescape(s))) do
					local w = width.px(l, lang, SIZE)
					T.truthy(w <= WIDEST, string.format("%s %s: %.0f px: %s", p.key, lang, w, l))
				end
			end
		end
	end
	T.truthy(seen > 500, "the tooltips were read: " .. seen)
end)

T.test("settings tooltips: the line breaks reach strings.json as \\n; in every language no empty line, no space at a line's edge", function()
	local sj, broken = written(), 0
	for _, p in ipairs(G.params(list, true)) do
		if p.tooltip then
			for _, lang in ipairs(l10n.LANGS) do
				local s = unescape(sj[lang][G.STRING_PREFIX .. p.key .. "_tip"])
				if l10n.SOURCE[lang] then T.eq(s, wrap(p.tooltip[lang], lang), p.key .. " " .. lang) end
				if s:find("\n", 1, true) then broken = broken + 1 end
				for _, l in ipairs(linesOf(s)) do
					-- the no-break and the ideographic space count too
					local seen = l:gsub("\194\160", " "):gsub("\226\128\175", " "):gsub("\227\128\128", " ")
					T.truthy(l ~= "" and seen == seen:match("^%s*(.-)%s*$"), p.key .. " " .. lang .. ": [" .. l .. "]")
				end
			end
		end
	end
	T.truthy(broken >= 900, "tooltips in lines: " .. broken)
end)

-- the quotation marks each language's tooltips put around a name
local QUOTES = {
	en = { '"', '"' }, ko = { '"', '"' }, pt_BR = { '"', '"' }, ja = { "「", "」" }, zh_TW = { "「", "」" }, zh_CN = { "“", "”" },
	de = { "„", "“" }, pl = { "„", "”" }, nl = { "‘", "’" }, es = { "«", "»" }, it = { "«", "»" }, ru = { "«", "»" }, fr = { "« ", " »" },
}
-- the settings a tooltip names: { tooltip's key = the setting's key }
local NAMES = {
	express_fare = "express_fare__modes", vehicle_lifespans = "vehicle_lifespans__rail_years", industry_upgrades = "emission_factors",
	prospecting_off = "industry_closure", rank_fare_off = "price_index",
}
-- Polish and Russian decline a name inside a sentence, so these are not the
-- setting's name letter for letter: { name as it is, as the sentence has
-- it }. With the name beside it, a renamed setting still fails here
local DECLINED = {
	pl = {
		industry_upgrades = { "Współczynniki zanieczyszczeń", "Współczynników zanieczyszczeń" },
		prospecting_off = { "Zamykanie i sprowadzanie zakładów", "Zamykaniu i sprowadzaniu zakładów" },
		rank_fare_off = { "Indeksy cen i płac", "Indeksów cen i płac" },
	},
	ru = { prospecting_off = { "Закрытие и привлечение предприятий", "Закрытии и привлечении предприятий" } },
}

-- The tooltips send the player to a tab of the AoM window and to other
-- settings by name: a renamed one would leave the player looking for it
T.test("settings tooltips: the AoM window's tabs and the settings they name exist, in every language", function()
	local tabs = require "hummer_age_of_mobility::/features/aom_window/tabs.lua"
	local sj = written()
	local function text(lang, key) return (unescape(sj[lang][G.STRING_PREFIX .. key]):gsub("\194\160", " "):gsub("\226\128\175", " ")) end
	local function names(key, lang, name)
		local q = QUOTES[lang]
		T.truthy(text(lang, key .. "_tip"):find(q[1] .. name .. q[2], 1, true), key .. " " .. lang .. ": " .. name)
	end
	local tabOf, settingOf = {}, {}
	for _, t in ipairs(tabs.TABS) do tabOf[t.title.en] = "aom_window__s__tab_" .. t.key end
	for _, p in ipairs(G.params(list, true)) do settingOf[p.name.en] = p.key end
	local seen = 0
	for _, p in ipairs(G.params(list, true)) do
		if p.tooltip then
			-- which ones it names: read from the English
			local title = p.tooltip.en:match('the "([^"\n]+)" tab of the AoM window')
			if title then
				seen = seen + 1
				T.truthy(tabOf[title], p.key .. ": tab " .. title)
				for _, lang in ipairs(l10n.LANGS) do names(p.key, lang, text(lang, tabOf[title])) end
			end
			local setting = p.tooltip.en:match('the "([^"\n]+)" setting')
			if setting then T.eq(NAMES[p.key], settingOf[setting], p.key .. ": setting " .. setting) end
		end
	end
	T.truthy(seen >= 14, "tabs named: " .. seen)
	for key, setting in pairs(NAMES) do
		for _, lang in ipairs(l10n.LANGS) do
			-- the note in brackets is left out: "Pollution factors (no
			-- greenify effect)" is "Pollution factors" wherever a text names it
			local name = text(lang, setting .. "_name"):gsub("（.*$", ""):gsub("%s*%(.*$", "")
			local d = DECLINED[lang] and DECLINED[lang][key]
			if d then
				T.eq(name, d[1], key .. " " .. lang .. ": the name declined in the tooltip")
				name = d[2]
			end
			names(key, lang, name)
		end
	end
end)

-- The other languages' numbers are held to the English's by
-- tools/locale.lua (sameNumbers)
T.test("settings tooltips: the numbers they give are the code's", function()
	local function has(id, ja, en)
		local d = T.feature(id).description
		T.truthy(d.ja:find(ja, 1, true), id .. ": " .. ja)
		T.truthy(d.en:find(en, 1, true), id .. ": " .. en)
	end
	-- pollution sensitivity: its share of the modern level in 1900, the
	-- decade each region reaches that level
	local exposure = require "hummer_age_of_mobility::/features/exposure_pollution_rating/exposure.lua"
	local at1900, modern = nil, {}
	for r, steps in pairs(exposure.REGION_ERA_FACTOR) do
		local share = string.format("%g", 100 * exposure.factorOf(r, 1900))
		T.eq(at1900 or share, share, r .. ": one share for every region")
		at1900 = share
		for _, e in ipairs(steps) do if e.value == 1 then modern[r] = math.min(modern[r] or e.from, e.from) end end
	end
	T.eq(modern.north_america, modern.japan, "told as one")
	has("exposure_pollution_rating", "1900年は現代の水準の" .. at1900 .. "%で", "It is " .. at1900 .. "% of the modern level in 1900")
	has("exposure_pollution_rating", "北米と日本が" .. modern.japan .. "年代、欧州が" .. modern.europe .. "年代です",
		"North America and Japan reach the modern level in the " .. modern.japan .. "s, Europe in the " .. modern.europe .. "s.")
	local express = require "hummer_age_of_mobility::/features/express_fare/model.lua"
	has("express_fare", express.SUPER_YEAR .. "年からは、" .. express.SUPER_KMH .. " km/h 以上",
		"From " .. express.SUPER_YEAR .. ", railway lines at " .. express.SUPER_KMH .. " km/h or more")
	-- an item's experience is x2 a tier (base); vegetables are tier 0
	local berries = require "hummer_age_of_mobility::/features/strawberries/defs.lua"
	T.eq(2 ^ berries.TIER, 8, "\"eight times\" in the English")
	has("strawberries", berries.START_YEAR .. "年から", "From " .. berries.START_YEAR .. ",")
	has("strawberries", "野菜の" .. string.format("%d", 2 ^ berries.TIER) .. "倍", "eight times the experience of vegetables")
	for _, id in ipairs({ "clean_depot", "clean_maintenance" }) do
		local from = require("hummer_age_of_mobility::/features/" .. id .. "/logic.lua").YEAR_FROM
		has(id, from .. "年から建てられます", "Available from " .. from .. ".")
	end
end)

-- the locale check wants as many lines as the English; a settings tooltip
-- is broken only to fit the screen, so its lines are each language's own
T.test("settings tooltips: a translation may have more or fewer lines than the English; other texts may not", function()
	local L = dofile(T.root .. "/tools/locale.lua")
	local tip, text = G.STRING_PREFIX .. "era_bgm_tip", T.registry.stringKey("era_bgm", "x_tip")
	local en = "Adds a button.\nIt opens the window."
	local byKey, order = {}, { tip, text }
	for _, k in ipairs(order) do byKey[k] = { en = en, ja = en, kind = "strings" } end
	local function check(s)
		local e = { text = s, src = l10n.hash(en) }
		return L.check(byKey, order, "de", { [tip] = e, [text] = e }, { same = {} }).errors
	end
	T.eq(#check("Fügt einen Knopf hinzu.\nEr öffnet das Fenster."), 0)
	local errors = check("Fügt einen\nKnopf hinzu.\nEr öffnet das Fenster.")
	T.eq(#errors, 1, table.concat(errors, " | "))
	T.truthy(errors[1]:find(text, 1, true) and errors[1]:find("lines differ", 1, true), errors[1])
	-- a line left in English is still found where the lines have moved
	errors = check("Fügt einen\nKnopf hinzu.\nIt opens the window.")
	local left = 0
	for _, e in ipairs(errors) do if e:find("still the English", 1, true) then left = left + 1 end end
	T.eq(left, 2, table.concat(errors, " | "))
end)
