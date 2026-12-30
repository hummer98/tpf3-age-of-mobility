-- What the player is told of a big event, as plain data: the offer's window
-- (laid out by heritage_train/petition_ui.lua), the papers of the opening,
-- the closing and the calling off (the AoM window's extra editions,
-- aom_window/paper_ui.lua) and the rows on top of its era tab. No game call
-- in here: what is read comes in (expo.lua, status.lua).
local kinds = require "hummer_age_of_mobility::/features/expo/kinds.lua"
local logic = require "hummer_age_of_mobility::/features/expo/logic.lua"
local months = require "hummer_age_of_mobility::/features/expo/months.lua"
local status = require "hummer_age_of_mobility::/features/expo/status.lua"
local words = require "hummer_age_of_mobility::/features/expo/words.lua"
local number = require "hummer_age_of_mobility::/core/number.lua"
local text = require "hummer_age_of_mobility::/core/text.lua"

local M = {}

local ID = "expo"

-- The offer's window and what it talks with, every event with its kind (as
-- heritage_train/petition.lua has them): to the game script, as commands ...
M.UI_ID = "hummer_age_of_mobility"
M.CHOOSE = "expo.choose"
M.SEEN = "expo.seen"
M.LOOK = "expo.look"
-- ... to the GUI script ...
M.READ = "expo.offer_read"
M.STATE = "expo.offer_state"
-- ... from it ...
M.SHOW = "expo.offer_show"
-- ... and by hand (dev_tests): { kind, act = "open" / "accept" / "decline" /
-- "close", sample = true or { town, free, still }: shown without an offer }
M.TEST = "expo.offer_test"

-- a text of the kind; what it is filled with after its name
local function say(k, lang)
	return function(name, ...)
		local key = words.key(k.id, name)
		return text.fill(text.runtime(ID, key, words.runtime[key], lang), ...)
	end
end

-- sentences as one paragraph
local function paragraph(lang, list) return table.concat(list, text.isCjk(lang) and "" or " ") end

------------------------------------------------------------------------
-- the offer
------------------------------------------------------------------------

function M.waits(rec) return type(rec) == "table" and rec.phase == "offer" end

-- input: { lang, title (the window's), date (as text), free (the hall needs
-- no materials), falls (the town's reputation can be taken), tab (the AoM
-- window is there to choose from later), materials (world.lua materials;
-- none, or nil: nothing is said of them) }
function M.offer(k, rec, input)
	local lang, town = input.lang, rec.townName
	local w, s = say(k, lang), status.of(k, rec)
	-- a cargo without a name has its icon beside the figure
	local materials = {}
	for i, m in ipairs(input.materials or {}) do
		local amount = number.whole(m.amount, lang)
		materials[i] = { cargo = m.cargo, name = m.name, icon = m.icon, amount = m.amount, text = m.name and m.name .. " " .. amount or amount }
	end
	return {
		title = input.title, sub = w("kind"), date = input.date, head = w("offer_head"), subhead = w("offer_sub", town),
		body = w("offer_body", town, months.text(s.opens, lang)),
		materials = #materials > 0 and { title = w("materials"), list = materials } or nil,
		keep = { text = w("accept"), enabled = true, note = paragraph(lang, {
			w(input.free and "note_free" or "note_place", town), w("note_grow", town), w(input.falls and "note_fail" or "note_fail_only", town) }) },
		force = { text = w("decline"), note = w("decline_note") },
		later = input.tab and w("later", months.text(s.answerBy, lang)) or nil,
		-- (the game script does what is pressed at once: nothing is waited
		-- for or refused, heritage_train/petition_window.lua)
		asked = false, refused = 0,
	}
end

-- an offer for a test view, in the year the kind's could come
function M.sampleOffer(k, sample)
	local month = k.tuning.offerFrom * 12 + 2
	return logic.offer(k, 0, type(sample.town) == "string" and sample.town or "Aytown", month)
end

------------------------------------------------------------------------
-- the papers
------------------------------------------------------------------------

