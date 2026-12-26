-- One-off events: a window that opens once per save when something new
-- first comes into the game (D-20261118-17: strawberries, so a player who
-- sees a new cargo appear learns why it is there; D-20261121-01: the super
-- express tier). It is the era popup's
-- window (window.script.lua AoMEraPopup, ui.lua eraPopup) with an event's
-- data in it instead of a decade's: the same heading, picture with its
-- credit, text, and the one flavour button, the same in every cultural
-- region. Plain data, no api, no react (testable alone).
--
-- Due when the event's feature is on and its saved slice says the thing
-- has come (introduced), and neither the save (aom_window's slice,
-- s.events[key], set when the window closes) nor this GUI session has
-- shown it: so a save where strawberries came before this version gets it
-- once after the load, and a load after it was closed never again.
local text = require "hummer_age_of_mobility::/core/text.lua"
local l10n = require "hummer_age_of_mobility::/core/l10n.lua"

local M = {}

local function readable(t) return type(t) == "table" end

-- the texts' run-time keys (aom_window's: this window's), per event and
-- field: "event_<event>_<field>"
local ID = "aom_window"
-- field -> its part of the key (lower case: registry.NAME_PATTERN)
-- (buttonTooltip: whose words the button quotes, as the era texts' own,
-- view.lua's buttonTip)
local FIELDS = { title = "title", artCredit = "art_credit", button = "button", buttonTooltip = "button_tip",
	background = "background", game = "game" }
local function textKey(event, field)
	return text.runtimeKey(ID, "event_" .. tostring(event) .. "_" .. FIELDS[field])
end

-- the strawberries feature's slice: the monthly look's record (auto). A
-- demand it recorded, or its first notice sent (announced; farmEver in
-- saves of the prototype), means strawberries are in this game. A farm
-- alone is not enough: the farm stands first and the demand may wait a
-- month for a town the rules allow, and the window says a town now asks
-- for them (it comes with the demand, at most a month later).
local function strawberriesIntroduced(s)
	local a = readable(s) and s.auto or nil
	if not readable(a) then return false end
	return a.announced == true or a.farmEver == true or a.town ~= nil
end

-- The super express event's picture: the one place it is named (the
-- strawberries' sits beside its feature the same way). Its licence is
-- still to be settled: nil here takes the picture and its credit out.
M.SUPER_ART = "hummer_age_of_mobility::/features/express_fare/event_art.tga"

-- express_fare's slice: its monthly rating's thresholds (th) carry the
-- year rated; the super tier is open from express_fare's SUPER_YEAR (the
-- same test the rating makes, so the window and the tier come together:
-- in a game started later, at the first month's rating)
local function superExpressIntroduced(s)
	local th = readable(s) and s.th or nil
	if not readable(th) then return false end
	local ok, model = pcall(require, "hummer_age_of_mobility::/features/express_fare/model.lua")
	if not ok or not readable(model) then return false end
	return model.superOpen(th.year) == true
end

M.LIST = {
	strawberries = {
		feature = "strawberries",
		textPath = "hummer_age_of_mobility::/features/strawberries/event_text.lua",
		-- the picture when the text names none of the mod's own (a draft
		-- pasted in as it is names its file outside the mod)
		art = "hummer_age_of_mobility::/features/strawberries/event_art.tga",
		introduced = strawberriesIntroduced,
	},
	-- the super express tier's opening (D-20261121-01): express_fare's;
	-- off, no window (and its slice is emptied)
	super_express = {
		feature = "express_fare",
		textPath = "hummer_age_of_mobility::/features/express_fare/event_text.lua",
		-- the picture (M.SUPER_ART; nil: none)
		art = M.SUPER_ART,
		introduced = superExpressIntroduced,
	},
	-- the container yard and ships of 1966 (ship rework stage 2,
	-- D-20261123-21): ship_rework's slice keeps the game year
	-- (ship_rework/event.lua); off, no window (and its slice is emptied).
	-- The picture sits beside its feature, as the strawberries' does
	container = {
		feature = "ship_rework",
		textPath = "hummer_age_of_mobility::/features/ship_rework/event_text.lua",
		art = "hummer_age_of_mobility::/features/ship_rework/event_art.tga",
		introduced = function(s) return require("hummer_age_of_mobility::/features/ship_rework/event.lua").introduced(s) end,
	},
	-- the PCC cars of 1945 (D-20261130-10): vehicle_emissions' slice keeps
	-- the game year (vehicle_emissions/event.lua); off, no window. The
	-- picture sits beside its feature, as the container's does
	pcc = {
		feature = "vehicle_emissions",
		textPath = "hummer_age_of_mobility::/features/vehicle_emissions/event_text.lua",
		art = "hummer_age_of_mobility::/features/vehicle_emissions/event_art.tga",
		introduced = function(s) return require("hummer_age_of_mobility::/features/vehicle_emissions/event.lua").introduced(s) end,
	},
}
-- the order two due events open in (one at a time)
M.ORDER = { "strawberries", "super_express", "container", "pcc" }

