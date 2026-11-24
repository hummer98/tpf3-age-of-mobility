-- greenify_off: the greenify tool's res gets isDisabledFn, nothing else does
local T = ...

local f = T.feature("greenify_off")
local M = require "hummer_age_of_mobility::/features/greenify_off/match.lua"

local RES = "gui/construction/tools/industry_greenify_tool.res"

local function tool()
	return {
		type = "construction_tool",
		data = { getDefinitionFn = { fileName = "gui/construction/tools/industry_greenify_tool.script@getDefinition" } },
	}
end

-- raw: mod params ({ greenify_off = 1 } = off)
local function install(raw)
	local w = T.mock.world()
	T.dispatch.installModifiers({ f }, T.options({ f }, raw or {}), addModifier)
	return w
end

T.test("options: on by default", function()
	T.eq(T.options({ f }, {}).greenify_off.enabled, true)
end)

T.test("greenify res gets isDisabledFn, getDefinitionFn kept", function()
	local w = install()
	for _, name in ipairs({ RES, RES .. ".lua" }) do
		local r = w.applyModifiers("loadGameRes", name, tool())
		T.eq(r.data.isDisabledFn.fileName, M.DISABLED_REF, name)
		T.eq(r.data.getDefinitionFn.fileName, "gui/construction/tools/industry_greenify_tool.script@getDefinition")
		T.eq(r.type, "construction_tool")
	end
end)

T.test("other tools and look-alike names are left alone", function()
	local w = install()
	for _, name in ipairs({
		"gui/construction/tools/marketing_campaign_tool.res",
		"gui/construction/tools/player_owned_tool.res.lua",
		"gui/construction/tools/industry_greenify_tool.res_v2",
		"gui/construction/tools/industry_greenify_tool.script",
		"gui/entity_window/icons/industry_greenify@2x.tga",
	}) do
		local r = w.applyModifiers("loadGameRes", name, tool())
		T.eq(r.data.isDisabledFn, nil, name)
	end
end)

T.test("data nil or empty: isDisabledFn still set", function()
	local w = install()
	local r = w.applyModifiers("loadGameRes", RES, { type = "construction_tool" })
	T.eq(r.data.isDisabledFn.fileName, M.DISABLED_REF)
	r = w.applyModifiers("loadGameRes", RES, { type = "construction_tool", data = {} })
	T.eq(r.data.isDisabledFn.fileName, M.DISABLED_REF)
end)

T.test("nil resource and nil name pass through without error", function()
	local w = install()
	T.eq(w.applyModifiers("loadGameRes", RES, nil), nil)
	T.eq(w.applyModifiers("loadGameRes", nil, { data = {} }).data.isDisabledFn, nil)
	T.eq(M.isGreenifyRes(nil), false)
	T.eq(w.logsWith("modifier failed"), 0)
end)

T.test("another mod's isDisabledFn: replaced, kept in params.previous, logged once", function()
	local w = install()
	local r = tool()
	r.data.isDisabledFn = { fileName = "other_mod::/x.script@isDisabled", params = { a = 1 } }
	r = w.applyModifiers("loadGameRes", RES, r)
	T.eq(r.data.isDisabledFn.fileName, M.DISABLED_REF)
	T.eq(r.data.isDisabledFn.params.previous.fileName, "other_mod::/x.script@isDisabled")
	T.eq(w.logsWith("replaced another isDisabledFn"), 1)
	-- patched again: ours is not nested in itself, no second line
	r = w.applyModifiers("loadGameRes", RES, r)
	T.eq(r.data.isDisabledFn.params.previous.fileName, "other_mod::/x.script@isDisabled")
	T.eq(w.logsWith("replaced another isDisabledFn"), 1)
end)

T.test("switched off: no modifier, the tool stays", function()
	local w = install({ greenify_off = 1 })
	local r = w.applyModifiers("loadGameRes", RES, tool())
	T.eq(r.data.isDisabledFn, nil)
end)

T.test("referenced script returns true", function()
	local fn = T.mock.useFn(M.DISABLED_REF)
	T.eq(type(fn), "function")
	T.eq(fn(RES, nil, {}), true)
	T.eq(fn(nil, nil, nil), true)
end)
