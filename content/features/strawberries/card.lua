-- strawberries' town card (town.script.lua), from the quote the GUI script
-- made (strawberries gui.handleEvent). builtin is passed in (the game's
-- builtin.lua, a recorder in the tests), so the card is testable without
-- react. Pure: no game API, no state.
--
-- q: nil (the feature is off, not a town): no card. sent: a request was
-- just sent (the result goes to the log).
local M = {}

local logo = require "hummer_age_of_mobility::/features/aom_window/logo.lua"

-- react events the card answers besides its buttons, so the requests can
-- be sent from outside (an external development tool, with { town = id }): the
-- card of that town's open window sends them
M.EV_PLACE = "strawberries.place"
M.EV_DEMAND = "strawberries.demand"
M.EV_QUOTE = "strawberries.quote"
M.UI_ID = "hummer_age_of_mobility"

local function text(b, s, class)
	return b.TextView{ meta = { class = class or "font-scale-body" }, text = tostring(s or "") }
end

local function button(b, label, onClick)
	return b.Button{
		meta = { class = "font-scale-body", enabled = true },
		content = text(b, label),
		onClick = onClick,
	}
end

local function tr(q, key)
	local t = type(q.t) == "table" and q.t or nil
	return t and t[key] or key
end

-- {1} in s replaced by v
local function fill(s, v)
	return (tostring(s or ""):gsub("{1}", function() return tostring(v) end))
end

-- the card: a layout at its root (a Component there reloads the GUI,
-- industry_closure/panel.script.lua root)
function M.build(b, q, sent, cb)
	if type(q) ~= "table" then return nil end
	cb = cb or {}
	local rows = {
		text(b, q.has and tr(q, "has_demand") or tr(q, "no_demand")),
		text(b, fill(tr(q, "farms"), tonumber(q.farms) or 0)),
	}
	-- one farm on the map: no button once there is one
	if (tonumber(q.farms) or 0) < 1 then rows[#rows + 1] = button(b, tr(q, "place_button"), cb.onPlace) end
	if not q.has then rows[#rows + 1] = button(b, tr(q, "demand_button"), cb.onDemand) end
	if sent then rows[#rows + 1] = text(b, tr(q, "sent"), "font-scale-body, warnings") end
	local body = b.BoxLayout{ orientation = b.type.Orientation.Vertical, children = rows }
	return b.BoxLayout{
		meta = { class = "box-plugin-vertical-space" },
		orientation = b.type.Orientation.Vertical,
		children = { logo.withHeading(b, tr(q, "card_title"), body) },
	}
end

-- whether a react event's param names this window's town (no town: none)
function M.forTown(p, town)
	return type(p) == "table" and tonumber(p.town) ~= nil and tonumber(p.town) == tonumber(town)
end

return M
