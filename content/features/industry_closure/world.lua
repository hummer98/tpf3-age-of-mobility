-- The engine side of closing and attracting industries: every call in a
-- pcall, lists read through engine.vec (userdata), nothing inside a
-- forEachEntityWithComponent walk. Used from the game script's update (the
-- commands), the GUI's handleEvent (the quotes) and the build menu's
-- attraction items (M.demand, which walks the map once a calendar month);
-- no state here except caches any Lua state may rebuild.
local engine = require "hummer_age_of_mobility::/core/engine.lua"
local perf = require "hummer_age_of_mobility::/core/perf.lua"
local cooldown = require "hummer_age_of_mobility::/features/industry_closure/cooldown.lua"

local M = {}

local function CT(name)
	return api.type.ComponentType[name]
end

local function try(fn, ...)
	local ok, v = pcall(fn, ...)
	if ok then return v end
	return nil
end

-- The construction of an industry entity: INDUSTRY.construction, or the
-- street connector's answer (vanilla's removeIndustries asks that one).
local function constructionOf(industry, ind)
	local c = ind and tonumber(ind.construction) or nil
	if c and c >= 0 and engine.exists(c) then return c end
	c = try(function() return api.engine.system.streetConnectorSystem.getConstructionEntityForSubconstruction(industry) end)
	c = tonumber(c)
	if c and c >= 0 then return c end
	return nil
end

-- the construction resource of a construction file name: { id, tag, name,
-- industry, landmark }, nil when it cannot be read
local resCache = {}
local function resOf(fileName)
	if type(fileName) ~= "string" then return nil end
	local hit = resCache[fileName]
	if hit ~= nil then return hit or nil end
	local info = try(function()
		local rep = api.res.constructionRep
		local id = rep.find(fileName)
		if not id or id < 0 then return false end
		local desc = rep.get(id)
		local company = desc.metadata and desc.metadata.company
		return {
			id = tonumber(id),
			tag = desc.placementTag,
			name = desc.description and desc.description.name or nil,
			industry = desc.isIndustry == true,
			landmark = company ~= nil and company.perkCategory == "LANDMARK",
		}
	end)
	-- an error is not cached: the next look tries again
	if info ~= nil then resCache[fileName] = info end
	return info or nil
end
M._resOf = resOf
function M._resetForTests()
	resCache = {}
	if M._resetPoints then M._resetPoints() end
	if M._resetDemand then M._resetDemand() end
	if M._resetChains then M._resetChains() end
end

-- An industry the player may close: { industry, construction, level, tag,
-- name, fileName } or nil plus why ("gone", "player", "manual",
-- "protected"). The same industries vanilla's own closure leaves alone are
-- left alone (manualDevelopment: mission industries; PLAYER_OWNED,
-- industries.script), and only a construction that is this one industry
-- and nothing else (no depot, no town building, not a landmark, as Remove
-- Industries 6485996 checks), so pulling it down takes nothing of the
-- player's with it.
function M.closable(industry)
	industry = tonumber(industry)
	if not industry or not engine.exists(industry) then return nil, "gone" end
	local ind = engine.getComp(industry, CT("INDUSTRY"))
	if not ind then return nil, "gone" end
	if ind.manualDevelopment then return nil, "manual" end
	if engine.getComp(industry, CT("PLAYER_OWNED")) then return nil, "player" end
	local c = constructionOf(industry, ind)
	if not c then return nil, "gone" end
	if engine.getComp(c, CT("PLAYER_OWNED")) then return nil, "player" end
	local con = engine.getComp(c, CT("CONSTRUCTION"))
	if not con then return nil, "gone" end
	local inds = engine.vec(con.industries)
	if #engine.vec(con.depots) > 0 or #engine.vec(con.townBuildings) > 0 or #inds ~= 1 or tonumber(inds[1]) ~= industry then
		return nil, "protected"
	end
	local res = resOf(con.fileName)
	if res and (res.landmark or not res.industry) then return nil, "protected" end
	return {
		industry = industry, construction = c, level = tonumber(ind.level), tag = res and res.tag or nil,
		name = engine.nameOf(industry), fileName = con.fileName,
	}
