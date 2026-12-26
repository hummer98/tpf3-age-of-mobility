-- The town's experience goes by one name in the player's texts:
-- 「町の経験値」 / "town experience", as the town window counts it. The trip speed
-- and the prosperity bonuses both scale what passengers arriving by public
-- transport give, so they say so in those words; the old names (passenger
-- experience, the experience of transit arrivals, of cargo delivery) said
-- three kinds of experience where the player sees one. Vanilla's own
-- breakdown names (Passenger Experience, Cargo Experience) stay where the
-- texts tell what the town window shows. Left out: the development
-- settings (dev_tests), which name the full count of passenger arrivals.
local T = ...
local G = dofile(T.root .. "/tools/generate.lua")

local OLD = {
	"旅客の経験値", "公共交通の到着の経験値", "貨物の配達の経験値", "旅客による経験値", "貨物の経験値",
	-- 「…得る町の経験値」 reads as a town that gains, not experience gained
	"得る町の経験値",
	"passenger experience", "transit arrivals give", "cargo delivery experience", "Cargo delivery experience",
	"Passenger XP", "Experience from transit arrivals", "cargo experience",
}

local function old(text)
	for _, w in ipairs(OLD) do
		if tostring(text):find(w, 1, true) then return w end
	end
	return nil
end

local function skipped(key)
	return key:find("dev_tests", 1, true) ~= nil
end

local function rowsOf(lang)
	local out = {}
	for _, row in ipairs(G.rows(T.registry.loadIndex().list, lang)) do out[row[1]] = row[2] end
	return out
end

local function has(text, want, what)
	T.truthy(type(text) == "string" and text:find(want, 1, true), what .. ": " .. tostring(text))
end

T.test("xp naming: the settings, the AoM window and the town window section say town experience", function()
	local ja, en = rowsOf("ja"), rowsOf("en")
	local name = G.STRING_PREFIX .. "passenger_speed_xp_name"
	T.eq(ja[name], "速達性で町の経験値を増やす")
	T.eq(en[name], "Town XP by trip speed")
	local r = T.registry.loadIndex()
	local pxp
	for _, f in ipairs(r.list) do if f.id == "prosperity_xp" then pxp = f end end
	has(pxp.description.ja, "公共交通で旅客が着いたときの町の経験値を増やします", "prosperity_xp ja")
	has(pxp.description.en, "passengers arriving by public transport give more town experience", "prosperity_xp en")
	T.eq(pxp.description.ja:find("掛かりません", 1, true), nil, "no line on cargo delivery")
	T.eq(pxp.description.en:find("not scaled", 1, true), nil, "no line on cargo delivery (en)")
	local tip = G.STRING_PREFIX .. "prosperity_xp__s__card_xp_tip"
	T.eq(ja[tip], "旅客の到着による町の経験値")
	T.eq(en[tip], "Town experience from passenger arrivals")
	-- the AoM window: the speed tab's bonus row and the growth tab's
	-- prosperity row name the same experience
	local tabs = require "hummer_age_of_mobility::/features/aom_window/tabs.lua"
	local jas, ens = {}, {}
	for _, t in pairs(tabs.strings()) do
		if type(t) == "table" then jas[#jas + 1] = t.ja; ens[#ens + 1] = t.en end
	end
	local function any(list, want)
		for _, s in ipairs(list) do if type(s) == "string" and s:find(want, 1, true) then return true end end
		return false
	end
	T.truthy(any(jas, "着いた町がその旅客から得る経験値が増えます"), "speed tab ja")
	T.truthy(any(ens, "the more town experience they give the town they arrive in"), "speed tab en")
	T.truthy(any(jas, "公共交通で着いた旅客から町が得る経験値が増えます。全種類で"), "growth tab ja")
	T.truthy(any(ens, "the more town experience the town gains from passengers arriving by public transport"), "growth tab en")
	T.truthy(any(jas, "町の経験値が増えます（「期待速度と速達性」）"), "growth tab, fast trips")
	T.eq(any(ens, "Cargo delivery experience"), false, "the cargo delivery row is gone")
end)

T.test("xp naming: no old name of the experience in the player's texts (strings.json's rows, ja and en)", function()
	local seen = 0
	for _, lang in ipairs({ "ja", "en" }) do
		for key, text in pairs(rowsOf(lang)) do
			if type(text) == "string" and key ~= "mod_desc" and not skipped(key) then
				seen = seen + 1
				T.eq(old(text), nil, lang .. " " .. key .. ": " .. text)
			end
		end
	end
	T.truthy(seen > 1000, "the rows were read: " .. seen)
	local tabs = require "hummer_age_of_mobility::/features/aom_window/tabs.lua"
	for key, t in pairs(tabs.strings()) do
		if type(t) == "table" then
			T.eq(old(t.ja), nil, key .. " ja"); T.eq(old(t.en), nil, key .. " en")
		end
	end
	-- the check sees an old name where there is one, and lets vanilla's
	-- breakdown names through
	T.eq(old("旅客の経験値が増えます"), "旅客の経験値")
	T.eq(old("旅客輸送の経験値として出ません"), nil)
	T.eq(old("does not show as Passenger Experience"), nil)
	T.eq(old("does not show as Cargo Experience"), nil)
end)

local function readFile(path)
	local f = assert(io.open(T.root .. "/" .. path, "rb"))
	local s = f:read("*a")
	f:close()
	return s
end

T.test("xp naming: the mod's description, the mod.io page, the design notes and the READMEs say town experience", function()
	local list = T.registry.loadIndex().list
	for _, lang in ipairs({ "ja", "en" }) do
		local desc = G.description(list, lang)
		T.eq(old(desc), nil, "description " .. lang)
		has(desc, lang == "ja" and "町の経験値" or "town experience", "description " .. lang)
	end
	has(G.description(list, "ja"), "公共交通で旅客が着いたときの町の経験値が増えます", "description ja, prosperity")
	has(G.description(list, "en"), "passengers arriving by public transport bring more town experience", "description en, prosperity")
	for _, p in ipairs({ "docs/modio_description.md", "docs/design.md", "README.md", "README.ja.md", "_metadata/modinfo.json" }) do
		for line in readFile(p):gmatch("[^\n]+") do T.eq(old(line), nil, p .. ": " .. line) end
	end
	local page = readFile("docs/modio_description.md")
	has(page, "公共交通で旅客が着いたときの町の経験値が増えます", "mod.io ja, prosperity")
	has(page, "passengers arriving by public transport bring more town experience", "mod.io en, prosperity")
end)
