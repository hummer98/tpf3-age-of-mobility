-- city_flat_fare's arithmetic, apart from the hooks so the tests can call
-- it directly. The price index is the core's (core/price_index.lua).
local M = {}

-- The minimum distance D in metres: a ride of D or less pays what vanilla
-- charges for D. A guess to be replaced by what the monthly log line
-- measures (the distance quantiles, the share at or under D). Why 500:
-- passengers only travel between residential and commercial / industrial
-- areas, and 1 km in game is already the width of a very large town
-- (user, D-20261116-39), so a typical town ride is well under 1 km; 500 m
-- is a few bus stops, about half such a town. At vanilla's default rate
-- (RATE below) the minimum is about 1,800 for a bus at default difficulty.
M.DEFAULT_D = 500

-- Vanilla's passenger price per metre with the defaults: the price
-- (economy/cargo_income.script.lua calcPassengerIncomeFn) is incomeFactor x
-- difficultyFactor x travelDistance x (0.5 + priceFactor), passengersFn's
-- incomeFactor is 62.5 x 0.001 x 35 x 1.5 x 1.1 = 3.609375
-- (economy/cargotype.script.lua), difficultyFactor is 1 at the default
-- passenger income and priceFactor defaults to 0.5. Used only to turn a
-- basePrice back into a distance when the event's distance is not usable.
M.RATE = 62.5 * 0.001 * 35 * 1.5 * 1.1

-- x as a positive finite number, else nil
local function positive(x)
	x = tonumber(x)
	if x and x == x and x > 0 and x ~= math.huge then return x end
	return nil
end
M.positive = positive

-- The event's distance is taken only while basePrice / distance stays
-- within RATE / RATIO_MAX .. RATE x RATIO_MAX: a distance in another unit
-- or of another quantity (not yet seen in game) would otherwise make
-- nearly every ride "short" and multiply fares by hundreds. The band is
-- wide: priceFactor (0.5 + 0..1) and the passenger income setting move
-- the rate by a few times at most.
M.RATIO_MAX = 10

-- The ride's distance in metres and where it came from:
--   "distance" the event's distance (a positive number, and a basePrice
--              that is missing or in the band above)
--   "base"     no usable distance (or one out of the band): basePrice /
--              RATE. basePrice holds the vehicle's priceFactor and the
--              difficulty factor, which a script cannot read per ride
--              without reading the vehicle's model; with RATE (the
--              defaults) the threshold stays D for a default vehicle at
--              default difficulty, and the minimum amount is D x RATE (x
--              index) for every vehicle: a vehicle or a setting that
--              raises the rate reaches the minimum on a shorter ride, it
--              does not pay a higher minimum.
--   "none"     neither is usable: nil
-- The fourth value is true when the event's distance was out of the band.
function M.rideDistance(distance, basePrice)
	local d = positive(distance)
	local b = positive(basePrice)
	local rejected = false
	if d and b then
		local ratio = b / d / M.RATE
		if ratio > M.RATIO_MAX or ratio < 1 / M.RATIO_MAX then d, rejected = nil, true end
	end
	if d then return d, "distance", rejected end
	if b then return b / M.RATE, "base", rejected end
	return nil, "none", rejected
end

-- Distances under this (metres) count as this in the multiplier: it keeps
-- D / d finite (a denormal d gave inf) and the logged multipliers
-- readable; a ride that short is a stop next to the boarding one.
M.MIN_DISTANCE = 1

-- The multiplier for one ride: max(1, D / distance) x index, so that
-- basePrice x m = max(vanilla's price for D, vanilla's price) x index
-- (basePrice is proportional to the distance). It is 1 x index at D
-- exactly, so the price does not jump there. Without a distance, or with a
-- D that is not a positive number, the index alone (the value of money
-- scales every ride, D-20261115-41). Returns m, the source of the
-- distance, the distance, and whether the event's distance was rejected.
function M.multiplier(distance, basePrice, D, index)
	local d, src, rejected = M.rideDistance(distance, basePrice)
	D = positive(D)
	if not d or not D then return index, src, d, rejected end
	return math.max(1, D / math.max(d, M.MIN_DISTANCE)) * index, src, d, rejected
end

return M
