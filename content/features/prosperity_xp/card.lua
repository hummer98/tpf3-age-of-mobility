-- Pure Lua (no api) part of prosperity_xp's town window card: what it
-- shows for one town, from prosperity_xp's saved entry of that town. The
-- GUI script (prosperity_xp.lua gui.handleEvent) reads the entry, the
-- town's level and the cargo names and icons on the main thread and hands
-- them in; the react side (town_card.script.lua) only lays the data out,
-- after the UI design (the design draft's "2. 町の窓", D-20261117-12): the
-- demanded cargo types as icons (the ones not yet delivered faded), the
-- count under them, and the effect as base's boosters show theirs.
local model = require "hummer_age_of_mobility::/features/prosperity_xp/model.lua"
local number = require "hummer_age_of_mobility::/core/number.lua"

local M = {}

M.UI_ID = "hummer_age_of_mobility"
-- react -> GUI script: the card of { town = id }
M.EV_READ = "prosperity_xp.read"
-- GUI script -> react: read again (the feature is on)
M.EV_TICK = "prosperity_xp.tick"

M.STRINGS = {
	card_title = { ja = "豊かさ", en = "Prosperity" },
	-- the count under the cargo icons; its tooltip is card_rule
	card_count = { ja = "{1}/{2} 種類が安定して届いています", en = "{1}/{2} cargo types delivered steadily" },
	-- a cargo icon's tooltip when the type is not yet delivered steadily
	card_cargo_missing = { ja = "{1}（まだ安定して届いていない）", en = "{1} (not yet delivered steadily)" },
	-- the effect's tooltip (the "+x%" under the house icon)
	card_xp_tip = { ja = "旅客の到着による町の経験値", en = "Town experience from passenger arrivals" },
	card_rule = {
		ja = "{1}か月続けて毎月届き、平均で需要の{2}%以上が届いている貨物の種類（月1回）",
		en = "Cargo types delivered every month for {1} months, on average at least {2}% of the demand (once a month)",
	},
	card_below = {
		ja = "Lv{1} から有効になります（この町は Lv{2}）",
		en = "Active from level {1} (this town: level {2})",
	},
	card_waiting = {
		ja = "まだ測っていません（月の初めに測ります）。",
		en = "Not measured yet (measured at the start of each month).",
	},
	card_no_demand = { ja = "この町はまだ貨物を需要していません。", en = "This town demands no cargo yet." },
}

function M.fill(s, ...)
	local args = { ... }
	return (tostring(s):gsub("{(%d)}", function(i) local v = args[tonumber(i)] return v ~= nil and tostring(v) or "?" end))
end

-- The cargo types of an entry, delivered ones first, each list in a fixed
-- order (the delivered by key, the others as model.count sorts them: the
-- least served first): { { key, ok } ... }. From the history, which holds
-- every demanded type; the saved "missing" list (cut at the GUI script's
-- MISSING_MAX) only when an entry has no history.
local function cargoKeys(e, tuning)
	local out = {}
	if type(e.hist) == "table" then
		-- only well-formed lists (model.count reads each as a list)
		local hist = {}
		for k, l in pairs(e.hist) do if type(l) == "table" then hist[k] = l end end
		local _, _, missing = model.count(hist, tuning)
		local miss = {}
		for _, k in ipairs(missing) do miss[k] = true end
		local ok = {}
		for k in pairs(hist) do if not miss[k] then ok[#ok + 1] = k end end
		table.sort(ok, function(a, b)
			local na, nb = tonumber(a), tonumber(b)
			if na and nb and na ~= nb then return na < nb end
			return tostring(a) < tostring(b)
		end)
		for _, k in ipairs(ok) do out[#out + 1] = { key = k, ok = true } end
		for _, k in ipairs(missing) do out[#out + 1] = { key = k, ok = false } end
	elseif type(e.missing) == "table" then
		for _, k in ipairs(e.missing) do out[#out + 1] = { key = k, ok = false } end
	end
	return out
end

-- input:
--   tr(key)    the text of a M.STRINGS key in the player's language
--   lang       that language, for the figures (core/number.lua)
--   entry      prosperity_xp's saved entry of the town (nil: none)
--   level      the town's level as the GUI reads it (nil: unknown)
--   names(k)   the display name of a cargo key (nil: the key)
--   icons(k)   the icon of a cargo key (nil: none, the type is left out
--              of the icons; it is still counted)
--   tuning     model.TUNING by default
-- Returns the card's data (plain values, town_card.script.lua lays it out):
--   { title, state = "ok" | "below" | "waiting" | "no_demand",
--     cargos = { { name, icon, ok, tip } ... },   -- state ok
--     count, countTip,                            -- state ok
--     xp = { label, tooltip, on },                -- state ok
--     note = { text, class } }                    -- below / waiting / no demand
-- The notes are states the player cannot change by an action (the level,
-- the month's reading, the demand): grey (aom-note), not the warning
-- yellow, which is kept for what the player can act on.
function M.build(input)
	local tr = input.tr
	local tuning = input.tuning or model.TUNING
	local out = { title = tr("card_title") }
	local e = type(input.entry) == "table" and input.entry or nil
	local level = tonumber(e and e.level) or tonumber(input.level)
	local below = level and level < tuning.fromLevel
	if below and not e then
		out.state = "below"
		out.note = { text = M.fill(tr("card_below"), tuning.fromLevel, math.floor(level)), class = "aom-note" }
		return out
	elseif not e then
		out.state = "waiting"
		out.note = { text = tr("card_waiting"), class = "aom-note" }
		return out
	elseif (tonumber(e.need) or 0) <= 0 then
		out.state = "no_demand"
		out.note = { text = tr("card_no_demand"), class = "aom-note" }
		return out
	end
	out.state = "ok"
	local mult = tonumber(e.mult) or 1
	local pct = math.floor((mult - 1) * 100 + 0.5)
	local cargos = {}
	for _, c in ipairs(cargoKeys(e, tuning)) do
		local icon = input.icons and input.icons(c.key) or nil
		if type(icon) == "string" and icon ~= "" then
			local name = (input.names and input.names(c.key)) or tostring(c.key)
			cargos[#cargos + 1] = { name = name, icon = icon, ok = c.ok,
				tip = c.ok and name or M.fill(tr("card_cargo_missing"), name) }
		end
	end
	out.cargos = cargos
	out.count = M.fill(tr("card_count"), tonumber(e.have) or 0, tonumber(e.need) or 0)
	out.countTip = M.fill(tr("card_rule"), tuning.months, math.floor(tuning.minShare * 100 + 0.5))
	out.xp = { label = "+" .. number.percent(pct, input.lang), tooltip = tr("card_xp_tip"), on = mult > 1 }
	-- an entry of a town that has gone below the level (it keeps its
	-- history; the multiplier is then 1)
	if below then out.note = { text = M.fill(tr("card_below"), tuning.fromLevel, math.floor(level)), class = "aom-note" } end
	return out
end

return M
