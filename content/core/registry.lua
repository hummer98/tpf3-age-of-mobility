-- Feature registry: loads the files listed in features/index.lua, checks
-- what each returns and turns the raw mod params into per-feature options.
-- Pure Lua (no api), so the tests and tools/generate.lua use it as is.
local M = {}

M.MOD_ID = "hummer_age_of_mobility"

-- whether what is still being made runs (a field only for the tests, which
-- look at both builds)
M.DEVELOPMENT = require "hummer_age_of_mobility::/core/development.lua"

-- no "__": option params are keyed "<feature>__<key>", and a "__" inside an
-- id or key could make two different pairs produce the same param key
M.NAME_PATTERN = "^[a-z][a-z0-9]*(_[a-z0-9]+)*$"
-- Lua patterns have no groups; this is the same rule, checked in two steps
local function validName(s)
	return type(s) == "string" and s:match("^[a-z][a-z0-9_]*$") ~= nil and not s:find("__", 1, true)
		and s:sub(-1) ~= "_"
end
M.validName = validName

function M.modulePath(name)
	return M.MOD_ID .. "::/features/" .. name .. ".lua"
end

M.INDEX_PATH = M.MOD_ID .. "::/features/index.lua"

-- string keys share one namespace with every other mod's strings.json
M.STRING_PREFIX = "hummer_age_of_mobility_"

-- The strings.json key of a feature's own text (F.strings). "__s__" keeps
-- it apart from the param keys (<prefix><id>_name, <prefix><id>__<key>_v1):
-- no id or key may contain "__", so no pair of them can spell it.
function M.stringKey(id, key)
	return M.STRING_PREFIX .. tostring(id) .. "__s__" .. tostring(key)
end

-- The key of a text made at run time (F.runtimeStrings, and the core's
-- own under id "core"): not in strings.json (the GUI and the game script
-- read it through core/text.lua pick), but in the per-language
-- translation files like the strings.json keys. "__r__", as "__s__".
function M.runtimeKey(id, key)
	return M.STRING_PREFIX .. tostring(id) .. "__r__" .. tostring(key)
end

