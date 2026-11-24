-- The translation files (content/translations/<code>.lua, core/l10n.lua) for
-- tools/generate.lua and the tests: what can be translated (the catalogue:
-- every strings.json key and every run-time text, with its ja and en), the
-- files read as data, their checks, and the list of missing and stale
-- translations (generate.lua --stale). Loaded with dofile after
-- tools/env.lua; returns M.
local l10n = require "hummer_age_of_mobility::/core/l10n.lua"
local registry = require "hummer_age_of_mobility::/core/registry.lua"

local M = {}

-- the core's run-time texts (id "core"): modules with a runtimeStrings()
-- giving { key = { ja, en } }
M.CORE_MODULES = {
	"hummer_age_of_mobility::/core/restart_notice.script.lua",
	"hummer_age_of_mobility::/core/price_index.lua",
}

-- The translatable texts: { key = { ja, en, kind = "strings" | "runtime" } }
-- and the keys in order (strings.json's, then the run-time ones sorted).
-- rows: generate.lua's strings.json rows of en and ja (same keys, same
-- order); features: the loaded features (their F.runtimeStrings).
function M.catalog(rowsEn, rowsJa, features, requireFn)
	requireFn = requireFn or require
	local byKey, order = {}, {}
	for i, r in ipairs(rowsEn) do
		local ja = rowsJa[i]
		byKey[r[1]] = { en = r[2], ja = ja and ja[1] == r[1] and ja[2] or r[2], kind = "strings" }
		order[#order + 1] = r[1]
	end
	local rt = {}
	local function put(key, t)
		if byKey[key] == nil then
			byKey[key] = { en = t.en, ja = t.ja, kind = "runtime" }
			rt[#rt + 1] = key
		end
	end
	for _, f in ipairs(features or {}) do
		for k, t in pairs(type(f.runtimeStrings) == "table" and f.runtimeStrings or {}) do put(registry.runtimeKey(f.id, k), t) end
	end
	for _, path in ipairs(M.CORE_MODULES) do
		local m = requireFn(path)
		for k, t in pairs(m.runtimeStrings()) do put(registry.runtimeKey("core", k), t) end
	end
	for k, t in pairs(l10n.punctStrings()) do put(k, t) end
	table.sort(rt)
	for _, k in ipairs(rt) do order[#order + 1] = k end
	return byKey, order
end

-- The translation file of lang under root, read as data (no globals):
-- its table, or nil and why. A missing file is an empty language ({}).
function M.readFile(root, lang)
	local path = root .. "/content/translations/" .. lang .. ".lua"
	local f = io.open(path, "rb")
	if not f then return {} end
	local src = f:read("*a")
	f:close()
	local chunk, err = load(src, "=" .. path, "t", {})
	if not chunk then return nil, err end
	local ok, t = pcall(chunk)
	if not ok then return nil, path .. ": " .. tostring(t) end
	if type(t) ~= "table" then return nil, path .. ": must return a table" end
	return t
end

-- every language but ja and en: { lang = table }, and the errors of files
-- that cannot be read
function M.readAll(root)
	local out, errors = {}, {}
	for _, lang in ipairs(M.targets()) do
		local t, err = M.readFile(root, lang)
		if t then out[lang] = t else errors[#errors + 1] = err end
	end
	return out, errors
end

-- the languages that have translation files: TF3's but ja and en
function M.targets()
	local out = {}
	for _, l in ipairs(l10n.LANGS) do
		if not l10n.SOURCE[l] then out[#out + 1] = l end
	end
	return out
end

------------------------------------------------------------------------
-- checks
------------------------------------------------------------------------

-- the {n} of s, sorted ("{1}{1}{2}" -> "1,1,2")
local function holes(s)
	local l = {}
	for n in s:gmatch("{(%d+)}") do l[#l + 1] = n end
	table.sort(l)
	return table.concat(l, ",")
end
M.holes = holes

-- the runs of digits of s, sorted: years, km/h, %, $ amounts. The
-- separators between them do not count ("1.5" and "1,5", "1,000" and
-- "1.000" are the same), so each language may write numbers its own way.
local function numbers(s)
	local l = {}
	for n in s:gsub("{%d+}", ""):gmatch("%d+") do l[#l + 1] = n end
	table.sort(l)
	return table.concat(l, ",")
end
M.numbers = numbers

local function lineCount(s)
	local _, n = s:gsub("\n", "")
	return n + 1
end

-- the width of s on screen in Latin letters: a character of three or four
-- bytes in UTF-8 (CJK, kana, hangul) counts two
function M.width(s)
	local w = 0
	for i = 1, #s do
		local b = s:byte(i)
		if b < 0x80 then w = w + 1
		elseif b >= 0xE0 then w = w + 2
		elseif b >= 0xC0 then w = w + 1 end
	end
	return w
end

-- a short text: a button, a tab, a heading, a table cell or a setting's
-- value. Above SHORT_FACTOR times its English, it is likely to be cut
-- off where the game does not wrap (a warning: only the game can tell).
M.SHORT_WIDTH = 15
M.SHORT_FACTOR = 1.8

-- Checks one language's table t against the catalogue: { errors =
-- {"..."}, warnings = {"..."}, missing = {keys}, stale = {keys}, unknown =
-- {keys the catalogue does not have: warned, never used} } (missing and
-- stale in catalogue order). Errors stop generate.lua: an entry not of the form
-- { text = "...", src = "<8 hex digits>" }, other {n} than the English,
-- other numbers than the English, another number of lines than the
-- English (lines are matched one by one: the vehicle lines, the game
-- lines). For a stale entry these are warnings: it was made from another
-- English, and it is listed as stale to be translated again anyway (a
-- changed number in the English must not stop the build).
function M.check(byKey, order, lang, t)
	local r = { errors = {}, warnings = {}, missing = {}, stale = {}, unknown = {} }
	if type(t) ~= "table" then
		r.errors[1] = lang .. ": the file must return a table"
		return r
	end
	local function err(k, why) r.errors[#r.errors + 1] = lang .. ": " .. tostring(k) .. ": " .. why end
	for k, e in pairs(t) do
		local c = type(k) == "string" and byKey[k] or nil
		if not c then
			-- a warning, not an error: a text removed or renamed in the mod
			-- must not stop the ja / en work until eleven files are mended
			-- (the tests ask the files in the repository to have none)
			r.unknown[#r.unknown + 1] = tostring(k)
			r.warnings[#r.warnings + 1] = lang .. ": " .. tostring(k) .. ": not a key of strings.json or of the run-time texts (a typo, or a text removed since): not used"
		elseif type(e) ~= "table" or type(e.text) ~= "string" or e.text == "" then
			err(k, "{ text = \"...\", src = \"...\" } expected, with a non-empty text")
		elseif type(e.src) ~= "string" or not e.src:match("^%x%x%x%x%x%x%x%x$") then
			err(k, "src must be the 8 hex digits of the English it was made from (generate.lua --stale lists them)")
		else
			for f in pairs(e) do
				if f ~= "text" and f ~= "src" then err(k, "unknown field '" .. tostring(f) .. "'") end
			end
			local en = c.en
			local stale = e.src ~= l10n.hash(en)
			local function bad(why)
				if stale then r.warnings[#r.warnings + 1] = lang .. ": " .. k .. " (stale): " .. why else err(k, why) end
			end
			if holes(e.text) ~= holes(en) then bad("{n} differ from the English: {" .. holes(e.text) .. "} vs {" .. holes(en) .. "}") end
			if numbers(e.text) ~= numbers(en) then bad("numbers differ from the English: " .. numbers(e.text) .. " vs " .. numbers(en)) end
			if lineCount(e.text) ~= lineCount(en) then bad("lines differ from the English: " .. lineCount(e.text) .. " vs " .. lineCount(en)) end
			-- the pieces joined at run time carry their own edge spaces (" and ",
			-- a leading space before a note): lost, the words run together
			local function edges(s) return (s:match("^%s*") or "") .. "|" .. (s:match("%s*$") or "") end
			if edges(e.text) ~= edges(en) then
				r.warnings[#r.warnings + 1] = lang .. ": " .. k .. ": the spaces at the start or end differ from the English"
			end
			local we = M.width(en)
			if we <= M.SHORT_WIDTH and M.width(e.text) > math.max(we * M.SHORT_FACTOR, we + 2) then
				r.warnings[#r.warnings + 1] = lang .. ": " .. k .. ": " .. M.width(e.text) .. " wide for the English's " .. we ..
					" (a short text: may be cut off in the game)"
			end
		end
	end
	for _, k in ipairs(order) do
		local e = t[k]
		local _, state = l10n.resolve(e, k, byKey[k].en)
		if state == "missing" then r.missing[#r.missing + 1] = k
		elseif state == "stale" then r.stale[#r.stale + 1] = k end
	end
	return r
end

------------------------------------------------------------------------
-- strings.json for one language
------------------------------------------------------------------------

-- the text of key in lang for strings.json: the translation (core/l10n.lua
-- resolve: a stale one only where l10n.KEEP_STALE keeps it), else the
-- English, so the game never shows the bare key
function M.textFor(t, key, en)
	local s = l10n.resolve(type(t) == "table" and t[key] or nil, key, en)
	return s or en
end

------------------------------------------------------------------------
-- the --stale list
------------------------------------------------------------------------

-- The texts lang lacks (missing and stale) as a list of { key, state,
-- en, ja, src (the hash to give the new translation), old (the stale
-- translation) } in catalogue order: what to hand a translator.
function M.todo(byKey, order, lang, t)
	local r = M.check(byKey, order, lang, t)
	local want = {}
	for _, k in ipairs(r.missing) do want[k] = "missing" end
	for _, k in ipairs(r.stale) do want[k] = "stale" end
	local out = {}
	for _, k in ipairs(order) do
		if want[k] then
			local c = byKey[k]
			local e = type(t) == "table" and t[k] or nil
			out[#out + 1] = { key = k, state = want[k], en = c.en, ja = c.ja, src = l10n.hash(c.en),
				old = want[k] == "stale" and type(e) == "table" and e.text or nil }
		end
	end
	return out
end

-- M.todo's list as JSON (str: generate.lua's JSON string writer), one
-- object a line
function M.todoJson(list, str)
	local L = {}
	for i, x in ipairs(list) do
		local parts = { '"key": ' .. str(x.key), '"state": ' .. str(x.state), '"src": ' .. str(x.src),
			'"en": ' .. str(x.en), '"ja": ' .. str(x.ja) }
		if x.old then parts[#parts + 1] = '"old": ' .. str(x.old) end
		L[#L + 1] = "  {" .. table.concat(parts, ", ") .. "}" .. (i < #list and "," or "")
	end
	return "[\n" .. table.concat(L, "\n") .. (#L > 0 and "\n" or "") .. "]\n"
end

return M
