-- Ship rework, stage 1: the one table of numbers (D-20261123-20). Every
-- number here is a first draft, to be tuned by playtest: change them here
-- and nowhere else (stats.lua, cargo.lua, cost.lua and the tests read them).
--
-- Values are the ones the game shows (the store and the vehicle window),
-- not the .mdl's: a model stores CAPACITY_UNIT times the shown capacity, per
-- compartment and per load config (the shown value is a quarter of the
-- file's, rounded up per compartment; measured on copies of the ships,
-- 2026-11-21/23). Speeds are km/h (the .mdl has m/s).
--
-- One row per ship:
--   id        the ship's name in the specification
--   file      the model's file name without ".mdl" when it differs from id
--             (the official mods' ships carry a version: ds_schaffhausen_v02);
--             matched as ".../<file>/<file>.mdl" in any mod, so an official
--             mod that is not active simply never shows its file
--   official  true for an official mod's ship (vanilla's otherwise)
--   was       vanilla's values as the specification lists them (capacity
--             shown, topSpeed km/h, loadSpeed, yearFrom, yearTo): for the logs, the
--             tests and the in-game check; nothing is written from them
--   capacity  the new shown capacity of the cargo load configs, the ship's
--             total over its compartments, the same for every cargo load
--             config (bulk, goods, liquid ...); nil = unchanged. A cargo
--             load config is any that carries more than passengers: a mixed
--             one (PASSENGERS+UNIVERSAL: dunara_castle, wilhelm_v02,
--             ds_schaffhausen_v02) counts as cargo. Load configs of
--             passengers alone, as the class or as the passenger cargo type
--             (cargo.passengersAlone), keep theirs (sternwheeler: 30
--             passengers stay)
--   topSpeed  new top speed, km/h; nil = unchanged
--   loadSpeed new loadSpeed; nil = unchanged
--   yearFrom  new start of availability (the store); nil = unchanged
--             (stage 2: the Tora from the container year, the small ferry,
--             whose file carries -1 so that it never shows with the
--             feature off)
--   yearTo    new end of availability (the store); 0 = no end (base's
--             own value for ships still sold); nil = unchanged
--   cargo     what the ship may carry after stage 1; nil = unchanged:
--             "passengers_only" (every class but PASSENGERS taken out of
--             each load config; one left with nothing is removed:
--             ds_schaffhausen_v02 has no passengers-alone config, only
--             UNIVERSAL and PASSENGERS+UNIVERSAL),
--             "cargo_only" (PASSENGERS taken out of each load config; one
--             left with nothing is removed),
--             "fish_only" (cargo by cargo type: fish),
--             "goods_only" (stage 2, the container ships: each load config
--             keeps the GOODS class alone, as the yard's cargoTransferSpeeds
--             names it; one without GOODS, the bulk one, is removed),
--             "bulk_only" (the same with the BULK class: the Votrans
--             Towboat Cargo keeps its bulk config, the FLATBED+GOODS one
--             is removed)
-- A ship not listed (other mods' ships, vanilla's passenger ships and fast
-- ferries) only gets the running cost formula of cost.lua.
local M = {}

