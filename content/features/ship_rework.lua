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
-- provisional name, to be rewritten
F.name = { ja = "船の見直し", en = "Ship rework" }
F.description = {
	ja = text.fill("貨物船とタンカーの積載量を時代に合わせて直し（大きい船ほど運ぶ量あたり安い）、すべての船の運行費を速さと大きさで決め直します。積めるものが変わる船もあります（旅客だけ・貨物だけ・魚だけ・ばら積み貨物だけ・商品貨物だけ）。何でも積める貨物船の多くは港での積み下ろしが遅く、積むものが決まった船は速く済みます。漁場には小型船だけが着けます。{1}年からは、港にコンテナヤード（大型船だけ。商品貨物の積み下ろしが{2}倍速く、ばら積み貨物は遅い）を建てられます。旅客の小型船も2隻（小型連絡船・快速艇）加わります。オフにすると船と漁場はバニラと同じになり、コンテナヤードも出ませんが、時代紹介の船の数字はオンのときの値のままです。", tbl.YARD.yearFrom, tbl.YARD.loadSpeedModifier),
	en = text.fill("Cargo ships and tankers get the capacity of their era (bigger ships cost less per unit carried), and every ship's running costs follow its speed and size. Some ships change what they carry (passengers only, cargo only, fish only, bulk cargo only or goods cargo only). Most general cargo ships, which take almost anything, are slow to load and unload in port, while ships built for one cargo are quick. Only small ships can use fishing grounds. From {1} a container yard can be added to a port (large ships only; goods cargo loads and unloads {2} times as fast, bulk cargo more slowly), and two small passenger boats (Small Ferry, Motor Launch) are added. Switched off, ships and fishing grounds stay vanilla's and the yard does not appear, but the era introductions still show the ship numbers of the rework.", tbl.YARD.yearFrom, tbl.YARD.loadSpeedModifier),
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
