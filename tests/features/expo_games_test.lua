-- The international games, the second of the big events (feature expo): what
-- differs from the world's fair, and that the two keep apart. The rest is
-- the same code (expo_test.lua, expo_papers_test.lua, expo_place_test.lua).
local T = ...

local ROOT = "hummer_age_of_mobility::/features/expo/"
local kinds = require(ROOT .. "kinds.lua")
local logic = require(ROOT .. "logic.lua")
local papers = require(ROOT .. "papers.lua")
local placing = require(ROOT .. "placing.lua")
local site = require(ROOT .. "site/site.lua")
local H = assert(loadfile(T.root .. "/tests/features/expo_world.lua"))(T)
local at, WALK, LINES = H.at, H.WALK, H.LINES
local EXPO, GAMES = kinds.byId.expo, kinds.byId.games

-- asked in January 1980 for the town 3
local function offered(workers)
	local w = H.world(1980, 1, nil, true)
	local S = H.session(w, { 1, 1 }, workers)
	T.eq(w.rec("games").phase, "offer"); T.eq(w.rec("games").town, 3); T.eq(w.rec("expo").phase, "none")
	return w, S
end
local function prepared(workers)
	local w, S = offered(workers)
	T.eq(S.event("expo.choose", { kind = "games", how = "accept" }), true)
	return w, S
end
local function opened(workers)
	local w, S = prepared(workers)
	local hall = w.build(3, 4, nil, nil, GAMES.con)
	S.to(1985, 1)
	T.eq(w.rec("games").phase, "open")
	return w, S, hall
end
local function letsIn(w, hall, k)
	local c = w.components[hall].CONSTRUCTION
	return site.places(k or GAMES, c.params, c.persistentMetadata.constructionConfig.level).capacity
end

T.test("the numbers agreed on", function()
	local t = GAMES.tuning
	T.eq(t.offerFrom, 1980); T.eq(t.offerTo, 1991); T.eq(t.prepareMonths, 60); T.eq(t.answerMonths, 12); T.eq(t.openMonths, 12)
	T.eq(t.rankFrom, 3); T.eq(t.rankTo, 7); T.eq(t.experience, 10); T.eq(t.openCapacity, 10000); T.eq(t.openWeight, 10)
	T.eq(t.shutCapacity, 1); T.eq(t.afterCapacity, 500); T.eq(t.afterWeight, 1); T.eq(t.reputationLeft, 0.5)
	T.eq(t.materials[1].amount, 400); T.eq(t.materials[2].amount, 400)
	T.eq(EXPO.tuning.afterCapacity, 1); T.eq(EXPO.tuning.openMonths, 12); T.eq(EXPO.tuning.experience, 10)
end)

T.test("X1: the offer from January 1980 to December 1991, not in a game begun later", function()
	local function start(y, m, last)
		local n
		local rec = logic.start(GAMES, at(y, m), function(k) n = k return last and k or 1 end)
		return rec, n
	end
	for _, x in ipairs({ { 1900, 1, at(1980, 1), 144 }, { 1979, 12, at(1980, 1), 144 }, { 1985, 6, at(1985, 6), 79 }, { 1991, 12, at(1991, 12), 1 } }) do
		local rec, n = start(x[1], x[2])
		T.eq(rec.offerAt, x[3]); T.eq(n, x[4]); T.eq(start(x[1], x[2], true).offerAt, at(1991, 12))
	end
	T.eq(start(1992, 1).phase, "none")
	T.eq(logic.offer(GAMES, 3, "X", at(1980, 1)).opensAt, at(1985, 1)); T.eq(logic.offer(GAMES, 3, "X", at(1991, 12)).opensAt, at(1996, 12))
	-- in a game from before both, each has its own month
	local w = H.world(1959, 1, nil, true)
	H.session(w, { 5, 7 })
	T.eq(w.rec("expo").offerAt, at(1960, 5)); T.eq(w.rec("games").offerAt, at(1980, 7))
end)

