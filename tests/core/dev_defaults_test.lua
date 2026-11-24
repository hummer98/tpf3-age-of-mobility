-- The development settings ship in the public version but are off by
-- default (D-20261123-23: 「開発用の試験機能はオフであればいいです。剥がす
-- のは大変なので」). One table of every development setting and its
-- off/normal value, checked three ways: the generated params (what
-- mod.json is written from), mod.json itself, and the options a new game
-- reads with no mod params. A param whose key, name or tooltip says
-- development/test and is not in the table fails, so a new development
-- setting cannot ship on by default unnoticed: add it here with its off value.
local T = ...
local G = dofile(T.root .. "/tools/generate.lua")

-- key in mod.json -> the feature, its param (nil: the feature's switch) and
-- the value that means off/normal
local DEV = {
	dev_tests = { feature = "dev_tests", off = false },
	perf_meter = { feature = "perf_meter", off = false },
	perf_meter__detail = { feature = "perf_meter", param = "detail", off = false },
	emission_factors__test_factor = { feature = "emission_factors", param = "test_factor", off = 1 },
	strawberries__dev_card = { feature = "strawberries", param = "dev_card", off = false },
	-- "tag" is the normal weights; the others are for measuring
	industry_spawn_weights__weights = { feature = "industry_spawn_weights", param = "weights", off = "tag" },
	-- "sample" is the normal method; "full" is for comparing the cost
	passenger_speed_xp__method = { feature = "passenger_speed_xp", param = "method", off = "sample" },
}
-- the test industry's number, one combo per digit: 0 is no target
for d = 0, require("hummer_age_of_mobility::/features/emission_factors/test_setting.lua").DIGITS - 1 do
	DEV["emission_factors__test_d" .. d] = { feature = "emission_factors", param = "test_d" .. d, off = 0 }
end

-- marks of a development setting. Not "measur"/"計測": ordinary tooltips
-- say how a feature measures (passenger_speed_xp, express_fare)
local PATTERNS = {
	"[Dd]evelop", "%f[%w][Dd]ev%f[%A]", "%f[%w]dev_", "_dev%f[%A]", "%f[%a][Tt]est", "[Dd]ebug", "[Ee]xperiment",
	"%f[%w]perf_", "開発", "試験", "デバッグ", "実験",
}

local function texts(t)
	local s = ""
	if type(t) == "table" then for _, v in pairs(t) do s = s .. " " .. tostring(v) end end
	return s
end

-- does the key, the name or the tooltip (in any language) say development/test?
local function looksDev(p)
	local s = p.key .. " " .. texts(p.name) .. " " .. texts(p.tooltip)
	for _, pat in ipairs(PATTERNS) do if s:find(pat) then return pat end end
	return nil
end

local function features()
	local r = T.registry.loadIndex()
	T.eq(#r.errors, 0, table.concat(r.errors, "; "))
	return r.list
end

T.test("dev defaults: every development setting's generated default is the off/normal value", function()
	local byKey = {}
	for _, p in ipairs(G.params(features())) do byKey[p.key] = p end
	for key, d in pairs(DEV) do
		local p = byKey[key]
		T.truthy(p, key .. ": listed but not a param any more (drop it from DEV)")
		if p then
			if p.switch then
				T.eq(p.defaultIndex == 1, d.off, key .. ": the switch's default")
			else
				local v = p.values[p.defaultIndex + 1]
				T.truthy(v, key .. ": default index out of range")
				T.eq(v and v.value, d.off, key .. ": default")
			end
		end
	end
end)

-- params_test checks mod.json against the generator as a whole; this names
-- the development setting when mod.json was edited by hand
T.test("dev defaults: mod.json chooses the same defaultIndex", function()
	local mj = assert(io.open(T.root .. "/mod.json")):read("*a")
	for _, p in ipairs(G.params(features())) do
		if DEV[p.key] then
			local block = mj:match('{\n\t\t\t"key": "' .. p.key:gsub("%p", "%%%0") .. '",.-\n\t\t}')
			T.truthy(block, p.key .. " in mod.json")
			T.truthy(block and block:find('"defaultIndex": ' .. p.defaultIndex .. "\n", 1, true), p.key .. ": " .. tostring(block))
		end
	end
end)

T.test("dev defaults: a new game with no mod params reads every development setting as off/normal", function()
	local o = T.options(features(), {})
	for key, d in pairs(DEV) do
		local fo = o[d.feature]
		T.truthy(fo, key .. ": feature " .. d.feature)
		if fo then
			if d.param then T.eq(fo[d.param], d.off, key) else T.eq(fo.enabled, d.off, key) end
		end
	end
end)

T.test("dev defaults: every param that says development/test is in the table", function()
	for _, p in ipairs(G.params(features())) do
		local pat = looksDev(p)
		T.truthy(not pat or DEV[p.key], p.key .. " looks like a development setting (" .. tostring(pat)
			.. "): add it to DEV in tests/core/dev_defaults_test.lua with its off value")
	end
end)

T.test("dev defaults: the scan catches the usual marks and passes the ordinary settings", function()
	local function param(key, en, ja, tip) return { key = key, name = { en = en, ja = ja }, tooltip = tip and { en = tip, ja = tip } } end
	T.truthy(looksDev(param("x__a", "(dev) Test: a", "a")))
	T.truthy(looksDev(param("x__b", "B", "開発用：b")))
	T.truthy(looksDev(param("x__c", "C", "c", "Development only. ...")))
	T.truthy(looksDev(param("x__dev_c", "C", "c")))
	T.truthy(looksDev(param("x__c", "C", "c", "試験用")))
	T.truthy(looksDev(param("x__log", "Experimental log", "実験のログ")))
	T.eq(looksDev(param("express_fare__coef", "Threshold factor", "基準の係数", "the fastest train")), nil)
	T.eq(looksDev(param("era_and_region__region", "Region", "地域", "Devon and Cornwall")), nil)
	T.eq(looksDev(param("x__q", "Quality", "品質", "a perfect fit")), nil)
end)
