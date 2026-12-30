-- What the AoM window shows, as plain data (no api, no react): the GUI
-- script builds it on the main thread (aom_window.lua gui.handleEvent) and
-- the window only lays it out (ui.lua). Everything here is testable alone.
-- Two shapes: the AoM window (M.snapshot: the welcome and rule tabs, the
-- era tab with its decade buttons) and the era popup (M.popup: one
-- decade's introduction, its own window, opened by a new decade or a
-- decade button).
local petition = require "hummer_age_of_mobility::/features/heritage_train/petition.lua"
local tabs = require "hummer_age_of_mobility::/features/aom_window/tabs.lua"
local about = require "hummer_age_of_mobility::/features/aom_window/about.lua"
local priceIndex = require "hummer_age_of_mobility::/core/price_index.lua"
local text = require "hummer_age_of_mobility::/core/text.lua"
local number = require "hummer_age_of_mobility::/core/number.lua"
local l10n = require "hummer_age_of_mobility::/core/l10n.lua"
local hints = require "hummer_age_of_mobility::/features/aom_window/hints.lua"
local agingModel = require "hummer_age_of_mobility::/features/vehicle_aging/model.lua"
local vehicleNames = require "hummer_age_of_mobility::/features/aom_window/vehicle_names.lua"
local statsView = require "hummer_age_of_mobility::/features/aom_window/stats_view.lua"
local textWidth = require "hummer_age_of_mobility::/features/aom_window/text_width.lua"
local valuesView = require "hummer_age_of_mobility::/features/aom_window/values_view.lua"

local M = {}

