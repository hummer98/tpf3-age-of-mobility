-- Takes vanilla's cleaning plant out of the build menu (decision
-- D-20261119-02). A plant cancels all pollution within 700 m, whatever
-- made it, so it is a way round the industry's own pollution control
-- (industry_upgrades) rather than a cure for one source: the measurement
-- of 2026-11-18 found no way for a range tool to tell the sources apart.
-- Industry pollution is to be fought on the industry itself.
-- Scope: the plant is gone from the build menu and the company window's
-- rank rewards (cleaning_plant_off/plant.lua has where the game reads
-- that). Plants already built stay as they are and keep working on
-- delivered machines: their construction file is untouched apart from
-- the menu, so a save with one still loads, and the player decides when
-- to pull it down (it cannot be built again).
local plant = require "hummer_age_of_mobility::/features/cleaning_plant_off/plant.lua"

local F = {}

F.id = "cleaning_plant_off"
F.name = { ja = "清掃工場を無効化", en = "No cleaning plant" }
F.description = {
	ja = "バニラの清掃工場を、建設メニューと会社のランクの報酬の一覧から外し、新しく建てられなくする。産業の公害は、産業ごとの公害対策で抑える。建てた清掃工場はそのまま残り、機械を届ければバニラと同じく動く（取り壊すと建て直せない）。オフならバニラと同じ（ランク10から、上限15）。",
	en = "Takes vanilla's cleaning plant out of the build menu and the company rank rewards, so no new one can be built; industry pollution is fought with each industry's own pollution control. Plants already built stay and keep working on delivered machines as in vanilla (one pulled down cannot be built again). Off: as in vanilla (from rank 10, up to 15).",
}
F.defaultEnabled = true

F.modifiers = {
	loadConstruction = function(fileName, data, ctx)
		if not plant.isCleanupCon(fileName) then return data end
		local had = plant.hide(data)
		if had then
			ctx.log.info("cleaning plant taken out of the build menu: " .. tostring(fileName))
		elseif had == false then
			ctx.log.warn("cleaning plant has no menu entry, left as it is: " .. tostring(fileName))
		end
		return data
	end,
}

return F
