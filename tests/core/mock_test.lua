-- the shared api mock (tests/mock_api.lua) behaves as the features expect
local T = ...

T.test("mock: year, config dict (raises while nil), neighbours both ways", function()
	local w = T.mock.world()
	T.eq(api.engine.util.getYear(), nil)
	w.year = 1950
	T.eq(api.engine.util.getYear(), 1950)
	T.raises(function() api.engine.config.getConfigDict() end)
	w.configDict = { nameList = "x" }
	T.eq(api.engine.config.getConfigDict().nameList, "x")
	T.eq(api.engine.util.town.isNeighbourTown(1, 2), false)
	w.neighbours(1, 2)
	T.eq(api.engine.util.town.isNeighbourTown(1, 2), true)
	T.eq(api.engine.util.town.isNeighbourTown(2, 1), true)
	T.eq(api.engine.util.town.isNeighbourTown(1, 3), false)
end)

T.test("mock: ug_require with or without ::, unknown raises, paths recorded", function()
	local w = T.mock.world()
	local tu = {}
	w.modules["/game_mechanics/towns/town_util.tl"] = tu
	T.eq(ug_require("::/game_mechanics/towns/town_util.tl"), tu)
	T.eq(ug_require("/game_mechanics/towns/town_util.tl"), tu)
	T.raises(function() ug_require("/nothing.tl") end)
	T.eq(#w.required, 3); T.eq(w.required[1], "::/game_mechanics/towns/town_util.tl")
	-- a new world has its own modules
	T.raises(function() T.mock.world(); ug_require("/game_mechanics/towns/town_util.tl") end)
end)

T.test("mock: enums, grid, building map, powerToDecibel", function()
	local w = T.mock.world()
	T.eq(api.type.enum.LandUseType.RESIDENTIAL, 0); T.eq(api.type.enum.MoveMode.LINES, 2)
	local p = api.type.Vec2f.new(3, 4)
	T.eq(api.engine.system.emissionGridSystem.getInterpolatedEmission(p, true, api.type.EmissionGrid.Type.Pollution), 0)
	w.emissionAt = function(x, y, kind) return x * 10 + y + (kind == "POLLUTION" and 0.5 or 0) end
	T.eq(api.engine.system.emissionGridSystem.getInterpolatedEmission(p, true, "POLLUTION"), 34.5)
	T.eq(w.gridCalls, 2)
	w.townBuildings[7] = { 70, 71 }
	T.eq(api.engine.system.townBuildingSystem.getTown2BuildingMap()[7][2], 71)
	T.eq(w.mapCalls, 1)
	T.near(api.util.powerToDecibel(1000), 30)
	T.eq(api.util.powerToDecibel(0), -math.huge)
end)