end

-- the player's money: a number, nil for infinite money (vanilla's
-- getPlayersBalance answers nil then, finance/account.tl), false when it
-- cannot be read. The ACCOUNT component of the player is the fallback.
function M.balance()
	local ok, b = pcall(function() return api.engine.util.finance.getPlayersBalance(api.engine.util.getPlayer()) end)
	if ok then
		if b == nil then return nil end
		if tonumber(b) then return tonumber(b) end
	end
	local acc = try(function() return engine.getComp(api.engine.util.getPlayer(), CT("ACCOUNT")) end)
	if acc and tonumber(acc.balance) then return tonumber(acc.balance) end
	return false
end

-- Bills amount (positive: what the player pays) in the journal's "other"
-- row, as vanilla books its marketing campaign; true when sent. No
-- callback: not allowed from a game script's update.
function M.book(amount)
	return pcall(function()
		local J = api.type.JournalEntry
		local entry = J.new()
		entry.amount = -math.floor(amount + 0.5)
		entry.time = -1
		entry.category.type = J.Type.OTHER
		api.cmd.sendCommand(api.cmd.makeJournalBookAssetCmd(api.engine.util.getPlayer(), entry, api.type.Vec3f.new(0, 0, 0)))
	end)
end

-- The road pieces vanilla clears after closing an industry (the
-- industry's own access road that would be left a dead end), read before
-- the industry goes, as industry_util.removeIndustries does.
function M.segments(construction)
	local list = try(function() return api.engine.util.construction.findSegmentsToDelete(construction) end)
	local out = {}
	for _, s in ipairs(engine.vec(list)) do
		if tonumber(s) then out[#out + 1] = tonumber(s) end
	end
	return out
end

-- What the construction's removal may take: the construction and its own
-- parts (Remove Industries 6485996 checks the proposal against these, so
-- a player's road or station joined to it is never pulled down with it).
local function ownParts(construction)
	local allowed = { [construction] = true }
	local con = engine.getComp(construction, CT("CONSTRUCTION"))
	if not con then return allowed end
	for _, field in ipairs({ "subconstructions", "frozenNodes", "frozenEdges", "industries", "stations" }) do
		for _, id in ipairs(engine.vec(con[field])) do
			if tonumber(id) then allowed[tonumber(id)] = true end
		end
	end
	return allowed
end

-- Sends the removal of the construction, as vanilla's closure does
-- (createProposalRemove, ignore errors, not player-initiated, dust); true
-- when sent; false, "protected" when the proposal would remove anything
-- but the construction's own parts (nothing sent).
function M.sendRemove(construction)
	local protected = false
	local ok, err = pcall(function()
		local context = api.type.Context.new()
		local p = api.engine.util.proposal.createProposalRemove(construction, context)
		if not p then error("no removal proposal") end
		local allowed = ownParts(construction)
		for _, id in ipairs(engine.vec(p.toRemove)) do
			if not allowed[tonumber(id)] then
				protected = true
				return
			end
		end
		api.cmd.sendCommand(api.cmd.makeWorldBuildProposalCmd(p, context, true, false, true))
	end)
	if protected then return false, "protected" end
	return ok, err
end

-- Is the construction still there: true / false, nil when the engine
-- could not be asked. "There" is the same file: an id taken again by
-- something else at once is gone.
function M.standing(construction, fileName)
	local ok, ex = pcall(api.engine.entityExists, construction)
	if not ok then return nil end
	if not ex then return false end
	local okC, con = pcall(api.engine.getComponent, construction, CT("CONSTRUCTION"))
	if not okC then return nil end
	if not con then return false end
	if fileName ~= nil and con.fileName ~= fileName then return false end
	return true
end

-- Sends the removal of the road pieces that still exist; the number sent
-- (0: nothing to do or it failed, err says which)
function M.sendSegmentsRemove(segments)
	local left = {}
	for _, s in ipairs(segments or {}) do
		if engine.exists(s) then left[#left + 1] = s end
	end
	if #left == 0 then return 0 end
	local ok, err = pcall(function()
		local p = api.engine.util.proposal.makeSegmentsRemoveProposal(left)
		api.cmd.sendCommand(api.cmd.makeWorldBuildProposalCmd(p, nil, true, false, true))
	end)
	if not ok then return 0, err end
	return #left
end

-- The industry types the map's economy (the climate) can place: the keys
-- of its placementParams, as vanilla's prospection tool lists them
-- (construction_react_util getPerksProspectionDefinitions). Sorted.
function M.types()
	local params = try(function()
		local eco = api.res.economyRep.get(api.res.economyRep.find(api.res.getBaseConfig().economyId))
		return eco.placementParams
	end)
	local out = {}
	if params == nil then return out end
	pcall(function()
		for k in pairs(params) do
			if type(k) == "string" then out[#out + 1] = k end
		end
	end)
	table.sort(out)
	return out
end

-- The climate's chains: its economy's cargoRequiredIndustries (cargo
-- category -> { industry type = weight }, what vanilla spawns for a cargo
-- new on the map), as { [category] = { type, ... } } with the types
-- sorted. For the attraction's "unlocked" test (D-20261129-22,
-- attract_tool.lockedTypes). nil when the table cannot be read or is
-- empty (then nothing is locked). Read once per Lua state: the economy
-- does not change in a game (an unreadable one is asked again).
local chainsCache, cargoCache = nil, nil
function M.chains()
	if chainsCache then return chainsCache end
	local cri = try(function()
		local eco = api.res.economyRep.get(api.res.economyRep.find(api.res.getBaseConfig().economyId))
		return eco.cargoRequiredIndustries
	end)
	if cri == nil then return nil end
	local out, any = {}, false
	-- a walk cut short is not taken: a type whose open chain was not read
	-- would be greyed by mistake
	local ok = pcall(function()
		for cargo, inds in pairs(cri) do
			if type(cargo) == "string" and cargo ~= "" then
				local tags = {}
				for tag in pairs(inds) do
					if type(tag) == "string" and tag ~= "" then tags[#tags + 1] = tag end
				end
				table.sort(tags)
				out[cargo] = tags
				any = true
			end
		end
	end)
	if not ok or not any then return nil end
	chainsCache = out
	return out
end
function M._resetChains() chainsCache = nil; cargoCache = nil end

-- The cargo by category, for the attraction's unlock reason
-- (D-20261129-23): { [category] = { name, demandable } }. name: the
-- cargo's name in the game's language (the first by id); demandable: the
-- category has a land use in the map's economy (what towns can demand:
-- industry_unlock unlocks only those, readCatalog's own test), nil when
-- the economy's categories cannot be read. {} when the repository cannot
-- be read (then no name and no test: the plain reason). Read once per Lua
-- state; a read without the repository or the economy's categories is not
-- kept (asked again: a demandable left unknown would let dyes be named).
-- The second value: true when the read was whole (kept).
function M.cargoCategories()
	if cargoCache then return cargoCache, true end
	local rep = try(function() return api.res.cargoTypeRep end)
	local all = rep and try(function() return rep.getAll() end)
	if type(all) ~= "table" then return {}, false end
	local cats = try(function()
		return api.res.economyRep.get(api.res.economyRep.find(api.res.getBaseConfig().economyId)).cargoCategories
	end)
	local ids = {}
	for id in pairs(all) do if tonumber(id) then ids[#ids + 1] = tonumber(id) end end
	table.sort(ids)
	local out = {}
	for _, id in ipairs(ids) do
		local c = try(function() return rep.get(id) end)
		local cat = c and try(function() return c.category end)
		if type(cat) == "string" and cat ~= "" and out[cat] == nil then
			local name = try(function() return c.name end)
			local demandable = nil
			if cats ~= nil then
				local lus = try(function() return cats[cat].landUses end)
				demandable = #engine.vec(lus) > 0
			end
			out[cat] = { name = type(name) == "string" and name ~= "" and name or nil, demandable = demandable }
		end
	end
	if cats == nil then return out, false end
	cargoCache = out
	return out, true
end

function M.isType(tag)
	for _, t in ipairs(M.types()) do
		if t == tag then return true end
	end
	return false
end

-- A cargo of a construction resource ("::/cargos/coal/coal.cargo") or
-- its id: { name, icon, id } in the game's language (id: the cargo type,
-- as a town's cargoNeeds name it); the file's short name, no icon and no
-- id when the cargo repository cannot tell
local function cargoOf(c)
	local t = try(function()
		local rep = api.res.cargoTypeRep
		local id = type(c) == "number" and c or rep.find(c)
		if id == nil or id < 0 then return nil end
		local ct = rep.get(id)
		return { name = ct.name, icon = ct.icon, id = tonumber(id) }
	end)
	if type(t) == "table" and type(t.name) == "string" and t.name ~= "" then
		if type(t.icon) ~= "string" or t.icon == "" then t.icon = nil end
		return t
	end
	return { name = tostring(c):match("([^/:]+)%.cargo$") or tostring(c), id = type(c) == "number" and c or nil }
end

local function isInput(st)
	if st == "INPUT_STOCK" then return true end
	local ok, v = pcall(function() return st == api.type.enum.StockListType.InputStock end)
	return ok and v == true
end

-- What a construction resource takes and makes, from its stock list as
-- the build menu's industry has it (updateScript.params.stockListConfig,
-- the climate's cargo only after base's postRun): ins = the input stocks
-- a production rule uses (amount > 0 in one of its input sets: a set
-- lists an amount per input stock, in their order), outs = the cargo its
-- production rules make. Booster rules are left out (the coal mine's
-- tools only boost it). Each { name, icon }, in the stock list's order.
-- The third value: false when the stock list could not be read (another
-- mod's updateScript of another shape), so "no input" is not taken from it.
local function cargosOf(desc)
	local slc = try(function() return desc.updateScript.params.stockListConfig end)
	local inputs, outputs = {}, {}
	for _, st in ipairs(engine.vec(slc and try(function() return slc.stocks end))) do
		local c = try(function() return { cargo = st.cargoType, input = isInput(st.type) } end)
		if c and c.cargo ~= nil then
			if c.input then inputs[#inputs + 1] = c.cargo else outputs[#outputs + 1] = c.cargo end
		end
	end
	local usedIn, made = {}, {}
	for _, r in ipairs(engine.vec(slc and try(function() return slc.rules end))) do
		if not try(function() return r.booster == true end) then
			for _, set in ipairs(engine.vec(try(function() return r.input end))) do
				for i, n in ipairs(engine.vec(set)) do
					if (tonumber(n) or 0) > 0 then usedIn[i] = true end
				end
			end
			pcall(function()
				for k, n in pairs(r.output) do
					if (tonumber(n) or 0) > 0 then made[k] = true end
				end
			end)
		end
	end
	local ins, outs = {}, {}
	for i, c in ipairs(inputs) do
		if usedIn[i] then ins[#ins + 1] = cargoOf(c) end
	end
	local listed = {}
	for _, c in ipairs(outputs) do
		if made[c] then outs[#outs + 1] = cargoOf(c); listed[c] = true end
	end
	-- made but without a stock of its own (not seen in base): still shown
	local rest = {}
	for c in pairs(made) do
		if not listed[c] then rest[#rest + 1] = c end
	end
	table.sort(rest, function(a, b) return tostring(a) < tostring(b) end)
	for _, c in ipairs(rest) do outs[#outs + 1] = cargoOf(c) end
	return ins, outs, slc ~= nil
end

-- The industry constructions by type ({ [tag] = { { name, icon,
-- lockedIcon, previewIcon, order, from, to, ins, outs, stocksRead }, ... } }): what
-- the attraction tool shows of a type (its name, the build menu's
-- pictures of it, description.icon / lockedIcon / previewIcon, its place
-- in the menu and its cargo) and its years (availability.yearFrom /
-- yearTo, 0 = no bound).
-- Read once per Lua state (a walk over every construction resource; the
-- resources do not change in a game).
local infoCache = nil
function M.typeInfos()
	if infoCache then return infoCache end
	local out = {}
	local ok = pcall(function()
		local rep = api.res.constructionRep
		for id in pairs(rep.getAll()) do
			local d = try(function() return rep.get(id) end)
			local tag = d and try(function() return d.isIndustry and d.placementTag end)
			if type(tag) == "string" and tag ~= "" then
				local name = try(function() return d.description.name end)
				local icon = try(function() return d.description.icon end)
				local locked = try(function() return d.description.lockedIcon end)
				local preview = try(function() return d.description.previewIcon end)
				-- its place in the build menu's industry tab (the menu sorts
				-- by it), for the attraction tab's order
				local order = try(function() return tonumber(engine.vec(d.menuCategory.categories)[1].order) end)
				local from = try(function() return tonumber(d.availability.yearFrom) end)
				local to = try(function() return tonumber(d.availability.yearTo) end)
				local ins, outs, stocksRead = cargosOf(d)
				out[tag] = out[tag] or {}
				table.insert(out[tag], {
					id = tonumber(id) or 0,
					name = type(name) == "string" and name ~= "" and name or nil,
					icon = type(icon) == "string" and icon ~= "" and icon or nil,
					lockedIcon = type(locked) == "string" and locked ~= "" and locked or nil,
					previewIcon = type(preview) == "string" and preview ~= "" and preview or nil,
					order = order,
					from = from or 0, to = to or 0, ins = ins, outs = outs, stocksRead = stocksRead,
				})
			end
		end
	end)
	-- the same order whatever order getAll hands them in
	for _, list in pairs(out) do table.sort(list, function(a, b) return a.id < b.id end) end
	if ok then infoCache = out end
	return out
end
function M._resetNames() infoCache = nil end

-- Can it be built in year: vanilla's build menu's test
-- (construction.tl: yearFrom == 0 or yearFrom <= year, yearTo == 0 or
-- yearTo > year). An unreadable year does not hide anything.
function M.availableIn(from, to, year)
	year = tonumber(year)
	if year == nil then return true end
	from, to = tonumber(from) or 0, tonumber(to) or 0
	return (from == 0 or from <= year) and (to == 0 or to > year)
end

-- A type as the attraction tool shows it in year: its first construction that
-- can be built then; nil when none can. A type of the climate without any
-- industry construction of its own cannot be built at all, so it is left
-- out too (the list showed its tag before the year filter).
function M.typeInfo(tag, year)
	local list = M.typeInfos()[tag]
	if list == nil then return nil end
	for _, e in ipairs(list) do
		if M.availableIn(e.from, e.to, year) then return e end
	end
	return nil
end

-- the current calendar's year, month and day in game-time ms, as
-- vanilla's formatDurationWithCurrentCalenderSpeed counts them (GAME_SPEED
-- millisPerDay; a stopped calendar, 0, counts at the default speed); for
-- the waits written in the GUI (the tool's tooltip, the notices)
function M.calendarSpans()
	local mpd = nil
	local ok, w = pcall(api.engine.util.getWorld)
	if ok and w ~= nil then
		local gs = engine.getComp(w, CT("GAME_SPEED"))
		mpd = gs and tonumber(gs.millisPerDay) or nil
	end
	local u = api.util or {}
	local okY, dy = pcall(function() return u.getDefaultYearDuration() end)
	return cooldown.spans(mpd, u.getYearDuration, u.getMonthDuration, okY and dy or nil)
end

-- the calendar year, nil when it cannot be read
function M.year()
	local ok, y = pcall(function() return api.engine.util.getYear() end)
	return ok and tonumber(y) or nil
end

-- the industries of a type now (each industry's construction resource
-- tag), their ids sorted
function M.idsOfType(tag)
	local out = {}
	for _, e in ipairs(engine.entitiesWith(CT("INDUSTRY"))) do
		local ind = engine.getComp(e, CT("INDUSTRY"))
		local c = ind and constructionOf(e, ind)
		local con = c and engine.getComp(c, CT("CONSTRUCTION"))
		local res = con and resOf(con.fileName)
		if res and res.tag == tag then out[#out + 1] = e end
	end
	table.sort(out)
	return out
end

function M.countOfType(tag)
	return #M.idsOfType(tag)
end

-- What the map asks of the industry types now (D-20261119-10: only a type
-- with a demand or a use can be attracted): { demanded, used, present }.
-- demanded: the cargo types some town demands (TOWN.cargoNeeds: { cargo
-- type, factor } pairs per district, as base's town_growth.script.tl and
-- the strawberries read them). used: the cargo types the industries on the
-- map take in (their construction's production inputs, as typeInfos reads
-- them: boosters are no input). present: the types on the map. Each a set.
-- nil when no town can be read (a map always has towns: an unreadable one
-- must not grey every item), and when the industries cannot be walked
-- (no "present" nor "used" would grey the types already on the map). One walk over the towns and one over the
-- industries, every engine call outside the walks.
function M.readDemand()
	local okT, towns = pcall(engine.entitiesWith, CT("TOWN"))
	local demanded, read = {}, false
	for _, town in ipairs(okT and towns or {}) do
		local tc = engine.getComp(town, CT("TOWN"))
		local raw = tc and try(function() return tc.cargoNeeds end)
		if raw ~= nil then
			read = true
			for _, d in ipairs(engine.vec(raw)) do
				for _, pair in ipairs(engine.vec(d)) do
					local id = tonumber(try(function() return pair[1] end))
					if id then demanded[id] = true end
				end
			end
		end
	end
	if not read then return nil end
	local used, present = {}, {}
	local infos = M.typeInfos()
	local okI, inds = pcall(engine.entitiesWith, CT("INDUSTRY"))
	if not okI then return nil end
	for _, e in ipairs(inds or {}) do
		local ind = engine.getComp(e, CT("INDUSTRY"))
		local c = ind and constructionOf(e, ind)
		local con = c and engine.getComp(c, CT("CONSTRUCTION"))
		local res = con and resOf(try(function() return con.fileName end))
		local tag = res and res.tag
		if type(tag) == "string" and tag ~= "" then
			present[tag] = true
			-- its own construction's inputs; a construction not among the
			-- type's (not found by id) takes the inputs of all of them
			local list = type(infos[tag]) == "table" and infos[tag] or {}
			local own = {}
			for _, info in ipairs(list) do
				if res.id ~= nil and info.id == res.id then own = { info }; break end
			end
			if #own == 0 then own = list end
			for _, info in ipairs(own) do
				for _, cargo in ipairs(type(info.ins) == "table" and info.ins or {}) do
					if type(cargo) == "table" and tonumber(cargo.id) then used[tonumber(cargo.id)] = true end
				end
			end
		end
	end
	return { demanded = demanded, used = used, present = present }
end

-- M.readDemand, read again once a calendar month (needs change with a
-- town's level and industries come and go, rarely; the build menu asks
-- every frame for every item, so the month is looked at no more than once
-- a real second). Without a readable date, once every
-- DEMAND_FALLBACK_SECONDS. An unreadable snapshot is not kept: asked again
-- a second later.
M.DEMAND_FALLBACK_SECONDS = 60
local demandCache = { at = nil, key = nil, snap = nil, kept = false }
local function monthKey()
	return perf.monthKey() or ("t" .. math.floor(os.time() / M.DEMAND_FALLBACK_SECONDS))
end
function M.demand()
	local t = os.time()
	if demandCache.at == t then return demandCache.snap end
	demandCache.at = t
	local key = monthKey()
	if demandCache.kept and demandCache.key == key then return demandCache.snap end
	local t0 = perf.start()
	local ok, snap = pcall(M.readDemand)
	perf.stop("industry_closure", "demand_scan", t0)
	if not ok then snap = nil end
	demandCache.key, demandCache.snap, demandCache.kept = key, snap, snap ~= nil
	M._demandReads = (M._demandReads or 0) + 1
	return snap
end
function M._resetDemand()
	demandCache = { at = nil, key = nil, snap = nil, kept = false }
	M._demandReads = 0
end

function M.isTown(town)
	town = tonumber(town)
	return town ~= nil and engine.exists(town) and engine.getComp(town, CT("TOWN")) ~= nil
end

-- x, y of an industry's construction (its transf), nil when unreadable
function M.positionOf(industry)
	local ok, x, y = pcall(function()
		local ind = api.engine.getComponent(industry, CT("INDUSTRY"))
		local con = api.engine.getComponent(ind.construction, CT("CONSTRUCTION"))
		local t = con.transf
		return tonumber(t[13]), tonumber(t[14])
	end)
	if ok and x and y then return x, y end
	return nil
end

-- vanilla places it (makeIndustrySpawnProposal(type, town), as the company
-- reward's prospection does); nil when it finds no place
function M.spawnProposal(tag, town)
	return try(function() return api.engine.util.proposal.makeIndustrySpawnProposal(tag, town) end)
end

-- x, y of the new construction in a spawn proposal (for the log), nil when
-- it cannot be read
function M.proposalPos(p)
	local ok, x, y = pcall(function()
		-- a Proposal (type.d.tl) holds its constructions in toAdd;
		-- constructionsToAdd is SimpleProposal's, kept as a fallback
		local c = nil
		pcall(function() c = p.toAdd[1] end)
		if c == nil then pcall(function() c = p.toAdd_native[1] end) end
		if c == nil then c = p.constructionsToAdd[1] end
		local t = c.transf
		return tonumber(t[13]), tonumber(t[14])
	end)
	if ok and x and y then return x, y end
	return nil
end

-- the build as vanilla's prospection sends it (do not ignore errors, not
-- player-initiated); true when sent
function M.sendBuild(p)
	return pcall(function()
		api.cmd.sendCommand(api.cmd.makeWorldBuildProposalCmd(p, nil, false, false))
	end)
end

-- metres between the spawn proposal's spot and the new industry that
-- still count as the same (the construction is placed where proposed)
M.MATCH_METRES = 50

-- The industry a build sent at (x, y) made: a new industry of the type
-- (not in before, the type's ids when it was sent: a vanilla closure in
-- the same days must not hide it), at the spot. Vanilla may place one of
-- the same type by itself meanwhile (a demanded cargo without supplier),
-- which must not be taken for ours. When either position cannot be read,
-- the first new one is taken (second value true: the log says so); a
-- vanilla spawn of the type in those days would then count as ours, a
-- rare mix-up left as it is. nil while there is none.
function M.newIndustry(tag, before, x, y)
	local known = {}
	for _, id in ipairs(type(before) == "table" and before or {}) do known[id] = true end
	local first = nil
	for _, id in ipairs(M.idsOfType(tag)) do
		if not known[id] then
			local ix, iy = M.positionOf(id)
			if x and y and ix then
				if math.abs(ix - x) <= M.MATCH_METRES and math.abs(iy - y) <= M.MATCH_METRES then return id, false end
			elseif not first then
				first = id
			end
		end
	end
	if first then return first, true end
	return nil
end

-- The seed of an industry's construction (its params.seed, which
-- vanilla gives a construction once and a rebuild keeps: how the
-- upgrades' trade volume follows an industry), nil when unreadable
function M.seedOf(industry)
	local ind = engine.getComp(industry, CT("INDUSTRY"))
	local c = ind and constructionOf(industry, ind)
	local con = c and engine.getComp(c, CT("CONSTRUCTION"))
	if not con then return nil end
	local seed = try(function() return con.params_native:asTable().seed end)
	if seed == nil then seed = try(function() return con.params.seed end) end
	return seed
end

-- The industry a record follows (pace.lua: { industry, seed, tag }) now:
-- its id, or nil and "gone" (none of the type carries its seed) or
-- "unread" (the industries could not be walked: not taken for gone).
-- Without a seed, the id alone.
function M.track(prev)
	if type(prev) ~= "table" then return nil, "gone" end
	local id = tonumber(prev.industry)
	local there = id and engine.exists(id) and engine.getComp(id, CT("INDUSTRY")) ~= nil
	if prev.seed == nil then
		if there then return id end
		return nil, "gone"
	end
	if there and M.seedOf(id) == prev.seed then return id end
	local ok, ids = pcall(M.idsOfType, prev.tag)
	if not ok then return nil, "unread" end
	for _, e in ipairs(ids) do
		if M.seedOf(e) == prev.seed then return e end
	end
	return nil, "gone"
end

-- the industry upgrades' engine module (its shipment and capacity
-- readings are the ones the trade volume uses), nil when it cannot load
local upWorld = nil
local function upgradesWorld()
	if upWorld == nil then
		local ok, m = pcall(require, "hummer_age_of_mobility::/features/industry_upgrades/world.lua")
		upWorld = ok and type(m) == "table" and m or false
	end
	return upWorld or nil
end

-- the items an industry ships a year (vanilla's shipment figure, every
-- output cargo), nil when unreadable
function M.shippedOf(industry)
	local u = upgradesWorld()
	return u and u.shipped and u.shipped(industry) or nil
end

-- its production capacity a year as built (the production rules, the
-- boosters left out), nil when unreadable
function M.capacityOf(industry)
	local u = upgradesWorld()
	local n = u and u.capacity and u.capacity(industry) or nil
	n = tonumber(n)
	if n and n > 0 then return n end
	return nil
end

-- The towns' buildings as points for the band (band.lua): { [town] = {
-- { x, y }, ... } }, each building's bounding box middle (as base's
-- entity_util.getPosition). One walk over the towns, then the engine's
-- town -> buildings map (getTown2BuildingMap, as the exposure rating read
-- it); a town whose buildings cannot be read gets its own middle. Read
-- once a search round (job.lua), never inside a walk.
local function middle(e)
	local ok, x, y = pcall(function()
		local bb = api.engine.getComponent(e, CT("BOUNDING_VOLUME")).bbox
		return (bb.min.x + bb.max.x) / 2, (bb.min.y + bb.max.y) / 2
	end)
	if ok and tonumber(x) and tonumber(y) then return tonumber(x), tonumber(y) end
	return nil
end
function M.townPoints()
	local towns = {}
	pcall(function() towns = engine.entitiesWith(CT("TOWN")) end)
	table.sort(towns)
	local okM, map = pcall(function() return api.engine.system.townBuildingSystem.getTown2BuildingMap() end)
	if not okM then map = nil end
	local out, n = {}, 0
	for _, town in ipairs(towns) do
		local pts = {}
		local list = map ~= nil and try(function() return map[town] end) or nil
		for _, b in ipairs(engine.vec(list)) do
			local x, y = middle(b)
			if x then pts[#pts + 1] = { x = x, y = y } end
		end
		if #pts == 0 then
			local x, y = middle(town)
			if x then pts[1] = { x = x, y = y } end
		end
		n = n + #pts
		out[town] = pts
	end
	return out, n
end

-- M.townPoints, read once a search round (a walk over every town
-- building; a round's 20 days hardly move a town), kept per Lua state by
-- key (the job and its round): after a load the round reads them again
local pointsCache = { key = nil, points = nil, n = 0 }
function M.pointsFor(key)
	if pointsCache.key ~= key then
		local pts, n = M.townPoints()
		pointsCache = { key = key, points = pts, n = n }
	end
	return pointsCache.points, pointsCache.n
end
function M.pointsCount() return pointsCache.n or 0 end
function M._resetPoints() pointsCache = { key = nil, points = nil, n = 0 } end

return M
