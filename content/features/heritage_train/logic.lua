-- The heritage train's rules, no game call in here: how many calendar
-- months each train has run on one line, which train is the first with
-- TARGET of them, and whether that train is still what it was.
--
-- The trains' months are kept as one string, not as a table: AoM's saved
-- state is one table that is copied whole whenever any feature saves, and
-- a table per train made that slow for a company with many trains (N37).
-- "id,num,line,months,lead,bought;" per train; num is the entity revision's
-- first number (an id is used again after a sale), lead a hash of the
-- leading vehicle's model name, bought its purchase time (game ms).
local M = {}

-- ten years on one line
M.TARGET = 120

-- the phases of the feature's slice. What the player's choice leads to:
-- "place" (a display is due) and "placed" (it stands), back and forth, or
-- "forced"
M.PHASES = { watch = true, named = true, choice = true, place = true, placed = true, forced = true }

-- what the player can choose
M.HOW = { keep = true, force = true }

local function finite(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

-- whole numbers only: a purchase time is over 2^31 late in a game
local function whole(v) return string.format("%.0f", v) end

------------------------------------------------------------------------
-- the trains' months
------------------------------------------------------------------------

-- A model name in short. It only has to tell the vehicles of one train
-- apart, together with their purchase times; under 2^31, so that every
-- step stays exact in a double
function M.hash(name)
	local h = 5381
	for i = 1, #name do h = (h * 33 + name:byte(i)) % 2147483648 end
	return string.format("%x", h)
end

function M.pack(e)
	return table.concat({ whole(e.id), whole(e.num), whole(e.line), whole(e.months), e.lead, whole(e.bought) }, ",") .. ";"
end

local ENTRY = "^(%-?%d+),(%-?%d+),(%-?%d+),(%d+),(%x+),(%-?%d+)$"
local function unpackEntry(text)
	local id, num, line, months, lead, bought = text:match(ENTRY)
	if not id then return nil end
	return { id = tonumber(id), num = tonumber(num), line = tonumber(line), months = tonumber(months), lead = lead, bought = tonumber(bought) }
end

-- where a train's entry begins and ends (its ";" left out); nil without one
local function at(text, id)
	local key = whole(id) .. ","
	local from = 1
	if text:sub(1, #key) ~= key then
		local before = text:find(";" .. key, 1, true)
		if not before then return nil end
		from = before + 1
	end
	local stop = text:find(";", from, true)
	if not stop then return nil end
	return from, stop - 1
end

-- one train's entry; nil without one, and for one that cannot be read
function M.find(text, id)
	if type(text) ~= "string" or not finite(id) then return nil end
	local from, to = at(text, id)
	return from and unpackEntry(text:sub(from, to)) or nil
end

-- text with the entry of e.id replaced by e (text as it is without one)
function M.replace(text, e)
	local from, to = at(text, e.id)
	if not from then return text end
	return text:sub(1, from - 1) .. M.pack(e) .. text:sub(to + 2)
end

-- every entry that can be read
function M.list(text)
	local out = {}
	if type(text) ~= "string" then return out end
	for part in text:gmatch("([^;]+);") do out[#out + 1] = unpackEntry(part) end
	return out
end

local function holds(parts, e)
	for _, p in ipairs(parts) do
		if p.bought == e.bought and M.hash(p.model) == e.lead then return true end
	end
	return false
end

-- One train at the turn of a month: its entry (nil: none kept) and why the
-- month did not count (nil: it did). old: its entry so far; t: the train as
-- world.train read it, nil when it could not be read.
--
-- The lead is the vehicle in front when the train was first seen. It counts
-- as replaced once it is nowhere in the train: an engine put before it, or
-- the other end of a multiple unit still there, changes nothing. A train
-- with its lead is also the same one whatever its revision says: a load kept
-- the revisions the one time it was measured, within one run of the game, and
-- to go by them alone would take ten years from every train at once if one
-- does not.
function M.month(old, t)
	-- an unread month is not held against the train
	if t == nil or t.num == nil then return old, "unreadable" end
	if t.gone then return nil, "gone" end
	if not t.own then return nil, "notOwn" end
	if t.lightrail then return nil, "lightrail" end
	if old and old.num ~= t.num and #t.parts > 0 then
		-- without its lead it is another train, on the id of one sold
		if holds(t.parts, old) then old.num = t.num else old = nil end
	end
	if t.passengers == nil then return old, "unreadable" end
	-- no seats just now: the engine alone while its coaches are changed
	if t.passengers == false then return old, "freight" end
	if #t.parts == 0 then return old, "unreadable" end
	local onLine = finite(t.line) and t.line >= 0
	local first = t.parts[1]
	if not old then
		if not onLine then return nil, "noLine" end
		return { id = t.id, num = t.num, line = t.line, months = t.depot and 0 or 1, lead = M.hash(first.model), bought = first.bought },
			t.depot and "depot" or nil
	end
	local e, why = old, nil
	if not holds(t.parts, e) then
		e.lead, e.bought, e.months, why = M.hash(first.model), first.bought, 0, "lead"
	end
	if onLine and t.line ~= e.line then
		e.line, e.months, why = t.line, 0, "line"
	end
	if why then return e, why end
	if not onLine then return e, "noLine" end
	if t.depot then return e, "depot" end
	e.months = e.months + 1
	return e, nil
end

-- the trains with TARGET months, the first to get there in front; of those
-- that got there in the same month the one bought first. waits: the id of
-- the one already waiting to be decided on, before all others: it may have
-- fewer months than them by now (a month in the depot). One that has left
-- its line meanwhile has too few to be in here
function M.ripe(text, waits)
	local out = {}
	for _, e in ipairs(M.list(text)) do
		if e.months >= M.TARGET then out[#out + 1] = e end
	end
	table.sort(out, function(a, b)
		if (a.id == waits) ~= (b.id == waits) then return a.id == waits end
		if a.months ~= b.months then return a.months > b.months end
		if a.bought ~= b.bought then return a.bought < b.bought end
		return a.id < b.id
	end)
	return out
end

-- the vehicle of t an entry has as its lead; nil when it is gone
function M.leadOf(e, t)
	for _, p in ipairs(t.parts) do
		if p.bought == e.bought and M.hash(p.model) == e.lead then return p end
	end
	return nil
end

------------------------------------------------------------------------
-- the heritage train
------------------------------------------------------------------------

-- The train's vehicles as one string, front to back:
-- "<model>,<bought>,<1 when it faces backwards>;". A model's file name may
-- hold any character a file name may
local function escape(s)
	return (s:gsub("[%%,;%c]", function(c) return string.format("%%%02X", c:byte()) end))
end
local function unescape(s)
	return (s:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end))
end

function M.packParts(parts)
	local out = {}
	for i, p in ipairs(parts) do
		out[i] = escape(p.model) .. "," .. whole(p.bought) .. "," .. (p.reversed and "1" or "0") .. ";"
	end
	return table.concat(out)
end

function M.parts(text)
	local out = {}
	if type(text) ~= "string" then return out end
	for model, bought, reversed in text:gmatch("([^,;]+),(%-?%d+),([01]);") do
		out[#out + 1] = { model = unescape(model), bought = tonumber(bought), reversed = reversed == "1" }
	end
	return out
end

-- What became of the heritage train h (the slice's train) by the train t
-- read now: "sold", "replaced" (its lead is nowhere in it), "changed" (only
-- other vehicles, or its revision: h is to be kept new), "same"; nil when
-- it cannot be told. While its lead is there it is the same train (M.month)
function M.fate(h, t)
	if t == nil then return nil end
	if t.gone then return "sold" end
	if type(t.parts) ~= "table" or #t.parts == 0 then return nil end
	for _, p in ipairs(t.parts) do
		if p.model == h.lead and p.bought == h.bought then
			local same = M.packParts(t.parts) == h.parts and (t.num == nil or t.num == h.num)
			return same and "same" or "changed"
		end
	end
	if t.num == nil then return nil end
	-- another number: the id of a train sold, used again
	return t.num == h.num and "replaced" or "sold"
end

-- The month's turn for the heritage train h, by the rules it was found by
-- (M.month): whether its months changed. Once it is on another line
-- (h.left) it is over with them. month: the calendar's, h.counted: the last
-- one done. A save from before the months went on has TARGET, and the line
-- the train is on
function M.serve(h, t, month)
	if not finite(month) or month == h.counted then return false end
	if not finite(h.months) then h.months = M.TARGET end
	local last = finite(h.counted) and h.counted or h.month
	h.counted = month
	if month == last or h.left or t == nil or t.gone then return true end
	if not (finite(t.line) and t.line >= 0) then return true end
	if not finite(h.line) then h.line = t.line end
	if t.line ~= h.line then
		h.left = true
	elseif t.passengers and not t.depot then
		h.months = h.months + 1
	end
	return true
end

-- the whole years the heritage train h ran on its line
function M.years(h)
	local months = type(h) == "table" and h.months
	return math.floor(math.max(finite(months) and months or 0, M.TARGET) / 12)
end

-- What the shop asks for these vehicles: priceOf(model) for each, summed.
-- fallback when one has no price
function M.price(parts, priceOf, fallback)
	if #parts == 0 then return fallback end
	local sum = 0
	for _, p in ipairs(parts) do
		local price = priceOf(p.model)
		if not finite(price) then return fallback end
		sum = sum + price
	end
	return sum
end

------------------------------------------------------------------------
-- the slice
------------------------------------------------------------------------

function M.fresh() return { phase = "watch", months = "" } end

-- the saved slice made usable. A phase nobody knows is left alone (nothing
-- is done in it): starting over could bring the protest a second time
function M.clean(s)
	if type(s) ~= "table" then return M.fresh() end
	if s.phase == nil then s.phase = "watch" end
	if s.phase == "named" then
		local h = s.train
		if type(h) ~= "table" or not finite(h.id) or not finite(h.num) or type(h.lead) ~= "string" or not finite(h.bought) then
			return M.fresh()
		end
	end
	-- the player's press, not yet done
	if s.ask ~= nil and (s.phase ~= "choice" or type(s.ask) ~= "table" or not M.HOW[s.ask.how]) then s.ask = nil end
	if type(s.falls) ~= "boolean" then s.falls = nil end
	if s.corrected ~= true then s.corrected = nil end
	-- the display is not known: it is looked for on the map (heritage_train.lua)
	if s.phase == "placed" and (type(s.built) ~= "table" or not finite(s.built.entity)) then
		s.phase, s.built = "place", nil
	end
	if s.phase == "watch" then
		if type(s.months) ~= "string" then s.months = "" end
		if not finite(s.month) then s.month = nil end
		-- half of a look is no look: the month begins again
		if type(s.todo) ~= "string" or type(s.next) ~= "string" then
			if s.todo ~= nil or s.next ~= nil then s.month = nil end
			s.todo = nil
		end
		-- nor is one of no month
		if s.month == nil then s.todo = nil end
		if s.todo == nil then s.next, s.tried = nil, nil end
		-- what finish reckons with: an error there would come back at every
		-- update, and the watching never go on
		if not (finite(s.tried) and s.tried >= 0 and s.tried % 1 == 0) then s.tried = nil end
		if not finite(s.waitsFrom) or s.month == nil or s.waitsFrom > s.month then s.waitsFrom = nil end
	end
	return s
end

-- the vehicles to put on display: as chosen when the train was given up,
-- else its lead alone; nil without one
function M.display(s)
	local d = type(s.given) == "table" and s.given.display
	if type(d) == "table" and type(d.lead) == "string" and d.lead ~= "" then return d end
	local lead = type(s.train) == "table" and s.train.lead
	return type(lead) == "string" and lead ~= "" and { lead = lead, turned = false } or nil
end

-- the first n ids of "1,2,3", and the rest
function M.take(todo, n)
	local ids, pos = {}, 1
	while #ids < n do
		local from, to, id = todo:find("^(%-?%d+),?", pos)
		if not from then return ids, "" end
		ids[#ids + 1] = tonumber(id)
		pos = to + 1
	end
	return ids, todo:sub(pos)
end

return M
