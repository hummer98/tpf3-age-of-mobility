-- Takes vanilla's prospecting out of the build menu and the company
-- window's rank rewards (decision D-20261119-07). Raw industries were to
-- be had both ways, and the attraction (industry_closure) builds one on
-- the edge of the town or gives the money back, so a 6 month search that
-- may find nothing had no reason left. Raw industries are attracted from the perks' "Prospecting"
-- tab, the place players know (industry_closure/attract_tool.lua), and
-- processing works from "Industry attraction".
-- Scope: every company_exploration resource loses its requiredTags and
-- menu entry (prospecting_off/explorations.lua has where the game reads
-- them). A prospection already under way in a save runs on in vanilla's
-- company script, from its saved state, and may still find its industry.
--
-- Why postRunFn: no addModifier kind loads generic .res files
-- (rank_fare_off); never from runFn (genericRep there froze the
-- simulation, 2026-11-15).
local res = require "hummer_age_of_mobility::/core/res.lua"
local engine = require "hummer_age_of_mobility::/core/engine.lua"
local explorations = require "hummer_age_of_mobility::/features/prospecting_off/explorations.lua"

local F = {}

F.id = "prospecting_off"
F.name = { ja = "バニラの資源調査を無効化", en = "No vanilla prospecting" }
F.description = {
	ja = table.concat({
		"バニラの資源調査を、建設メニューと会社のランクの報酬から外します。",
		"「産業の閉鎖と誘致」がオンなら、原料の産業は誘致で増やせます。",
	}, "\n"),
	en = table.concat({
		"Removes vanilla's prospecting from the build menu and the company rank rewards.",
		"With \"Closing and attracting industries\" on, you can attract raw industries instead.",
	}, "\n"),
}
F.defaultEnabled = true

function F.postRunFn(ctx)
	local rep = res.genericRep()
	if not rep then
		ctx.log.warn("api.res.genericRep missing, prospecting left as vanilla's")
		return
	end
	local okAll, ids = pcall(rep.getAllOfType, explorations.TYPE)
	if not okAll then
		ctx.log.warn("explorations not listed, prospecting left as vanilla's: " .. tostring(ids))
		return
	end
	local list = engine.vec(ids)
	local hidden, total = 0, 0
	for i = 1, engine.maxn(list) do
		local id = list[i]
		if id ~= nil then
			total = total + 1
			local okR, r = pcall(rep.get, id)
			local d, had = explorations.hide(okR and r and r.data or nil)
			if d == nil then
				ctx.log.warn("exploration " .. tostring(id) .. " unreadable, left as it is")
			else
				local ok, err = pcall(function() r:setData(d) end)
				if not ok then
					ctx.log.warn("exploration " .. tostring(id) .. " not written: " .. tostring(err))
				elseif had then
					hidden = hidden + 1
				end
			end
		end
	end
	ctx.log.info(string.format("%d of %d prospections taken out of the build menu and the rank rewards", hidden, total))
end

return F
