-- industry_auto_extend_off: the "speed" setting (D-20261118-23) picks
-- industries_config.res data.extendTimeSpanYears; "Same as vanilla" (the
-- default) leaves the config alone, the others write 1, 2 or 0 and touch
-- nothing else
local T = ...

local f = T.feature("industry_auto_extend_off")
local speed = require "hummer_age_of_mobility::/features/industry_auto_extend_off/speed.lua"
local NAME = "::/game_mechanics/industries/industries_config.res"
-- the speed's 1-based setting indices
local VANILLA, SLOW, VERY_SLOW, STOP = 1, 2, 3, 4

-- api.res.genericRep from tests/mock_api.lua: entries { {name, data}, ... },
-- ids are positions, opts.noFind makes find miss every name
local function rep(w, entries, opts)
	return w.genericRep(entries, opts)
end

local function base()
	return { extendTimeSpanYears = 0.5, unusedTimeSpanYears = 5, closureCountdownTimeSpanYears = 2 }
end

local function run(raw)
	local opts = T.options({ f }, raw or {})
	return T.dispatch.runPostRun({ f }, opts)
end

-- the params with the speed set to index i (the switch on)
local function at(i, extra)
	local raw = { industry_auto_extend_off__speed = i }
	for k, v in pairs(extra or {}) do raw[k] = v end
	return raw
end

T.test("options: on by default, speed same as vanilla by default", function()
	local o = T.options({ f }, {}).industry_auto_extend_off
	T.eq(o.enabled, true)
	T.eq(o.speed, speed.VANILLA)
	T.eq(f.params[1].default, VANILLA)
end)