-- the order of the years they come in (the buttons that open them again)
M.BY_YEAR = { "strawberries", "pcc", "container", "super_express" }

function M.valid(key) return type(key) == "string" and M.LIST[key] ~= nil end

-- The first event due, or nil. isOn(id) / peek(id): ctx's; seenGame: the
-- save's marks (aom_window's s.events), seenGui: this GUI session's
-- (shown, not closed yet: no second opening before the save has the mark).
function M.due(isOn, peek, seenGame, seenGui)
	seenGame = readable(seenGame) and seenGame or {}
	seenGui = readable(seenGui) and seenGui or {}
	for _, key in ipairs(M.ORDER) do
		local e = M.LIST[key]
		if not seenGame[key] and not seenGui[key] and isOn(e.feature) == true then
			local ok, s = pcall(peek, e.feature)
			if ok and e.introduced(s) then return key end
		end
	end
	return nil
end

-- The events that have come in this game and whose feature is on, by year,
-- seen or not (isOn, peek: ctx's)
function M.past(isOn, peek)
	local out = {}
	for _, key in ipairs(M.BY_YEAR) do
		local e = M.LIST[key]
		if isOn(e.feature) == true then
			local ok, s = pcall(peek, e.feature)
			if ok and e.introduced(s) then out[#out + 1] = key end
		end
	end
	return out
end

-- the event's text table (event_text.lua); nil when it cannot be loaded
function M.text(key)
	local e = M.LIST[key]
	if not e then return nil end
	local ok, t = pcall(require, e.textPath)
	return ok and readable(t) and t or nil
end

-- a text field in lang (core/text.lua pick: the translation file, then
-- the table's own, then en); nil for no text
local function pick(t, lang, k)
	if type(t) == "string" then return t end
	if not readable(t) then return nil end
	return text.pick(t, lang, k)
end

-- the game lines in lang: { ja = {lines}, en = {lines} }'s, or another
-- language's from its translation file (the lines joined by "\n"; one
-- with another number of lines than the English is not used, as the
-- lines go by position with gameNeeds)
local function pickLines(t, lang, k)
	if not readable(t) then return nil end
	if l10n.KNOWN[lang] and not l10n.SOURCE[lang] and readable(t.en) then
		local s = l10n.lookup(lang, k, table.concat(t.en, "\n"))
		if s then
			local ls = {}
			for x in (s .. "\n"):gmatch("(.-)\n") do ls[#ls + 1] = x end
			if #ls == #t.en then return ls end
		end
	end
	local own = l10n.KNOWN[lang] and t[lang] or nil
	if readable(own) then return own end
	return t.en
end

-- every event's texts as { key = { ja, en } } (the game lines joined by
-- "\n"), for aom_window's F.runtimeStrings; a text that cannot be loaded
-- is left out
function M.runtimeStrings()
	local out = {}
	for _, ev in ipairs(M.ORDER) do
		local t = M.text(ev)
		if t then
			for f, part in pairs(FIELDS) do
				local v = t[f]
				if f ~= "game" and readable(v) and type(v.ja) == "string" and v.ja ~= "" and type(v.en) == "string" and v.en ~= "" then
					out["event_" .. ev .. "_" .. part] = { ja = v.ja, en = v.en }
				end
			end
			if readable(t.game) and readable(t.game.ja) and readable(t.game.en) then
				out["event_" .. ev .. "_game"] = { ja = table.concat(t.game.ja, "\n"), en = table.concat(t.game.en, "\n") }
			end
		end
	end
	return out
end

local function nonEmpty(s) return type(s) == "string" and s ~= "" and s or nil end

-- the buttons that open them again: { { key, label (the event's title) } }
function M.buttons(isOn, peek, lang)
	local out = {}
	for _, key in ipairs(M.past(isOn, peek)) do
		local t = M.text(key)
		local title = t and nonEmpty(pick(t.title, lang, textKey(key, "title")))
		if title then out[#out + 1] = { key = key, label = title } end
	end
	return out
end

-- The event's window as data, in the era popup's shape (view.popup):
--   { event, title, heading, image, imageCredit, sections = { background,
--     systems (the game lines) }, sources = {} (only the picture's credit
--     is shown), button, buttonTip (the text's buttonTooltip, with its own
--     button only), pending }
-- input: lang, ui(key) (the window's own words, tabs.UI), event (the key),
-- text (the text table; not a table: event_text.lua), pending (the event due: marked
-- seen when the window closes), isOn (ctx.isOn: a game line whose feature
-- in the text's gameNeeds is off is left out, as the era popup leaves out
-- the lines of features that are off; nil: every line). nil for an unknown
-- event or no text.
function M.popup(input)
	local key0 = input.event
	if not M.valid(key0) then return nil end
	local e = M.LIST[key0]
	local t = readable(input.text) and input.text or M.text(key0)
	if not readable(t) then return nil end
	local lang, ui = input.lang, input.ui
	local title = nonEmpty(pick(t.title, lang, textKey(key0, "title")))
	if not title then return nil end
	local ownButton = nonEmpty(pick(t.button, lang, textKey(key0, "button")))
	local p = {
		event = key0,
		-- the title bar (the era popup's says "Era introduction")
		title = ui("event_title"),
		heading = title,
		image = (type(t.art) == "string" and t.art:find("^hummer_age_of_mobility::/")) and t.art or e.art,
		imageCredit = nil,
		sections = {},
		sources = {},
		button = ownButton or ui("close"),
		pending = input.pending == key0 and key0 or nil,
	}
	-- the tooltip goes with the text's own button: none on the plain close
	if ownButton then p.buttonTip = nonEmpty(pick(t.buttonTooltip, lang, textKey(key0, "buttonTooltip"))) end
	-- the credit goes with the picture: none without one
	if p.image then p.imageCredit = nonEmpty(pick(t.artCredit, lang, textKey(key0, "artCredit"))) end
	local bg = nonEmpty(pick(t.background, lang, textKey(key0, "background")))
	if bg then p.sections[#p.sections + 1] = { key = "background", label = ui("background"), lines = { bg } } end
	local game = readable(t.game) and pickLines(t.game, lang, textKey(key0, "game")) or nil
	local needs = readable(t.gameNeeds) and t.gameNeeds or {}
	local lines = {}
	for i, l in ipairs(readable(game) and game or {}) do
		local need = needs[i]
		local on = type(need) ~= "string" or type(input.isOn) ~= "function" or input.isOn(need) == true
		if on and nonEmpty(l) then lines[#lines + 1] = l end
	end
	if #lines > 0 then p.sections[#p.sections + 1] = { key = "systems", label = ui("systems"), lines = lines } end
	return p
end

return M
