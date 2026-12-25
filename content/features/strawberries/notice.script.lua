-- GUI side of the strawberries notification: params from the game script
-- ({ kind = "born" | "moved" | "demand", demand = town name, near = town name }) to
-- title and text in the player's language. Names, not ids, travel: a
-- notice kept in the log must not depend on the towns still being there.
-- The texts come through _() from strings.json (F.strings, core/text.lua).
local text = require "hummer_age_of_mobility::/core/text.lua"
local noticeSound = require "hummer_age_of_mobility::/core/notice_sound.lua"

local ID = "strawberries"

local M = {}

M.ICON = "::/game_mechanics/notifications/gui/icons/building_industry_plus.tga"

-- the fallbacks where _ is missing (the tests): F.strings' texts
M.FALLBACK = {
	notice_title = { ja = "いちご", en = "Strawberries" },
	notice_born = { ja = "{1}で、いちごが求められるようになりました。名産のいちご農園が{2}の近くに拓かれました。", en = "{1} now asks for strawberries. A strawberry farm has opened near {2}." },
	notice_demand = { ja = "{1}で、いちごが求められるようになりました。いちご農園は{2}の近くにあります。", en = "{1} now asks for strawberries. The strawberry farm is near {2}." },
	notice_moved = { ja = "いちご農園が閉じられ、新しい農園が{1}の近くに拓かれました。", en = "The strawberry farm has closed; a new one has opened near {1}." },
}

local function fill(s, a, b)
	return (tostring(s or ""):gsub("{(%d)}", function(i)
		local v = ({ a, b })[tonumber(i)]
		return v ~= nil and tostring(v) or ""
	end))
end

-- NotificationGuiData for params in lang; nil for params it cannot show
function M.build(params, lang)
	if type(params) ~= "table" then return nil end
	local key = params.kind == "born" and "notice_born" or params.kind == "moved" and "notice_moved"
		or params.kind == "demand" and "notice_demand" or nil
	if not key then return nil end
	local function tr(k) return text.get(ID, k, M.FALLBACK[k], lang) end
	local body = params.kind == "moved" and fill(tr(key), params.near or "?") or fill(tr(key), params.demand or "?", params.near or "?")
	return { title = tr("notice_title"), description = body, icon = M.ICON, soundOnMount = noticeSound.initialize() }
end

M.useDataState = function(params)
	local ok, res = pcall(M.build, params, text.language())
	return ok and res or nil
end

function data()
	return M
end

return M