T.test("options: the four speeds, in the order of the settings screen", function()
	local want = { speed.VANILLA, 1, 2, 0 }
	T.eq(#f.params[1].values, 4)
	for i, v in ipairs(want) do
		T.eq(T.options({ f }, at(i)).industry_auto_extend_off.speed, v, "index " .. i)
	end
	-- the labels say the interval; the default is named after vanilla
	local ja = {}
	for i, v in ipairs(f.params[1].values) do ja[i] = v.ja end
	T.eq(table.concat(ja, "|"), "バニラと同じ（0.5年ごと）|ゆっくり（1年ごと）|とてもゆっくり（2年ごと）|止める")
	T.eq(f.params[1].values[1].en, "Same as vanilla (every 0.5 years)")
	-- an index out of range or a string reads as the default
	T.eq(T.options({ f }, at(9)).industry_auto_extend_off.speed, speed.VANILLA)
	T.eq(T.options({ f }, at("4")).industry_auto_extend_off.speed, 0)
end)

T.test("options: a save from before the speed setting (switch only) reads as vanilla", function()
	-- the old switch on meant "stopped"; with no speed param it is the new default
	local o = T.options({ f }, { industry_auto_extend_off = 2 }).industry_auto_extend_off
	T.eq(o.enabled, true); T.eq(o.speed, speed.VANILLA)
	T.eq(speed.years(o), nil)
	T.eq(speed.stopped(o), false)
	o = T.options({ f }, { industry_auto_extend_off = 1 }).industry_auto_extend_off
	T.eq(o.enabled, false); T.eq(speed.years(o), nil)
end)

T.test("speed.years / stopped: off, vanilla, numbers, odd values", function()
	T.eq(speed.years(nil), nil)
	T.eq(speed.years({}), nil)
	T.eq(speed.years({ enabled = false, speed = 0 }), nil, "off: nothing written")
	T.eq(speed.years({ enabled = true, speed = speed.VANILLA }), nil)
	T.eq(speed.years({ enabled = true, speed = 1 }), 1)
	T.eq(speed.years({ enabled = true, speed = 2 }), 2)
	T.eq(speed.years({ enabled = true, speed = 0 }), 0)
	T.eq(speed.years({ enabled = true, speed = -1 }), nil)
	T.eq(speed.years({ enabled = true, speed = 0 / 0 }), nil)
	T.eq(speed.years({ enabled = true, speed = "1" }), nil)
	T.eq(speed.years({ enabled = true }), nil)
	T.eq(speed.stopped({ enabled = true, speed = 0 }), true)
	T.eq(speed.stopped({ enabled = false, speed = 0 }), false)
	T.eq(speed.stopped({ enabled = true, speed = 2 }), false)
	T.eq(speed.stopped(nil), false)
end)

T.test("postRunFn: same as vanilla (default) -> the config is not even read", function()
	local w = T.mock.world()
	local r = rep(w, { { NAME, base() } })
	local calls = 0
	local find, get = r.find, r.get
	r.find = function(...) calls = calls + 1; return find(...) end
	r.get = function(...) calls = calls + 1; return get(...) end
	local ran, failed = run()
	T.eq(ran, 1); T.eq(#failed, 0)
	T.eq(calls, 0)
	T.eq(r.sets, 0)
	T.eq(r.data(1).extendTimeSpanYears, 0.5)
	T.eq(w.logsWith("speed same as vanilla, industries_config.res not touched"), 1)
	-- another mod's value stays
	local w2 = T.mock.world()
	local other = base(); other.extendTimeSpanYears = 0.25
	local r2 = rep(w2, { { NAME, other } })
	run(at(VANILLA))
	T.eq(r2.sets, 0); T.eq(r2.data(1).extendTimeSpanYears, 0.25)
end)

T.test("postRunFn: slow 1, very slow 2, stop exactly 0, other fields kept", function()
	for _, c in ipairs({ { SLOW, 1 }, { VERY_SLOW, 2 }, { STOP, 0 } }) do
		local w = T.mock.world()
		local r = rep(w, { { NAME, base() } })
		local ran, failed = run(at(c[1]))
		T.eq(ran, 1); T.eq(#failed, 0)
		local d = r.data(1)
		T.eq(d.extendTimeSpanYears, c[2])
		T.eq(d.unusedTimeSpanYears, 5)
		T.eq(d.closureCountdownTimeSpanYears, 2)
		T.eq(r.sets, 1)
		T.eq(w.logsWith("extendTimeSpanYears 0.5 -> " .. tostring(c[2])), 1)
	end
end)

T.test("postRunFn: other generic resources are not changed", function()
	local w = T.mock.world()
	local other = { extendTimeSpanYears = 0.5, x = 1 }
	local r = rep(w, {
		{ "::/game_mechanics/company/company_growth_config.res", other },
		{ NAME, base() },
		{ "::/game_mechanics/towns/town_ratings_sensitivity.res", { a = 2 } },
	})
	run(at(STOP))
	T.eq(r.data(1).extendTimeSpanYears, 0.5)
	T.eq(r.data(1).x, 1)
	T.eq(r.data(3).a, 2)
	T.eq(r.data(2).extendTimeSpanYears, 0)
	T.eq(r.sets, 1)
end)

T.test("postRunFn: name matched by substring when the exact name is not found", function()
	local w = T.mock.world()
	local r = rep(w, {
		{ "::/game_mechanics/company/company_growth_config.res", { y = 1 } },
		{ "some_mod::/game_mechanics/industries/industries_config.res", base() },
	}, { noFind = true })
	run(at(SLOW))
	T.eq(r.data(2).extendTimeSpanYears, 1)
	T.eq(r.data(2).unusedTimeSpanYears, 5)
	T.eq(r.data(1).y, 1)
end)

T.test("postRunFn: data nil -> left as is with a warning, no error", function()
	local w = T.mock.world()
	local r = rep(w, { { NAME, nil } })
	local ran, failed = run(at(STOP))
	T.eq(ran, 1); T.eq(#failed, 0)
	T.eq(r.sets, 0)
	T.eq(w.logsWith("has no data"), 1)
end)

T.test("postRunFn: empty data -> only extendTimeSpanYears added", function()
	local w = T.mock.world()
	local r = rep(w, { { NAME, {} } })
	run(at(VERY_SLOW))
	T.eq(r.data(1).extendTimeSpanYears, 2)
	local n = 0
	for _ in pairs(r.data(1)) do n = n + 1 end
	T.eq(n, 1)
	T.eq(w.logsWith("extendTimeSpanYears nil -> 2"), 1)
end)

T.test("postRunFn: config missing, genericRep missing, find raising -> warning, nothing set", function()
	local w = T.mock.world()
	local r = rep(w, { { "::/other.res", { a = 1 } } })
	local _, failed = run(at(STOP))
	T.eq(#failed, 0)
	T.eq(r.sets, 0)
	T.eq(w.logsWith("not found, automatic extension left as is"), 1)
	local w2 = T.mock.world()
	local _, failed2 = run(at(STOP))
	T.eq(#failed2, 0)
	T.eq(w2.logsWith("genericRep missing, automatic extension left as is"), 1)
	-- find raising falls back to the scan
	local w3 = T.mock.world()
	local r3 = rep(w3, { { NAME, base() } })
	r3.find = function() error("bad name") end
	run(at(STOP))
	T.eq(r3.data(1).extendTimeSpanYears, 0)
end)

T.test("switched off: config not changed, postRunFn not run, whatever the speed", function()
	for _, i in ipairs({ VANILLA, SLOW, STOP }) do
		local w = T.mock.world()
		local r = rep(w, { { NAME, base() } })
		local ran = run(at(i, { industry_auto_extend_off = 1 }))
		T.eq(ran, 0)
		T.eq(r.data(1).extendTimeSpanYears, 0.5)
		T.eq(r.sets, 0)
	end
end)

T.test("settings screen: the switch and the speed's combo box in mod.json and strings.json", function()
	local G = dofile(T.root .. "/tools/generate.lua")
	local mj = G.modJson({ f }, "0.9.0")
	T.truthy(mj:find('"key": "industry_auto_extend_off__speed"', 1, true))
	T.truthy(mj:find('"uiType": "ComboBox"', 1, true))
	T.truthy(mj:find('"hummer_age_of_mobility_industry_auto_extend_off__speed_v4"%]'))
	T.truthy(mj:find('"defaultIndex": 0', 1, true), "the speed's default: same as vanilla")
	local sj = G.stringsJson({ f })
	T.truthy(sj:find('"hummer_age_of_mobility_industry_auto_extend_off_name": "産業の自動拡張の速さ"', 1, true))
	T.truthy(sj:find('"hummer_age_of_mobility_industry_auto_extend_off__speed_v1": "バニラと同じ（0.5年ごと）"', 1, true))
	T.truthy(sj:find('"hummer_age_of_mobility_industry_auto_extend_off__speed_v4": "止める"', 1, true))
	T.truthy(sj:find('"hummer_age_of_mobility_industry_auto_extend_off__speed_v2": "Slow (every year)"', 1, true))
	-- the old wording is gone (the extension is vanilla's by default)
	for _, t in ipairs({ f.name.ja, f.description.ja, f.params[1].tooltip.ja }) do
		T.eq(t:find("を止める", 1, true), nil, t)
		T.eq(t:find("バニラのまま", 1, true), nil, t)
	end
	T.truthy(f.description.ja:find("初期設定はバニラと同じ", 1, true))
end)
