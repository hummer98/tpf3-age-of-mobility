-- GUI side of the attraction's notification: params from the game script
-- ({ kind = "built" | "failed" | "poor", town = the town's name, tag = the
-- industry type, cost (paid; refunded when failed), industry = the new
-- industry's id (built), reason (failed), short (poor) })
-- to title, text, icon, sound and the click, in the player's language.
-- The texts come through _() from strings.json (F.strings,
-- core/text.lua); the type's name and picture from the construction
-- resources (world.typeInfos).
--
-- Built: vanilla's prospection sound once, the industry's build menu
-- picture, and a click takes the camera to the new industry (as
-- vanilla's prospection notice, notification_util's default click: focus
-- and select). Failed and poor: vanilla's notification sound as they show
-- up (core/notice_sound.lua).
local text = require "hummer_age_of_mobility::/core/text.lua"
local noticeSound = require "hummer_age_of_mobility::/core/notice_sound.lua"
local F = require "hummer_age_of_mobility::/features/industry_closure.lua"
local cost = require "hummer_age_of_mobility::/features/industry_closure/cost.lua"
local world = require "hummer_age_of_mobility::/features/industry_closure/world.lua"
local attract = require "hummer_age_of_mobility::/features/industry_closure/attract_tool.lua"

local ID = "industry_closure"

local M = {}

-- vanilla's prospection notice icons (company_notification_prospection)
M.ICON_OK = "::/game_mechanics/notifications/gui/icons/building_industry_checkmark.tga"
M.ICON_FAIL = "::/game_mechanics/notifications/gui/icons/building_industry_x.tga"
-- vanilla's town sounds (TownSFX.Prospection: prospection.wav)
M.SFX = "::/game_mechanics/towns/sound/town_sfx.gres"

local fill = attract.fill

local function moneyText(v)
	local ok, s = pcall(function() return api.util.formatMoney(v) end)
	if ok and type(s) == "string" and s ~= "" then return s end
	return cost.money(v, text.language())
end

-- the type's name and build menu picture (its first construction, by id)
local function typeOf(tag)
	local list = type(tag) == "string" and world.typeInfos()[tag] or nil
	local name, icon = nil, nil
	for _, e in ipairs(type(list) == "table" and list or {}) do
		name = name or e.name
		icon = icon or e.icon
	end
	return name or tag or "?", icon
end

local function sound()
	local ok, s = pcall(function() return api.gui.genericRep.get(api.gui.genericRep.find(M.SFX)).data.Prospection end)
	if ok and type(s) == "table" and #s > 0 then return s end
	return nil
end

-- the camera to the industry and the industry selected, as vanilla's
-- notification_util default click; true when it is there (dryRun: only
-- that)
local function focus(industry, stack, dryRun)
	local e = tonumber(industry)
	if not e then return false end
	local ok, there = pcall(api.engine.entityExists, e)
	if not ok or not there then return false end
	if dryRun then return true end
	pcall(function() api.gui.camera.focusEntity(e) end)
	pcall(function() api.gui.fireReactEvent("selectEntity", { entity = e, stack = stack }) end)
	return true
end
M._focus = focus

-- NotificationGuiData for params in lang; nil for params it cannot show.
-- built: the town and the type, a click to the new industry; failed: the
-- town and the type (in the body, which wraps; not when the reason names
-- them itself), the reason (fail_<reason>: what most draws fell in), then
-- that the money is back and the next can be applied for at once (the spec's 3.4); poor:
-- the money the application lacked (the dialog greys its button first;
-- this is for money spent between the dialog and the game script)
function M.build(params, lang)
	if type(params) ~= "table" then return nil end
	local function tr(k) return text.get(ID, k, F.strings[k], lang) end
	local name, icon = typeOf(params.tag)
	local town = params.town or "?"
	local kind = params.kind
	if kind == "built" then
		local industry = params.industry
		return {
			title = tr("notice_title"), description = fill(tr("notice_built"), town, name), icon = M.ICON_OK, previewImage = icon,
			soundOnMount = sound(),
			wouldClick = function() return focus(industry, false, true) end,
			onClick = function(stack) return focus(industry, stack, false) end,
		}
	end
	if kind == "failed" then
		local reason = F.strings["fail_" .. tostring(params.reason)] and params.reason or "none"
		local lines = {}
		if reason ~= "none" then lines[#lines + 1] = fill(tr("notice_fail_what"), town, name) end
		lines[#lines + 1] = fill(tr("fail_" .. reason), town, name)
		lines[#lines + 1] = fill(tr("fail_refund"), params.cost and moneyText(params.cost) or "")
		lines[#lines + 1] = tr("fail_again")
		return { title = tr("notice_fail_title"), description = table.concat(lines, "\n"), icon = M.ICON_FAIL,
			soundOnMount = noticeSound.initialize() }
	end
	if kind == "poor" then
		local short = tonumber(params.short)
		return { title = tr("notice_title"), description = fill(tr("poor"), moneyText(short and short > 0 and short or params.cost or 0)), icon = M.ICON_FAIL,
			soundOnMount = noticeSound.initialize() }
	end
	return nil
end

M.useDataState = function(params)
	local ok, res = pcall(M.build, params, text.language())
	return ok and res or nil
end

function data()
	return M
end

return M
