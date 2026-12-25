-- The attraction tool in the build menu's perks (decision D-20261118-11):
-- one item per industry type; pick an item, click a town on the map, and
-- confirm in the dialog that opens (D-20261128-07: it replaced the two
-- clicks on the map, whose tooltip was hard to read; dialog.lua). Raw
-- industries (no input cargo: mines, farms, forests, ...) go in vanilla's
-- "Prospecting" tab, processing works in a tab of their own, "Industry
-- attraction" (decision D-20261119-07: vanilla's prospecting is gone,
-- prospecting_off, and the place players know it from now attracts raw
-- industries by the same rules). In both tabs only the types the map has
-- a demand or a use for can be picked (D-20261119-10, M.demandReason); the
-- rest stay listed, greyed, with the reason; so are all of them while an
-- attraction is under way or the next one's condition is not met. This
-- module is the pure part: the slots, the menu definitions, the dialog's
-- contents and the tooltip's lines. No game API: attract_tool.script.lua hands in what the
-- engine says (the types, the quote, the clock) and draws.
-- A type not unlocked yet by industry_unlock is greyed too, in both tabs,
-- whatever the map has (D-20261129-22, M.lockedTypes).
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
-- plan's 1.6). The next attraction's condition and one under way grey
-- the item with the reason; the money and the year are told on the map's
-- tooltip and in the dialog, every reason at once (D-20261117-45).
-- pure: which cargo the town pyramid unlocks (its tiers), for lockedTypes
local unlockRules = require "hummer_age_of_mobility::/features/industry_unlock/rules.lua"

local M = {}