T.test("G1: not to the town that accepted the fair, taken out after the ranks; none with three towns", function()
	local towns = {}
	for i = 1, 9 do towns[i] = { id = i, residents = 1000 - i, develops = true, recorded = true } end
	local function got(k, phase, n)
		local list = {}
		for i = 1, n or 9 do list[i] = towns[i] end
		return table.concat(logic.candidates(k, list, logic.taken(k, { expo = { phase = phase, town = 4 }, games = { phase = "closed", town = 5 } })), ",")
	end
	for _, phase in ipairs({ "prep", "open", "closed", "cancelled" }) do T.eq(got(GAMES, phase), "3,5,6,7", phase) end
	for _, phase in ipairs({ "offer", "declined", "none", "wait" }) do T.eq(got(GAMES, phase), "3,4,5,6,7", phase) end
	T.eq(got(EXPO, "none"), "3,4,5,6,7", "the fair goes by nobody")
	T.eq(logic.taken(GAMES, {}), nil)
	-- the whole way: the fair held in the only town there can be
	local w = H.world(1960, 1, { 30, 20, 10 }, true)
	local S = H.session(w)
	T.eq(w.rec("expo").town, 3)
	S.event("expo.choose", { how = "accept" })
	S.to(1965, 1)
	T.eq(w.rec("expo").phase, "cancelled")
	S.to(1991, 12)
	T.eq(w.rec("games").phase, "wait")
	S.to(1992, 1)
	T.eq(w.rec("games").phase, "none"); T.eq(w.rec("games").town, nil)
	-- the test event goes by it too, and by the town it is given
	T.eq(S.event("expo.offer", { kind = "games" }), nil)
	T.eq(S.event("expo.offer", { kind = "games", town = 3 }), true); T.eq(w.rec("games").town, 3); T.eq(w.rec("expo").phase, "cancelled")
end)