M.ID = "aom_window"
-- the id of fireGuiScriptEvent / makeScriptingSendEventCmd; event names
-- carry the feature id (CONTRIBUTING)
M.UI_ID = "hummer_age_of_mobility"
M.EV_READ = "aom_window.read"     -- window -> GUI script: the snapshot ({ popup = true, decade }: the popup's)
M.EV_SEEN = "aom_window.seen"     -- window / popup -> game script: welcome / decade / event closed
M.EV_SHOWN = "aom_window.shown"   -- window / popup -> GUI script: opened on the welcome / a decade
M.EV_TICK = "aom_window.tick"     -- GUI script -> react: refresh (feature on)
M.EV_SHOW = "aom_window.show"     -- GUI script -> react: open the popup on a decade / the window on the welcome;
                                  -- { event = key }: a one-off event (events.lua), after any decade;
                                  -- { event = key, test = true }: that event by hand (dev_tests on), nothing marked;
                                  -- { hint = key }: a rule hint (hints.lua), last of all;
                                  -- { hint = key, test = true }: that hint by hand (dev_tests on), nothing marked;
                                  -- { tab, page, from, open, record }: a test view (window.script.lua testView), sent by hand only,
                                  -- taken only with the development test tools on (dev_tests)
M.EV_HINTS = "aom_window.hints"   -- the welcome page's check -> game script: { on } (the rule hints' switch)
-- test events sent by hand (dev_tests on), relayed by the AoM button to the
-- game script (dev_tests/switch.lua RELAYED): a hint's seen mark cleared
-- ({ hint = key | "all" }), the switch set ({ on = true | false })
M.EV_HINT_RESET = "aom_window.hint_reset"
M.EV_HINTS_SET = "aom_window.hints_set"
-- this decade's row in the expected-speed tables, in every language: the
-- English font (Lato) has no ▶ / ▼ / ▲ and no ideographic space (they come
-- out as tofu), so an arrow both Lato and Noto CJK carry, and ASCII spaces
-- about as wide as "→ " in Lato (→ 1.0 em + space 0.26 em = 5 spaces) so
-- the other rows' years line up roughly with the marked one
M.NOW_MARK = "→ "
M.NOW_PAD = "     "
-- a test event sent by hand (dev_tests on), relayed the same way: marks
-- seen as closing them would ({ welcome = true, era = true, hint = key,
-- event = key }, each optional; era: the decade due, else this year's;
-- event: a one-off event or an extra edition that has come), so an automated
-- in-game test that cannot click gets past the welcome and the decade to
-- a hint, and can see a hint closed once stay closed
M.EV_SEEN_TEST = "aom_window.seen_test"
-- by hand too (dev_tests on), relayed: the company records' reading times
-- set to zero (company_look.lua zero), for a measurement of its own
M.EV_LOOK_RESET = "aom_window.look_reset"
M.EV_HIDE = "aom_window.hide"     -- by hand only (a test event, dev_tests on or off): closes the window and the era popup, marks nothing
                                  -- ({ window = true } / { popup = true } / { hint = true }: that one only)
                                  -- a hidden welcome is not "closed" to the GUI script: no era popup comes by
                                  -- itself until a load (the popup's test view still opens one)

-- The statistics tab (D-20261215-11, stats_view.lua):
-- the window tells the GUI script that it shows the tab or no longer does
-- ({ open, filter }: the tab on screen, the filter chosen), so the GUI
-- reader (stats_live.lua) reads only while it is seen
M.EV_STATS = "aom_window.stats"
-- GUI script -> react: the reader has new figures, read the snapshot again
M.EV_STATS_READY = "aom_window.stats_ready"
-- test events sent by hand (dev_tests on), as the test views: choose the
-- filter ({ filter = "all" | "ROAD" | ... }), press a line's button of
-- table 3 ({ list = "losing" | "top", row = n })
M.EV_STATS_FILTER = "aom_window.stats_filter"
M.EV_STATS_LINE = "aom_window.stats_line"
M.STATS_TAB = tabs.STATS.key

-- the welcome tab's key (tabs.INTRO.key)
M.INTRO_TAB = tabs.INTRO.key
-- the About page's key: the tab of the AoM tag (ui.lua windowHeader),
-- snap.about, not one of snap.tabs, so the window still opens on the
-- welcome or a rule tab and the tabs keep their order (D-20261118-22)
M.ABOUT_TAB = "about"

-- the rows of each of the era popup's vehicle lists shown folded
M.POPUP_VEHICLES = 5

-- the six ratings of a town (values_view.lua)
M.RATINGS = valuesView.RATINGS

-- deep equality of two snapshots (plain tables, strings, numbers, booleans)
function M.same(a, b)
	if a == b then return true end
	if type(a) ~= "table" or type(b) ~= "table" then return false end
	for k, v in pairs(a) do
		if not M.same(v, b[k]) then return false end
	end
	for k in pairs(b) do
		if a[k] == nil then return false end
	end
	return true
end

function M.fill(s, ...)
	local args = { ... }
	return (tostring(s):gsub("{(%d)}", function(i) return tostring(args[tonumber(i)] or "") end))
end

------------------------------------------------------------------------
-- line breaking
------------------------------------------------------------------------

-- UTF-8 characters of s with their width (2 for anything outside ASCII)
local function chars(s)
	local out = {}
	for ch in tostring(s):gmatch("[%z\1-\127\194-\244][\128-\191]*") do
		out[#out + 1] = { ch, #ch == 1 and 1 or 2 }
	end
	return out
end

-- s as a TextView's text, "" for nil.
-- The text goes out unbroken: the game wraps it (textAutoWrap in
-- window.css.lua / era_popup.css.lua) at the TextView's width, measured
-- with the real glyphs. Breaking it here by a character count left the
-- welcome text in the left 70 % of the window at 1.5x UI scale (the
-- count cannot know the font's width; decision 2026-11-16).
function M.text(s)
	if s == nil then return "" end
	return tostring(s)
end

-- s broken into lines of at most width (in half-width units): at a space
-- where there is one in reach, else anywhere (Japanese has no spaces).
-- Existing line breaks stay. Never raises; "" for nil; unbroken without
-- a width. Not used for the window's text any more (M.text).
function M.wrap(s, width)
	if s == nil then return "" end
	if not tonumber(width) then return tostring(s) end
	local out = {}
	for para in (tostring(s) .. "\n"):gmatch("(.-)\n") do
		local cs = chars(para)
		local line, w, lastSpace = {}, 0, nil
		local i = 1
		while i <= #cs do
			local c = cs[i]
			if w + c[2] > width and #line > 0 then
				if lastSpace and lastSpace > 1 then
					-- back to the last space: the word goes to the next line
					local keep = {}
					for j = 1, lastSpace - 1 do keep[j] = line[j] end
					out[#out + 1] = table.concat(keep)
					local rest, rw = {}, 0
					for j = lastSpace + 1, #line do
						rest[#rest + 1] = line[j]
						rw = rw + (#line[j] == 1 and 1 or 2)
					end
					line, w = rest, rw
				else
					out[#out + 1] = table.concat(line)
					line, w = {}, 0
				end
				lastSpace = nil
				-- a space at the start of a line is dropped
				if c[1] == " " and #line == 0 then i = i + 1 end
			else
				line[#line + 1] = c[1]
				w = w + c[2]
				if c[1] == " " then lastSpace = #line end
				i = i + 1
			end
		end
		out[#out + 1] = table.concat(line)
	end
	return table.concat(out, "\n")
end

------------------------------------------------------------------------
-- the welcome page
------------------------------------------------------------------------

-- Whether this save gets the welcome page, decided once by the game script
-- (own.welcome is then set and never decided again): "due" for a new game
-- or a save AoM is added to, "skip" for a save AoM was in before this
-- version (the window has marked a decade seen, or era_and_region recorded
-- its region in an earlier year), nil while that cannot be told yet (no
-- year to compare the record with).
function M.welcomeDecision(own, era, year)
	if type(own) == "table" and own.seen ~= nil then return "skip" end
	local recorded = type(era) == "table" and tonumber(era.recordedYear) or nil
	if recorded then
		year = tonumber(year)
		if not year then return nil end
		if recorded < year then return "skip" end
	end
	return "due"
end

-- The banner on top of the welcome's first page (a band of the mod's
-- official picture with its title; made by an external script). TGA
-- like base's GUI pictures, 2072x400 px: 2x the page's 1036 x 200 units
-- (window.css.lua aom-banner), sharp up to 2x UI scale. One picture for
-- every language: the logo is the mod's name, the heading under it says
-- it in the player's language. Without a path the page is text only. A
-- path the game cannot load is a "Texture error" warning in its log, not
-- a crash; what it then draws (nothing or a placeholder) is not checked
-- in the game yet, but the CSS caps it at 1036 x 200, so the window keeps
-- its size and the text still shows under it. Kept beside the feature's
-- code (content/features/aom_window/) so commit_feature.sh takes it along.
M.WELCOME_IMAGE = "hummer_age_of_mobility::/features/aom_window/welcome_header.tga"

-- The welcome tab: { key, title, pages = { { blocks, label } }, blocks }
-- (blocks: the first page's, for readers of a plain tab). A paragraph
-- with needs only while one of those features is on; an empty page goes.
-- The first page starts with the banner ({ kind = "image", path }). A
-- background paragraph (bg) whose text is missing is left out. A small
-- heading (sub) comes with the first paragraph shown under it, so none
-- stands over nothing and a page of headings alone goes too. A check
-- (check = "hints": the rule hints' switch) is { kind = "check", key,
-- label, note, value = input.hintsOn }.
function M.introTab(input, ui)
	local intro = tabs.INTRO
	local backgrounds = M.backgroundsOf(input)
	local pages = {}
	for i, page in ipairs(intro.pages) do
		local blocks = {}
		-- the small heading waiting for its first paragraph
		local pending = nil
		for j, p in ipairs(page.paras) do
			local on = p.needs == nil
			for _, id in ipairs(p.needs or {}) do
				if input.isOn(id) == true then on = true end
			end
			if p.sub then
				pending = { kind = "sub", text = M.text(input.tr(M.ID, tabs.introKey(i, j), p.sub)) }
			elseif on then
				local before = #blocks
				if p.check == "hints" then
					local function t(k) return input.tr(M.ID, hints.stringKey(k), hints.TEXTS[k]) end
					blocks[#blocks + 1] = { kind = "check", key = p.check, label = t("check"), note = t("check_note"), value = input.hintsOn ~= false }
				elseif p.bg then
					local t = tabs.bgText(p.bg, backgrounds)
					if t then blocks[#blocks + 1] = { kind = "why", text = M.text(input.tr(M.ID, tabs.bgKey(p.bg), t)) } end
				elseif p.cond then
					local cond = M.text(input.tr(M.ID, tabs.introKey(i, j) .. "_cond", p.cond))
					local res = M.text(input.tr(M.ID, tabs.introKey(i, j) .. "_res", p.res))
					blocks[#blocks + 1] = { kind = "rule", cond = cond, res = res, arrow = ui("rule_arrow"), text = cond .. " " .. ui("rule_arrow") .. " " .. res }
				else
					local s = input.tr(M.ID, tabs.introKey(i, j), p)
					blocks[#blocks + 1] = { kind = "p", text = M.text(p.item and (text.bullet(input.lang) .. s) or s) }
				end
				if pending and #blocks > before then
					table.insert(blocks, before + 1, pending)
					pending = nil
				end
			end
		end
		if #blocks > 0 then
			if page.heading then table.insert(blocks, 1, { kind = "h", text = input.tr(M.ID, tabs.introKey(i), page.heading) }) end
			pages[#pages + 1] = { blocks = blocks }
		end
	end
	for i, page in ipairs(pages) do page.label = M.fill(ui("page_count"), i, #pages) end
	if pages[1] and type(M.WELCOME_IMAGE) == "string" and M.WELCOME_IMAGE ~= "" then
		table.insert(pages[1].blocks, 1, { kind = "image", path = M.WELCOME_IMAGE })
	end
	return { key = intro.key, title = input.tr(M.ID, "tab_" .. intro.key, intro.title), pages = pages, blocks = pages[1] and pages[1].blocks or {} }
end

-- The approved background paragraphs the window shows: input.backgrounds
-- when given (false: none, as when the file is missing), else the file
-- tabs.lua loaded (nil when it is missing)
function M.backgroundsOf(input)
	if input.backgrounds == false then return nil end
	if type(input.backgrounds) == "table" then return input.backgrounds end
	return tabs.BACKGROUNDS
end

------------------------------------------------------------------------
-- the era introductions
------------------------------------------------------------------------

-- The decade the window opens on by itself, or nil: the newest decade
-- era_and_region recorded for the window (pending), when neither the game
-- script (seenGame, saved: no second opening after a load) nor this GUI
-- session (seenGui: no second opening before the game script has the
-- answer) has shown it.
function M.showDue(pending, seenGame, seenGui)
	local d = type(pending) == "table" and tonumber(pending.decade) or nil
	if not d then return nil end
	if d <= (tonumber(seenGame) or -math.huge) or d <= (tonumber(seenGui) or -math.huge) then return nil end
	return d
end

-- The decades the era tab's buttons open: every written decade from the
-- first one (1900s) up to this year's, so a game begun in 1950 can read
-- the past too (D-20261127-15). Not cut at the save's recordedYear.
-- nil year: none.
function M.decades(year, texts, region)
	local now = region.decade(year)
	if not now then return {} end
	local out = {}
	for d = texts.FIRST_DECADE, math.min(now, texts.LAST_DECADE), 10 do
		out[#out + 1] = d
	end
	return out
end

local function lines(s)
	local out = {}
	if type(s) ~= "string" or s == "" then return out end
	for l in (s .. "\n"):gmatch("(.-)\n") do
		if l ~= "" then out[#out + 1] = l end
	end
	return out
end

-- The automatic new-vehicle lines of a decade (texts.lua impacts.vehicles,
-- made by an external tool) without what this game
-- does not have: they list base's and the official mods' vehicles, so an
-- official mod not installed showed its vehicles, and a sale end that a mod
-- removed (Vehicles No End Year) was still told.
--   src     the texts' Japanese lines (the keys of models.meta)
--   lines   the same lines as shown (translated; one per source line)
--   lang    a sale-end line left with fewer names is made again in this
--           language, as era_vehicles.lua endLine does (the names:
--           vehicle_names.lua)
--   models  { meta = era_vehicle_models.lua, look = function(name) ->
--           found (true / false / nil: cannot tell), yearTo }
-- A line without meta (written by hand, or texts newer than the models),
-- a list that does not match line for line, or no look: shown as it is.
-- A vehicle is left out only when the game surely lacks every model of it;
-- a sale end, when no model of it still ends that year.
-- the sale-end lines' words (this feature's run-time texts, M.runtimeStrings):
-- {1} the year, {2} the names (joined by the language's list mark) or the
-- one name of a row
M.ENDED = {
	line = { ja = "{1}年: 販売終了 — {2}", en = "{1}: off sale — {2}" },
	row = { ja = "{1}年: {2}", en = "{1}: {2}" },
}

local function endLine(year, names, lang)
	return text.fill(text.runtime(M.ID, "ended_line", M.ENDED.line, lang), year, table.concat(names, text.punct(lang, "list")))
end

-- a vehicle is there unless the game surely lacks every model of it
local function present(look, files)
	if type(files) ~= "table" or files[1] == nil then return true end
	for _, f in ipairs(files) do
		if look(f) ~= false then return true end
	end
	return false
end

-- a sale end still happens that year unless no model of it still ends then
local function stillEnds(look, files, year)
	if type(files) ~= "table" or files[1] == nil then return true end
	for _, f in ipairs(files) do
		local found, yearTo = look(f)
		if found == nil or (found and (yearTo == nil or yearTo == year)) then return true end
	end
	return false
end

-- the names of a sale-end line's meta, or nil when one cannot be made again
local function soundEnds(m)
	-- (no names at all: nothing to make again either)
	if not (type(m) == "table" and type(m.ends) == "table" and m.ends[1] ~= nil and tonumber(m.year)) then return nil end
	for _, e in ipairs(m.ends) do
		if not (type(e) == "table" and type(e.ja) == "string" and type(e.en) == "string") then return nil end
	end
	return m.ends
end

function M.vehicleLines(src, lines, lang, models)
	local meta = type(models) == "table" and models.meta or nil
	local look = type(models) == "table" and models.look or nil
	if type(meta) ~= "table" or type(look) ~= "function" or type(src) ~= "table" or type(lines) ~= "table" or #src ~= #lines then return lines end
	local out = {}
	for i, l in ipairs(lines) do
		local m = meta[src[i]]
		if type(m) ~= "table" then
			out[#out + 1] = l
		elseif type(m.ends) == "table" then
			-- a line whose names cannot be made again is shown as it is
			local ends, year = soundEnds(m), tonumber(m.year)
			local keep, all = {}, true
			for _, e in ipairs(ends or {}) do
				if stillEnds(look, e.files, year) then keep[#keep + 1] = vehicleNames.pick(e, lang) else all = false end
			end
			if all then out[#out + 1] = l
			elseif #keep > 0 then out[#out + 1] = endLine(year, keep, lang) end
		elseif present(look, m.files) then
			out[#out + 1] = l
		end
	end
	return out
end

-- The kind of vehicle, for its icon in the era popup (ui.lua
-- VEHICLE_ICONS): from the first model's folder (base's and the official
-- mods' vehicle/<kind>/, vehicle/road/<kind>/), else from the kind the
-- line names ("（機関車、…", "(locomotive, …"); nil when neither tells
local FOLDER_KIND = {
	train = "train", tram = "tram", bus = "bus", truck = "truck",
	ship = "ship", plane = "airplane", helicopter = "helicopter",
}
local TEXT_KIND = {
	["機関車"] = "train", ["電車"] = "train", ["気動車"] = "train", ["客車"] = "train", ["貨車"] = "train",
	["トラム"] = "tram", ["バス"] = "bus", ["トラック"] = "truck", ["船"] = "ship",
	["飛行機"] = "airplane", ["ヘリコプター"] = "helicopter",
	-- the English lines' (a translation that does not match line for line)
	locomotive = "train", ["electric train set"] = "train", ["diesel train set"] = "train",
	tram = "tram", bus = "bus", truck = "truck", ship = "ship", aircraft = "airplane", helicopter = "helicopter",
}
function M.vehicleKind(files, text)
	local f = type(files) == "table" and files[1] or nil
	if type(f) == "string" then
		local k = f:match("/vehicle/road/([%a_]+)/") or f:match("/vehicle/([%a_]+)/")
		if k and FOLDER_KIND[k] then return FOLDER_KIND[k] end
	end
	if type(text) == "string" then
		-- (plain finds: a byte set like [^、] would cut the kana too)
		local open = text:find("（", 1, true)
		local stop = open and text:find("、", open, true)
		local k = (open and stop) and text:sub(open + #"（", stop - 1) or text:match("%(([%a ]+),")
		if k and TEXT_KIND[k] then return TEXT_KIND[k] end
	end
	return nil
end

-- a sale end in the texts' lines (the Japanese source, or a line as shown)
local function isEndLine(s)
	return type(s) == "string" and (s:find("販売終了 — ", 1, true) ~= nil or s:find("off sale — ", 1, true) ~= nil)
end

-- one sold-out vehicle's line: its year and its name (the list's title
-- says they go off sale)
local function endRow(year, name, lang)
	return text.fill(text.runtime(M.ID, "ended_row", M.ENDED.row, lang), year, name)
end

-- The era popup's two vehicle lists (D-20261117-12, the UI design's
-- canvas 5): the new vehicles and the sale ends apart, one row a vehicle
-- with the kind for its icon: { new = { { kind, text } }, ended = { ... } }.
-- Same arguments and the same leaving out as M.vehicleLines; a sale end
-- of several names becomes one row a name (each with its own kind) where
-- the models tell the names, else one row as it is (kind nil).
function M.vehicleRows(src, lines, lang, models)
	local out = { new = {}, ended = {} }
	if type(lines) ~= "table" then return out end
	local meta = type(models) == "table" and models.meta or nil
	local look = type(models) == "table" and models.look or nil
	local matched = type(src) == "table" and #src == #lines
	local usable = matched and type(meta) == "table"
	for i, l in ipairs(lines) do
		local s = matched and src[i] or l
		local m = usable and meta[s] or nil
		if type(m) ~= "table" then m = nil end
		if (m and type(m.ends) == "table") or isEndLine(s) or isEndLine(l) then
			local ends = soundEnds(m)
			if ends then
				local year = tonumber(m.year)
				for _, e in ipairs(ends) do
					if type(look) ~= "function" or stillEnds(look, e.files, year) then
						out.ended[#out.ended + 1] = { kind = M.vehicleKind(e.files), text = endRow(year, vehicleNames.pick(e, lang), lang) }
					end
				end
			else
				out.ended[#out.ended + 1] = { text = l }
			end
		elseif not (m and type(look) == "function") or present(look, m.files) then
			out.new[#out.new + 1] = { kind = M.vehicleKind(m and m.files, s), text = l }
		end
	end
	return out
end

-- s, or nil when it is empty (a field left blank in a translation)
local function nonEmpty(s)
	if s == nil or tostring(s) == "" then return nil end
	return tostring(s)
end

-- One decade's introduction for the window: { decade, heading, title,
-- body, vehicles = { { kind, text } } (new), ended = { { kind, text } }
-- (off sale; M.vehicleRows), systems = {lines}, button, image, sources =
-- {titles}, borrowed, imageCredit (with the image), buttonTip (with the
-- button: whose words it quotes) }. The old layout (one { ja, en } text)
-- gives the body only. tr(id, key, fallback): the translated text
-- (core/text.lua get); width: of the lines (unbroken when nil: the game wraps them); show:
-- which run-time lines (texts.decadeText's show, by name: speeds = false
-- without the expected speed lines, emissions = false without the vehicle
-- emission lines, sensitivity / controls = true with the pollution
-- sensitivity / pollution control lines, boosts = true with the boost's
-- levels, cleanMaintenance / cleanDepot = true with the clean building
-- line, express = true with
-- express_fare's threshold lines, subsidy = true or a factor with
-- transit_subsidy's line; nil: the defaults); models: the game's models
-- for the new vehicles (M.vehicleRows; nil: every line shown).
function M.entry(d, eraSlice, lang, tr, texts, region, width, show, models)
	local function wrap(s) return M.wrap(s, width) end
	local r = region.current(eraSlice)
	local t, from = texts.decadeText(r, d, show, lang)
	if not t then return nil end
	local key = texts.eraKey(from, texts.clampDecade(d))
	local function regionName(x)
		local n = region.NAMES[x]
		return n and tr("era_and_region", texts.regionKey(x), n) or tostring(x)
	end
	local e = {
		decade = d,
		heading = M.fill(tr("era_and_region", "title_era", texts.titles.era), d, regionName(r)),
		vehicles = {}, ended = {}, systems = {}, sources = {},
	}
	local body = texts.body(t)
	if body then e.body = wrap(tr("era_and_region", key, body)) end
	if texts.isRich(t) then
		if type(t.title) == "table" then e.title = tr("era_and_region", key .. "_title", t.title) end
		if type(t.button) == "table" then e.button = tr("era_and_region", key .. "_button", t.button) end
		local imp = type(t.impacts) == "table" and t.impacts or {}
		for _, part in ipairs({ "vehicles", "systems" }) do
			local joined = texts.joinLines(imp[part])
			if joined then
				local ls = lines(tr("era_and_region", key .. "_" .. part, joined))
				if part == "vehicles" then
					-- rows with their kind (an icon each, no bullet), the
					-- sale ends in a list of their own (M.vehicleRows)
					local rows = M.vehicleRows(type(imp.vehicles) == "table" and imp.vehicles.ja or nil, ls, lang, models)
					for _, which in ipairs({ "new", "ended" }) do
						local into = which == "new" and e.vehicles or e.ended
						for _, r in ipairs(rows[which]) do into[#into + 1] = { kind = r.kind, text = wrap(r.text) } end
					end
				else
					for _, l in ipairs(ls) do
						e[part][#e[part] + 1] = wrap(l)
					end
				end
			end
		end
		for _, s in ipairs(type(t.sources) == "table" and t.sources or {}) do
			if type(s) == "table" and type(s.title) == "string" then e.sources[#e.sources + 1] = wrap(s.title) end
		end
		-- a picture only where the data names one, with its credit: the
		-- game's text is the only place the CC BY / BY-SA credit is shown,
		-- so it goes with the picture, not into a tooltip (D-20261117-11)
		if type(t.image) == "string" and t.image ~= "" then
			e.image = t.image
			if type(t.imageCredit) == "table" then e.imageCredit = nonEmpty(tr("era_and_region", key .. "_image_credit", t.imageCredit)) end
		end
		-- whose words the button quotes (only where it quotes someone)
		if e.button and type(t.buttonTooltip) == "table" then e.buttonTip = nonEmpty(tr("era_and_region", key .. "_button_tip", t.buttonTooltip)) end
	end
	if from ~= r then
		e.borrowed = wrap(texts.fill(tr("era_and_region", "borrowed", texts.borrowed), regionName(r), regionName(from)))
	end
	return e
end

------------------------------------------------------------------------
-- the snapshot
------------------------------------------------------------------------

local function kmh(ms)
	return string.format("%.0f", (tonumber(ms) or 0) * 3.6)
end

-- the expected speed table's km/h as written there (4.2, 15.0): rounding
-- to whole km/h would make neighbouring decades look the same
local function tableKmh(v, lang)
	return number.decimal(v, 1, lang)
end

-- The era_and_region region the expected speeds are read for: the saved
-- one (region.current), the same passenger_speed_xp rates with; nil
-- without the region module (the model then takes its own M.region).
local function speedRegion(input)
	local region = input.region
	if type(region) == "table" and type(region.current) == "function" then return region.current(input.era) end
	return nil
end

-- a region's name in the player's language (era_and_region's strings)
local function regionLabel(input, r)
	local region, texts = input.region, input.texts
	local n = type(region) == "table" and type(region.NAMES) == "table" and region.NAMES[r] or nil
	if n and type(texts) == "table" and type(texts.regionKey) == "function" then
		return input.tr("era_and_region", texts.regionKey(r), n)
	end
	if type(n) == "table" then
		local s = text.pick(n, input.lang)
		return s ~= "" and s or tostring(r)
	end
	return tostring(r)
end

local live = {}

function live.speed(input, ui, blocks)
	local model = input.models and input.models.speed
	-- values of a feature that is off do not apply to this game
	if not model or input.isOn("passenger_speed_xp") ~= true then return end
	if input.year and type(model.expectedFor) == "function" then
		local e = model.expectedFor(input.year, speedRegion(input))
		-- between towns only (D-20261126-04): the model still gives the
		-- in-town value, which no longer rates anything
		blocks[#blocks + 1] = { kind = "p", text = M.fill(ui("expected_now"), tableKmh(e.intercityKmh, input.lang)) }
	end
end

-- the graph of prices and wages, then vanilla's inflation setting as the
-- indices read it (input.inflation: price_index.currentRates() of this
-- GUI; level nil = unreadable, normal), while price_index is on
-- name | value rows (the UI review 19), the explanations in the rules
function live.economy(input, ui, blocks, nowHeading)
	if input.isOn("price_index") ~= true or type(input.inflation) ~= "table" then return end
	blocks[#blocks + 1] = valuesView.index(input, ui, nowHeading)
	blocks[#blocks + 1] = { kind = "values", rows = { { ui("value_inflation"), priceIndex.levelText(input.inflation.level, input.lang) } } }
end

-- buttons ({ key, label }) in rows that fit the page: the widths at the
-- large text size (body 19), so a row holds at every setting
M.BUTTONS_W, M.BUTTON_MIN, M.BUTTON_PAD, M.BUTTON_GAP = 1036, 96, 24, 6
function M.buttonRows(list, lang)
	local rows, line, used = {}, nil, 0
	for _, b in ipairs(list) do
		local w = math.max(M.BUTTON_MIN, textWidth.px(b.label, lang, 19) + M.BUTTON_PAD) + M.BUTTON_GAP
		if not line or used + w > M.BUTTONS_W then
			line, used = {}, 0
			rows[#rows + 1] = line
		end
		line[#line + 1] = b
		used = used + w
	end
	return rows
end

function live.era(input, ui, blocks)
	-- no era table here: the expected speeds by decade are the speed tab's
	-- (rules.expected), and the decades' texts are the popup's (the
	-- buttons below)
	-- the region
	local texts, region = input.texts, input.region
	local s = input.era
	-- name | value rows, as the other values (the UI review B8)
	local rows = {}
	if type(s) == "table" and region.valid(s.region) then
		local function name(x)
			local n = region.NAMES[x]
			return n and input.tr("era_and_region", texts.regionKey(x), n) or tostring(x)
		end
		rows[#rows + 1] = { ui("region_heading"), name(region.current(s)) }
		local how = s.setting == "auto" and "region_how_auto" or "region_how_set"
		rows[#rows + 1] = { ui("region_how"), M.fill(ui(how), tostring(s.recordedYear or "?")) }
		-- no "Moving" row while a switch is under way: a region changed
		-- mid-game is not supported, so the window does not speak of it
		-- (D-20261126-16, D-20261126-23); the switch itself still blends
		-- (region.mix) and its own notice is left as it is
	else
		rows[#rows + 1] = { ui("region_heading"), ui("region_none") }
	end
	blocks[#blocks + 1] = { kind = "values", rows = rows }
	blocks[#blocks + 1] = { kind = "h", text = ui("eras_heading") }
	blocks[#blocks + 1] = { kind = "eras" }
	-- the one-off events and the extra editions that have come, opened
	-- again; nothing of a kind yet: not even its heading
	for _, group in ipairs({ "events", "extras" }) do
		local list = input.again and input.again[group] or {}
		if #list > 0 then
			blocks[#blocks + 1] = { kind = "h", key = group, text = ui(group .. "_heading") }
			blocks[#blocks + 1] = { kind = "again", hint = ui(group .. "_hint"), rows = M.buttonRows(list, input.lang) }
		end
	end
end

-- rule tables of a tab (tabs.lua rules), under its feature lines
local rules = {}

-- the regions on the speed chart, in the order they reach the ceiling
-- (North America first, then Europe, then Japan: expected_speed.lua)
M.CHART_REGIONS = { "north_america", "europe", "japan" }
-- the unit over the chart's scale (a run-time text)
M.CHART_UNIT = { ja = "km/h", en = "km/h" }

-- A "nice" scale for values up to max: the smallest step of 0.5, 1, 2, 5,
-- 10 ... that needs at most 5 steps; top = steps * step. Returns top, step.
function M.scale(max)
	max = tonumber(max) or 0
	if max ~= max or max <= 0 then return 1, 1 end
	local step = 0.5
	local mult = { 2, 2.5, 2 }
	local i = 1
	while math.ceil(max / step - 1e-9) > 5 do
		step = step * mult[i]
		i = i % #mult + 1
	end
	return math.ceil(max / step - 1e-9) * step, step
end

-- the first index from which values stay the same to the end, when the
-- line rose before it and stays flat for at least one more decade; nil
-- for a line that never levels off (or is flat from the start)
function M.plateauIndex(values)
	local n = #values
	if n < 3 then return nil end
	local k = n
	while k > 1 and values[k - 1] == values[n] do k = k - 1 end
	if k == 1 or k == n then return nil end
	return k
end

-- The speed chart's data (decision 2026-11-16: the table was hard to
-- read; then: lines, not bars): one chart, between towns (in town went
-- with D-20261126-04: trips within a town are not rated), a step line
-- per region of model.expectedTable, the save's region marked current
-- (drawn thick by ui.lua), the decade of this year marked, the value of
-- the current region in this decade, and where its line levels off. All
-- three regions on one chart: they differ only in when they rise, which a
-- region switch would hide. nil when not one region gives a full table.
local function speedChart(model, input, ui, r, decades, now)
	local series = {}
	local keys = type(model.REGION_KEYS) == "table" and model.REGION_KEYS or {}
	for _, name in ipairs(M.CHART_REGIONS) do
		local ok, list = pcall(model.expectedTable, name)
		-- a region the model does not know comes back as the default's
		-- table: left out rather than drawn twice
		local key = keys[name] or name
		if ok and type(list) == "table" and #list == #decades and type(list[1]) == "table" and list[1].region == key then
			local inter = {}
			for i, e in ipairs(list) do
				inter[i] = type(e) == "table" and tonumber(e.intercityKmh) or nil
				if inter[i] == nil or tonumber(e.decade) ~= decades[i] then inter = nil break end
			end
			if inter then
				series[#series + 1] = { region = name, label = regionLabel(input, name), current = name == r, intercity = inter }
			end
		end
	end
	if #series == 0 then return nil end
	local nowIndex = nil
	for i, d in ipairs(decades) do
		if d == now then nowIndex = i end
	end
	local charts = {}
	for _, class in ipairs({ { "intercity", "chart_intercity" } }) do
		local field = class[1]
		local max = 0
		local lines = {}
		local cur = nil
		for _, s in ipairs(series) do
			for _, v in ipairs(s[field]) do
				if v > max then max = v end
			end
			lines[#lines + 1] = { region = s.region, label = s.label, current = s.current, values = s[field] }
			if s.current then cur = lines[#lines] end
		end
		local top, step = M.scale(max)
		-- the scale's labels, one a grid line from 0 up (ui.lua chartPieces)
		local scale = {}
		for i = 0, math.floor(top / step + 0.5) do scale[i + 1] = number.write(string.format("%g", i * step), input.lang) end
		local c = { key = field, title = ui(class[2]), top = top, step = step, scale = scale, lines = lines }
		if cur then
			if nowIndex then c.value = M.fill(ui("kmh"), tableKmh(cur.values[nowIndex], input.lang)) end
			local k = M.plateauIndex(cur.values)
			if k then
				c.plateau = k
				c.note = M.fill(ui("chart_plateau"), cur.label, decades[k], tableKmh(cur.values[k], input.lang))
			end
		end
		charts[#charts + 1] = c
	end
	local legend = {}
	for _, s in ipairs(series) do
		legend[#legend + 1] = { region = s.region, current = s.current, text = s.current and M.fill(ui("chart_this_game"), s.label) or s.label }
	end
	local labels = {}
	for i, d in ipairs(decades) do labels[i] = tostring(d) end
	return { kind = "speedchart", decades = decades, labels = labels, now = nowIndex, charts = charts, legend = legend,
		unit = text.runtime(M.ID, "chart_unit", M.CHART_UNIT, input.lang), nowLabel = ui("chart_now"), plateauLabel = ui("chart_plateau_mark"),
		scaleNote = M.text(ui("chart_scale_note")) }
end

-- The expected speeds by decade, as passenger_speed_xp rates with them:
-- a chart of the three regions' step lines (speedChart), then
-- model.expectedTable of the save's region as a table folded under it (one
-- row per decade, this year's decade marked; ui.lua shows it on a click).
-- A table that cannot be read leaves one line; a chart that cannot be
-- built leaves the table open.
function rules.expected(input, ui, blocks)
	local model = input.models and input.models.speed
	if type(model) ~= "table" or type(model.expectedTable) ~= "function" or input.isOn("passenger_speed_xp") ~= true then return end
	local r = speedRegion(input)
	local ok, list = pcall(model.expectedTable, r)
	if not ok or type(list) ~= "table" or #list == 0 then
		blocks[#blocks + 1] = { kind = "p", text = M.text(ui("expected_none")) }
		return
	end
	local now = nil
	if tonumber(input.year) then
		now = type(model.decadeOf) == "function" and model.decadeOf(input.year) or math.floor(input.year / 10) * 10
	end
	local rows, decades = {}, {}
	for _, e in ipairs(list) do
		local d = type(e) == "table" and tonumber(e.decade) or nil
		if d then
			decades[#decades + 1] = d
			rows[#rows + 1] = { (d == now and M.NOW_MARK or M.NOW_PAD) .. M.fill(ui("year_row"), d), M.fill(ui("kmh"), tableKmh(e.intercityKmh, input.lang)) }
		end
	end
	local header = { ui("col_year"), ui("col_expected_out") }
	-- no region module: the model's own region, a table key ("northAmerica")
	-- turned back into era_and_region's name for the label
	if r == nil then
		local key = type(list[1]) == "table" and list[1].region or nil
		r = key
		for name, k in pairs(type(model.REGION_KEYS) == "table" and model.REGION_KEYS or {}) do
			if k == key then r = name end
		end
	end
	blocks[#blocks + 1] = { kind = "sub", text = M.fill(ui("expected_heading"), regionLabel(input, r)) }
	-- where the in-town column was (D-20261126-04): grey, a state the
	-- player cannot change; once on the tab, so not in live.speed
	blocks[#blocks + 1] = { kind = "note", grey = true, text = M.text(ui("expected_town_off")) }
	local cok, chart = pcall(speedChart, model, input, ui, r, decades, now)
	local folded = cok and chart ~= nil
	if folded then blocks[#blocks + 1] = chart end
	-- the → note belongs to the table: over a folded one it would point at
	-- nothing, so it goes with the table (ui.lua shows it when opened)
	local note = M.text(ui("expected_note"))
	if not folded then blocks[#blocks + 1] = { kind = "p", text = note } end
	-- weights 1 : 4 (aom-w1of5 / aom-w4of5): the plain cells' 140 cut the
	-- between-towns heading at the large font ("Expected betwee", English,
	-- 2026-11-26); with the in-town column gone the row has room, and the
	-- year keeps about the plain first cell's 200
	blocks[#blocks + 1] = { kind = "table", header = header, rows = rows, weights = { 1, 4 },
		fold = folded and "expected" or nil, show = ui("table_show"), hide = ui("table_hide"), note = folded and note or nil }
end

-- Tables a rule group ends with (tabs.lua group.table = key): fn(input, ui)
-- -> blocks, put after the group's rows (under its fold where the tab
-- folds); none when it returns nothing
local groupTables = {}

-- The express fare thresholds by decade (D-20261201-12), under the express
-- fare rules: one row per row of express_fare's model.DECADES, read from
-- the model (input.models.express) so the window shows what the lines are
-- rated with; this year's decade marked as the expected speed table marks
-- it (M.NOW_MARK; from the 1990s on the last row, which holds from then).
-- The last row says it holds on (express_row_last). Nothing without the
-- model (the feature not in the index).
function groupTables.express(input, ui)
	local m = type(input.models) == "table" and input.models.express or nil
	if type(m) ~= "table" or type(m.decadeRows) ~= "function" then return nil end
	local ok, list = pcall(m.decadeRows)
	if not ok or type(list) ~= "table" or #list == 0 then return nil end
	local year = tonumber(input.year)
	local now = nil
	if year and type(m.decadeRow) == "function" then
		local okR, r = pcall(m.decadeRow, year)
		now = okR and type(r) == "table" and r.decade or nil
	end
	local rows = {}
	for i, r in ipairs(list) do
		local d = type(r) == "table" and tonumber(r.decade) or nil
		if d then
			local label = M.fill(ui(i == #list and "express_row_last" or "year_row"), d)
			rows[#rows + 1] = { (d == now and M.NOW_MARK or M.NOW_PAD) .. label,
				-- whole km/h, as the line window and the rating have them
				M.fill(ui("kmh"), string.format("%d", math.floor((tonumber(r.express) or 0) + 0.5))),
				M.fill(ui("kmh"), string.format("%d", math.floor((tonumber(r.limited) or 0) + 0.5))),
				"+" .. number.percent(math.floor(((tonumber(r.mult) or 1) - 1) * 100 + 0.5), input.lang) }
		end
	end
	if #rows == 0 then return nil end
	return {
		{ kind = "sub", text = ui("express_table_heading") },
		-- four even shares (aom-w1of4): the plain cells' 140 would cut
		-- "Limited express rate" at the large font (about 168), as it cut
		-- the expected speed table's heading (2026-11-26)
		{ kind = "table", header = { ui("col_year"), ui("col_express_kmh"), ui("col_limited_kmh"), ui("col_limited_rate") }, rows = rows,
			weights = { 1, 1, 1, 1 } },
	}
end
M.groupTables = groupTables

-- The era tab's table: what the cultural region changes, a row per feature
-- in the index; nothing when none is
function rules.regions(input, ui, blocks)
	local rows = {}
	for i, r in ipairs(tabs.REGION_ROWS) do
		if input.isOn(r.needs) ~= nil then
			rows[#rows + 1] = { M.text(input.tr(M.ID, "region_row" .. i .. "_what", r.what)), M.text(input.tr(M.ID, "region_row" .. i .. "_diff", r.diff)) }
		end
	end
	if #rows == 0 then return end
	blocks[#blocks + 1] = { kind = "sub", text = ui("regions_heading") }
	blocks[#blocks + 1] = { kind = "table", header = { ui("col_region_what"), ui("col_region_diff") }, rows = rows, wide = true, striped = true }
end

-- a share as a percent, one decimal when it has one (12.5%)
local function pctFine(v, lang)
	v = tonumber(v)
	if not v or v ~= v then return nil end
	return number.percent(number.short(math.floor(v * 1000 + 0.5) / 10, 1, lang), lang)
end

-- a value worked out by fn, or "—" when it cannot be (no year, a module
-- or state missing or of the wrong shape, an error)
local function valueOf(ui, fn)
	local ok, v = pcall(fn)
	if ok and type(v) == "string" and v ~= "" then return v end
	return ui("dash")
end

-- The tab a value of a feature goes on: the first in tabs.TABS whose
-- features list it (a feature listed on two tabs, as
-- exposure_pollution_rating on pollution and growth, shows its value once,
-- on the first); nil when no tab lists it. Read each call, not cached.
function M.valueTab(id)
	for _, t in ipairs(tabs.TABS) do
		for _, f in ipairs(t.features or {}) do
			if f.id == id then return t.key end
		end
	end
	return nil
end

-- The values of this year the features work with that the window did not
-- show before (J-12): the
-- residents' pollution sensitivity (exposure_pollution_rating), the
-- express fare thresholds (express_fare). No subsidy share: transit_subsidy
-- is off and kept out of the window (D-20261126-21), and with it off the
-- row could never show. A row only while its feature is on (a feature that is off
-- does not apply its value to this game); "—" when it cannot be read. Read
-- as the features read them (the price and wage indices are the graph's,
-- values_view.index): the sensitivity from the era
-- slice and the year with the feature's own module
-- (input.models.exposure), the thresholds from
-- express_fare's saved slice (input.express.th, written by its monthly
-- rating). Returns { { name, value } }.
-- A row goes on its feature's tab (M.valueTab), not on a tab named here:
-- moving a feature between tabs in tabs.lua moves its value with it
-- (D-20261126-18: the express thresholds from the economy tab to speed).
function M.values(input, ui, tabKey)
	local out = {}
	local function here(id) return M.valueTab(id) == tabKey and input.isOn(id) == true end
	local year = tonumber(input.year)
	local models = type(input.models) == "table" and input.models or {}
	local function add(name, fn) out[#out + 1] = { ui(name), valueOf(ui, fn) } end
	-- the save's cultural region by name; nil without the region module.
	-- (During a switch the value is the blend the feature uses, under the
	-- new region's name: region.mix / region.blend.)
	local function regionName()
		local r = speedRegion(input)
		return r ~= nil and regionLabel(input, r) or nil
	end
	if here("exposure_pollution_rating") then
		add("value_sensitivity", function()
			local m = models.exposure
			if not year or type(m) ~= "table" or type(m.regionEraFactor) ~= "function" then return nil end
			local v = m.regionEraFactor(input.era, year)
			if type(v) ~= "number" then return nil end
			local name = regionName()
			if not name then return M.fill(ui("value_sensitivity_cell_noregion"), math.floor(year / 10) * 10, pctFine(v, input.lang)) end
			return M.fill(ui("value_sensitivity_cell"), name, math.floor(year / 10) * 10, pctFine(v, input.lang))
		end)
	end
	if here("express_fare") then
		add("value_express", function()
			local th = type(input.express) == "table" and input.express.th or nil
			if type(th) ~= "table" or type(th.limited) ~= "number" or type(th.express) ~= "number" then return nil end
			-- half up (string.format rounds half to even: 64.5 gave 64)
			local l, e = tostring(math.floor(th.limited + 0.5)), tostring(math.floor(th.express + 0.5))
			-- from 1981 the super tier's threshold first (express_fare
			-- saves it in th.super once open)
			local sup = type(th.super) == "number" and th.super or nil
			if sup and sup > 0 then
				local su = tostring(math.floor(sup + 0.5))
				if type(th.year) == "number" then return M.fill(ui("value_express_year_super"), su, l, e, math.floor(th.year)) end
				return M.fill(ui("value_express_cell_super"), su, l, e)
			end
			if type(th.year) == "number" then return M.fill(ui("value_express_year"), l, e, math.floor(th.year)) end
			return M.fill(ui("value_express_cell"), l, e)
		end)
	end
	return out
end

------------------------------------------------------------------------
-- cargo as icons and names
------------------------------------------------------------------------

-- a cargo (resource name or id) as { name, icon } with what input.cargoInfo
-- reads (cargoTypeRep in the game); the file's own name when unreadable
local function chip(input, c)
	local info = type(input.cargoInfo) == "function" and input.cargoInfo(c) or nil
	local name = type(info) == "table" and info.name or nil
	if type(name) ~= "string" or name == "" then
		name = tostring(c):match("([^/]+)%.cargo$") or tostring(c)
	end
	return { name = name, icon = type(info) == "table" and info.icon or nil }
end

-- whether the game reads a cargo (one of no climate of this map does not)
local function readable(input, c)
	return type(input.cargoInfo) ~= "function" or input.cargoInfo(c) ~= nil
end

-- the candidate a chooser's chip shows: the first the game reads (the
-- first of the list stands for a climate that may not be this map's:
-- bricks are not subarctic), else the first
local function firstOf(input, candidates)
	if type(candidates) ~= "table" then return nil end
	for _, c in ipairs(candidates) do if readable(input, c) then return c end end
	return candidates[1]
end

-- the other candidates of a cargo chosen from them (the chip is firstOf),
-- as the note under it; one the game cannot read (not in this map's
-- climate) left out, and one in skip ({ [resource name] = true }: what an
-- earlier slot's chip shows, which pollution.select's taken passes over,
-- so the note never offers a cargo the same row already asks); nil when
-- none is left
local function altOf(input, ui, candidates, skip)
	if type(candidates) ~= "table" or #candidates < 2 then return nil end
	local first = firstOf(input, candidates)
	local names = {}
	for _, c in ipairs(candidates) do
		if c ~= first and readable(input, c) and not (skip and skip[c]) then names[#names + 1] = chip(input, c).name end
	end
	if #names == 0 then return nil end
	-- in the choice's order: the second if the first is not made, the
	-- third if that is not either ("それも無ければ")
	return M.fill(ui("step_alt"), chip(input, first).name, table.concat(names, ui("step_alt_then")))
end

-- The groups of the levels tables (D-20261120-26): pollution control's
-- two cargo tables (pollution.TABLES), the boost's four processing groups
-- (boost.lua's lists by group; the raw industries' boost is the window's
-- rows, U6). Their headings: tabs.lua st_group_<group>
M.STEP_GROUPS = { pollution = { "processing", "raw" }, boost = { "A", "B", "C", "D" } }

-- a level's cargo of one group as chips, and the note of the candidates
-- of a cargo the level asks first: pollution control's slots added at it,
-- the boost's building material at the first level of the group asking it
local function groupCargo(input, ui, kind, group, i, s)
	local us = input.upgradeSteps
	local chips, alts = {}, {}
	if kind == "pollution" then
		local slots = type(us.tables) == "table" and us.tables[group] or nil
		-- the earlier slots' chips: a later slot's note leaves them out (the
		-- choice never takes a cargo an earlier slot took)
		local shown = {}
		for _, slot in ipairs(type(slots) == "table" and slots or {}) do
			local from = tonumber(slot.from)
			if from and from <= i and type(slot.candidates) == "table" and slot.candidates[1] then
				local first = firstOf(input, slot.candidates)
				chips[#chips + 1] = chip(input, first)
				if from == i then alts[#alts + 1] = altOf(input, ui, slot.candidates, shown) end
				shown[first] = true
			end
		end
	else
		local list = type(s.groups) == "table" and s.groups[group] or nil
		for _, c in ipairs(type(list) == "table" and list or {}) do
			if c == us.material and type(us.materials) == "table" then
				if us.materials[1] then chips[#chips + 1] = chip(input, firstOf(input, us.materials)) end
				-- the note on the first level asking it
				local before = us.boost[i - 1]
				local earlier = false
				for _, x in ipairs(type(before) == "table" and type(before.groups) == "table" and before.groups[group] or {}) do
					if x == us.material then earlier = true end
				end
				if not earlier then alts[#alts + 1] = altOf(input, ui, us.materials) end
			else
				chips[#chips + 1] = chip(input, c)
			end
		end
	end
	return chips, #alts > 0 and table.concat(alts, " ") or nil
end

-- a level's name for a group: group A's boost names (aName), the raw
-- industries' pollution control names (rawName), else the plain one; by
-- industry_upgrades' run-time keys (the kind's own name in the key)
local function stepName(input, kind, group, i, s)
	local lang = input.lang
	local function pick(t, suffix)
		return text.pick(t, lang, text.runtimeKey("industry_upgrades", "step_" .. kind .. suffix .. "_" .. i))
	end
	if kind == "boost" and group == "A" and type(s.aName) == "table" then return pick(s.aName, "_a") end
	if kind == "pollution" and group == "raw" and type(s.rawName) == "table" then return pick(s.rawName, "_raw") end
	if type(s.name) == "table" then return pick(s.name, "") end
	return tostring(s.key or "")
end

-- The levels of an industry_upgrades measure as a table (pollution control
-- or the output boost): level, year, technology, the cargo it needs as
-- chips, its effect. Made from the feature's own STEPS (input.upgradeSteps
-- [kind]), so the number of levels, the years, the cargo and the effects
-- follow it. group (D-20261120-26): one of M.STEP_GROUPS[kind], its cargo
-- and names (input.upgradeSteps.tables, .materials, .material); nil: the
-- steps' own cargo list (s.cargo, s.candidates: what a reader without the
-- groups shows). nil when they cannot be read.
function M.stepTable(input, ui, kind, group)
	local steps = type(input.upgradeSteps) == "table" and input.upgradeSteps[kind] or nil
	if type(steps) ~= "table" or #steps == 0 then return nil end
	local rows = {}
	for i, s in ipairs(steps) do
		if type(s) == "table" then
			local chips, alt = {}, nil
			if group then
				chips, alt = groupCargo(input, ui, kind, group, i, s)
			else
				for _, c in ipairs(type(s.cargo) == "table" and s.cargo or {}) do chips[#chips + 1] = chip(input, c) end
				-- a step choosing its cargo from candidates: the first as its
				-- chip, the others in their order after it
				if type(s.candidates) == "table" and type(s.cargo) == "table" and s.cargo[1] then
					local cands = { s.cargo[1] }
					for _, c in ipairs(s.candidates) do if c ~= s.cargo[1] then cands[#cands + 1] = c end end
					alt = altOf(input, ui, cands)
				end
			end
			-- the field by the table's kind (a boost step may carry a pollution
			-- factor of its own too)
			local effect = ui("dash")
			if kind == "boost" and tonumber(s.boost) then
				effect = "+" .. number.percent(math.floor(tonumber(s.boost) * 100 + 0.5), input.lang)
			elseif kind ~= "boost" and tonumber(s.f) then
				-- pollution and noise times f: the share taken away
				effect = "-" .. number.percent(math.floor((1 - tonumber(s.f)) * 100 + 0.5), input.lang)
			end
			rows[#rows + 1] = { level = tostring(i), year = tonumber(s.year) and tostring(math.floor(s.year)) or ui("dash"),
				tech = M.text(stepName(input, kind, group, i, s)), chips = chips, alt = alt and M.text(alt) or nil, effect = effect }
		end
	end
	return { kind = "steptable", needs = { "industry_upgrades" }, group = group,
		header = { ui("col_step_level"), ui("col_step_year"), ui("col_step_tech"), ui("col_step_cargo"),
			ui(kind == "boost" and "col_step_boost" or "col_step_pollution") }, rows = rows }
end

-- The levels tables of a kind, one per group (M.STEP_GROUPS) when the
-- groups' data is there, each { title, table }: the group's heading (a
-- boost group's industries after it, input.industryName by the stems of
-- input.upgradeSteps.industries, those it cannot name left out), the
-- table. Without the groups' data: one table, no heading. Empty when the
-- steps cannot be read.
function M.stepTables(input, ui, kind)
	local us = type(input.upgradeSteps) == "table" and input.upgradeSteps or nil
	local out = {}
	if not us then return out end
	local byGroup = (kind == "pollution" and type(us.tables) == "table") or (kind == "boost" and type(us.materials) == "table")
	if not byGroup then
		local st = M.stepTable(input, ui, kind)
		if st then out[1] = { table = st } end
		return out
	end
	for _, g in ipairs(M.STEP_GROUPS[kind] or {}) do
		local st = M.stepTable(input, ui, kind, g)
		if st then
			local title = ui("st_group_" .. g:lower())
			if kind == "boost" and type(us.industries) == "table" and type(input.industryName) == "function" then
				local stems = {}
				for stem, grp in pairs(us.industries) do if grp == g then stems[#stems + 1] = stem end end
				table.sort(stems)
				local names = {}
				for _, stem in ipairs(stems) do
					local n = input.industryName(stem)
					if type(n) == "string" and n ~= "" then names[#names + 1] = n end
				end
				if #names > 0 then title = M.fill(ui("st_group_with"), title, table.concat(names, ui("st_group_sep"))) end
			end
			out[#out + 1] = { title = M.text(title), table = st }
		end
	end
	return out
end

-- The output boost's pollution factor at its first and last level, from
-- its steps' pollution field: "1.75", 7, "12"; nil while they carry none
function M.boostPollution(input)
	local steps = type(input.upgradeSteps) == "table" and input.upgradeSteps.boost or nil
	if type(steps) ~= "table" or #steps == 0 then return nil end
	local first, last = steps[1], steps[#steps]
	local a = type(first) == "table" and tonumber(first.pollution) or nil
	local b = type(last) == "table" and tonumber(last.pollution) or nil
	if not (a and b) then return nil end
	return number.write(string.format("%g", a), input.lang), #steps, number.write(string.format("%g", b), input.lang)
end

-- This game's perishable cargo (input.freshCargo: { { id, seconds, name,
-- icon, town } }, read from the game by aom_window.lua), shortest deadline
-- first; one towns never demand (town == false) dimmed, with why in its
-- tooltip. nil when it cannot be read.
function M.freshChips(input, ui)
	local list = type(input.freshCargo) == "table" and input.freshCargo or nil
	if not list or #list == 0 then return nil end
	local out = {}
	for _, c in ipairs(list) do
		if type(c) == "table" then
			local town = c.town ~= false
			out[#out + 1] = { name = tostring(c.name or c.id or "?"), icon = c.icon, dim = not town or nil,
				tip = not town and ui("chip_no_town_tip") or nil }
		end
	end
	return #out > 0 and out or nil
end

-- the fold key of group gi of a tab (the test event's open = <key>)
function M.groupKey(tabKey, gi)
	return tostring(tabKey) .. "_g" .. tostring(gi)
end

-- a paragraph or row with needs only while one of them is in the index
-- (on or off: the tab explains its rules with their state)
-- whether every feature of needs is switched on
function M.allOn(input, needs)
	for _, id in ipairs(needs or {}) do
		if input.isOn(id) ~= true then return false end
	end
	return true
end

local function needed(input, needs)
	if needs == nil then return true end
	for _, id in ipairs(needs) do
		if input.isOn(id) ~= nil then return true end
	end
	return false
end

-- One rule tab's blocks, in the four parts (tabs.lua): the background
-- under its heading (the approved paragraphs of backgrounds.lua and the
-- tab's own, a missing approved one left out), the rules (rows under their
-- group titles, then the tab's table), the values of this game, the hints;
-- then the tab's features with their state. A part with nothing in it
-- goes with its heading. present: the tab's features in the index.
-- The attraction's numbers for its rows: the wait's shortest and longest
-- days and the next attraction's years, as text, in this game's calendar
-- (input.attract: { days = { lo, hi }, years }, as the dialog counts them,
-- job.shownDays and pace.CAP_MS / the calendar's year); the default
-- calendar's (job.WAIT_DAYS, pace.CAP_YEARS) when it is not given. The
-- years whole as they are, else to one decimal.
function M.attractNumbers(input)
	local job = require "hummer_age_of_mobility::/features/industry_closure/job.lua"
	local pace = require "hummer_age_of_mobility::/features/industry_closure/pace.lua"
	local a = type(input) == "table" and type(input.attract) == "table" and input.attract or {}
	local d = type(a.days) == "table" and a.days or {}
	local lo, hi = tonumber(d[1]) or job.WAIT_DAYS[1], tonumber(d[2]) or job.WAIT_DAYS[2]
	local y = tonumber(a.years)
	if not y or y ~= y or y <= 0 or y == math.huge then y = pace.CAP_YEARS end
	local yt = number.short(math.floor(y * 10 + 0.5) / 10, 1, type(input) == "table" and input.lang or nil)
	return { tostring(math.floor(lo)), tostring(math.floor(hi)), yt }
end

-- "x2" / "2倍" and "10 years" / "10年" of the rows below (run-time texts,
-- M.agingStrings). The years with their number in the text, one text a
-- number: a language whose noun changes with the number (Russian 10 лет,
-- 2 года) writes each as it is. The numbers are the model's fixed rates.
M.AGING_TIMES = { ja = "{1}倍", en = "x{1}" }
local function agingYears(y)
	local n = agingModel.yearsText(y)
	return { ja = n .. "年", en = n .. (n == "1" and " year" or " years") }
end
function M.agingYearsKey(y) return "aging_years_" .. (agingModel.yearsText(y):gsub("%.", "_")) end
function M.agingStrings()
	local r = agingModel.rates()
	local out = { aging_times = M.AGING_TIMES }
	for _, y in ipairs({ r.pollutionYears, r.noiseYears }) do out[M.agingYearsKey(y)] = agingYears(y) end
	return out
end

-- Vehicle ageing's numbers for its economy rows (tabs.lua agingNums),
-- from vehicle_aging's model.rates (fixed values), so the rows show what
-- the game script bills and sends.
-- kind "cost": { a year's rise "10%", the scale after 10 and 20 years };
-- "emissions": { pollution's years, its maximum, noise's years, its maximum }
function M.agingNumbers(input, kind)
	local r = agingModel.rates()
	local lang = type(input) == "table" and input.lang or nil
	local function times(x) return text.fill(text.runtime(M.ID, "aging_times", M.AGING_TIMES, lang), agingModel.scaleText(x, lang)) end
	local function years(y) return text.runtime(M.ID, M.agingYearsKey(y), agingYears(y), lang) end
	if kind == "cost" then
		return { number.percent(agingModel.percentText(agingModel.costScale(1, r)), lang), times(agingModel.costScale(10, r)), times(agingModel.costScale(20, r)) }
	end
	return { years(r.pollutionYears), times(r.pollutionMax), years(r.noiseYears), times(r.noiseMax) }
end

-- what stands above a tab's background (tab.top)
local top = {}

function top.speed(input, ui, blocks)
	valuesView.trips(input, ui, blocks)
end

function top.growth(input, ui, blocks)
	valuesView.unlock(input, ui, blocks, function(c) return chip(input, c) end)
	valuesView.towns(input, ui, blocks)
end

-- the heritage train's choice, or its display, while the player has it to
-- make, nothing else of it; under it the big events, a card each
function top.era(input, _ui, blocks)
	local r = petition.row(input.heritage, input.lang)
	if r then blocks[#blocks + 1] = { kind = "notice", text = r.text, button = r.button } end
	for _, e in ipairs(input.expo or {}) do
		blocks[#blocks + 1] = { kind = "notice", text = e.text, lines = e.lines, warn = e.warn, button = e.button, choose = e.choose }
	end
end

function M.ruleTab(input, ui, tab, present, nowHeading)
	local blocks = {}
	local key = "tab_" .. tab.key
	-- what the player may do next, before the background and the rules
	-- (D-20261225-04)
	if tab.top and top[tab.top] then top[tab.top](input, ui, blocks) end
	local backgrounds = M.backgroundsOf(input)
	local psm = input.models and input.models.speed
	local tu = type(psm) == "table" and type(psm.TUNING) == "table" and psm.TUNING or {}
	-- the speed tab's numbers ({1}..{4}: passenger_speed_xp's tuning)
	local function speedFill(s)
		if tab.key ~= "speed" then return s end
		return M.fill(s, tostring(math.floor((tu.transferPenalty or 300) / 60 + 0.5)),
			tostring(tu.months or 12), number.write(tu.ratioFull or 2, input.lang), number.write(tu.maxMultiplier or 1.5, input.lang))
	end
	-- the background: paragraphs under their small headings ({ sub }); a
	-- heading whose paragraphs are all left out goes too
	local why, pending = {}, nil
	local own, subs, paras = 0, 0, 0
	for _, p in ipairs(tab.background or {}) do
		if p.sub then
			subs = subs + 1
			local s = input.tr(M.ID, key .. "_bgsub" .. subs, p.sub)
			pending = s and s ~= "" and { kind = "sub", text = M.text(s) } or nil
		else
			if not p.bg then own = own + 1 end
			if needed(input, p.needs) then
				local s
				if p.bg then
					local t = tabs.bgText(p.bg, backgrounds)
					s = t and input.tr(M.ID, tabs.bgKey(p.bg), t) or nil
				else
					s = input.tr(M.ID, key .. "_why" .. own, p)
				end
				if s and s ~= "" then
					if pending then why[#why + 1] = pending; pending = nil end
					why[#why + 1] = { kind = "why", text = M.text(s) }
					paras = paras + 1
				end
			end
		end
	end
	if #why > 0 then
		blocks[#blocks + 1] = { kind = "h", text = ui("bg_heading") }
		-- only the first few paragraphs shown (headings not counted), the
		-- rest, with their headings, under base's fold (the UI review A3;
		-- how many: tabs.BG_SHOWN, per tab, nil = all)
		local shown = tonumber(tabs.BG_SHOWN and tabs.BG_SHOWN[tab.key])
		local foldKey = "bg_" .. tab.key
		local seen, folded = 0, false
		for _, b in ipairs(why) do
			if shown and not folded and seen >= shown then
				folded = true
				blocks[#blocks + 1] = { kind = "more", key = foldKey, open = false, more = M.fill(ui("bg_more"), paras - shown), less = ui("show_less"),
					moreTip = ui("show_more_tip"), lessTip = ui("show_less_tip") }
			end
			if folded then b.under, b.underOpen = foldKey, false end
			if b.kind == "why" then seen = seen + 1 end
			blocks[#blocks + 1] = b
		end
	end
	-- the rules
	local ruleBlocks = {}
	local n = 0
	local folding = tabs.GROUP_FOLD and tabs.GROUP_FOLD[tab.key] == true
	local openSoFar, groupFold = 0, {}
	-- the tab's table (tab.rules), made first, placed with its group below
	local tableBlocks = {}
	if tab.rules and rules[tab.rules] then rules[tab.rules](input, ui, tableBlocks) end
	for gi, g in ipairs(tab.groups or {}) do
		local rows = {}
		for _, r in ipairs(g.rows) do
			n = n + 1
			-- r.whenOn: a row only while its features are on (the town
			-- pyramid's, D-20261129-03's follow-up), not merely in the mod
			if needed(input, r.needs) and not (r.whenOn and not M.allOn(input, r.needs)) then
				local cond = input.tr(M.ID, key .. "_r" .. n .. "_cond", r.cond)
				local res = r.res and input.tr(M.ID, key .. "_r" .. n .. "_res", r.res) or ""
				-- the boost's pollution factors from its steps, when they carry them
				if r.tmpl then
					local f1, last, fl = M.boostPollution(input)
					if f1 then res = M.fill(input.tr(M.ID, key .. "_r" .. n .. "_tmpl", r.tmpl), f1, last, fl) end
				end
				-- the attraction's numbers in {2}..{4}, before the setting's
				-- {1} (M.fill would empty what it is not given)
				if r.nums == "attract" then
					local n = M.attractNumbers(input)
					local function put(t) return (tostring(t):gsub("{([234])}", function(i) return n[tonumber(i) - 1] end)) end
					cond, res = put(cond), put(res)
				elseif r.nums == "aging_cost" or r.nums == "aging_emissions" then
					local n = M.agingNumbers(input, r.nums == "aging_cost" and "cost" or "emissions")
					local up = table.unpack or unpack
					cond, res = M.fill(cond, up(n)), M.fill(res, up(n))
				end
				-- numbers of a feature's own table ({1}..: tabs.lua values);
				-- not with r.option on the same row (M.fill would empty the
				-- setting's {1} first)
				if type(r.values) == "function" then
					local ok, v = pcall(r.values, input.lang)
					if ok and type(v) == "table" then
						local up = table.unpack or unpack
						cond, res = M.fill(cond, up(v)), M.fill(res, up(v))
					end
				end
				-- the setting the row names, as chosen (shown off too: it is
				-- what the feature would use)
				if r.option then
					-- a value with a line of its own ("Stop" says what happens instead)
					local alt = r.option.alt
					if alt and input.optionValue and input.optionValue(r.option[1], r.option[2]) == alt.value then
						res = input.tr(M.ID, key .. "_r" .. n .. "_alt", alt.res)
					end
					local function labelOf(o) return input.optionLabel and input.optionLabel(o[1], o[2]) or "?" end
					-- option.more: further settings as {2}, {3}, ... (vehicle
					-- ageing's years and maxima, N5)
					local labels = { labelOf(r.option) }
					for _, o in ipairs(r.option.more or {}) do labels[#labels + 1] = labelOf(o) end
					local up = table.unpack or unpack
					cond, res = M.fill(cond, up(labels)), M.fill(res, up(labels))
				end
				cond, res = M.text(speedFill(cond)), M.text(speedFill(res))
				-- text: the row as one line, for whatever reads a block as text
				local chips = r.chips == "fresh" and M.freshChips(input, ui) or nil
				if r.chips and not chips then res = ui("dash") end
				if chips then
					local names = {}
					for _, c in ipairs(chips) do names[#names + 1] = c.name end
					res = table.concat(names, " ")
				end
				rows[#rows + 1] = { kind = "rule", cond = cond, res = res, arrow = ui("rule_arrow"), text = cond .. " " .. ui("rule_arrow") .. " " .. res, needs = r.needs,
					tip = r.tip and input.tr(M.ID, key .. "_r" .. n .. "_tip", r.tip) or nil, chips = chips }
			end
		end
		-- a group's table of levels before its rows (g.steps), the note on
		-- its cargo under it
		-- (D-20261120-26: a table per group, each under its small heading);
		-- not for another feature's row alone in the group (greenify_off's
		-- under pollution control, D-20261225-12)
		if g.steps and #rows > 0 and needed(input, { "industry_upgrades" }) then
			local at = 1
			for _, x in ipairs(M.stepTables(input, ui, g.steps)) do
				if x.title then
					-- steps: drawn as a table's heading (ui.lua aom-st-group)
					table.insert(rows, at, { kind = "sub", text = x.title, steps = true, needs = { "industry_upgrades" } })
					at = at + 1
				end
				table.insert(rows, at, x.table)
				at = at + 1
			end
			if at > 1 then table.insert(rows, at, { kind = "note", text = M.text(ui("step_note_" .. g.steps)), needs = { "industry_upgrades" } }) end
		end
		-- a group's own table after its rows (g.table: groupTables), only
		-- under rows shown
		if g.table and #rows > 0 and groupTables[g.table] then
			local okT, tbs = pcall(groupTables[g.table], input, ui)
			for _, tb in ipairs(okT and type(tbs) == "table" and tbs or {}) do rows[#rows + 1] = tb end
		end
		if #rows > 0 then
			local title = g.title and input.tr(M.ID, key .. "_g" .. gi, g.title) or nil
			if title and folding then
				-- base's fold per group (the UI review 22), the first
				-- tabs.GROUP_OPEN of them open
				local fk = M.groupKey(tab.key, gi)
				openSoFar = openSoFar + 1
				local open = openSoFar <= (tonumber(tabs.GROUP_OPEN) or 1)
				groupFold[gi] = { key = fk, open = open }
				ruleBlocks[#ruleBlocks + 1] = { kind = "more", key = fk, title = title, open = open,
					moreTip = ui("show_more_tip"), lessTip = ui("show_less_tip") }
				for _, r in ipairs(rows) do r.under, r.underOpen = fk, open end
			elseif title then
				ruleBlocks[#ruleBlocks + 1] = { kind = "sub", text = title }
			end
			for _, r in ipairs(rows) do ruleBlocks[#ruleBlocks + 1] = r end
			-- the tab's table right after the group it belongs to
			-- (tab.rulesGroup), under that group's fold
			if gi == tab.rulesGroup then
				local gf = groupFold[gi]
				for _, tb in ipairs(tableBlocks) do
					if gf then tb.under, tb.underOpen = gf.key, gf.open end
					ruleBlocks[#ruleBlocks + 1] = tb
				end
				tableBlocks = {}
			end
		end
	end
	-- no group for it (none, or its group left empty): after the rows
	for _, tb in ipairs(tableBlocks) do ruleBlocks[#ruleBlocks + 1] = tb end
	if #ruleBlocks > 0 then
		blocks[#blocks + 1] = { kind = "h", text = input.tr(M.ID, key .. "_rules", tab.rulesTitle) }
		for _, b in ipairs(ruleBlocks) do blocks[#blocks + 1] = b end
	end
	-- the values of this game: the heading only over something to show
	-- (a tab whose features on add no value rows, such as the economy tab
	-- with only ship_rework, would show it alone)
	local nowAt = #blocks + 1
	blocks[nowAt] = { kind = "h", text = nowHeading }
	if tab.live and live[tab.live] then live[tab.live](input, ui, blocks, nowHeading) end
	-- the graph brings its own heading, and this one for when it cannot be
	-- drawn (ui.lua)
	if blocks[nowAt + 1] and blocks[nowAt + 1].kind == "indexchart" then table.remove(blocks, nowAt) end
	local vrows = M.values(input, ui, tab.key)
	if #vrows > 0 then
		-- one table with the live block's rows when it ends in one
		local last = blocks[#blocks]
		if last and last.kind == "values" then
			for _, r in ipairs(vrows) do last.rows[#last.rows + 1] = r end
		else
			blocks[#blocks + 1] = { kind = "values", rows = vrows }
		end
	end
	if #blocks == nowAt then blocks[nowAt] = nil end
	-- the hints
	local hints = {}
	for i, h in ipairs(tab.hints or {}) do
		if needed(input, h.needs) then hints[#hints + 1] = { kind = "hint", text = M.text(input.tr(M.ID, key .. "_hint" .. i, h)) } end
	end
	if #hints > 0 then
		blocks[#blocks + 1] = { kind = "h", text = ui("hints_heading") }
		for _, b in ipairs(hints) do blocks[#blocks + 1] = b end
	end
	-- the features
	blocks[#blocks + 1] = { kind = "h", text = ui("features_heading") }
	for _, item in ipairs(present) do
		local on = input.isOn(item.id) == true
		local name = input.featureName and input.featureName(item.id)
		-- (the settings' name key: a translation file gives it in strings.json
		-- and, where _ is not asked, here)
		name = type(name) == "table" and text.pick(name, input.lang, text.paramNameKey(item.id)) or item.id
		blocks[#blocks + 1] = { kind = "feature", id = item.id, name = M.text(name), on = on, state = on and ui("on") or ui("off") }
	end
	return blocks
end

------------------------------------------------------------------------
-- the About page (about.lua's texts, D-20261118-22)
------------------------------------------------------------------------

-- the strings.json keys of about.lua's texts: about_<field>, a block's
-- about_b<i>, a row's about_b<i>_r<j> (its label) and _res (its text; a
-- row with an address has none, the address is not translated)
local function aboutKey(i, j, res)
	return "about_b" .. i .. (j and ("_r" .. j) or "") .. (res and "_res" or "")
end

-- about.lua's texts for F.strings (A: about.lua's shape, for the tests)
function M.aboutStrings(A)
	A = A or about
	local out = {}
	for field, key in pairs({ tabTooltip = "about_tip", head = "about_head", versionLine = "about_version", versionLineRelease = "about_version_release" }) do
		if type(A[field]) == "table" then out[key] = { ja = A[field].ja, en = A[field].en } end
	end
	for i, blk in ipairs(A.blocks or {}) do
		if blk.kind == "rows" then
			for j, r in ipairs(blk.rows or {}) do
				out[aboutKey(i, j)] = { ja = r.ja, en = r.en }
				if type(r.right) == "table" then out[aboutKey(i, j, true)] = { ja = r.right.ja, en = r.right.en } end
			end
		else
			out[aboutKey(i)] = { ja = blk.ja, en = blk.en }
		end
	end
	return out
end

-- a row's address: the about.lua field it names, nil when that is not a
-- non-empty string
local function address(A, r)
	local u = type(r) == "table" and type(r.url) == "string" and A[r.url] or nil
	if type(u) == "string" and u ~= "" then return u end
	return nil
end

-- whether a rows block has a row to show (a row with an address, or with
-- a text on its right)
local function rowShown(A, r)
	if type(r) ~= "table" then return false end
	if r.url ~= nil then return address(A, r) ~= nil end
	return type(r.right) == "table"
end

-- The About page: { key = "about", title, tooltip (the tag's), blocks }.
-- The blocks are the other tabs' kinds: the head as a section title
-- ("h"), the version line in the grey note, "p" for body text, "rule"
-- rows (left the item, right its text or address), "note" for the small
-- print. input.version / input.build: core.VERSION / core.BUILD, read
-- each time the snapshot is built; without a build id the short line
-- (a release's), without a version no line. A: about.lua's shape (the
-- tests). Empty texts and rows without an address are left out, and an
-- ifAddress heading goes with them when no row under it has one.
function M.aboutTab(input, A)
	A = A or about
	local function ui(key) return input.tr(M.ID, key, tabs.UI[key]) end
	-- a text whose table is missing is none (not the key)
	local function t(key, fb)
		if type(fb) ~= "table" then return "" end
		return M.text(input.tr(M.ID, key, fb))
	end
	local blocks = {}
	local head = t("about_head", A.head)
	if head ~= "" then blocks[#blocks + 1] = { kind = "h", text = head } end
	local v, build = input.version, input.build
	if type(v) == "string" and v ~= "" then
		local line = (type(build) == "string" and build ~= "")
			and M.fill(t("about_version", A.versionLine), v, build)
			or M.fill(t("about_version_release", A.versionLineRelease), v)
		if line ~= "" then blocks[#blocks + 1] = { kind = "note", text = line } end
	end
	local list = A.blocks or {}
	for i, blk in ipairs(list) do
		if type(blk) ~= "table" then
			-- left out
		elseif blk.kind == "rows" then
			for j, r in ipairs(blk.rows or {}) do
				if rowShown(A, r) then
					local cond = t(aboutKey(i, j), r)
					local res = address(A, r) or t(aboutKey(i, j, true), r.right)
					if cond ~= "" and res ~= "" then
						blocks[#blocks + 1] = { kind = "rule", cond = cond, res = res, arrow = ui("rule_arrow"), text = cond .. " " .. ui("rule_arrow") .. " " .. res }
					end
				end
			end
		else
			local shown = true
			if blk.ifAddress then
				-- the next rows block: shown only with a row that has its address
				shown = false
				for k = i + 1, #list do
					local nb = list[k]
					if type(nb) == "table" and nb.kind == "rows" then
						for _, r in ipairs(nb.rows or {}) do
							if address(A, r) then shown = true end
						end
						break
					end
				end
			end
			local s = shown and t(aboutKey(i), blk) or ""
			if s ~= "" then
				local kind = blk.kind == "heading" and "h" or blk.kind == "small" and "note" or "p"
				blocks[#blocks + 1] = { kind = kind, text = s }
			end
		end
	end
	return { key = M.ABOUT_TAB, title = head, tooltip = t("about_tip", A.tabTooltip), blocks = blocks }
end

-- The whole window as data. input:
--   lang         "ja" / "en"
--   tr(id, key, fallback)  translated text (core/text.lua get)
--   isOn(id)     ctx.isOn: true / false, nil when not in the index
--   featureName(id)  the feature's { ja, en } name, nil when unknown
--   optionLabel(id, key)  the label of a feature's setting as chosen, in
--                lang (nil when unknown; a tab line's option)
--   optionValue(id, key)  that setting's value as chosen (nil when unknown;
--                a tab line's option.alt)
--   year         the game year (nil when unreadable)
--   era, psx, prosperity   ctx.peek of era_and_region,
--                passenger_speed_xp, prosperity_xp (nil when nothing
--                saved)
--   towns        live.lua rows { id, name, level, ratings } (nil)
--   ratingName(r)  a rating's name (base's _()), nil for the fallback
--   models       { speed, exposure, express } model modules (speed:
--                passenger_speed_xp/model.lua, exposure:
--                exposure_pollution_rating/exposure.lua; no subsidy share,
--                D-20261126-21; express: express_fare/model.lua, its
--                thresholds by decade)
--   inflation    price_index.currentRates() of this GUI (nil: unreadable)
--   express      ctx.peek of express_fare (its saved thresholds .th)
--   backgrounds  the approved background paragraphs (backgrounds.lua);
--                nil: the file tabs.lua loaded, false: none
--   texts, region   era_and_region's modules
--   again        the buttons that open a window again: { events, extras },
--                each a list of { key, label } (events.buttons, extras.buttons)
--   heritage     heritage_train's slice while that feature is on
--   expo         the big events' rows while that feature is on (expo/papers.lua rows)
--   welcome      true while the welcome page is due (marked seen on close)
--   version, build  core.VERSION / core.BUILD (the About page's version line)
--   stats        the statistics tab's figures (stats_live.snapshot; nil
--                before its first read): the tab { key, title, stats =
--                stats_view.model, records }
--   records      the company's records (extras.records), over its tables
function M.snapshot(input)
	local function ui(key) return input.tr(M.ID, key, tabs.UI[key]) end
	local snap = { title = ui("window_title"), tooltip = ui("button_tooltip"), close = ui("close"), tabs = {}, eras = {},
		welcome = input.welcome == true or nil,
		-- the rule hints' switch (the welcome page's check shows it; the
		-- window drops the player's click once this agrees with it)
		hintsOn = input.hintsOn,
		erasNone = ui("eras_none"), erasHint = ui("eras_hint"),
		nav = { prev = ui("page_prev"), next = ui("page_next"), first = ui("page_first"), last = ui("page_last") } }
	snap.now = input.year and M.fill(ui("now"), input.year) or ui("now_no_year")
	-- the welcome tab first, whatever else is in the index (it is this
	-- window's own page: none without the window)
	if input.isOn(M.ID) ~= nil then
		local intro = M.introTab(input, ui)
		if #intro.pages > 0 then snap.tabs[1] = intro end
	end
	for _, tab in ipairs(tabs.TABS) do
		local present = {}
		for _, item in ipairs(tab.features) do
			if input.isOn(item.id) ~= nil then present[#present + 1] = item end
		end
		if #present > 0 then
			snap.tabs[#snap.tabs + 1] = { key = tab.key, title = input.tr(M.ID, "tab_" .. tab.key, tab.title), blocks = M.ruleTab(input, ui, tab, present, snap.now) }
		end
		-- the statistics tab after its neighbour (with the window, as the
		-- welcome: it reads the game, no feature of its own). input.stats:
		-- the GUI reader's last figures (stats_live.snapshot), nil before
		-- the first read (every value "-", the lines calculating)
		if tab.key == tabs.STATS.after and input.isOn(M.ID) ~= nil then
			snap.tabs[#snap.tabs + 1] = { key = tabs.STATS.key, title = input.tr(M.ID, "tab_" .. tabs.STATS.key, tabs.STATS.title),
				stats = statsView.model(input.stats, input.lang, ui), records = input.records }
		end
	end
	-- the About page, the AoM tag's tab (with the window: it is this
	-- window's own page, as the welcome)
	if input.isOn(M.ID) ~= nil then snap.about = M.aboutTab(input) end
	-- the decade buttons of the era tab (each opens the popup)
	if input.texts and input.region and input.isOn("era_and_region") ~= nil then
		for _, d in ipairs(M.decades(input.year, input.texts, input.region)) do
			snap.eras[#snap.eras + 1] = { decade = d, label = M.fill(ui("decade_label"), d) }
		end
	end
	return snap
end

-- The era popup as data: one decade's introduction in its own window.
-- input: lang, tr, isOn, era (era_and_region's slice), texts, region,
-- vehicleModels (M.vehicleRows' models; nil: every vehicle line shown),
-- decade (the one to show; nil or outside the written range: none),
-- subsidyMult (transit_subsidy's setting factor for its line; nil: x1),
-- pending (the decade opened by itself, marked seen when the popup closes
-- on it). Returns nil when there is nothing to show; else
--   { decade, title (window bar), heading ("1900年代（欧州）／<title>"),
--     image, imageCredit (shown under it),
--     sections = { { key, label, lines = { text } } (background without
--       a label, game changes),
--       { key, label, rows = { { kind, kindLabel, text } }, lines (the
--       rows' texts, for whatever reads a section as text), count, limit, more, less,
--       moreTip, lessTip } (the new vehicles, the sale ends: a list longer
--       than limit shows its first limit rows and opens / folds) }, in the
--     order background, new vehicles, sale ends, game changes (the UI
--     design's canvas 5), the empty ones left out,
--     sourcesLabel, sources = { text }, sourcesAnyFont (true where the
--     language's font lacks the Japanese in the titles, which are never
--     translated; nil elsewhere), borrowed, button (the decade's
--     flavour text, "Close" without one), buttonTip (its tooltip: whose
--     words the flavour text is; nil without either), pending }
function M.popup(input)
	if not (input.texts and input.region) or input.isOn("era_and_region") == nil then return nil end
	local d = tonumber(input.decade)
	if not d then return nil end
	local function ui(key) return input.tr(M.ID, key, tabs.UI[key]) end
	-- transit_subsidy's line only while it is on, at its setting's factor
	-- (input.subsidyMult; nil: x1)
	local subsidy = input.isOn("transit_subsidy") == true and (tonumber(input.subsidyMult) or true)
	-- the expected speed lines only while passenger_speed_xp rates with
	-- them, as in the notification (era_and_region logic.checkDecade)
	local speeds = input.isOn("passenger_speed_xp") == true
	-- the vehicle emission steps only while vehicle_emissions sets them
	local emissions = input.isOn("vehicle_emissions") == true
	-- the express fare threshold only while express_fare rates with it
	local express = input.isOn("express_fare") == true
	-- the pollution sensitivity line only while exposure_pollution_rating
	-- rates with the table; the pollution control lines only while a
	-- measure can be fitted (industry_upgrades with emission_factors)
	local sensitivity = input.isOn("exposure_pollution_rating") == true
	local controls = input.isOn("industry_upgrades") == true and input.isOn("emission_factors") == true
	-- the boost's levels in the same lines while industry_upgrades is on
	-- (the boost needs no emission_factors), and the clean maintenance
	-- building / depot line while those features add them
	local boosts = input.isOn("industry_upgrades") == true
	local cleanMaintenance = input.isOn("clean_maintenance") == true
	local cleanDepot = input.isOn("clean_depot") == true
	-- vanilla's inflation setting as the indices read it, in the save's
	-- first introduction only (the one the notification carries it in) and
	-- while price_index applies them; input.inflation: this GUI's
	-- price_index.currentRates() (level nil: unreadable, 0 told as normal)
	local inflation = nil
	if input.isOn("price_index") == true and type(input.inflation) == "table" and type(input.texts.inflationDecade) == "function"
		and type(input.era) == "table" and d == input.texts.inflationDecade(input.era.recordedYear) then
		inflation = tonumber(input.inflation.level) or 0
	end
	-- the express threshold in the save's first introduction even where it
	-- does not change, as the notification (era_and_region logic)
	local expressFirst = express and type(input.era) == "table" and type(input.texts.inflationDecade) == "function"
		and d == input.texts.inflationDecade(input.era.recordedYear) or nil
	local e = M.entry(d, input.era, input.lang, input.tr, input.texts, input.region, nil,
		{ speeds = speeds, emissions = emissions, sensitivity = sensitivity, controls = controls, boosts = boosts,
			cleanMaintenance = cleanMaintenance, cleanDepot = cleanDepot, express = express,
			expressFirst = expressFirst, subsidy = subsidy, inflation = inflation }, input.vehicleModels)
	if not e then return nil end
	-- the button says the decade's own line (the era texts' flavour, kept
	-- as the popup's own colour: chosen over vanilla's plain OK),
	-- with whose words it is as its tooltip; a decade without a line closes
	-- with the usual word and no tooltip
	local line = e.button ~= "" and e.button or nil
	local p = {
		decade = d,
		title = ui("popup_title"),
		-- wrapped by the game at the popup's width (era_popup.css.lua)
		heading = M.text(e.title and M.fill(ui("popup_heading"), e.heading, e.title) or e.heading),
		image = e.image,
		imageCredit = e.imageCredit,
		sections = {},
		sourcesLabel = ui("sources"),
		sources = e.sources,
		sourcesAnyFont = not l10n.hasCjkFont(input.lang) or nil,
		borrowed = e.borrowed,
		button = line or ui("close"),
		buttonTip = line and e.buttonTip or nil,
		pending = tonumber(input.pending) == d and d or nil,
	}
	local function section(key, list)
		if #list == 0 then return end
		p.sections[#p.sections + 1] = { key = key, label = ui(key), lines = list }
	end
	-- a vehicle list: its count beside the title; a long one (twenty and
	-- more in some decades) folded to its first few, in the list's own
	-- order (by year), so the first rows are the decade's first arrivals
	-- (decision 2026-11-16: too long)
	local function list(key, rows)
		if #rows == 0 then return end
		local out, texts = {}, {}
		for i, r in ipairs(rows) do
			out[i] = { kind = r.kind, kindLabel = r.kind and ui("kind_" .. r.kind) or nil, text = r.text }
			texts[i] = r.text
		end
		local sec = { key = key, label = ui(key), rows = out, lines = texts, count = M.fill(ui("list_count"), #rows) }
		if #rows > M.POPUP_VEHICLES then
			sec.limit = M.POPUP_VEHICLES
			sec.more = M.fill(ui("show_more"), #rows - M.POPUP_VEHICLES)
			sec.less = ui("show_less")
			sec.moreTip = ui("show_more_tip")
			sec.lessTip = ui("show_less_tip")
		end
		p.sections[#p.sections + 1] = sec
	end
	section("background", e.body and { e.body } or {})
	list("vehicles", e.vehicles)
	list("ended", e.ended)
	section("systems", e.systems)
	return p
end

return M
