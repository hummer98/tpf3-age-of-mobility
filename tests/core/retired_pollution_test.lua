-- Decision D-20261119-02 took out the town buildings' pollution
-- (town_building_pollution, town_garbage_pollution) and the buffer green
-- (buffer_green): what an old save may still hold must load, and nothing
-- of the index may write those values again.
local T = ...

local VANILLA = dofile(T.root .. "/tests/core/vanilla_town_models.lua")
local RETIRED = { "town_building_pollution", "town_garbage_pollution", "buffer_green" }

-- a content file read the way the game reads it: data() defined as a
-- global, taken out again
local function loadData(path)
	local chunk = assert(loadfile(T.root .. "/content/features/buffer_green/" .. path, "t", _G))
	chunk()
	local fn = rawget(_G, "data")
	rawset(_G, "data", nil)
	return fn()
end

local function all()
	return T.registry.loadIndex().list
end

local function install(raw)
	local w = T.mock.world()
	local fs = all()
	T.dispatch.installModifiers(fs, T.options(fs, raw or {}), addModifier)
	return w
end

T.test("index: the retired features are gone, with their files and settings", function()
	local ids = {}
	for _, f in ipairs(all()) do ids[f.id] = true end
	for _, id in ipairs(RETIRED) do
		T.eq(ids[id], nil, id)
		T.eq(io.open(T.root .. "/content/features/" .. id .. ".lua"), nil, id .. ".lua")
		T.eq(io.open(T.root .. "/tests/features/" .. id .. "_test.lua"), nil, id .. "_test.lua")
	end
	local mod = assert(io.open(T.root .. "/mod.json", "rb")); local s = mod:read("*a"); mod:close()
	for _, id in ipairs(RETIRED) do T.eq(s:find(id, 1, true), nil, "mod.json: " .. id) end
end)

-- an old save's settings still carry the retired keys: read as unknown
T.test("old settings: the retired keys are ignored", function()
	local fs = all()
	local o = T.options(fs, { town_building_pollution = 2, town_building_pollution__strength = 4,
		town_garbage_pollution__strength = 4, buffer_green = 2, buffer_green__strength = 3, buffer_green__upkeep = 1 })
	for _, id in ipairs(RETIRED) do T.eq(o[id], nil, id) end
	T.eq(o.cleaning_plant_off.enabled, true)
end)

T.test("town buildings: no feature writes pollution into a vanilla building model", function()
	T.eq(#VANILLA, 486)
	local w = install()
	local hit = {}
	for _, p in ipairs(VANILLA) do
		local d = w.applyModifiers("loadModel", p, { metadata = {} })
		if type(d.metadata.emissions) == "table" then hit[#hit + 1] = p end
	end
	T.eq(#hit, 0, table.concat(hit, ", "))
end)

-- an old save's game state listing the retired features as on: the core
-- keeps running and no feature trips over it
T.test("old save state: the retired features in core.on are harmless", function()
	local w = T.mock.world()
	w.state.data = { core = { on = { town_building_pollution = true, town_garbage_pollution = true, buffer_green = true }, subs = {} },
		f = {}, v = {} }
	local s = T.gameScript(all(), w)
	s.update(nil, w.state, 1); s.update(nil, w.state, 1)
	-- the core's own failure lines (hooks, its bookkeeping)
	T.eq(w.logsWith(" failed ("), 0)
	T.eq(w.logsWith("core check failed"), 0)
	T.eq(w.state.data.core.on.cleaning_plant_off, true, "bookkeeping ran")
end)

T.test("buffer green: the files a built green needs stay, the .con cannot be built", function()
	local con = loadData("buffer_green.con.lua")
	T.eq(con.menuCategory, nil, "no menu")
	T.eq(con.availability.yearFrom, nil, "no year")
	T.eq(con.updateScript.fileName, "hummer_age_of_mobility::/features/buffer_green/green.script@updateFn")
	T.eq(con.params[1].key, "hummer_aom_green_size", "the size key built greens carry")
	T.eq(#con.params[1].values, 3)
	T.truthy(loadData("emitter.mdl").lods, "carrier model loads")
	-- and nothing of the index makes it buildable again
	local w = install()
	local d = w.applyModifiers("loadConstruction", "hummer_age_of_mobility::/features/buffer_green/buffer_green.con", loadData("buffer_green.con.lua"))
	T.eq(d.menuCategory, nil)
	T.eq(d.updateScript.params.hummer_aom_buffer_green, nil)
	local m = w.applyModifiers("loadModel", "hummer_age_of_mobility::/features/buffer_green/emitter.mdl", loadData("emitter.mdl"))
	T.eq(m.metadata.emissions, nil, "the carrier carries nothing")
end)

T.test("buffer green: a green the engine builds again lowers nothing and costs no upkeep", function()
	local script = loadData("green.script.lua")
	local con = loadData("buffer_green.con.lua")
	for size = 1, 3 do
		local r = script.updateFn(con.updateScript.params, { hummer_aom_green_size = size })
		local g = r.subconstructions[1]
		T.eq(r.maintenanceCost, 0, "size " .. size)
		T.eq(g.emissionEmitter.pollutionPower, 0)
		T.eq(g.metadata.emissions[1].pollution, 0)
		for _, mdl in ipairs(g.models) do T.truthy(mdl.id ~= script.lib.MODEL_REF, "no carriers") end
		T.truthy(#g.models > 4, "the park still has its trees")
	end
	T.eq(script.updateFn(nil, nil).maintenanceCost, 0, "nil params")
end)

-- a green built with the feature on carried its sizes in the captured
-- params; the engine building it from those keeps its values
T.test("buffer green: captured sizes of an old green still build as they were", function()
	local script = loadData("green.script.lua")
	local sizes = { { key = "small", side = 40, carriers = 10, pollution = -200, pollutionRadius = 200, cost = 40000, upkeep = 80000 } }
	local r = script.updateFn({ hummer_aom_buffer_green = { sizes = sizes } }, { hummer_aom_green_size = 1 })
	T.eq(r.maintenanceCost, 80000)
	T.eq(r.subconstructions[1].emissionEmitter.pollutionPower, -200)
end)
