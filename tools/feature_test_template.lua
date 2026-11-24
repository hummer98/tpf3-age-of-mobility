-- Template for a feature's tests. Copy to tests/features/<name>_test.lua and
-- replace "template". tests/run.lua finds the file by its name; T is the
-- harness (tests/run.lua): T.test, T.eq, T.near, T.truthy, T.raises,
-- T.feature, T.options, T.gameScript, T.mock (tests/mock_api.lua), T.engine.
local T = ...

local f = T.feature("template")

T.test("options: defaults", function()
	local o = T.options({ f }, {})
	T.eq(o.template.enabled, true)
	T.eq(o.template.strength, 1)
end)

T.test("modifier: passes data on", function()
	local w = T.mock.world()
	T.dispatch.installModifiers({ f }, T.options({ f }, {}), addModifier)
	T.eq(w.applyModifiers("loadModel", "vehicle/x.mdl", { a = 1 }).a, 1)
end)

T.test("game script: state survives a new worker", function()
	local w = T.mock.world()
	T.gameScript({ f }, w).update(nil, w.state, 1)
	-- another worker: a new script table, the same engine state
	T.gameScript({ f }, w).update(nil, w.state, 1)
	T.eq(w.state.data.f.template.month, 0)
end)

T.test("handleEvent: x2 answers { [0] = 2 }, x1 answers nothing", function()
	local w = T.mock.world()
	T.eq(T.gameScript({ f }, w).handleEvent(nil, w.state, "", "TransportVehicleSystem", "OnCalcTicketPrice", {}), nil)
	w.modParams = { template__strength = 2 }
	T.eq(T.gameScript({ f }, w).handleEvent(nil, w.state, "", "TransportVehicleSystem", "OnCalcTicketPrice", {})[0], 2)
end)

T.test("edge cases: nil param, userdata list, switched off", function()
	local w = T.mock.world()
	T.eq(#T.engine.vec(T.mock.userdata({ 1, 2 })), 2)
	w.modParams = { template = 1 }
	T.eq(T.gameScript({ f }, w).handleEvent(nil, w.state, "", "x", "OnCalcTicketPrice", nil), nil)
end)
