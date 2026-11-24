-- The attraction tool in the build menu's perks (decision D-20261118-11):
-- one item per industry type; pick an item, click a town on the map,
-- click the same town again to attract (the UI design's two clicks). Raw
-- industries (no input cargo: mines, farms, forests, ...) go in vanilla's
-- "Prospecting" tab, processing works in a tab of their own, "Industry
-- attraction" (decision D-20261119-07: vanilla's prospecting is gone,
-- prospecting_off, and the place players know it from now attracts raw
-- industries by the same rules). In both tabs only the types the map has
-- a demand or a use for can be picked (D-20261119-10, M.demandReason); the
-- rest stay listed, greyed, with the reason. This module is the pure part:
-- the slots, the menu definitions, the confirmation's steps and the
-- tooltip's lines. No game API: attract_tool.script.lua hands in what the
-- engine says (the types, the quote, the clock) and draws.
--
-- Why slots: the menu reads its tools from construction_tool resources,
-- one definition per resource (construction_react_util forEachDefinition),
-- and resources are files that cannot grow in a game. The climate and
-- other mods decide how many industry types there are (base: about 32 in
-- all, about 20 a climate), so M.SLOTS resources wait (slots/attract_NN),
-- each taking the n-th type of the map; a slot without a type is hidden
-- by its isDisabledFn.
--
-- Why no company metadata on the items: with it the company window would
-- list them as rank rewards (getAllCompanyDefinitions), and vanilla's
-- lock, cooldown bar and "Cooldown: x" in the menu come only from a
-- company permit, which AoM cannot consume without side effects (the
-- plan's 1.6). The wait, the money and the year are told on the map's
-- tooltip instead, every reason at once (D-20261117-45).
local M = {}

M.SLOTS = 40
-- the second click must come within this many real seconds, on the same
-- town (the UI design's confirmation)
M.CONFIRM_SECONDS = 5
-- and not sooner than this: base's selector helper may hand one press in
-- twice (its Selector onSelect and the IA_APPLY input action), which must
-- not count as the second click
M.CONFIRM_MIN_SECONDS = 0.3
-- real seconds a request sent is taken as on its way while the game
-- script's queue has not shown it yet (its own timeout is 30 s), and
-- after which an outcome never seen is no longer waited for
M.SENT_SECONDS = 40
-- real seconds a quote for one town and type is kept while the mouse
-- moves (the GUI script builds it; a click always asks again)
M.QUOTE_SECONDS = 0.5
-- the processing works' tab: between vanilla's prospecting (1000) and
-- mechanics (10000)
M.CATEGORY = "hummer_aom_attraction"
M.CATEGORY_ORDER = 2000
-- the raw industries' tab: vanilla's own (gui/construction/menu/
-- menu_categories/category_prospections.res: order 1000, its icon, the
-- name "Prospecting"), used as it is
M.RAW_CATEGORY = "prospections"
-- an item's place in its tab (vanilla's prospection items count the same
-- way from their res' order)
M.ITEM_ORDER = 1000
-- a type without a build menu picture of its own (another mod's): the
-- picture vanilla gives an item without a preview
M.FALLBACK_ICON = "::/gui/construction/tools/temp_upgradetool.tga"

-- {1}, {2}, ... in s replaced by the arguments
local function fill(s, ...)
	local args = { ... }
	return (tostring(s or ""):gsub("{(%d+)}", function(i)
		local v = args[tonumber(i)]
		return v ~= nil and tostring(v) or ""
	end))
end
M.fill = fill

local function str(v)
	return type(v) == "string" and v ~= "" and v or nil
end

-- The years a type can be built in: the union of its constructions'
-- (0 = no bound), as the menu tests one item (construction.tl: yearFrom
-- 0 or <= year, yearTo 0 or > year). A type with an old and a new
-- construction stays in the menu across both.
function M.availability(list)
	local from, to = nil, nil
	for _, e in ipairs(list or {}) do
		local f, t = tonumber(e.from) or 0, tonumber(e.to) or 0
		if f == 0 or from == 0 then from = 0 else from = math.min(from or f, f) end
		if t == 0 or to == 0 then to = 0 else to = math.max(to or t, t) end
	end
	return { yearFrom = from or 0, yearTo = to or 0 }
end

-- A raw industry: one whose construction takes no cargo in (ins: the
-- input cargo list of world.typeInfos). A stock list that could not be
-- read (stocksRead false: another mod's updateScript of another shape)
-- or no list at all tells nothing, and such a type stays with the
-- processing works: a works in the Prospecting tab would mislead more
-- than a mine in the attraction tab.
function M.isRaw(ins, stocksRead)
	if stocksRead == false then return false end
	return type(ins) == "table" and #ins == 0
end

-- The cargo a type makes, across all its constructions (one with other
-- outputs, another mod's, counts too), each cargo once (by id, else by
-- name), in the order first seen: what the demand is asked about
-- (M.demandReason); the menu's text keeps the first construction's.
function M.outsOf(list)
	local out, seen = {}, {}
	for _, e in ipairs(type(list) == "table" and list or {}) do
		for _, c in ipairs(type(e) == "table" and type(e.outs) == "table" and e.outs or {}) do
			local key = type(c) == "table" and (tonumber(c.id) or c.name) or nil
			if key ~= nil and not seen[key] then
				seen[key] = true
				out[#out + 1] = c
			end
		end
	end
	return out
end

-- The slots: the climate's types (types: the tags of its placementParams)
-- that have an industry construction of their own (infos: world.typeInfos),
-- in the build menu's industry order (the first construction's menu
-- order; none last), then by name. Each { tag, name, icon, lockedIcon,
-- previewIcon, years, ins, outs } from its first construction (by id).
-- raw: no input cargo (it goes in the Prospecting tab).
-- Returns the list (at most M.SLOTS) and how many were left out.
function M.slots(types, infos)
	local out = {}
	for _, tag in ipairs(types or {}) do
		local list = type(infos) == "table" and infos[tag] or nil
		if type(list) == "table" and #list > 0 then
			local first = list[1]
			local named = first
			for _, e in ipairs(list) do
				if str(e.name) then named = e; break end
			end
			out[#out + 1] = {
				tag = tag, name = str(named.name) or tag, icon = str(first.icon), lockedIcon = str(first.lockedIcon),
				previewIcon = str(first.previewIcon), order = tonumber(first.order), years = M.availability(list),
				ins = first.ins or {}, outs = first.outs or {}, raw = M.isRaw(first.ins, first.stocksRead),
				made = M.outsOf(list),
			}
		end
	end
	table.sort(out, function(a, b)
		if a.order ~= b.order then
			if a.order == nil then return false end
			if b.order == nil then return true end
			return a.order < b.order
		end
		if a.name ~= b.name then return a.name < b.name end
		return a.tag < b.tag
	end)
	local over = 0
	while #out > M.SLOTS do
		table.remove(out)
		over = over + 1
	end
	return out, over
end

-- a list of cargo names ({ name, icon } each), joined
local function names(list, sep)
	local out = {}
	for _, c in ipairs(list or {}) do
		local n = type(c) == "table" and str(c.name) or nil
		if n then out[#out + 1] = n end
	end
	return table.concat(out, sep)
end

-- Why a type cannot be attracted now, nil when it can (D-20261119-10:
-- "only the types the map has a demand or a use for", the reading of
-- D-20261117-12's "the types that can be built this year", since base's
-- industries have no years): a type whose cargo some town demands or an
-- industry on the map takes in, or a type already on the map. snap:
-- world.demand() ({ demanded, used, present }; nil when it cannot be
-- read: nothing is greyed). A type whose output is not known (none, or a
-- cargo without an id) tells nothing and stays open: an item greyed by
-- mistake would hide a type for good, one too many costs nothing.
-- Both tabs alike (raw industries and processing works).
function M.demandReason(entry, snap, t)
	if type(entry) ~= "table" or type(snap) ~= "table" then return nil end
	if type(snap.present) == "table" and entry.tag ~= nil and snap.present[entry.tag] then return nil end
	-- every construction's cargo when the slot has it, else the shown one
	local outs = type(entry.made) == "table" and entry.made or type(entry.outs) == "table" and entry.outs or {}
	if #outs == 0 then return nil end
	local demanded = type(snap.demanded) == "table" and snap.demanded or {}
	local used = type(snap.used) == "table" and snap.used or {}
	for _, c in ipairs(outs) do
		local id = type(c) == "table" and tonumber(c.id) or nil
		if id == nil or demanded[id] or used[id] then return nil end
	end
	t = t or {}
	local n = names(outs, t.list_sep or ", ")
	if n == "" then return t.tip_demand_none end
	return fill(t.tip_demand, n)
end

-- The item's text in the menu's description: what it does, the cargo in
-- -> out (the names; the menu's text cannot hold icons), the wait after
-- one is built (cooldownText: "Cooldown: 5 Years", nil for none), and
-- that a failure is not billed. The cost is not written: the menu keeps
-- the definitions it read first, and the cost follows the price index
-- (the map's tooltip has it).
function M.description(entry, t, cooldownText)
	t = t or {}
	local lines = { fill(t.item_desc, entry.name) }
	local sep = t.list_sep or ", "
	local ins, outs = names(entry.ins, sep), names(entry.outs, sep)
	if ins ~= "" and outs ~= "" then
		lines[#lines + 1] = ins .. " → " .. outs
	elseif outs ~= "" then
		lines[#lines + 1] = "→ " .. outs
	elseif ins ~= "" then
		lines[#lines + 1] = ins .. " →"
	end
	if cooldownText then lines[#lines + 1] = cooldownText end
	lines[#lines + 1] = t.attract_noplace
	return table.concat(lines, "\n")
end

-- The tab of a slot's item: vanilla's Prospecting for a raw industry,
-- the Industry attraction tab for the rest
function M.categoryOf(entry)
	if type(entry) == "table" and entry.raw then return M.RAW_CATEGORY end
	return M.CATEGORY
end

-- The build menu's definition of one slot. recipe: the map's action
-- (attract_tool.script.lua); town: api.type.ComponentType.TOWN.
-- disabledFn: the reason the item cannot be used now (M.demandReason),
-- nil when it can.
function M.definition(resName, slot, entry, t, recipe, town, cooldownText, disabledFn)
	t = t or {}
	local icon = entry.icon or M.FALLBACK_ICON
	local def = {
		resName = resName,
		icon = { icon = icon, lockedIcon = entry.lockedIcon },
		previewIcon = { icon = entry.previewIcon or icon },
		name = fill(t.item_name, entry.name),
		description = M.description(entry, t, cooldownText),
		-- a tool of its own (Industry Tram Access 6428712 runs one); the town
		-- borders come from hudIcons, as vanilla's town tools ask for them
		action = "ACTION_CUSTOM",
		availability = { yearFrom = entry.years and entry.years.yearFrom or 0, yearTo = entry.years and entry.years.yearTo or 0 },
		params = {},
		hudIcons = { componentTypes = { town }, showTownBorders = true },
		customAction = { recipe = recipe, customParam = { tag = entry.tag, slot = slot } },
		menuCategory = { categories = { { category = M.categoryOf(entry), order = M.ITEM_ORDER + slot } } },
	}
	-- Greyed while the map has no demand or use for the type (the item
	-- stays in the list: the menu's availability holds years only). The
	-- field is vanilla's (construction.tl: definition.disabled.message
	-- greys the item, leaves its custom action unmade, so the map tool
	-- cannot start, and writes the message on the item's picture), but the
	-- menu keeps the definitions it read first, so it is looked up each
	-- time the menu reads it (twice an item every frame: disabledFn answers
	-- from the monthly snapshot without new strings), and is nil while the
	-- item can be used. Should the
	-- menu ever copy the definition, the map's tooltip still refuses with
	-- the same reason (industry_closure quoteTool).
	if type(disabledFn) == "function" then
		setmetatable(def, { __index = function(_, k)
			if k ~= "disabled" then return nil end
			local ok, why = pcall(disabledFn)
			if ok and type(why) == "string" and why ~= "" then return { message = why } end
			return nil
		end })
	end
	return def
end

------------------------------------------------------------------------
-- the two clicks
------------------------------------------------------------------------

-- st.arm = { town, tag, at }: the town picked by the first click, at =
-- the real seconds it was clicked. One for the whole GUI: one tool is
-- active at a time.

function M.isArmed(arm, town, tag, now)
	if type(arm) ~= "table" or town == nil then return false end
	if arm.town ~= town or arm.tag ~= tag then return false end
	local t, at = tonumber(now), tonumber(arm.at)
	if not t or not at or t < at then return false end
	return t - at <= M.CONFIRM_SECONDS
end

-- Is the first click (arm) on town with the tool of tag, its time left
-- aside: what the tooltip reads in its step, where no clock is read
-- (core/clock.lua); M.expire drops the arm when the time runs out.
function M.armedFor(arm, town, tag)
	if type(arm) ~= "table" or town == nil then return false end
	return arm.town == town and arm.tag == tag
end

-- The time of the first click run out at now (or the clock gone back): it
-- is forgotten, as a hover or a click would. For a tooltip left still,
-- where no hover comes; from the main thread, which reads the clock.
function M.expire(st, now)
	local arm = type(st) == "table" and st.arm or nil
	if type(arm) ~= "table" then return end
	local at, t = tonumber(arm.at), tonumber(now)
	if at and t and (t < at or t - at > M.CONFIRM_SECONDS) then st.arm = nil end
end

-- The mouse over town (nil: no town) with the tool of tag: another town or
-- another tool forgets the first click, and so does the time running out.
-- Off the towns it stays (moving across a road to the same town again).
function M.hover(st, town, tag, now)
	local arm = st.arm
	if type(arm) ~= "table" then return end
	if town ~= nil and (town ~= arm.town or tag ~= arm.tag) then st.arm = nil; return end
	if tag ~= arm.tag then st.arm = nil; return end
	local at, t = tonumber(arm.at), tonumber(now)
	if at and t and (t < at or t - at > M.CONFIRM_SECONDS) then st.arm = nil end
end

-- A click on town with the tool of tag; q: the quote asked for that click.
-- "none" (no town), "refused" (something stops it: the reasons are on the
-- tooltip), "armed" (the first click), "send" (the second, within the
-- time, on the same town).
function M.click(st, town, tag, now, q)
	if town == nil then return "none" end
	if type(q) ~= "table" or not q.ok then
		st.arm = nil
		return "refused"
	end
	if M.isArmed(st.arm, town, tag, now) then
		-- the same press a second time: still the first click
		if tonumber(now) - tonumber(st.arm.at) < M.CONFIRM_MIN_SECONDS then return "armed" end
		st.arm = nil
		return "send"
	end
	st.arm = { town = town, tag = tag, at = tonumber(now) }
	return "armed"
end

-- Is a request sent (sent = { at, ... }) still to be waited for at now
function M.sentOpen(sent, now)
	if type(sent) ~= "table" then return false end
	local at, t = tonumber(sent.at), tonumber(now)
	if not at or not t then return false end
	return t >= at and t - at <= M.SENT_SECONDS
end

-- The quote as it stands while a request sent is on its way: the GUI's
-- copy of the game state may not hold it in the queue yet, so the tool
-- says "being processed" (tip_pending) itself and refuses another (the game script would
-- refuse it for the wait, with a second notice)
function M.withPending(q)
	if type(q) ~= "table" or q.pending or type(q.t) ~= "table" then return q end
	local c = {}
	for k, v in pairs(q) do c[k] = v end
	local reasons = {}
	for _, r in ipairs(type(q.reasons) == "table" and q.reasons or {}) do reasons[#reasons + 1] = r end
	reasons[#reasons + 1] = q.t.tip_pending
	c.reasons, c.pending, c.ok = reasons, true, false
	return c
end

-- After a send: what the newest result says of it. sent = { town, seq }
-- (seq: the results counted when it was sent, q.seq); nil while nothing
-- newer is there, "close" when it was built (the tool closes: the wait
-- begins), "done" for any other outcome (the tool stays, another town can
-- be tried).
function M.outcome(sent, q)
	if type(sent) ~= "table" or type(q) ~= "table" or type(q.last) ~= "table" then return nil end
	local last = q.last
	if last.k ~= "attract" or tonumber(last.n) == nil or last.n <= (tonumber(sent.seq) or 0) then return nil end
	if tonumber(last.e) ~= tonumber(sent.town) then return nil end
	return last.r == "attracted" and "close" or "done"
end

------------------------------------------------------------------------
-- the tooltip
------------------------------------------------------------------------

-- the line kinds and their classes: vanilla's SimpleTooltipRecipe colours
-- (success / error-tape / information, font-scale-body) and AoM's grey
-- note in the small font (aom-note: a state told, nothing to act on)
M.CLASSES = {
	good = "font-scale-body, success",
	bad = "font-scale-body, error-tape",
	info = "font-scale-body, information",
	note = "font-scale-annotation, aom-note",
}

-- The tooltip's lines ({ text, kind } each) for a quote: phase "none" (no
-- town under the mouse), "hover" (a town), "armed" (the town of the first
-- click). Every reason that stops it, one a line, red, and then the cost
-- red as well; otherwise the town and type in green, a grey note and the
-- cost (red when the money is short, as vanilla's cost line).
function M.lines(q, phase)
	if type(q) ~= "table" or type(q.t) ~= "table" then return {} end
	local t = q.t
	local out = {}
	local function add(text, kind)
		if text ~= nil and text ~= "" then out[#out + 1] = { text = tostring(text), kind = kind } end
	end
	local short = q.enough == false
	local cost = q.costText and fill(t.tip_cost, q.costText) or nil
	if phase == "none" or q.town == nil then
		add(t.tip_choose, "info")
		add(cost, short and "bad" or "info")
		return out
	end
	if not q.ok then
		for _, r in ipairs(type(q.reasons) == "table" and q.reasons or {}) do add(r, "bad") end
		if #out == 0 then add(t.tip_failed or "?", "bad") end
		add(cost, "bad")
		return out
	end
	if phase == "armed" then
		add(fill(t.tip_armed, q.town, q.typeName), "good")
		add(t.tip_armed_note, "note")
	else
		add(fill(t.tip_here, q.town, q.typeName), "good")
		add(t.tip_here_note, "note")
	end
	add(cost, short and "bad" or "info")
	return out
end

------------------------------------------------------------------------
-- the slot resources
------------------------------------------------------------------------

M.SCRIPT = "hummer_age_of_mobility::/features/industry_closure/attract_tool.script"

-- the file name of slot i (1-based): slots/attract_01.res.lua ...
function M.resFile(i)
	return string.format("attract_%02d.res.lua", i)
end

-- The text of slot i's resource (tools/attract_slots.lua writes them; a
-- test checks the files say this)
function M.resSource(i)
	return table.concat({
		"-- Slot " .. i .. " of the industry attraction tab (attract_tool.lua: the",
		"-- slots). Written by tools/attract_slots.lua; do not edit by hand.",
		"function data()",
		"\treturn {",
		"\t\ttype = \"construction_tool\",",
		"\t\tdata = {",
		"\t\t\tgetDefinitionFn = { fileName = \"" .. M.SCRIPT .. "@getDefinition\", params = { slot = " .. i .. " } },",
		"\t\t\tisDisabledFn = { fileName = \"" .. M.SCRIPT .. "@isDisabled\", params = { slot = " .. i .. " } },",
		"\t\t},",
		"\t}",
		"end",
		"",
	}, "\n")
end

return M
