-- The era introductions' vehicle lists (era_and_region/texts.lua) against
-- the models behind them (aom_window/era_vehicle_models.lua) and, for the
-- ships, against ship_rework's table (D-20261123-23): the lists and the
-- models are generated together by the maintainer's era_vehicles.lua
-- --mod <AoM root>, the ships' numbers from table.lua (the values of the
-- feature on). A table change, or a hand edit of a line, without running
-- the generator again fails here. The sale ends are checked for the
-- ships the generator can list: with AOM_VEHICLE_INVENTORY (the path of
-- the maintainer's vehicle inventory CSV) by its rule, else the ships
-- with a line of their own in the lists (see listableShips).
local T = ...

local texts = require "hummer_age_of_mobility::/features/era_and_region/texts.lua"
local META = require "hummer_age_of_mobility::/features/aom_window/era_vehicle_models.lua"
local tbl = require "hummer_age_of_mobility::/features/ship_rework/table.lua"

local REGEN = "run the generator again (era_vehicles.lua --mod <AoM root>)"
local REGIONS = { "europe", "north_america", "japan" }

-- every list: { region, decade, ja = {...}, en = {...} }
local function lists()
	local out = {}
	for _, region in ipairs(REGIONS) do
		local ds = {}
		for d in pairs(texts.decades[region] or {}) do ds[#ds + 1] = d end
		table.sort(ds)
		for _, d in ipairs(ds) do
			local v = texts.decades[region][d].impacts and texts.decades[region][d].impacts.vehicles
			if v then out[#out + 1] = { region = region, decade = d, ja = v.ja or {}, en = v.en or {} } end
		end
	end
	return out
end

local function isShipFile(f) return f:find("/vehicle/ship/", 1, true) ~= nil end
local function filesOf(m)
	local out = {}
	if m.files then for _, f in ipairs(m.files) do out[#out + 1] = f end end
	for _, e in ipairs(m.ends or {}) do for _, f in ipairs(e.files or {}) do out[#out + 1] = f end end
	return out
end
local function hasShip(m)
	for _, f in ipairs(filesOf(m)) do if isShipFile(f) then return true end end
	return false
end

T.test("era lists: every line has its models, ja and en alike", function()
	local n = 0
	for _, L in ipairs(lists()) do
		local where = L.region .. " " .. L.decade
		T.eq(#L.ja, #L.en, where .. ": ja and en lines")
		for _, ja in ipairs(L.ja) do
			n = n + 1
			T.truthy(META[ja], where .. ": no era_vehicle_models.lua entry for " .. ja .. "; " .. REGEN)
		end
	end
	T.truthy(n > 100, "lines read: " .. n)
end)

-- A sale-end entry may be a part of a listed one: the generator also keeps
-- the lines of base's vehicles alone (texts made before the official mods
-- counted as vanilla), whose sale ends are a part of the full line of the
-- same year. A new-vehicle ship entry must be a listed line: one left over
-- from older numbers is the drift this test is for.
local function endKey(e) return e.en .. "\0" .. table.concat(e.files or {}, "\0") end
T.test("era lists: every ship entry of era_vehicle_models.lua is a line of the texts", function()
	local seen, endsOf = {}, {}
	for _, L in ipairs(lists()) do
		for _, ja in ipairs(L.ja) do
			seen[ja] = true
			local m = META[ja]
			if m and m.ends then
				local y = tonumber(m.year)
				endsOf[y] = endsOf[y] or {}
				for _, e in ipairs(m.ends) do endsOf[y][endKey(e)] = true end
			end
		end
	end
	local n = 0
	for key, m in pairs(META) do
		if hasShip(m) and not seen[key] then
			local part = m.ends ~= nil
			for _, e in ipairs(m.ends or {}) do part = part and (endsOf[tonumber(m.year)] or {})[endKey(e)] == true end
			T.truthy(part, "era_vehicle_models.lua has a ship line no list has: " .. key .. "; " .. REGEN)
		end
		if hasShip(m) then n = n + 1 end
	end
	T.truthy(n > 10, "ship entries: " .. n)
end)

-- the parts of a new-vehicle line: year, and the bracket's items
local function parse(s, lang)
	if lang == "ja" then
		local y, inner = s:match("^(%d+)年: .-（(.-)）")
		return tonumber(y), inner and inner:gsub("、", "\0") or nil
	end
	local y, inner = s:match("^(%d+): .- %((ship, .-)%)")
	return tonumber(y), inner and inner:gsub(", ", "\0") or nil
end
local function items(inner)
	local t = {}
	for p in (inner .. "\0"):gmatch("(.-)%z") do t[#t + 1] = p end
	return t
end
-- the shown values of a line: speed, passengers, cargo and its word
local function values(s, lang)
	local year, inner = parse(s, lang)
	if not inner then return nil end
	local v = { year = year }
	for _, p in ipairs(items(inner)) do
		local kmh = p:match("^(%d+) km/h$")
		if kmh then v.speed = tonumber(kmh) end
		local n, w
		if kmh then -- not an amount
		elseif lang == "ja" then w, n = p:match("^(%S+) (%d+)$") else n, w = p:match("^(%d+) (%S+)$") end
		if n then
			if w == "旅客" or w == "passengers" then v.pass = tonumber(n)
			else v.cargo, v.word = tonumber(n), w end
		end
	end
	return v
end

-- the table's ships the generator can list: as era_vehicles.lua (its
-- applyShips and M.groups), a ship row of the vehicle inventory CSV from
-- base, an official ug_* pack (not one still named by its file id) or AoM
-- itself (source hummer_age_of_mobility: the small ferry and the planing
-- launch, named by the mod's strings) whose model is ".../<n>/<n>.mdl"
-- with n the row's file or id. A table ship without such a row the
-- generator warns about and leaves out, so its lines are not looked for
-- here. The CSV is the maintainer's, not in this
-- repository: its path in AOM_VEHICLE_INVENTORY (the one the generator
-- reads); without it, the ships with a line of their own in the lists
local INVENTORY = os.getenv("AOM_VEHICLE_INVENTORY")
-- era_vehicles.lua's M.modelName: base's "x.zip:n/n.mdl" too (no ":" in n)
local function modelName(file)
	local dir, name = (file or ""):match("([^/:]+)/([^/]+)%.mdl$")
	if dir and dir == name then return name end
	return nil
end
local function splitCsv(line)
	local out, i, n = {}, 1, #line
	while i <= n + 1 do
		if line:sub(i, i) == '"' then
			local buf, j = {}, i + 1
			while j <= n do
				local ch = line:sub(j, j)
				if ch == '"' then
					if line:sub(j + 1, j + 1) == '"' then buf[#buf + 1] = '"'; j = j + 2
					else j = j + 1 break end
				else buf[#buf + 1] = ch; j = j + 1 end
			end
			out[#out + 1] = table.concat(buf)
			i = j + 1
		else
			local j = line:find(",", i, true) or (n + 1)
			out[#out + 1] = line:sub(i, j - 1)
			i = j + 1
		end
	end
	return out
end
local function listableShips(path)
	local f = path and path ~= "" and io.open(path, "r")
	if not f then return nil end
	local head, seen = nil, {}
	for line in f:lines() do
		line = line:gsub("\r$", "")
		if line ~= "" then
			local cells = splitCsv(line)
			if not head then head = {}; for k, name in ipairs(cells) do head[name] = k end
			else
				local function cell(name) return cells[head[name] or 0] or "" end
				local src = cell("source")
				local official = src:match("^ug_") ~= nil and not cell("name_en"):match("^[%l%d_]+$")
				local n = cell("kind") == "ship" and (src == "base" or official or src == "hummer_age_of_mobility") and modelName(cell("file"))
				-- M.groups: a vehicle of no year is not listed; applyShips puts
				-- the table's yearFrom over the CSV's first (applied below)
				if n then seen[n] = math.max(seen[n] or 0, tonumber(cell("yearFrom")) or 0) end
			end
		end
	end
	f:close()
	return seen
end

-- the generator's words for "<type>_only" (its M.CARGO_WORD, base's
-- translations of the cargo): a new one goes in both
local WORD = { fish_only = { ja = "魚", en = "fish" }, goods_only = { ja = "商品", en = "goods" },
	bulk_only = { ja = "ばら積み", en = "bulk" } }

T.test("era lists: ship lines say what ship_rework's table says", function()
	local checked, ends = {}, {}
	for _, L in ipairs(lists()) do
		for i, ja in ipairs(L.ja) do
			local m = META[ja] or {}
			for _, f in ipairs(m.files or {}) do
				local row = tbl.rowOf(f)
				if row then
					local was = row.was or {}
					for _, lang in ipairs({ "ja", "en" }) do
						local s = lang == "ja" and ja or L.en[i]
						local v = values(s, lang)
						local where = L.region .. " " .. L.decade .. " " .. row.id .. " (" .. s .. "): "
						T.truthy(v, where .. "not a ship line")
						local speed = row.topSpeed or was.topSpeed
						if speed then T.eq(v.speed, speed, where .. "top speed; " .. REGEN) end
						if row.yearFrom then T.eq(v.year, row.yearFrom, where .. "year; " .. REGEN) end
						if row.cargo == "passengers_only" then
							T.eq(v.cargo, nil, where .. "passengers only: no cargo; " .. REGEN)
						else
							local cap = row.capacity or was.capacity
							if cap then T.eq(v.cargo, cap, where .. "capacity; " .. REGEN) end
							-- a ship of no "<type>_only" says 貨物 / cargo (also when
							-- its cargo value is one the generator does not know)
							local w = WORD[row.cargo] or { ja = "貨物", en = "cargo" }
							if v.cargo then T.eq(v.word, w[lang], where .. "cargo word; " .. REGEN) end
						end
						if row.cargo == "cargo_only" then T.eq(v.pass, nil, where .. "cargo only: no passengers; " .. REGEN) end
					end
					checked[row.id] = true
				end
			end
			for _, e in ipairs(m.ends or {}) do
				for _, f in ipairs(e.files or {}) do
					local row = tbl.rowOf(f)
					if row then
						ends[row.id] = ends[row.id] or {}
						ends[row.id][tonumber(m.year)] = true
					end
				end
			end
		end
	end
	local n = 0
	for _ in pairs(checked) do n = n + 1 end
	T.truthy(n >= 10, "ships checked: " .. n)
	-- sale ends: in the table's year alone (0: none); nil leaves vanilla's
	-- (the table's was.yearTo when it lists one)
	local inv = listableShips(INVENTORY)
	local function listed(row)
		if not inv then return checked[row.id] end
		local y = inv[row.file or row.id]
		return y ~= nil and (row.yearFrom or y) > 0
	end
	for _, row in ipairs(tbl.SHIPS) do
		-- a ship the generator leaves out has no sale-end line either
		local yearTo
		if listed(row) then
			yearTo = row.yearTo
			if yearTo == nil and row.was then yearTo = row.was.yearTo end
		end
		local got = ends[row.id] or {}
		if yearTo == 0 then
			T.eq(next(got), nil, row.id .. ": no end of sale in the table, but a sale-end line; " .. REGEN)
		elseif yearTo and yearTo >= texts.FIRST_DECADE and yearTo < texts.LAST_DECADE + 10 then
			T.truthy(got[yearTo], row.id .. ": no sale-end line in " .. yearTo .. "; " .. REGEN)
			for y in pairs(got) do T.eq(y, yearTo, row.id .. ": a sale-end line in another year; " .. REGEN) end
		end
	end
end)

-- the parser above on lines of the shapes the generator writes, so a
-- failure above is the data's, not the parser's
T.test("era lists: the ship line parser", function()
	local v = values("1915年: スターンウィーラー（船、20 km/h、旅客 30、貨物 56）", "ja")
	T.eq(v.year, 1915); T.eq(v.speed, 20); T.eq(v.pass, 30); T.eq(v.cargo, 56); T.eq(v.word, "貨物")
	v = values("1948: Borealis (ship, 38 km/h, 15 fish) — vanilla's first ship", "en")
	T.eq(v.speed, 38); T.eq(v.pass, nil); T.eq(v.cargo, 15); T.eq(v.word, "fish")
	v = values("1913: Schaffhausen (ship, 32 km/h, 66 passengers)", "en")
	T.eq(v.pass, 66); T.eq(v.cargo, nil)
	T.eq(values("1930年: 販売終了 — ドゥナラ・キャッスル", "ja"), nil)
end)
