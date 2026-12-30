-- The numbers of the big events (kinds.lua), all of them provisional: they
-- are to be changed after playing. Nothing else in the feature holds one of
-- its own. A save keeps the months it has already fixed (when the offer
-- comes, when the hall opens and closes), not these.
local M = {}

M.expo = {
	-- the offer comes once, in a month from January of the first year to
	-- December of the last
	offerFrom = 1960,
	offerTo = 1966,
	-- to one of the towns of these ranks by residents, and not at all on a
	-- map with fewer towns than minTowns
	rankFrom = 3,
	rankTo = 7,
	minTowns = 3,
	-- calendar months: left without an answer it is turned down; from the
	-- offer to the opening; open
	answerMonths = 12,
	prepareMonths = 60,
	openMonths = 12,

	-- What the hall is built of, before the difficulty's factor
	-- (landmarkResources). A material a rule: a day without the one does
	-- not hold up the other. batch x cycles is what the site can use up a
	-- year: far above any need, so that only the player's transport decides
	-- how long it takes.
	materials = {
		{ cargo = "::/cargos/steel/steel.cargo", amount = 400 },
		{ cargo = "::/cargos/planks/planks.cargo", amount = 400 },
	},
	stock = 200,
	batch = 4,
	cycles = 1000,

	-- places for visitors and the pull on them: while open, and at any
	-- other time (0 has not been tried in the game, 1 has)
	openCapacity = 10000,
	openWeight = 10,
	shutCapacity = 1,
	shutWeight = 1,
	-- the same once it is over
	afterCapacity = 1,
	afterWeight = 1,

	-- raw town experience a visitor
	experience = 10,
	-- what is left of the town's reputation when it is called off
	reputationLeft = 0.5,
	-- metres from the hall's entrance within which a passenger stop is told
	-- as being there: one at about 40 m was used, one at about 130 m was not
	-- (measured 2026-12-28, build 40464)
	stopRadius = 60,
}

-- The international games: what differs from the fair, their years and that
-- the stadium stays in use. Open as long as the fair, at the same experience
-- a visitor
M.games = setmetatable({
	offerFrom = 1980,
	offerTo = 1991,
	afterCapacity = 500,
}, { __index = M.expo })

return M