M.PAPERS = { open = true, closed = true, cancelled = true }
M.ORDER = {}
for _, k in ipairs(kinds.LIST) do
	for _, paper in ipairs({ "open", "closed", "cancelled" }) do M.ORDER[#M.ORDER + 1] = k.id .. "_" .. paper end
end

-- A paper's key, under which it is marked seen in the save. Another offer
-- within one game, which only a test makes, has papers of its own
function M.key(k, rec, paper)
	return k.id .. "_" .. paper .. ((rec.n or 1) > 1 and ":" .. rec.n or "")
end

-- the kind and the paper of a key, and which offer's; nil for another key
function M.parse(key)
	if type(key) ~= "string" then return nil end
	local id, paper, n = key:match("^(%l+)_(%l+):?(%d*)$")
	local k = kinds.byId[id]
	if not k or not M.PAPERS[paper] then return nil end
	return k, paper, tonumber(n) or 1
end

function M.valid(key) return M.parse(key) ~= nil end

local function recordOf(slice, k)
	return logic.clean(type(slice) == "table" and type(slice.kinds) == "table" and slice.kinds[k.id] or nil)
end

-- the first paper not shown yet, of where each kind is now: one that has
-- been overtaken (loaded without the AoM window) is not told any more
function M.due(slice, seenGame, seenGui)
	seenGame = type(seenGame) == "table" and seenGame or {}
	seenGui = type(seenGui) == "table" and seenGui or {}
	for _, k in ipairs(kinds.LIST) do
		local rec = recordOf(slice, k)
		if rec and M.PAPERS[rec.phase] then
			local key = M.key(k, rec, rec.phase)
			if not seenGame[key] and not seenGui[key] then return key end
		end
	end
	return nil
end

-- whether the paper has come in this game, seen or not
function M.come(slice, key)
	local k, paper, n = M.parse(key)
	local rec = k and recordOf(slice, k)
	return rec ~= nil and rec ~= false and (rec.n or 1) == n and type(rec.days) == "table" and rec.days[paper] ~= nil
end

-- the record a test view shows. v: { town, visitors, xp, from, to (levels),
-- removed, fell (false: the reputation did not) }
local function sampleRecord(k, paper, v)
	local rec = M.sampleOffer(k, v)
	local visitors = logic.finite(v.visitors) and v.visitors or 12345
	rec.phase, rec.closesAt, rec.closed = paper, rec.opensAt + k.tuning.openMonths, rec.opensAt + k.tuning.openMonths
	rec.visitors, rec.xp = visitors, logic.finite(v.xp) and v.xp or visitors * k.tuning.experience
	rec.levelFrom, rec.levelTo, rec.how = tonumber(v.from) or 5, tonumber(v.to) or 7, v.removed == true and "removed" or "time"
	rec.fell = v.fell ~= false and { from = 0.8, to = 0.4 } or nil
	local d = logic.ym(paper == "closed" and rec.closed or rec.opensAt)
	rec.days = { [paper] = { y = d.y, m = d.m, d = 1 } }
	return rec
end

local body = {}

function body.open(w, _s, input)
	local out = { w("open_body") }
	if input.noStop then out[2] = w("stop") end
	return out
end

function body.closed(w, s, input)
	local out = {}
	if s.visitors > 0 then out[1] = w("closed_xp", s.townName, number.whole(s.experience, input.lang)) end
	if s.levels then out[#out + 1] = w("closed_level", s.levels.from, s.levels.to) end
	out[#out + 1] = w(s.removed and "closed_removed" or "closed_stays")
	return { paragraph(input.lang, out) }
end

function body.cancelled(w, s, input)
	local out = { w("cancelled_body", s.townName) }
	local function percent(v) return number.percent(math.floor(v * 100 + 0.5), input.lang) end
	if s.reputation then out[2] = w("cancelled_fell", s.townName, percent(s.reputation.from), percent(s.reputation.to)) end
	return { paragraph(input.lang, out) }
end

-- The window of the paper input.event in the era popup's shape (as
-- aom_window/extras.lua popup); nil when the save has none such.
-- input: lang, title (the window's), event, slice (the feature's), live(k,
-- rec) (readout.lua live), dateText(day), pending (the key due), test (a test
-- view: sampleRecord's v, noStop)
function M.popup(input)
	local k, paper, n = M.parse(input.event)
	if not k then return nil end
	local rec, live
	if input.test then
		rec, live = sampleRecord(k, paper, input.test), input.live(k, nil)
	else
		rec = recordOf(input.slice, k)
		if not rec or rec.phase ~= paper or (rec.n or 1) ~= n then return nil end
		live = input.live(k, rec)
	end
	local s, w = status.of(k, rec, live), say(k, input.lang)
	local none = paper == "closed" and s.visitors == 0
	local sub = none and w("closed_none") or w(paper .. "_sub", paper == "closed" and number.whole(s.visitors, input.lang) or s.townName)
	local noStop = s.noStop
	if input.test then noStop = input.test.noStop == true end
	return {
		event = input.event,
		title = input.title,
		heading = w("kind"),
		paper = { form = "words", date = input.dateText(type(rec.days) == "table" and rec.days[paper] or {}), headline = w(paper .. "_head"), subhead = sub },
		sections = { { key = "background", lines = body[paper](w, s, { lang = input.lang, noStop = noStop }) } },
		sources = {},
		button = w(paper .. "_button"),
		pending = input.pending == input.event and input.event or nil,
	}
end

------------------------------------------------------------------------
-- the rows of the era tab
------------------------------------------------------------------------

-- months the row of a closed event stays
M.ROW_MONTHS = 12

-- { text, lines (more of it), warn (what the player can do something about),
-- button, choose (the kind the button is for) }; nil for none. month: the
-- calendar's now
function M.row(k, rec, live, month, lang)
	rec = logic.clean(rec)
	local s, w = status.of(k, rec, live), say(k, lang)
	if not s then return nil end
	local p, town = s.stage, s.townName
	if p == "offer" then
		return { text = w("row_offer", town, months.text(s.answerBy, lang)), button = w("row_button"), choose = k.id }
	elseif p == "prep" then
		local h = s.hall.state
		local line = h == "none" and w("row_none") or h == "complete" and w("row_complete")
			or h == "building" and s.hall.percent and w("row_building", number.percent(s.hall.percent, lang)) or nil
		return { text = w("row_prep", town, months.text(s.opens, lang)), lines = { line }, warn = s.noStop and w("stop") or nil }
	elseif p == "open" then
		return { text = w("row_open", town, months.text(s.closes, lang)),
			lines = { w("row_figures", number.whole(s.visitors, lang), number.whole(s.experience, lang)) }, warn = s.noStop and w("stop") or nil }
	elseif p == "closed" and rec.closed and month and month - rec.closed < M.ROW_MONTHS then
		return { text = w("row_closed", town, number.whole(s.visitors, lang), number.whole(s.experience, lang)) }
	end
	return nil
end

-- every kind's; live(k, rec) as popup's
function M.rows(slice, live, month, lang)
	local out = {}
	for _, k in ipairs(kinds.LIST) do
		local rec = recordOf(slice, k)
		out[#out + 1] = rec and M.row(k, rec, (rec.phase == "prep" or rec.phase == "open") and live(k, rec) or nil, month, lang) or nil
	end
	return out
end

return M
