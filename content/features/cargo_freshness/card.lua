-- The vehicle window's freshness card of cargo_freshness, as data (pure
-- Lua, no api): what each perishable cargo type the vehicle carries would
-- earn if delivered now, how many of its items are still at the full
-- surcharge, and how long until that changes. The GUI script reads the
-- vehicle's items on the main thread (cargo_freshness.lua vehicleCard) and
-- hands them in; vehicle_eow.script.lua lays the data out (the design
-- draft's "3b": a booster row per cargo type, a clock line under it, a
-- grey note at the end). The surcharge is model.lua's, the same the fare
-- event pays.
local model = require "hummer_age_of_mobility::/features/cargo_freshness/model.lua"
local number = require "hummer_age_of_mobility::/core/number.lua"

local M = {}

M.UI_ID = "hummer_age_of_mobility"
-- the vehicle window -> GUI script: { entity } -> the card (M.build)
M.EV_READ = "cargo_freshness.read"
-- GUI script -> react: read again
M.EV_TICK = "cargo_freshness.tick"

-- game seconds a minute, as base's vehicle window counts its "3 min"
M.MINUTE_SECONDS = 60

M.STRINGS = {
	card_title = { ja = "鮮度", en = "Freshness" },
	card_count_tip = { ja = "積まれてからの期限の残りが{1}%以上の個数／積んでいる個数", en = "Items with at least {1}% of the deadline left since loading / items carried" },
	card_bar_tip = { ja = "{1}: いちばん長く積まれている荷の期限の残り {2}%", en = "{1}: the item loaded longest ago has {2}% of its deadline left" },
	card_fare_tip = {
		ja = "いま届けたときの割増（期限の残り{1}%以上で最大+{2}%、0%で+0%）",
		en = "The surcharge if delivered now (up to +{2}% with {1}% of the deadline left or more, +0% at none)",
	},
	card_until_drop = { ja = "割増が減り始めるまで あと {1}", en = "{1} until the surcharge starts to fall" },
	card_until_deadline = { ja = "期限まで あと {1}（いちばん長く積まれている荷）", en = "{1} to the deadline (the item loaded longest ago)" },
	card_late = { ja = "期限切れ（割増なし）", en = "Past the deadline (no surcharge)" },
	card_minutes = { ja = "{1}分", en = "{1} min" },
	card_under_minute = { ja = "1分未満", en = "under 1 min" },
	card_towns_only = {
		ja = "町の建物に届けたときだけ付きます（産業への配送には付きません）。",
		en = "Paid only on delivery to town buildings (not to industries).",
	},
}

function M.fill(s, ...)
	local args = { ... }
	return (tostring(s):gsub("{(%d)}", function(i) local v = args[tonumber(i)] return v ~= nil and tostring(v) or "" end))
end

-- "N分" (whole game minutes, down), "1分未満" under a minute
function M.minutesText(tr, ms)
	local s = (tonumber(ms) or 0) / 1000
	local m = math.floor(s / M.MINUTE_SECONDS)
	if m < 1 then return tr("card_under_minute") end
	return M.fill(tr("card_minutes"), m)
end

local function pct(x) return math.floor(x * 100 + 0.5) end

-- input:
--   tr(key)    the text of a M.STRINGS key in the player's language
--   lang       that language, for the figures (core/number.lua)
--   now        the game clock (ms)
--   cargos     { { name, icon, deadlineMs, items = { { pickup, ext } ... } } ... }
--              the vehicle's perishable cargo types (cargoInfo's deadline)
--   fareMax, fullAt   the feature's settings (model.multiplier)
-- Returns nil when the vehicle carries no perishable item (or none whose
-- times can be read), without a clock, or with the surcharge set to none,
-- else
--   { title, rows = { { name, icon, inZone, total, countTip,
--       bar = { value, on, text, tooltip },
--       fare = { label, on, tooltip },
--       clock = { text, late } } ... }, note }
function M.build(input)
	local tr = input.tr
	local now = tonumber(input.now)
	local fullAt = tonumber(input.fullAt) or model.DEFAULT_FULL_AT
	local fareMax = tonumber(input.fareMax) or model.DEFAULT_MAX
	-- no clock: nothing to tell; the surcharge set to none: nothing earned,
	-- so no card (the fare event pays nothing either)
	if not now or fareMax <= 1 then return nil end
	local rows = {}
	for _, c in ipairs(type(input.cargos) == "table" and input.cargos or {}) do
		c = type(c) == "table" and c or {}
		local items = type(c.items) == "table" and c.items or {}
		local deadline = tonumber(c.deadlineMs)
		-- a type none of whose items gives a share (times unreadable) is
		-- left out: "past the deadline" would be a guess
		local any = false
		for _, it in ipairs(items) do
			if type(it) == "table" and model.remaining(now, it.pickup, it.ext, deadline or 0) ~= nil then any = true end
		end
		if #items > 0 and deadline and deadline > 0 and any then
			local inZone, sum, n = 0, 0, 0
			-- the oldest item (least share left) and the oldest still in time
			local oldest, live
			for _, it in ipairs(items) do
				local share, late = model.remaining(now, type(it) == "table" and it.pickup or nil, type(it) == "table" and it.ext or nil, deadline)
				n = n + 1
				-- an item whose numbers give no share earns nothing, as the
				-- fare event pays it
				sum = sum + model.multiplier(share, fareMax, fullAt)
				if share then
					if share >= fullAt - 1e-9 then inZone = inZone + 1 end
					if not oldest or share < oldest.share then oldest = { share = share } end
					if not late then
						local allowed = deadline + math.max(0, tonumber(it.ext) or 0)
						local left = allowed - (now - tonumber(it.pickup))
						if not live or share < live.share then live = { share = share, left = left, allowed = allowed } end
					end
				end
			end
			local name = tostring(c.name or "")
			local avg = n > 0 and sum / n or 1
			local fpct = pct(avg - 1)
			-- down, so a share just under the line never reads as at it
			-- (49.6% shows 49%, grey, out of the zone)
			local opct = oldest and math.floor(oldest.share * 100 + 1e-9) or 0
			local clock
			if not live then
				clock = { text = tr("card_late"), late = true }
			elseif live.share >= fullAt - 1e-9 then
				clock = { text = M.fill(tr("card_until_drop"), M.minutesText(tr, live.left - live.allowed * fullAt)) }
			else
				clock = { text = M.fill(tr("card_until_deadline"), M.minutesText(tr, live.left)) }
			end
			rows[#rows + 1] = {
				name = name, icon = c.icon, inZone = inZone, total = n,
				countTip = M.fill(tr("card_count_tip"), pct(fullAt)),
				bar = {
					value = oldest and math.max(0, math.min(1, oldest.share)) or 0,
					on = oldest ~= nil and oldest.share >= fullAt - 1e-9,
					text = number.percent(opct, input.lang),
					tooltip = M.fill(tr("card_bar_tip"), name, opct),
				},
				fare = { label = "+" .. number.percent(fpct, input.lang), on = fpct >= 1, tooltip = M.fill(tr("card_fare_tip"), pct(fullAt), pct(fareMax - 1)) },
				clock = clock,
			}
		end
	end
	if #rows == 0 then return nil end
	return { title = tr("card_title"), rows = rows, note = tr("card_towns_only") }
end

return M
