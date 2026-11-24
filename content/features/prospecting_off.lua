-- Takes vanilla's prospecting out of the build menu and the company
-- window's rank rewards (decision D-20261119-07). Raw industries were to
-- be had both ways, and the attraction (industry_closure) brings one at
-- once and for sure, so a 6 month search that may find nothing had no
-- reason left. Raw industries are attracted from the perks' "Prospecting"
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
	ja = "バニラの資源調査（会社のランクの報酬。資源ごとに1回きりで、6か月のうちに見つかるかどうかは運次第）を、建設メニューと会社のランクの報酬の一覧から外します。原料の産業は資源調査でも誘致でも手に入り、誘致ならすぐ・必ず建つので、資源調査を選ぶ理由がないためです。原料の産業は、「産業の閉鎖と誘致」がオンなら、建設メニューのパーク（トロフィー）の「資源調査」タブで誘致します（ほかの誘致と同じく、すぐ・必ず、費用とクールダウンあり。オフのときは、バニラが自然に出す原料の産業だけになります）。進行中の資源調査はそのまま続きます。オフならバニラと同じです（資源調査のタブにバニラの項目も並びます）。",
	en = "Takes vanilla's prospecting (a company rank reward: once per resource, and the industry may or may not be found within 6 months) out of the build menu and the company rank rewards. Raw industries could be had both by prospecting and by attracting, and an attraction brings one at once and for sure, so prospecting had no reason left. With \"Closing and attracting industries\" on, raw industries are attracted from the \"Prospecting\" tab of the build menu's perks (the trophy) instead, like any other attraction: at once and for sure, for money and with a cooldown (with it off, only the raw industries vanilla places by itself appear). A prospection already under way goes on. Off: as in vanilla (vanilla's items are listed in the Prospecting tab as well).",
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
