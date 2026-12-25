-- GUI side of the era_and_region notification: params from the game script
-- ({ kind, region, decade, from, to, year, years }) to title and text in the
-- player's language. Text keys, not text, travel in params, so a notice
-- kept in the log follows a later change of language. The texts come
-- through _() from strings.json (F.strings, core/text.lua); lang picks the
-- fallback where _ is missing or does not know a key.
local texts = require "hummer_age_of_mobility::/features/era_and_region/texts.lua"
local region = require "hummer_age_of_mobility::/features/era_and_region/region.lua"
local text = require "hummer_age_of_mobility::/core/text.lua"
local l10n = require "hummer_age_of_mobility::/core/l10n.lua"
local noticeSound = require "hummer_age_of_mobility::/core/notice_sound.lua"

local ID = "era_and_region"

local M = {}

M.ICON_ERA = "::/game_mechanics/notifications/gui/icons/building_temple.tga"
M.ICON_REGION = "::/game_mechanics/notifications/gui/icons/settings.tga"

-- the player's language, one of TF3's codes (core/text.lua)
M.language = text.language

local function tr(key, fallback, lang)
	return text.get(ID, key, fallback, lang)
end

local function regionName(r, lang)
	local n = region.NAMES[r]
	return n and tr(texts.regionKey(r), n, lang) or tostring(r)
end

-- NotificationGuiData for params in lang; nil for params it cannot show
function M.build(params, lang)
	if type(params) ~= "table" then return nil end
	lang = l10n.KNOWN[lang] and lang or "en"
	local r = region.valid(params.region) and params.region or region.DEFAULT
	if params.kind == "era" then
		local t, from = texts.decadeText(r, params.decade)
		if not t then return nil end
		-- the title names the real decade; the text is the nearest written one
		local d = region.decade(params.decade)
		local desc = tr(texts.eraKey(from, texts.clampDecade(params.decade)), texts.body(t), lang)
		if from ~= r then desc = desc .. " " .. texts.fill(tr("borrowed", texts.borrowed, lang), regionName(r, lang), regionName(from, lang)) end
		-- the run-time lines (texts.runtimeLines): the vehicle emission
		-- steps, the region's expected speed switches and express_fare's
		-- threshold. With the AoM window off this notice is the only place
		-- they are told. Made at run time, so they do not go through _(); only
		-- the written decades carry them, as in the window (decadeText).
		-- speeds / emissions = false: passenger_speed_xp / vehicle_emissions
		-- was off when it was sent (a notice from before the field says
		-- nothing: shown). express = true only when express_fare was on when
		-- this was sent (a notice from before the field: none; the factor
		-- older notices carry is no longer read, D-20261201-12). sensitivity / controls
		-- likewise only when true: exposure_pollution_rating, and
		-- industry_upgrades with emission_factors, were on when it was sent.
		local show = {
			speeds = params.speeds,
			emissions = params.emissions,
			sensitivity = params.sensitivity == true,
			controls = params.controls == true,
			-- boosts / cleanMaintenance / cleanDepot likewise: industry_upgrades,
			-- clean_maintenance and clean_depot were on when it was sent
			boosts = params.boosts == true,
			cleanMaintenance = params.cleanMaintenance == true,
			cleanDepot = params.cleanDepot == true,
			express = params.express == true,
			expressFirst = params.expressFirst == true,
			-- the inflation level as the game script read it (sent with the
			-- save's first introduction only; none in older notices)
			inflation = tonumber(params.inflation),
		}
		-- subsidy: transit_subsidy's factor when it was on when this was sent
		-- (a notice from before the field: none)
		show.subsidy = tonumber(params.subsidy) or false
		local extra = t.expectedSpeeds and texts.runtimeLines(r, params.decade, show, lang)[lang] or {}
		if #extra > 0 then desc = desc .. "\n\n" .. table.concat(extra, "\n") end
		return { title = texts.fill(tr("title_era", texts.titles.era, lang), d, regionName(r, lang)), description = desc, icon = M.ICON_ERA,
			soundOnMount = noticeSound.initialize() }
	elseif params.kind == "region" then
		local t = texts.regionIntro[r]
		return { title = texts.fill(tr("title_region", texts.titles.region, lang), regionName(r, lang)),
			description = tr(texts.introKey(r), t, lang), icon = M.ICON_REGION, soundOnMount = noticeSound.initialize() }
	elseif params.kind == "change" then
		local pair = regionName(params.from, lang) .. " → " .. regionName(params.to, lang)
		return {
			title = tr("change_title", texts.change.title, lang),
			description = texts.fill(tr("change_body", texts.change.body, lang), pair, tostring(params.year or "?"),
				tostring(params.years or region.TRANSITION_YEARS)),
			icon = M.ICON_REGION,
			soundOnMount = noticeSound.initialize(),
		}
	end
	return nil
end

M.useDataState = function(params)
	local ok, res = pcall(M.build, params, M.language())
	return ok and res or nil
end

function data()
	return M
end

return M