-- .mdl capacity per shown unit (base's model_metadata_util divides by 4)
M.CAPACITY_UNIT = 4

-- Stage 2 (D-20261123-21, its specification sections 1 and 4): the
-- container yard (yard.lua) and the 1966 event (event.lua) read this one
-- row, so the yard, the window and the Tora (yearFrom below) keep one year.
-- First drafts. price and maintenance: three times base's large pier
-- (90,000 and 15,000, medium_pier.module.lua); the module file carries the
-- same numbers (the tests compare them).
M.YARD = {
	yearFrom = 1966,
	cargoClasses = { "GOODS" },
	loadSpeedModifier = 8,
	-- the large ships are 50 to 84 m; a shorter quay loads the part beyond
	-- it slower (measured, r12 B9)
	length = 100,
	modes = { "SHIP" },
	-- the berth's ship lanes set to modes too (yard.lua) when true. The
	-- terminal's modes alone do not keep small ships out: with this off, the
	-- engine put kakadua and the small ferries on a line to the yard; with
	-- it on, "Unkown" (e2e 2026-11-23). The unloading that failed earlier
	-- was a yard with no receiver in its catchment, not these lanes
	shipLanesOnly = true,
	-- goods only, as the specification first wanted ("not shared with
	-- passengers"). An earlier e2e (2026-11-23) saw the ship stay "Arrived"
	-- and unload nothing, but that yard had no receiver in its catchment;
	-- measured again with a receiver in reach (e2e 2026-11-23): goods unload
	-- at x8 (vehicleCompatibility 8, totalPenalty 0.125) with passengers off,
	-- and small ships are still refused.
	passengers = false,
	price = 270000,
	maintenance = 45000,
}

-- Ship roles by the speed in port (ship_role_speed_spec_20261124): a ship
-- that may carry anything (the general cargo ships: wilhelm, dunara_castle,
-- sydfart, terra_nova, wopper) loads at 0.6 of vanilla's loadSpeed, a ship
-- built for one cargo (the fishing boats, the tankers, the bulk-only
-- Votrans) loads fast, so each has a reason to be chosen. The general ships
-- keep all they carry (fish and liquid too); the Votrans Towboat Cargo
-- alone loses its FLATBED+GOODS config (goods, machines and fish) to become
-- the bulk carrier. herkules_xi_universal keeps 25 (a modern multi-purpose ship
-- from 1990), the sternwheeler its 10 (already the slowest, and the same
-- number loads its passengers)
M.SHIPS = {
	-- sold to 1935 (base: 1910): without it no tanker is sold from 1910 to
	-- the Votrans Tanker of 1935
	{ id = "zoroaster", file = "zoroaster_v03", official = true,
		was = { capacity = 45, topSpeed = 22, loadSpeed = 20, yearTo = 1910 }, capacity = 90, yearTo = 1935 },
	{ id = "wilhelm", file = "wilhelm_v02", official = true,
		was = { capacity = 38, topSpeed = 22, loadSpeed = 20 }, loadSpeed = 12, cargo = "cargo_only" },
	{ id = "dunara_castle",
		was = { capacity = 40, topSpeed = 20, loadSpeed = 20 }, capacity = 150, loadSpeed = 12, cargo = "cargo_only" },
	-- sold to 1950: with the Votrans Towboat Cargo bulk only, no other small
	-- ship but the sternwheeler would take goods and machines to the small
	-- piers and the fishing grounds from 1935 to the Wopper of 1950.
	-- 22 km/h (base: 30), as the cargo ships of its years (wilhelm and
	-- zoroaster 22, dunara_castle 20); its
	-- price and running costs follow the speed through base's formula
	{ id = "sydfart",
		was = { capacity = 20, topSpeed = 30, loadSpeed = 20, yearTo = 1930 }, capacity = 140, topSpeed = 22,
		loadSpeed = 12, yearTo = 1950 },
	{ id = "sternwheeler",
		was = { capacity = 30, topSpeed = 40, loadSpeed = 10 }, capacity = 56, topSpeed = 20 },
	-- terra_nova sold to 1990 (base: 1975): with the Tora goods only, no
	-- larger ship would take bulk and plain cargo from 1975 to 1990
	{ id = "terra_nova",
		was = { capacity = 50, topSpeed = 45, loadSpeed = 30, yearTo = 1975 }, capacity = 200, topSpeed = 30,
		loadSpeed = 18, yearTo = 1990 },
	-- bulk only: the small ships' bulk carrier, fast in port where the
	-- general cargo ships are slow
	{ id = "votrans_universal",
		was = { capacity = 30, topSpeed = 33, loadSpeed = 20 }, capacity = 260, loadSpeed = 25, cargo = "bulk_only" },
	-- sold to 1996 (base: 1990), the year of the Damen tanker: no tanker
	-- would be sold from 1990 to 1996
	{ id = "votrans_tanker",
		was = { capacity = 30, topSpeed = 33, loadSpeed = 20, yearTo = 1990 }, capacity = 260, loadSpeed = 25,
		yearTo = 1996 },
	-- wopper stays in the store (yearTo 0: no end, as base's later ships
	-- have it): the fishing boats carry fish alone, so after 2005 a small
	-- cargo ship must still take bulk, goods and tools to the small piers
	-- (aom-design, 2026-11-23)
	{ id = "wopper",
		was = { capacity = 40, topSpeed = 30, loadSpeed = 25, yearTo = 2005 }, capacity = 120, loadSpeed = 15,
		yearTo = 0 },
	-- the container ships (stage 2): goods only; the Tora comes with the
	-- container yard
	{ id = "tora_typ",
		was = { capacity = 80, topSpeed = 40, loadSpeed = 25, yearFrom = 1970 }, capacity = 320,
		cargo = "goods_only", yearFrom = M.YARD.yearFrom },
	{ id = "herkules_xi_universal",
		was = { capacity = 60, topSpeed = 32, loadSpeed = 20 }, capacity = 280, loadSpeed = 25 },
	{ id = "damen_tanker",
		was = { capacity = 80, topSpeed = 28, loadSpeed = 30 }, capacity = 180 },
	{ id = "luise_deymann",
		was = { capacity = 120, topSpeed = 30, loadSpeed = 35 }, capacity = 400 },
	{ id = "virgo_universal",
		was = { capacity = 80, topSpeed = 40, loadSpeed = 15 }, capacity = 400, loadSpeed = 30,
		cargo = "goods_only" },
	{ id = "yara_birkeland",
		was = { capacity = 120, topSpeed = 42, loadSpeed = 10 }, capacity = 640, loadSpeed = 35,
		cargo = "goods_only" },
	{ id = "ps_trillium",
		was = { topSpeed = 35 }, topSpeed = 20 },
	{ id = "ds_schaffhausen", file = "ds_schaffhausen_v02", official = true,
		was = { capacity = 66, topSpeed = 32, loadSpeed = 40 }, cargo = "passengers_only" },
	-- the fishing boats: fish only, four times vanilla's capacity and
	-- loadSpeed 40, so a fishing boat fills up and leaves the fishing
	-- grounds well before a general cargo ship does
	{ id = "british_columbia",
		was = { capacity = 10, loadSpeed = 10 }, capacity = 40, loadSpeed = 40, cargo = "fish_only" },
	{ id = "kakadua",
		was = { capacity = 15, loadSpeed = 20 }, capacity = 60, loadSpeed = 40, cargo = "fish_only" },
	{ id = "baltica",
		was = { capacity = 20, loadSpeed = 20 }, capacity = 80, loadSpeed = 40, cargo = "fish_only" },
	-- stage 2: AoM's own small ferry (vehicle/ship/aom_ferry_small, a copy
	-- of british_columbia's definition with 12 passengers, 38 km/h and
	-- loadSpeed 15 in the file). Hidden in the file (-1 / -1); its store
	-- years come from here, so off it never shows 【推測】: -1 / -1 hiding
	-- is measured for modules only, not yet for a vehicle (e2e, slot 3).
	-- "was" is the file's own (no cargo capacity: passengers alone).
	-- From 1850, not 1884: with the Wilhelm and the Dunara Castle cargo
	-- only, no passenger ship would be sold from 1850 to 1884
	{ id = "aom_ferry_small",
		was = { topSpeed = 38, loadSpeed = 15, yearFrom = -1, yearTo = -1 }, yearFrom = 1850, yearTo = 1960 },
	-- stage 2: the planing launch (vehicle/ship/aom_planing_launch,
	-- aom-model's own model: 16 passengers, 50 km/h and loadSpeed 20 in the
	-- file). Hidden there as the small ferry is; from 1930 with no end
	-- (yearTo 0, as base's ships still sold). In M.PLANING below.
	{ id = "aom_planing_launch",
		was = { topSpeed = 50, loadSpeed = 20, yearFrom = -1, yearTo = -1 }, yearFrom = 1930, yearTo = 0 },
}

-- ships that plane or ride on air: a gentler speed factor (cost.lua);
-- by file name, add more here
M.PLANING = {
	hovercraft_ap1_88 = true,
	oita_hovercraft = true,
	damen_ferry = true,
	-- AoM's own planing launch (stage 2)
	aom_planing_launch = true,
}

-- running cost formula (cost.lua): runningCostScale = speed x size
M.COST = {
	-- speed: max(1, v / SPEED_BASE), at most SPEED_CAP
	SPEED_BASE = 30,
	SPEED_CAP = 3,
	-- planing: 1 + PLANING_SLOPE * (v / SPEED_BASE - 1), within the same 1 .. SPEED_CAP
	PLANING_SLOPE = 0.5,
	-- size: min(1, (capacity / SIZE_BASE) ^ SIZE_EXP), at least SIZE_FLOOR;
	-- passengers-only ships 1
	SIZE_BASE = 100,
	SIZE_EXP = -1 / 3,
	SIZE_FLOOR = 0.5,
}

-- the row of a file name per file ("sydfart" -> row)
M.BY_FILE = {}
for _, row in ipairs(M.SHIPS) do M.BY_FILE[row.file or row.id] = row end

local function norm(fileName) return type(fileName) == "string" and (fileName:gsub("\\", "/")) or "" end

-- the model's file name without ".mdl" when it is ".../<n>/<n>.mdl", else nil
function M.modelName(fileName)
	local dir, name = norm(fileName):match("([^/]+)/([^/]+)%.mdl$")
	if dir and dir == name then return name end
	return nil
end

-- the row of a model file, nil for a ship not in the table
function M.rowOf(fileName)
	local n = M.modelName(fileName)
	return n and M.BY_FILE[n] or nil
end

function M.isPlaning(fileName)
	local n = M.modelName(fileName)
	return n ~= nil and M.PLANING[n] == true
end

return M
