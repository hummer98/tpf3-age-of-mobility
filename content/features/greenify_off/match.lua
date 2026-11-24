-- Which resource greenify_off patches, and what it points the tool at.
-- A module of its own: a feature file may only return the known fields.
local M = {}

-- the base tool, gui/construction/tools/industry_greenify_tool.res(.lua);
-- a mod shipping a replacement under the same path is meant too. Checked to
-- the end so that a differently named tool (..._tool.res_v2) is left alone.
M.RES_PATTERN = "gui/construction/tools/industry_greenify_tool%.res"

-- content/features/greenify_off/is_disabled.script.lua, read by util.useFn
M.DISABLED_REF = "hummer_age_of_mobility::/features/greenify_off/is_disabled.script@isDisabled"

function M.isGreenifyRes(fileName)
	if type(fileName) ~= "string" then return false end
	local s, e = fileName:find(M.RES_PATTERN)
	if not s then return false end
	local rest = fileName:sub(e + 1)
	return rest == "" or rest == ".lua"
end

-- The loadGameRes step: the greenify tool gets our isDisabledFn. Shared by
-- greenify_off and emission_factors; with both on it runs twice on the
-- resource, the second time a no-op. log: ctx.log of the caller.
function M.hideTool(fileName, res, log)
	if type(res) ~= "table" or not M.isGreenifyRes(fileName) then return res end
	if type(res.data) ~= "table" then res.data = {} end
	local old = res.data.isDisabledFn
	-- Another mod's isDisabledFn is replaced, not chained: ours answers
	-- true whatever it would say, so the result is the same. It is kept
	-- in params.previous for whoever inspects the resource.
	local params = {}
	local name = type(old) == "table" and old.fileName or old
	if name == M.DISABLED_REF then
		-- ours already (resource patched twice): keep what it replaced
		params.previous = type(old.params) == "table" and old.params.previous or nil
	elseif old ~= nil then
		params.previous = old
		log.info("replaced another isDisabledFn on " .. fileName .. ": " .. tostring(name))
	end
	res.data.isDisabledFn = { fileName = M.DISABLED_REF, params = params }
	return res
end

return M