M.SLOTS = 40
-- real seconds a quote for one town and type is kept while the mouse
-- moves (the GUI script builds it; a click always asks again)
M.QUOTE_SECONDS = 0.5
-- real seconds the map-wide reasons the build menu greys its items with
-- (one under way, the next attraction's condition) are kept before they
-- are asked again
M.STATUS_SECONDS = 1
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

-- The types not unlocked yet by industry_unlock's town pyramid
-- (D-20261129-22: "未解禁の産業は誘致できない（資源産業含む）"): a type is
-- unlocked when it is in the chain (chains: world.chains, the climate's
-- cargoRequiredIndustries) of a cargo outside the unlock table (the start's
-- cargo: tier below industry_unlock's first tier, or no tier known) or of
-- a cargo unlocked (record.unlocked, industry_unlock's own record). The
-- target test is by the cargo's tier alone, not by whether towns demand
-- it: dyes and fabric (tier 2) are no town's demand and never unlocked
-- themselves, but vanilla spawns their works only for a chain a town
-- demands (clothes, tools, ...), so those works wait for that cargo.
-- Returns { [type] = cargo }, nil when nothing is locked: no table (an
-- unreadable or empty one must not grey anything, as demandReason), every
-- height done (industry_unlock's own "all unlocked"), or none left. cargo:
-- the category whose unlock opens the type first (D-20261129-23, the
-- tooltip's {1}): of the target cargo in its chains that towns can demand
-- (demandable(category) not false: industry_unlock unlocks only those, so
-- dyes would name an unlock that never comes), the one of the lowest tier
-- when it is alone in that tier; true when there is none, or two or more
-- (within a tier the unlock picks by the towns' free slots, rules.pick,
-- which cannot be told ahead: a name then might promise the wrong one,
-- D-20261129-23).
-- A type in no chain (another mod's, the strawberry farm) is never in it.
-- record nil: nothing unlocked yet (a new game before the feature's first
-- look has no record).
function M.lockedTypes(chains, record, demandable)
	if type(chains) ~= "table" or next(chains) == nil then return nil end
	record = type(record) == "table" and record or {}
	if record.allDone or (tonumber(record.done) or 0) >= unlockRules.LAST then return nil end
	local unlocked = type(record.unlocked) == "table" and record.unlocked or {}
	local inChain, open, first = {}, {}, {}
	for cargo, tags in pairs(chains) do
		local tier = unlockRules.tierOf(cargo)
		local target = unlockRules.isTarget({ tier = tier })
		local named = target and not unlocked[cargo] and not (type(demandable) == "function" and demandable(cargo) == false)
		for _, tag in ipairs(type(tags) == "table" and tags or {}) do
			inChain[tag] = true
			if not target or unlocked[cargo] then open[tag] = true end
			local f = first[tag]
			if named then
				if f == nil or tier < f.tier then
					first[tag] = { tier = tier, cargo = cargo, n = 1 }
				elseif tier == f.tier then
					f.n = f.n + 1
				end
			end
		end
	end
	local out, any = {}, false
	for tag in pairs(inChain) do
		if not open[tag] then
			local f = first[tag]
			out[tag] = f and f.n == 1 and f.cargo or true
			any = true
		end
	end
	return any and out or nil
end

-- a set's keys sorted, joined (the GUI script's change test and its log)
function M.setText(set)
	local keys = {}
	for k in pairs(type(set) == "table" and set or {}) do keys[#keys + 1] = tostring(k) end
	table.sort(keys)
	return table.concat(keys, ",")
end

-- Why a type cannot be attracted for its unlock, nil when it can.
-- locked: { [type] = the cargo's name, or true } (the GUI script's
-- M.lockedTypes with the names put in). The words are t.tip_locked ({1}
-- the cargo) or, without a name, t.tip_locked_none (one place:
-- industry_closure's strings, D-20261129-23).
function M.unlockReason(entry, locked, t)
	if type(entry) ~= "table" or type(locked) ~= "table" or entry.tag == nil or not locked[entry.tag] then return nil end
	t = t or {}
	local name = str(locked[entry.tag])
	if name and t.tip_locked then return fill(t.tip_locked, name) end
	-- no labels: still a reason ("?", as the tooltip's lines), so the menu
	-- greys as the quote refuses
	return t.tip_locked_none or "?"
end

-- the type's own reason: the unlock's alone while it is locked
-- (D-20261129-23: one line, the next step to take; "nothing wants it"
-- tells nothing to do before the unlock), else the demand's; nil when none
function M.ownReason(entry, locked, snap, t)
	local a = M.unlockReason(entry, locked, t)
	if a then return a end
	local b = M.demandReason(entry, snap, t)
	if b and b ~= "" then return b end
	return nil
end

-- The item's text in the menu's description: what it does and the cargo
-- in -> out (the names; the menu's text cannot hold icons). The cost and
-- the wait are not written: the menu keeps the definitions it read first,
-- and both change (the price index; the next attraction's condition is
-- on the item's grey and the map's tooltip, the cost in the dialog).
function M.description(entry, t)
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
-- disabledFn: the reason the item cannot be used now (M.menuReason), nil
-- when it can.
function M.definition(resName, slot, entry, t, recipe, town, disabledFn)
	t = t or {}
	local icon = entry.icon or M.FALLBACK_ICON
	local def = {
		resName = resName,
		icon = { icon = icon, lockedIcon = entry.lockedIcon },
		previewIcon = { icon = entry.previewIcon or icon },
		name = fill(t.item_name, entry.name),
		description = M.description(entry, t),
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

-- The item's grey: the type's own reason (M.demandReason) and the
-- map-wide ones (an attraction under way, the next one's condition), one
-- a line; nil when none
function M.menuReason(own, mapReasons)
	local out = {}
	if type(own) == "string" and own ~= "" then out[#out + 1] = own end
	for _, r in ipairs(type(mapReasons) == "table" and mapReasons or {}) do
		if type(r) == "string" and r ~= "" then out[#out + 1] = r end
	end
	if #out == 0 then return nil end
	return table.concat(out, "\n")
end

------------------------------------------------------------------------
-- the dialog
------------------------------------------------------------------------

-- The confirmation's contents for a quote (a town's): title, text (what,
-- where, the days, the refund: the three facts), the attracting button's
-- text with the cost at its head and whether it can be pressed, the
-- cancel button's text. When it cannot be pressed, every reason (the map
-- tooltip's words): reasons, one a line, shown above the text (a greyed
-- button shows no tooltip, D-20261218-26), and okTip, the same joined.
-- The text stays as when it can be pressed. nil without a town or labels.
function M.dialog(q)
	if type(q) ~= "table" or type(q.t) ~= "table" or q.town == nil then return nil end
	local t = q.t
	local days = type(q.days) == "table" and q.days or {}
	local d = {
		title = t.attract_title,
		text = fill(t.dlg_text, q.town, q.typeName, days[1] or "?", days[2] or "?"),
		okText = fill(t.dlg_ok, q.costText or "?"),
		okEnabled = q.ok == true,
		cancelText = t.dlg_cancel,
	}
	if not d.okEnabled then
		local reasons = {}
		for _, r in ipairs(type(q.reasons) == "table" and q.reasons or {}) do reasons[#reasons + 1] = tostring(r) end
		if #reasons == 0 then reasons[1] = t.tip_failed or "?" end
		d.reasons = reasons
		d.okTip = table.concat(reasons, "\n")
	end
	return d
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
-- town under the mouse: choose one) or "hover" (a town). A town that can
-- be attracted to: its name alone, green (the cost and the wait are in
-- the dialog); one that cannot: its name and every reason, one a line,
-- red (D-20261117-45).
function M.lines(q, phase)
	if type(q) ~= "table" or type(q.t) ~= "table" then return {} end
	local t = q.t
	local out = {}
	local function add(text, kind)
		if text ~= nil and text ~= "" then out[#out + 1] = { text = tostring(text), kind = kind } end
	end
	if phase == "none" or q.town == nil then
		add(t.tip_choose, "info")
		return out
	end
	if q.ok then
		add(q.town, "good")
		return out
	end
	add(q.town, "info")
	local n = #out
	for _, r in ipairs(type(q.reasons) == "table" and q.reasons or {}) do add(r, "bad") end
	if #out == n then add(t.tip_failed or "?", "bad") end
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
