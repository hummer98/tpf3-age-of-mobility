-- GUI side of the unlock notification: params from the game script
-- ({ cargo = name, cargoId, town = name or nil, level, last = true for the
-- last cargo }) to title and text in the player's language. The cargo's
-- name is read again here (the game's name in the player's language) when
-- its id still has a type; the name sent is the fallback. Names, not ids,
-- for the town: a notice kept in the log must not depend on it being there.
local text = require "hummer_age_of_mobility::/core/text.lua"
local noticeSound = require "hummer_age_of_mobility::/core/notice_sound.lua"

local ID = "industry_unlock"

local M = {}

M.ICON = "::/game_mechanics/notifications/gui/icons/building_industry_plus.tga"

-- the fallbacks where _ is missing (the tests): F.strings' texts
M.FALLBACK = {
	notice_title = { ja = "新しい産業", en = "New industry" },
	notice_town = { ja = "{1} が Lv{2} になり、{3} が解禁されました。まもなく、その産業が地図に現れます。", en = "{1} has reached level {2}, which unlocks a new cargo: {3}. Industries that make it will appear on the map soon." },
	notice_plain = { ja = "{1} が解禁されました。まもなく、その産業が地図に現れます。", en = "A new cargo is unlocked: {1}. Industries that make it will appear on the map soon." },
	notice_last = { ja = "これで、すべての貨物が解禁されました。", en = "Every cargo is now unlocked." },
}

local function fill(s, ...)
	local args = { ... }
	return (tostring(s or ""):gsub("{(%d)}", function(i)
		local v = args[tonumber(i)]
		return v ~= nil and tostring(v) or ""
	end))
end

local function cargoName(params)
	local ok, name = pcall(function()
		return api.res.cargoTypeRep.get(params.cargoId).name
	end)
	if ok and type(name) == "string" and name ~= "" then return name end
	return params.cargo or "?"
end

-- NotificationGuiData for params in lang; nil for params it cannot show
function M.build(params, lang)
	if type(params) ~= "table" or params.cargo == nil then return nil end
	local function tr(k) return text.get(ID, k, M.FALLBACK[k], lang) end
	local cargo = cargoName(params)
	local body
	if params.town ~= nil and tonumber(params.level) then
		body = fill(tr("notice_town"), params.town, math.floor(tonumber(params.level)), cargo)
	else
		body = fill(tr("notice_plain"), cargo)
	end
	if params.last == true then body = body .. (text.isCjk(lang) and "" or " ") .. tr("notice_last") end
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
