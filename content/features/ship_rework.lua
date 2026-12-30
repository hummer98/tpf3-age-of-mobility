-- Ship rework, stage 1 (D-20261123-20): cargo ships and tankers get the
-- capacities of their era (bigger ships cheaper per unit carried,
-- D-20261123-08), every ship a running cost by speed and size, a few ships
-- what they may carry set right, and the fishing grounds' piers small ships
-- only. All numbers are first drafts in one table
-- (ship_rework/table.lua), tuned by playtest.
--
-- The models are changed at load by a loadModel modifier, in place: vanilla's
-- ships, the official mods' (their files carry a version,
-- ds_schaffhausen_v02; without the mod, its file never loads and nothing
-- happens) and, for the running cost only, other mods' ships (their price
-- and their author's runningCostScale, as a factor, stay). Price and
-- running costs are worked out again by base's own function from the new
-- values (ship_rework/apply.lua says why). Off: nothing is touched, ships
-- and fishing grounds stay vanilla's. New games only (D-20261121-03,
-- D-20261122-09).
--
-- Parts (ship_rework/apply.lua runs them in this order): stats.lua (1),
-- cargo.lua (3), cost.lua (2), then pricing; fishing.lua (4) is the
-- construction modifier.
--
-- Stage 2 (D-20261123-21) on the same switch: the container yard
-- (ship_rework/yard.lua, a loadModule modifier gives the hidden module its
-- year), the container ships goods only and AoM's small ferry (rows of
-- table.lua; their store descriptions get one sentence saying so,
-- ship_rework/notes.lua), and the year kept for the 1966 event window
-- (ship_rework/event.lua, the game script; aom_window/events.lua's row).
-- Off: no modifier runs, so the yard and the ferry stay hidden (their
-- files carry -1 / -1), and the event slice is emptied.
local apply = require "hummer_age_of_mobility::/features/ship_rework/apply.lua"
local fishing = require "hummer_age_of_mobility::/features/ship_rework/fishing.lua"
-- stage 2 (D-20261123-21): the container yard (a harbour module) and the
-- 1966 event's year
local yard = require "hummer_age_of_mobility::/features/ship_rework/yard.lua"
-- stage 2: the container ships' descriptions say they carry goods cargo only
local notes = require "hummer_age_of_mobility::/features/ship_rework/notes.lua"
-- the description's year and goods factor come from the ship table, so a
-- playtest change of the table keeps the text true (as yard.lua's YARD_DESC)
local tbl = require "hummer_age_of_mobility::/features/ship_rework/table.lua"
local text = require "hummer_age_of_mobility::/core/text.lua"

local F = {}

F.id = "ship_rework"
F.name = { ja = "船の見直し", en = "Ship rework" }
F.description = {
	ja = table.concat({
		"貨物船の積載量を時代に合わせ、船の運行費を速さと大きさで決め直します。",
		"何でも積める貨物船の多くは、港での積み下ろしが遅くなります。",
		"積むものが決まった船のほうが、速く済みます。",
		"漁場には小型船だけが着けます。",
		text.fill("{1}年からは、大型船用のコンテナヤードを港に建てられます。", tbl.YARD.yearFrom),
	}, "\n"),
	en = table.concat({
		"Gives cargo ships the capacity of their era, and sets ships' running costs",
		"by their speed and size.",
		"Most cargo ships that take almost any cargo are slow to load and unload in port.",
		"Ships built for one cargo are quicker.",
		"Only small ships can use fishing grounds.",
		text.fill("From {1}, a container yard for large ships can be added to a port.", tbl.YARD.yearFrom),
	}, "\n"),
}
F.defaultEnabled = true

F.modifiers = {
	loadModel = function(fileName, data, ctx)
		return apply.loadModel(fileName, data, ctx)
	end,
	loadConstruction = function(fileName, data, ctx)
		return fishing.loadConstruction(fileName, data, ctx)
	end,
	loadModule = function(fileName, data, ctx)
		return yard.loadModule(fileName, data, ctx)
	end,
}

F.gameScript = require("hummer_age_of_mobility::/features/ship_rework/event.lua").gameScript

-- the names and descriptions the stage 2 files ask for by key
-- (hummer_age_of_mobility_ship_rework__s__<key>): the yard's module, the
-- small ferry's .mdl and the planing launch's. The stage 2 words as
-- approved on 2026-11-23 (vanilla's terms: 商品貨物 for GOODS). The era lists
-- name the ships by these (era_and_region/texts.lua, generated from them),
-- so a rename here is generated there again.
F.strings = {
	ferry_small_name = { ja = "小型連絡船", en = "Small Ferry" },
	ferry_small_desc = {
		ja = "岸や島、漁場や石油プラットフォームへ、少人数の乗客を運ぶ小さな旅客船です。",
		en = "A small passenger boat that carries a handful of people to shores, islands, fishing grounds and oil platforms.",
	},
	planing_launch_name = { ja = "快速艇", en = "Motor Launch" },
	planing_launch_desc = {
		ja = "速度が上がると船体が水面から持ち上がり、滑るように走る旅客艇です。小型連絡船より速く、少し多く乗れます。",
		en = "A passenger launch whose hull lifts and skims over the water at speed: faster than the small ferry, with a few more seats.",
	},
}
for k, v in pairs(yard.STRINGS) do F.strings[k] = v end
-- the sentence the three container ships' descriptions get (notes.lua)
for k, v in pairs(notes.STRINGS) do F.strings[k] = v end

return F