T.test("X2: turned down, or left for twelve months, it does not come again", function()
	local w, S = offered()
	T.eq(S.event("expo.choose", { kind = "games", how = "decline" }), true); T.eq(w.rec("games").phase, "declined")
	S.months(30)
	T.eq(w.rec("games").phase, "declined")
	w, S = offered()
	S.months(12)
	T.eq(w.rec("games").phase, "declined"); T.eq(w.rec("games").how, "silence"); T.eq(#w.commands, 0)
end)

T.test("X5: the materials are used up well within the five years at every difficulty", function()
	for _, factor in ipairs({ 0, 0.5, 1, 2, 4 }) do T.truthy(logic.buildYears(GAMES, factor, 0.5) < 5, factor) end
end)

T.test("X6, X7, X15, G2: ten thousand while it is open, each visitor 10 experience; after a year five hundred, who count for nothing", function()
	local w, S, hall = opened()
	T.eq(letsIn(w, hall), 10000)
	local xp = w.xp[3]
	S.arrive({ { hall + 1, WALK }, { hall + 1, LINES }, { hall + 1, LINES }, { 5, LINES } })
	T.eq(w.rec("games").visitors, 3)
	S.to(1985, 3)
	T.eq(w.rec("games").visitors, 3); T.eq(w.rec("games").xp, 30); T.eq(w.xp[3], xp + 30); T.eq(w.rec("games").phase, "open")
	-- three months in, and in its last month, it is open as at the start
	for i, m in ipairs({ 4, 12 }) do
		S.to(1985, m)
		S.update(30)
		T.eq(w.rec("games").phase, "open", m); T.eq(letsIn(w, hall), 10000, m)
		S.arrive({ { hall + 1, WALK } })
		T.eq(w.rec("games").visitors, 3 + i, m)
	end
	S.to(1986, 1)
	S.update(30)
	local r = w.rec("games")
	T.eq(r.phase, "closed"); T.eq(r.how, "time"); T.eq(r.closed, at(1986, 1)); T.eq(r.visitors, 5); T.eq(r.xp, 50); T.eq(w.xp[3], xp + 50); T.eq(r.done, true)
	T.eq(letsIn(w, hall), 500)
	local p = site.places(GAMES, w.components[hall].CONSTRUCTION.params, 4)
	T.eq(p.weight, 1); T.eq(table.concat(p.disallowed, ","), "DRIVE")
	local n = #w.commands
	S.arrive({ { hall + 1, WALK }, { hall + 1, LINES } })
	S.months(14)
	T.eq(w.rec("games").visitors, 5); T.eq(w.rec("games").xp, 50); T.eq(w.xp[3], xp + 50); T.eq(#w.commands, n, "nothing more is sent")
	T.eq(letsIn(w, hall), 500)
end)

T.test("the length and the experience are the kind's own numbers, not the fair's, which are the same today", function()
	local t = GAMES.tuning
	local months, xp = rawget(t, "openMonths"), rawget(t, "experience")
	t.openMonths, t.experience = 5, 7
	local ok, err = pcall(function()
		local w, S, hall = opened()
		local before = w.xp[3]
		T.eq(w.rec("games").closesAt, at(1985, 6))
		S.arrive({ { hall + 1, WALK }, { hall + 1, LINES } })
		S.to(1985, 5)
		T.eq(w.rec("games").phase, "open"); T.eq(w.rec("games").xp, 14); T.eq(w.xp[3], before + 14)
		S.to(1985, 6)
		S.update(30)
		local r = w.rec("games")
		T.eq(r.phase, "closed"); T.eq(r.how, "time"); T.eq(r.closed, at(1985, 6)); T.eq(r.xp, 14); T.eq(w.xp[3], before + 14)
	end)
	-- (nil where the fair's number is taken over)
	t.openMonths, t.experience = months, xp
	T.eq(t.openMonths, 12); T.eq(t.experience, 10)
	if not ok then error(err, 0) end
end)

T.test("X9: not ready: called off, half the reputation; a stadium finished after that lets in one", function()
	local w, S = prepared()
	local hall = w.build(3, 2, nil, nil, GAMES.con)
	S.to(1985, 1)
	T.eq(w.rec("games").phase, "cancelled"); T.near(w.score[3], 0.4, 1e-9); T.eq(w.sentOf("decreaseReputation")[1].p.reason, "Games")
	w.components[hall].CONSTRUCTION.persistentMetadata.constructionConfig.level = 4
	S.months(6)
	T.eq(letsIn(w, hall), 1); T.eq(#w.sentOf("build"), 0)
	-- the fair's hall in the town is no stadium
	w, S = prepared()
	w.build(3, 4)
	S.to(1985, 1)
	T.eq(w.rec("games").phase, "cancelled")
end)

T.test("X10: loaded at any point it goes on", function()
	local w, S = prepared()
	local function load() S = H.session(w) S.update(6) end
	load()
	local hall = w.build(3, 4, nil, nil, GAMES.con)
	S.to(1984, 12)
	load()
	T.eq(letsIn(w, hall), 1)
	S.to(1985, 1)
	S.arrive({ { hall + 1, WALK } })
	load()
	T.eq(w.rec("games").visitors, 1); T.eq(letsIn(w, hall), 10000)
	-- saved between the sending and the building at the close
	S.to(1985, 12)
	T.eq(w.rec("games").phase, "open")
	w.hold = true
	S.to(1986, 1)
	T.eq(letsIn(w, hall), 10000)
	w.hold = false
	load()
	S.update(60)
	T.eq(w.rec("games").phase, "closed"); T.eq(letsIn(w, hall), 500); T.eq(w.rec("games").done, true)
end)

T.test("X16: the stadium taken away while they are open: closed there and then", function()
	local w, S, hall = opened()
	S.arrive({ { hall + 1, WALK } })
	w.remove(hall)
	S.update(3)
	T.eq(w.rec("games").phase, "closed"); T.eq(w.rec("games").how, "removed"); T.eq(w.rec("games").xp, 10)
end)

T.test("G3: both at once, in one town: neither's visitors, places, papers or tests touch the other", function()
	local w = H.world(1990, 1, nil, true)
	local S = H.session(w, { 24 })
	for _, id in ipairs({ "expo", "games" }) do
		T.eq(S.event("expo.offer", { kind = id, town = 4 }), true)
		T.eq(S.event("expo.choose", { kind = id, how = "accept" }), true)
	end
	local fair, stadium = w.build(4, 4), w.build(4, 3, nil, nil, GAMES.con)
	T.eq(S.event("expo.finish_site", { kind = "games" }), true); T.eq(w.components[stadium].CONSTRUCTION.persistentMetadata.constructionConfig.level, 4)
	S.event("expo.opens_in", { months = 0 })
	S.update(30)
	T.eq(w.rec("expo").phase, "open"); T.eq(w.rec("games").phase, "prep"); T.eq(letsIn(w, fair, EXPO), 10000); T.eq(letsIn(w, stadium), 1)
	S.event("expo.opens_in", { kind = "games", months = 0 })
	S.update(80)
	T.eq(w.rec("games").con, stadium); T.eq(w.rec("expo").con, fair)
	S.arrive({ { fair + 1, WALK }, { stadium + 1, LINES }, { stadium + 1, LINES } })
	T.eq(w.rec("expo").visitors, 1); T.eq(w.rec("games").visitors, 2); T.eq(w.rec("expo").modes.LINES, nil); T.eq(w.rec("games").modes.LINES, 2)
	S.event("expo.allow_cars", { kind = "games", on = true })
	S.update(60)
	T.eq(w.components[stadium].CONSTRUCTION.params.expo_cars, 1); T.eq(w.components[fair].CONSTRUCTION.params.expo_cars, nil)
	local xp = w.xp[4]
	S.months(1)
	T.eq(w.xp[4], xp + 10 + 20); T.eq(w.rec("expo").xp, 10); T.eq(w.rec("games").xp, 20)
	S.event("expo.closes_in", { kind = "games", months = 0 })
	S.update(80)
	T.eq(w.rec("games").phase, "closed"); T.eq(w.rec("expo").phase, "open"); T.eq(letsIn(w, stadium), 500); T.eq(letsIn(w, fair, EXPO), 10000)
	S.arrive({ { fair + 1, WALK }, { stadium + 1, LINES } })
	T.eq(w.rec("expo").visitors, 2); T.eq(w.rec("games").visitors, 2)
	local s = w.state:get().f.expo
	T.eq(papers.due(s), "expo_open"); T.eq(papers.due(s, { expo_open = true }), "games_closed")
	T.eq(#papers.rows(s, function() return {} end, at(1990, 2), "en"), 2)
	S.months(12)
	S.update(60)
	T.eq(w.rec("expo").phase, "closed"); T.eq(letsIn(w, fair, EXPO), 1); T.eq(letsIn(w, stadium), 500)
end)

T.test("the tests' tools on: every worker soon counts for an opening moved by them; off, the save is read as seldom as ever", function()
	local w, S = prepared(4)
	local hall = w.build(3, 4, nil, nil, GAMES.con)
	S.months(2)
	S.event("expo.opens_in", { kind = "games", months = 0 })
	S.update(4 * 26)
	for _ = 1, 4 do S.arrive({ { hall + 1, WALK } }) end
	T.eq(w.rec("games").visitors, 4)
	for _, on in ipairs({ true, false }) do
		w, S = prepared(1)
		w.modParams = { dev_tests = on and 2 or 1 }
		S.months(1)
		local reads, get = 0, w.state.get
		w.state.get = function(...) reads = reads + 1 return get(...) end
		-- (short of the 100th, when the core itself reads it)
		S.update(90)
		T.truthy(on and reads >= 3 or not on and reads == 0, reads)
	end
end)

T.test("X12: nothing in a released build", function()
	T.released(function()
		local w = H.world(1980, 1, nil, true)
		w.modParams = { dev_tests = 1 }
		local S = H.session(w)
		S.months(3)
		T.eq(S.event("expo.choose", { kind = "games", how = "accept" }), nil); T.eq(w.rec("games"), nil); T.eq(#w.commands, 0)
	end)
end)

T.test("X3, X16: the item's reasons are its own, whatever the fair's state", function()
	local w = H.world(1990, 1, nil, true)
	placing._reset()
	local function why(phase) return placing.refusal(GAMES, phase and { phase = phase, town = 4 } or nil) end
	T.eq(why(nil), "tip_not_accepted"); T.eq(why("prep"), nil); T.eq(why("closed"), "tip_over"); T.eq(why("cancelled"), "tip_cancelled")
	w.build(4, 1)
	T.eq(why("prep"), nil, "the fair's hall is not one")
	w.build(4, 1, nil, nil, GAMES.con)
	T.eq(why("prep"), "tip_placed"); T.eq(why("open"), "tip_placed")
	-- the item for it
	local env = setmetatable({}, { __index = _G })
	assert(loadfile(T.root .. "/content/features/expo/games_tool.res.lua", "t", env))()
	local d = env.data()
	T.eq(d.type, "construction_tool"); T.eq(d.data.getDefinitionFn.params.kind, "games"); T.eq(d.data.isDisabledFn.params.kind, "games")
	T.truthy(GAMES.order ~= EXPO.order)
end)

------------------------------------------------------------------------
-- what it says
------------------------------------------------------------------------

T.test("X11, X14, X15: the texts agreed on, in both languages", function()
	local function rec(phase, more)
		local r = { phase = phase, town = 4, townName = "Aytown", offered = at(1980, 3), opensAt = at(1985, 3), closesAt = at(1986, 3), closed = at(1986, 3), visitors = 1234, paid = 1234, xp = 12340,
			modes = {}, how = "time", days = {}, levelFrom = 5, levelTo = 5 }
		for k, v in pairs(more or {}) do r[k] = v end
		return r
	end
	local HALL, DONE = { level = 2 }, { level = 4, complete = true }
	for lang, t in pairs({
		ja = { kind = "国際大会", head = "国際大会を、わが町へ！", sub = "Aytownが開催に名乗り",
			body = "Aytownが、1985年3月から1年間、スポーツの国際大会を開こうとしています。会場づくりと観客の輸送を、あなたの会社に任せたいそうです。",
			note = "開幕までにAytownの近くに会場を設置し、鋼鉄と板を運び込んで完成させます。路線でつないだ町から来る人が多いほど、Aytownが成長します。間に合わないと開催は中止になり、Aytownの評判が今の半分に下がります。",
			free = "開幕までにAytownの近くに会場を設置します。路線でつないだ町から来る人が多いほど、Aytownが成長します。間に合わないと、開催は中止になります。",
			open = "国際大会、開幕！|Aytownで、門が開く|これから1年間、路線でつながった町から、人々が会場を訪れます。|会場の入口の近くに、旅客用の停留所か駅を設置してください。|いざ、会場へ！",
			closed = "国際大会、閉幕|来場者は1,234人|Aytownは、経験値を12,340獲得しました。会場は、町の競技場として使われ続けます。|また会う日まで！",
			removed = "国際大会、閉幕|来場者はいませんでした|会場の撤去により、会期の途中で閉幕しました。|また会う日まで！",
			cancelled = "国際大会、開催中止|会場の完成が間に合わず|Aytownでの開催は取りやめになりました。Aytownの評判が、80%から40%に下がりました。|この悔しさは、忘れない！",
			rows = { "Aytownが、国際大会の開催への協力を求めています（1981年2月まで）。", "国際大会（Aytown）：1985年3月に開幕|会場：未設置。建設メニューから選んでください。",
				"国際大会（Aytown）：1985年3月に開幕|会場：建設中（45%）。鋼鉄と板を運び込んでください。", "国際大会（Aytown）：1985年3月に開幕|会場：完成",
				"国際大会（Aytown）：開催中、1986年3月に閉幕|来場者 1,234人、町の経験値 +12,340", "国際大会（Aytown）：来場者 1,234人、町の経験値 +12,340" } },
		en = { kind = "International Games", head = "Bring the Games to our town!", sub = "Aytown bids to be the host",
			body = "Aytown wants to host the International Games for one year from March 1985, and is asking your company to build the stadium and carry the spectators.",
			note = "Place the stadium near Aytown and deliver steel and planks to complete it before the opening. The more people come from the towns you connect, the more Aytown grows. If it is not ready in time, the event is cancelled and your reputation in Aytown is halved.",
			free = "Place the stadium near Aytown before the opening. The more people come from the towns you connect, the more Aytown grows. If it is not ready in time, the event is cancelled.",
			open = "Let the Games begin!|The gates open in Aytown|For the next year, people will come to the stadium from the towns you have connected.|Place a passenger stop or station near the entrance of the stadium.|Off to the Games!",
			closed = "The Games close|1,234 visitors|Aytown gained 12,340 experience. The stadium stays in use by the town.|Until we meet again!",
			removed = "The Games close|Nobody came|The stadium was removed, so the Games closed early.|Until we meet again!",
			cancelled = "The Games are cancelled|The stadium was not ready in time|Aytown will no longer host the event. Your reputation in Aytown fell from 80% to 40%.|We won't forget this one!",
			rows = { "Aytown is asking for your help to host the International Games (answer by February 1981).", "International Games (Aytown): opens March 1985|Stadium: not placed. Select it in the build menu.",
				"International Games (Aytown): opens March 1985|Stadium: under construction (45%). Deliver steel and planks.", "International Games (Aytown): opens March 1985|Stadium: complete",
				"International Games (Aytown): open, close March 1986|1,234 visitors, town experience +12,340", "International Games (Aytown): 1,234 visitors, town experience +12,340" } },
	}) do
		local p = papers.offer(GAMES, rec("offer"), { lang = lang, falls = true, tab = true })
		T.eq(p.sub, t.kind); T.eq(p.head, t.head); T.eq(p.subhead, t.sub); T.eq(p.body, t.body); T.eq(p.keep.note, t.note)
		T.eq(papers.offer(GAMES, rec("offer"), { lang = lang, free = true }).keep.note, t.free)
		local function paper(r, live)
			local x = papers.popup({ lang = lang, title = "", event = "games_" .. r.phase, slice = { kinds = { games = r } }, live = function() return live or {} end, dateText = function() return "" end })
			T.eq(x.heading, t.kind)
			return table.concat({ x.paper.headline, x.paper.subhead, table.concat(x.sections[1].lines, "|"), x.button }, "|")
		end
		T.eq(paper(rec("open"), { hall = DONE, stop = false }), t.open)
		T.eq(paper(rec("closed")), t.closed); T.eq(paper(rec("closed", { how = "removed", visitors = 0, xp = 0 })), t.removed)
		T.eq(paper(rec("cancelled", { fell = { from = 0.8, to = 0.4 } })), t.cancelled)
		for i, x in ipairs({ { "offer" }, { "prep", { hall = false } }, { "prep", { hall = HALL, progress = { share = 0.45 } } }, { "prep", { hall = DONE } }, { "open", { hall = DONE } }, { "closed" } }) do
			local r = papers.row(GAMES, rec(x[1]), x[2] or {}, at(1987, 2), lang)
			T.eq(table.concat({ r.text, r.lines and r.lines[1] }, "|"), t.rows[i])
			T.eq(r.choose, i == 1 and "games" or nil)
		end
		T.eq(papers.row(GAMES, rec("closed"), {}, at(1987, 3), lang), nil)
	end
	-- the item's name, and why it cannot be used
	local words = require(ROOT .. "words.lua")
	local function both(t) return t.ja .. "|" .. t.en end
	T.eq(both(words.strings.games_place_name), "国際大会の競技場|International Games stadium")
	T.eq(both(words.strings.games_place_desc), "国際大会の競技場です。鋼鉄と板を運び込むと完成します。|The stadium of the International Games. Deliver steel and planks to complete it.")
	T.eq(both(words.runtime.games_tip_not_accepted), "引き受けた国際大会がありません|You have not accepted the International Games")
	T.eq(both(words.runtime.games_tip_over), "国際大会は終わりました|The International Games are over")
	T.eq(both(words.runtime.games_tip_cancelled), "国際大会は中止になりました|The International Games were cancelled")
end)