-- every field a feature may return; anything else is a typo (gamescript,
-- postRun, ...) that would otherwise be ignored without a word
local FIELDS = {
	id = "string", name = "table", description = "table", defaultEnabled = "boolean", params = "table",
	modifiers = "table", preRunFn = "function", postRunFn = "function", gameScript = "table", gui = "table", strings = "table",
	runtimeStrings = "table",
	-- alwaysModifiers: modifiers installed whether the feature is on or off
	-- (not for a hidden one), for what AoM keeps right as long as it is
	-- loaded at all; ctx.options.enabled tells the switch. emission_factors
	-- wraps the emissions game script this way, as the town pollution
	-- rating formula it keeps there is not tied to its switch (D-20261211-08
	-- addendum 1)
	alwaysModifiers = "table",
	-- hidden = true: kept in the mod, off, and not offered in the settings
	-- (tools/generate.lua writes no param for it and leaves it out of the
	-- mod's description); it needs defaultEnabled = false, but for one
	-- still being made
	hidden = "boolean",
	-- developing = true: a hidden feature still being made. It is on in a
	-- development build (core/development.lua), without a setting; in a
	-- published one it is off as any hidden one. Taken out together with
	-- hidden once the feature is to be published; its defaultEnabled is the
	-- one it will have then, and is not read before (M.options)
	developing = "boolean",
}
local GAME_FIELDS = {
	events = "table", stateVersion = "number", init = "function", migrate = "function",
	update = "function", handleEvent = "function", onDisable = "function",
}
local GUI_FIELDS = { update = "function", handleEvent = "function" }
local UI_TYPES = { ComboBox = true, Button = true }
-- a typo here (defaultIndex, tooltips) would silently fall back to defaults
local PARAM_FIELDS = { key = "string", name = "table", tooltip = "table", uiType = "string", values = "table", default = "number" }
-- ja and en are required; TF3's other languages (core/l10n.lua) may be
-- there too, though their place is the translation files
local l10n = require "hummer_age_of_mobility::/core/l10n.lua"
local VALUE_FIELDS = { value = true }
for _, l in ipairs(l10n.LANGS) do VALUE_FIELDS[l] = true end

-- a { ja, en } text: both non-empty strings, and any other language given
-- a non-empty string too (a nil or a number there would show nothing)
local function text(t)
	if not (type(t) == "table" and type(t.ja) == "string" and t.ja ~= "" and type(t.en) == "string" and t.en ~= "") then return false end
	for _, l in ipairs(l10n.LANGS) do
		local v = t[l]
		if v ~= nil and not (type(v) == "string" and v ~= "") then return false end
	end
	return true
end

local function count(t)
	local n = 0
	for _ in pairs(t) do n = n + 1 end
	return n
end

local function checkFields(where, t, allowed, errors)
	for k, v in pairs(t) do
		local want = allowed[k]
		if not want then
			errors[#errors + 1] = where .. ": unknown field '" .. tostring(k) .. "'"
		elseif type(v) ~= want then
			errors[#errors + 1] = where .. "." .. tostring(k) .. ": " .. want .. " expected, got " .. type(v)
		end
	end
end

-- list of error strings, empty when the feature is fine
function M.validate(f, name)
	local errors = {}
	if type(f) ~= "table" then return { tostring(name) .. ": the file must return a table, got " .. type(f) } end
	local where = tostring(name)
	checkFields(where, f, FIELDS, errors)
	if f.id ~= name then errors[#errors + 1] = where .. ": id must equal the file name, got " .. tostring(f.id) end
	if not validName(name) then errors[#errors + 1] = where .. ": name must match " .. M.NAME_PATTERN end
	if not text(f.name) then errors[#errors + 1] = where .. ".name: { ja = ..., en = ... } expected" end
	if f.description ~= nil and not text(f.description) then
		errors[#errors + 1] = where .. ".description: { ja = ..., en = ... } expected"
	end
	-- a hidden switch on by default could never be turned off
	if f.hidden == true and f.developing ~= true and f.defaultEnabled ~= false then
		errors[#errors + 1] = where .. ".hidden: needs defaultEnabled = false"
	end
	if f.developing == true and f.hidden ~= true then
		errors[#errors + 1] = where .. ".developing: needs hidden = true"
	end
	local seen = {}
	for i, p in ipairs(type(f.params) == "table" and f.params or {}) do
		local pw = where .. ".params[" .. i .. "]"
		if type(p) ~= "table" then
			errors[#errors + 1] = pw .. ": table expected"
		else
			checkFields(pw, p, PARAM_FIELDS, errors)
			if not validName(p.key) then errors[#errors + 1] = pw .. ".key must match " .. M.NAME_PATTERN
			elseif p.key == "enabled" then errors[#errors + 1] = pw .. ".key 'enabled' is the on/off switch"
			elseif seen[p.key] then errors[#errors + 1] = pw .. ".key '" .. p.key .. "' repeated" end
			if type(p.key) == "string" then seen[p.key] = true end
			if not text(p.name) then errors[#errors + 1] = pw .. ".name: { ja = ..., en = ... } expected" end
			if p.tooltip ~= nil and not text(p.tooltip) then errors[#errors + 1] = pw .. ".tooltip: { ja = ..., en = ... } expected" end
			if p.uiType ~= nil and not UI_TYPES[p.uiType] then errors[#errors + 1] = pw .. ".uiType: ComboBox or Button" end
			local values = p.values
			if type(values) ~= "table" or #values == 0 then
				errors[#errors + 1] = pw .. ".values: non-empty list expected"
			else
				for j, v in ipairs(values) do
					if type(v) ~= "table" or v.value == nil or not text(v) then
						errors[#errors + 1] = pw .. ".values[" .. j .. "]: { value = ..., ja = ..., en = ... } expected"
					else
						for k in pairs(v) do
							if not VALUE_FIELDS[k] then errors[#errors + 1] = pw .. ".values[" .. j .. "]: unknown field '" .. tostring(k) .. "'" end
						end
					end
				end
				local d = p.default
				if d ~= nil and (type(d) ~= "number" or d ~= math.floor(d) or d < 1 or d > #values) then
					errors[#errors + 1] = pw .. ".default: 1-based index into values expected"
				end
			end
		end
	end
	if type(f.params) == "table" and #f.params ~= count(f.params) then
		errors[#errors + 1] = where .. ".params: list expected (no named keys)"
	end
	for _, field in ipairs({ "modifiers", "alwaysModifiers" }) do
		for kind, fn in pairs(type(f[field]) == "table" and f[field] or {}) do
			if type(kind) ~= "string" or type(fn) ~= "function" then
				errors[#errors + 1] = where .. "." .. field .. ": { <modifier kind> = function } expected"
			end
		end
	end
	if type(f.gameScript) == "table" then
		checkFields(where .. ".gameScript", f.gameScript, GAME_FIELDS, errors)
		-- a name listed twice would call the handler twice per event and
		-- multiply its answer by itself
		local names = {}
		for i, e in ipairs(type(f.gameScript.events) == "table" and f.gameScript.events or {}) do
			if type(e) ~= "string" or e == "" then errors[#errors + 1] = where .. ".gameScript.events[" .. i .. "]: name expected"
			elseif names[e] then errors[#errors + 1] = where .. ".gameScript.events: '" .. e .. "' listed twice" end
			if type(e) == "string" then names[e] = true end
		end
		if f.gameScript.events and not f.gameScript.handleEvent then
			errors[#errors + 1] = where .. ".gameScript.events without handleEvent"
		end
		if f.gameScript.handleEvent and not f.gameScript.events then
			errors[#errors + 1] = where .. ".gameScript.handleEvent without events: list the event names it handles"
		end
	end
	if type(f.gui) == "table" then checkFields(where .. ".gui", f.gui, GUI_FIELDS, errors) end
	for _, field in ipairs({ "strings", "runtimeStrings" }) do
		for k, t in pairs(type(f[field]) == "table" and f[field] or {}) do
			if not validName(k) then
				errors[#errors + 1] = where .. "." .. field .. ": key '" .. tostring(k) .. "' must match " .. M.NAME_PATTERN
			elseif not text(t) then
				errors[#errors + 1] = where .. "." .. field .. "." .. k .. ": { ja = ..., en = ... } expected"
			end
		end
	end
	return errors
end

-- Loads features by name. One broken file does not take the others down:
-- it is reported in errors and left out. requireFn: require (tests inject).
-- Returns { list = {feature...}, byId = {}, errors = {"..."} }
function M.load(names, requireFn)
	requireFn = requireFn or require
	local r = { list = {}, byId = {}, errors = {} }
	if type(names) ~= "table" then
		r.errors[1] = "index: list of feature names expected, got " .. type(names)
		return r
	end
	for i, name in ipairs(names) do
		if type(name) ~= "string" then
			r.errors[#r.errors + 1] = "index[" .. i .. "]: name expected, got " .. type(name)
		elseif r.byId[name] then
			r.errors[#r.errors + 1] = name .. ": listed twice in the index"
		else
			local ok, f = pcall(requireFn, M.modulePath(name))
			if not ok then
				r.errors[#r.errors + 1] = name .. ": load failed: " .. tostring(f)
			else
				local errs = M.validate(f, name)
				if #errs > 0 then
					for _, e in ipairs(errs) do r.errors[#r.errors + 1] = e end
				else
					r.list[#r.list + 1] = f
					r.byId[name] = f
				end
			end
		end
	end
	return r
end

-- the names from features/index.lua, through the same requireFn
function M.loadIndex(requireFn)
	requireFn = requireFn or require
	local ok, names = pcall(requireFn, M.INDEX_PATH)
	if not ok then return M.load(nil, requireFn), "index load failed: " .. tostring(names) end
	return M.load(names, requireFn)
end

------------------------------------------------------------------------
-- params
------------------------------------------------------------------------

-- the switch is keyed by the bare id, an option by "<id>__<key>"
function M.paramKey(id, key)
	if key == nil then return id end
	return id .. "__" .. key
end

-- on/off switch: index 1 = off, 2 = on (the order in mod.json)
M.SWITCH_VALUES = { false, true }

-- The options the modifiers of this Lua state were installed with (the
-- load's runFn, dispatch.installModifiers), nil before. For a script the
-- core does not run, in a Lua state where runFn ran: the base's workers
-- script AoM points at its copy (industry_upgrades/workers_script.lua) has
-- no ctx, and getModParams read there gave the development test tools off
-- while they were on (seen in an e2e).
M.loadOptions = nil
function M.noteLoadOptions(opts)
	if type(opts) == "table" then M.loadOptions = opts end
end

function M.switchDefault(f)
	return f.defaultEnabled == false and 1 or 2
end

-- Whether a feature is kept from the player whatever the settings: hidden,
-- and not one still being made in a development build
function M.withheld(f)
	return f.hidden == true and not (f.developing == true and M.DEVELOPMENT == true)
end

-- raw: this mod's params as the game hands them ({key = 1-based index},
-- numbers or numeric strings). A missing or out-of-range index falls back
-- to the declared default, so a setting added in an update reads as its
-- default in a save made before it. A hidden feature is always off, but
-- for one still being made (developing) in a development build: always on.
-- Returns { [id] = { enabled = bool, <key> = value, ... } } for every feature.
function M.options(features, raw)
	raw = type(raw) == "table" and raw or {}
	local out = {}
	for _, f in ipairs(features or {}) do
		local o = {}
		local idx = tonumber(raw[M.paramKey(f.id)])
		local enabled = M.SWITCH_VALUES[idx or M.switchDefault(f)]
		if enabled == nil then enabled = M.SWITCH_VALUES[M.switchDefault(f)] end
		-- a hidden feature has no setting to show the player, so a value
		-- the game hands over (an older save's, another tool's) must not
		-- switch it on unseen (D-20261126-21)
		if f.hidden == true then enabled = not M.withheld(f) end
		o.enabled = enabled
		for _, p in ipairs(f.params or {}) do
			local i = tonumber(raw[M.paramKey(f.id, p.key)])
			local v = i and p.values[i]
			if v == nil then v = p.values[p.default or 1] end
			o[p.key] = v.value
		end
		out[f.id] = o
	end
	return out
end

-- runFn and postRunFn get (captureParams, settings, allModParams); mods
-- disagree about which argument holds this mod's params, so look in both.
-- Not ipairs({third, second}): a nil third would end the loop before second.
function M.modParamsFrom(second, third)
	if type(third) == "table" and type(third[M.MOD_ID]) == "table" then return third[M.MOD_ID] end
	if type(second) == "table" and type(second[M.MOD_ID]) == "table" then return second[M.MOD_ID] end
	return {}
end

-- The game's config dict (runFn / postRunFn's second argument: climate,
-- nameList, economy, ...) as a plain { key = value } table of strings.
-- base types it { {string, string} }, a list of pairs (base mod.script.tl
-- preRunFn reads it with ipairs and v[1] / v[2]), and the game script's
-- getConfigDict gave nothing to a key lookup (era_and_region region.lua,
-- 2026-11-15), so the pairs are read by index; string keys of a map are
-- taken too. Anything else (nil, a number, a broken entry) gives {} or
-- leaves that entry out; nothing here raises.
local MAX_DICT = 256
function M.configDictFrom(cd)
	local out = {}
	if type(cd) ~= "table" and type(cd) ~= "userdata" then return out end
	local function get(t, k)
		local ok, v = pcall(function() return t[k] end)
		return ok and v or nil
	end
	local okN, n = pcall(function() return #cd end)
	if okN and type(n) == "number" then
		for i = 1, math.min(n, MAX_DICT) do
			local p = get(cd, i)
			if p ~= nil then
				local k, v = get(p, 1), get(p, 2)
				if type(k) == "string" and type(v) == "string" and out[k] == nil then out[k] = v end
			end
		end
	end
	if type(cd) == "table" then
		-- pcall: a __pairs that raises must not take runFn down
		pcall(function()
			for k, v in pairs(cd) do
				if type(k) == "string" and type(v) == "string" and out[k] == nil then out[k] = v end
			end
		end)
	end
	return out
end

-- The config dict of runFn / postRunFn's arguments: base passes it second
-- (captureParams, configDict, allModParams), but some mods' hooks are
-- written as if it came first, so the second argument is taken when it
-- holds a nameList or a climate (every game's dict has a climate), else
-- the third, else {}.
function M.loadConfigDict(second, third)
	local d = M.configDictFrom(second)
	if d.nameList or d.climate then return d end
	local d3 = M.configDictFrom(third)
	if d3.nameList or d3.climate then return d3 end
	return d
end

-- the enabled features in index order
function M.enabled(features, opts)
	local out = {}
	for _, f in ipairs(features or {}) do
		if opts and opts[f.id] and opts[f.id].enabled then out[#out + 1] = f end
	end
	return out
end

return M
