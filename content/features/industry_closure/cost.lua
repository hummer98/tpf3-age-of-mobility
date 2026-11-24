-- What closing and attracting an industry cost (decisions D-20261115-47,
-- D-20261115-59, D-20261116-31). Pure: the price index and the settings
-- come in, so the tests and both sides (the GUI's quote, the game script's
-- bill) compute the same number.
--
-- Closure = close_cost (1900 money) x the industry's level x the price
-- index. Attraction = close_cost x attract_share x the price index, with
-- attract_share below 1 for every setting, so closing a level-1 industry
-- always costs more than attracting one (D-20261115-59: the company buys
-- the works and pulls them down; an attraction is only a grant).
-- Level: D-20261115-47 "the industry's stage" (the proposal adopted in that
-- decision); vanilla's INDUSTRY.level, at least 1. Industries extend by
-- themselves as in vanilla by default (industry_auto_extend_off's speed,
-- D-20261118-23), so a well-served one costs more to close as it grows;
-- with the speed "Stop" most stay at level 1 and pay the base amount.
--
-- The default 2,000,000 (attraction 500,000): early-game money. Vanilla's
-- smallest loan offer is 5-10 million (game_mechanics/finance/loan_util,
-- the first of the four cards), so closing a level-1 industry in 1900 is a
-- fifth to two fifths of a first loan: payable in the first years, not a
-- "cleaning plant" price (D-20261116-31), and still a real decision next to
-- a 1900 coach (about 48,000, price_probe 2026-11-16) or a vehicle's crew
-- (price_index fixed_cost 60,000 a year). Provisional: to be tuned in a
-- test game.
local M = {}

M.DEFAULT_CLOSE = 2000000
M.DEFAULT_SHARE = 0.25

local function num(v, default)
	v = tonumber(v)
	if not v or v ~= v or v == math.huge or v == -math.huge then return default end
	return v
end

local function index(P)
	P = num(P, 1)
	if P <= 0 then return 1 end
	return P
end

-- the level the closure is billed by: 1 for anything unreadable or below
function M.stage(level)
	level = num(level, 1)
	level = math.floor(level)
	if level < 1 then return 1 end
	return level
end

local function base(opts)
	local c = num(opts and opts.close_cost, M.DEFAULT_CLOSE)
	if c < 0 then c = M.DEFAULT_CLOSE end
	return c
end

local function share(opts)
	local s = num(opts and opts.attract_share, M.DEFAULT_SHARE)
	-- an attraction never costs as much as a closure (D-20261115-59)
	if s <= 0 or s >= 1 then s = M.DEFAULT_SHARE end
	return s
end

-- whole money units, as the journal takes them
local function round(v) return math.floor(v + 0.5) end

-- level: the industry's INDUSTRY.level; P: the price index; opts: the
-- feature's options (close_cost, attract_share)
function M.closure(level, P, opts)
	return round(base(opts) * M.stage(level) * index(P))
end

function M.attraction(P, opts)
	return round(base(opts) * share(opts) * index(P))
end

-- balance: the player's money, nil for infinite money (vanilla's
-- getPlayersBalance answers nil then); false when it could not be read,
-- which the caller decides on
function M.enough(balance, cost)
	if balance == nil then return true end
	balance = tonumber(balance)
	if not balance then return false end
	return balance >= (tonumber(cost) or 0)
end

-- 1,234,567 (the logs; the GUI uses the game's own money format)
function M.money(v)
	v = math.floor((tonumber(v) or 0) + 0.5)
	local s = tostring(math.abs(v))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if out:sub(1, 1) == "," then out = out:sub(2) end
	return (v < 0 and "-" or "") .. out
end

return M
