-- What the player is told of a big event (expo/papers.lua): the texts agreed
-- on, letter for letter; when the offer's window and the papers come; the
-- rows of the AoM window's era tab. The windows themselves:
-- aom_window_test.lua, "expo".
local T = ...

local ROOT = "hummer_age_of_mobility::/features/expo/"
local kinds = require(ROOT .. "kinds.lua")
local logic = require(ROOT .. "logic.lua")
local months = require(ROOT .. "months.lua")
local papers = require(ROOT .. "papers.lua")
local words = require(ROOT .. "words.lua")
local l10n = require "hummer_age_of_mobility::/core/l10n.lua"
local H = assert(loadfile(T.root .. "/tests/features/expo_world.lua"))(T)
local at, world, session, prepared, opened = H.at, H.world, H.session, H.prepared, H.opened
local EXPO = kinds.byId.expo

local function rec(phase, more)
	local r = { phase = phase, town = 4, townName = "Aytown", offered = at(1960, 3), opensAt = at(1965, 3), closesAt = at(1966, 3), n = 1,
		visitors = 12345, paid = 12345, xp = 123450, modes = {}, closed = at(1966, 3), how = "time", levelFrom = 5, levelTo = 5,
		days = { open = { y = 1965, m = 3, d = 1 }, closed = { y = 1966, m = 3, d = 1 }, cancelled = { y = 1965, m = 3, d = 1 } } }
	for k, v in pairs(more or {}) do r[k] = v end
	return r
end
local NAMES = { [5] = "Town", [6] = "Town", [7] = "City" }
local function live(o) return function() local l = { levelName = function(n) return NAMES[n] end } for k, v in pairs(o or {}) do l[k] = v end return l end end
local function popup(r, lang, o)
	o = o or {}
	local k = o.kind or EXPO
	return papers.popup({ lang = lang, title = "T", event = o.event or papers.key(k, r, r.phase), slice = { kinds = { [k.id] = r } }, live = live(o.live),
		dateText = function(d) return d.y .. "/" .. d.m .. "/" .. d.d end, pending = o.pending, test = o.test })
end
local function row(r, lang, o)
	return papers.row((o or {}).kind or EXPO, r, live(o)(), (o or {}).month or at(1966, 3), lang)
end
local HALL = { con = 1, level = 2, complete = false }
local DONE = { con = 1, level = 4, complete = true }

------------------------------------------------------------------------
-- the texts
------------------------------------------------------------------------

T.test("X14: the offer's window: the texts agreed on, in both languages, with their other sentences", function()
	for lang, t in pairs({
		ja = { sub = "万国博覧会", head = "万博を、わが町へ！", subhead = "Aytownが開催に名乗り",
			body = "Aytownが、1965年3月から1年間の万国博覧会を開こうとしています。会場づくりと来場者の輸送を、あなたの会社に任せたいそうです。",
			keep = "引き受ける",
			note = "開幕までにAytownの近くに会場を設置し、鋼鉄と板を運び込んで完成させます。路線でつないだ町から来る人が多いほど、Aytownが成長します。間に合わないと開催は中止になり、Aytownの評判が今の半分に下がります。",
			free = "開幕までにAytownの近くに会場を設置します。路線でつないだ町から来る人が多いほど、Aytownが成長します。間に合わないと、開催は中止になります。",
			force = "断る", forceNote = "断っても、評判は下がりません。",
			later = "閉じても、1961年2月までは、AoMウィンドウの「時代と文化圏」タブから選べます。" },
		en = { sub = "World's fair", head = "Bring the fair to our town!", subhead = "Aytown bids to be the host",
			body = "Aytown wants to host a world's fair for one year from March 1965, and is asking your company to build the site and carry the visitors.",
			keep = "Accept",
			note = "Place the site near Aytown and deliver steel and planks to complete it before the opening. The more people come from the towns you connect, the more Aytown grows. If it is not ready in time, the event is cancelled and your reputation in Aytown is halved.",
			free = "Place the site near Aytown before the opening. The more people come from the towns you connect, the more Aytown grows. If it is not ready in time, the event is cancelled.",
			force = "Decline", forceNote = "Declining does not affect your reputation.",
			later = "You can close this window and choose later, until February 1961, from the \"Era & region\" tab of the AoM window." },
	}) do
		local p = papers.offer(EXPO, rec("offer"), { lang = lang, title = "T", date = "D", free = false, falls = true, tab = true })
		T.eq(p.title, "T"); T.eq(p.date, "D"); T.eq(p.sub, t.sub); T.eq(p.head, t.head); T.eq(p.subhead, t.subhead); T.eq(p.body, t.body)
		T.eq(p.keep.text, t.keep); T.eq(p.keep.note, t.note); T.eq(p.force.text, t.force); T.eq(p.force.note, t.forceNote); T.eq(p.later, t.later)
		p = papers.offer(EXPO, rec("offer"), { lang = lang, free = true, falls = false, tab = false })
		T.eq(p.keep.note, t.free); T.eq(p.later, nil)
	end
end)

-- what the GUI script answers the window's READ with
local function offered(w, sample)
	require("hummer_age_of_mobility::/core/perf.lua").shared().expoWindows = nil
	return T.worker({ "dev_tests", "expo" }, w).guiHandleEvent(nil, w.state, T.mock.engineState(), "", papers.UI_ID, papers.READ, { kind = "expo", sample = sample })
end

T.test("the offer's materials: what this game's difficulty asks for, with the game's names and icons; the choice's words stay", function()
	local steel, planks = "::/cargos/steel/steel.cargo", "::/cargos/planks/planks.cargo"
	local function flat(p)
		if not p.materials then return nil end
		local out = { p.materials.title }
		for _, m in ipairs(p.materials.list) do
			out[#out + 1] = table.concat({ m.cargo, tostring(m.name), tostring(m.icon), type(m.amount) .. m.amount, m.text }, ",")
		end
		return table.concat(out, "|")
	end
	local function line(cargo, name, icon, n, words) return table.concat({ cargo, name, icon, "number" .. n, words }, ",") end
	local TITLE = "建設に必要な資材|"
	local w = world(1960, 3)
	session(w)
	T.inLanguage("ja", function()
		T.eq(w.rec().phase, "offer")
		for factor, n in pairs({ [1] = "400", [0.5] = "200", [3] = "1200" }) do
			w.factor = factor
			local words = n == "1200" and "1,200" or n
			T.eq(flat(offered(w)), TITLE .. line(steel, "鋼鉄", "steel.tga", n, "鋼鉄 " .. words) .. "|" .. line(planks, "板", "planks.tga", n, "板 " .. words), factor)
		end
		-- none needed: not even the title
		w.factor = 0
		T.eq(offered(w).materials, nil); T.eq(offered(w).keep.note:find("鋼鉄", 1, true), nil)
		-- a test view shows them in such a game too, unless told not to
		T.eq(flat(offered(w, {})), TITLE .. line(steel, "鋼鉄", "steel.tga", 400, "鋼鉄 400") .. "|" .. line(planks, "板", "planks.tga", 400, "板 400"))
		w.factor = 0.5
		T.eq(#offered(w, {}).materials.list, 2); T.eq(offered(w, {}).materials.list[1].amount, 200)
		T.eq(offered(w, { free = true }).materials, nil)
		-- one of them alone comes to nothing
		local list = EXPO.tuning.materials
		local was = list[1].amount
		list[1].amount = 1
		local ok, err = pcall(function()
			T.eq(flat(offered(w)), TITLE .. line(planks, "板", "planks.tga", 200, "板 200"))
			T.truthy(offered(w).keep.note:find("鋼鉄と板", 1, true))
		end)
		list[1].amount = was
		T.truthy(ok, err)
		-- what cannot be read is left out, down to the title
		w.factor = 1
		local rep, base = api.res.cargoTypeRep, api.res.getBaseConfig
		local function with(get, find) api.res.cargoTypeRep = { find = find or rep.find, get = get } return flat(offered(w)) end
		T.eq(with(function(id) local t = rep.get(id) return { name = t.name } end), TITLE .. line(steel, "鋼鉄", "nil", 400, "鋼鉄 400") .. "|" .. line(planks, "板", "nil", 400, "板 400"))
		T.eq(with(function(id) return { name = "", icon = rep.get(id).icon } end), TITLE .. line(steel, "nil", "steel.tga", 400, "400") .. "|" .. line(planks, "nil", "planks.tga", 400, "400"))
		T.eq(with(function(id) if id == 11 then error("no steel") end return rep.get(id) end), TITLE .. line(planks, "板", "planks.tga", 400, "板 400"))
		T.eq(with(rep.get, function(name) return name:find("steel") and 11 or -1 end), TITLE .. line(steel, "鋼鉄", "steel.tga", 400, "鋼鉄 400"))
		T.eq(with(function() return {} end), nil); T.eq(with(function() error("none") end), nil)
		api.res.cargoTypeRep = nil
		T.eq(offered(w).materials, nil)
		api.res.cargoTypeRep = rep
		api.res.getBaseConfig = function() error("no settings") end
		T.eq(offered(w).materials, nil); T.truthy(offered(w).keep.note:find("鋼鉄と板", 1, true))
		api.res.getBaseConfig = base
	end)
	T.inLanguage("en", function() T.eq(offered(w).materials.title, "Materials needed for construction") end)
end)

T.test("X14: the opening's paper, without a stop too", function()
	for lang, t in pairs({
		ja = { "万国博覧会", "万博、開幕！", "Aytownで、門が開く", "これから1年間、路線でつながった町から、人々が会場を訪れます。", "いざ、会場へ！",
			"会場の入口の近くに、旅客用の停留所か駅を設置してください。" },
		en = { "World's fair", "The fair opens!", "The gates open in Aytown", "For the next year, people will come to the site from the towns you have connected.", "Off to the fair!",
			"Place a passenger stop or station near the entrance of the site." },
	}) do
		local p = popup(rec("open"), lang, { live = { hall = DONE, stop = true } })
		T.eq(p.event, "expo_open"); T.eq(p.title, "T"); T.eq(p.heading, t[1]); T.eq(p.paper.headline, t[2]); T.eq(p.paper.subhead, t[3]); T.eq(p.paper.date, "1965/3/1")
		T.eq(#p.sections, 1); T.eq(table.concat(p.sections[1].lines, "|"), t[4]); T.eq(p.button, t[5])
		T.eq(table.concat(popup(rec("open"), lang, { live = { hall = DONE, stop = false } }).sections[1].lines, "|"), t[4] .. "|" .. t[6])
		T.eq(#popup(rec("open"), lang, { live = { hall = DONE } }).sections[1].lines, 1, "not known: nothing said")
	end
end)

T.test("X14, X15: the closing's paper: the figures; the level only with another name; nobody; taken away", function()
	for lang, t in pairs({
		ja = { "万博、閉幕", "来場者は12,345人", "Aytownは、経験値を123,450獲得しました。", "会期中に、町は「Town」から「City」に成長しました。",
			"会場は、記念の施設として残ります。", "会場の撤去により、会期の途中で閉幕しました。", "来場者はいませんでした", "また会う日まで！", "" },
		en = { "The fair closes", "12,345 visitors", "Aytown gained 123,450 experience.", "During the event, the town grew from \"Town\" to \"City\".",
			"The site stays as a reminder of the fair.", "The site was removed, so the fair closed early.", "Nobody came", "Until we meet again!", " " },
	}) do
		local function body(r) local p = popup(r, lang) T.eq(#p.sections[1].lines, 1) return p.sections[1].lines[1], p.paper.subhead end
		local p = popup(rec("closed"), lang)
		T.eq(p.paper.headline, t[1]); T.eq(p.paper.subhead, t[2]); T.eq(p.button, t[8]); T.eq(p.paper.date, "1966/3/1")
		T.eq((body(rec("closed"))), t[3] .. t[9] .. t[5])
		T.eq((body(rec("closed", { levelTo = 6 }))), t[3] .. t[9] .. t[5], "a level of the same name")
		T.eq((body(rec("closed", { levelTo = 7 }))), t[3] .. t[9] .. t[4] .. t[9] .. t[5])
		T.eq((body(rec("closed", { how = "removed" }))), t[3] .. t[9] .. t[6])
		local lines, sub = body(rec("closed", { visitors = 0, xp = 0 }))
		T.eq(sub, t[7]); T.eq(lines, t[5])
	end
end)

T.test("X9, X14: the calling off's paper: the reputation only when it fell", function()
	for lang, t in pairs({
		ja = { "万博、開催中止", "会場の完成が間に合わず", "Aytownでの開催は取りやめになりました。", "Aytownの評判が、80%から40%に下がりました。", "この悔しさは、忘れない！" },
		en = { "The fair is cancelled", "The site was not ready in time", "Aytown will no longer host the event.", " Your reputation in Aytown fell from 80% to 40%.", "We won't forget this one!" },
	}) do
		local p = popup(rec("cancelled", { fell = { from = 0.8, to = 0.4 } }), lang)
		T.eq(p.paper.headline, t[1]); T.eq(p.paper.subhead, t[2]); T.eq(p.sections[1].lines[1], t[3] .. t[4]); T.eq(p.button, t[5])
		T.eq(popup(rec("cancelled"), lang).sections[1].lines[1], t[3])
	end
end)

T.test("X11: the rows of the era tab: by the phase and the hall; gone twelve months after the closing", function()
	local function flat(r) return r and table.concat({ r.text, table.concat(r.lines or {}, "/"), r.warn or "-", r.button or "-", r.choose or "-" }, "|") end
	for lang, t in pairs({
		ja = { offer = "Aytownが、万国博覧会の開催への協力を求めています（1961年2月まで）。||-|選ぶ|expo",
			none = "万国博覧会（Aytown）：1965年3月に開幕|会場：未設置。建設メニューから選んでください。|-|-|-",
			building = "万国博覧会（Aytown）：1965年3月に開幕|会場：建設中（45%）。鋼鉄と板を運び込んでください。|-|-|-",
			complete = "万国博覧会（Aytown）：1965年3月に開幕|会場：完成|会場の入口の近くに、旅客用の停留所か駅を設置してください。|-|-",
			unread = "万国博覧会（Aytown）：1965年3月に開幕||-|-|-",
			open = "万国博覧会（Aytown）：開催中、1966年3月に閉幕|来場者 12,345人、町の経験値 +123,450|-|-|-",
			closed = "万国博覧会（Aytown）：来場者 12,345人、町の経験値 +123,450||-|-|-" },
		en = { offer = "Aytown is asking for your help to host a world's fair (answer by February 1961).||-|Choose|expo",
			none = "World's fair (Aytown): opens March 1965|Site: not placed. Select it in the build menu.|-|-|-",
			building = "World's fair (Aytown): opens March 1965|Site: under construction (45%). Deliver steel and planks.|-|-|-",
			complete = "World's fair (Aytown): opens March 1965|Site: complete|Place a passenger stop or station near the entrance of the site.|-|-",
			unread = "World's fair (Aytown): opens March 1965||-|-|-",
			open = "World's fair (Aytown): open, closes March 1966|12,345 visitors, town experience +123,450|-|-|-",
			closed = "World's fair (Aytown): 12,345 visitors, town experience +123,450||-|-|-" },
	}) do
		T.eq(flat(row(rec("offer"), lang)), t.offer)
		T.eq(flat(row(rec("prep"), lang, { hall = false })), t.none)
		T.eq(flat(row(rec("prep"), lang, { hall = HALL, progress = { share = 0.459 }, stop = true })), t.building)
		T.eq(flat(row(rec("prep"), lang, { hall = HALL, stop = true })), t.unread, "its progress not read: no line of it")
		T.eq(flat(row(rec("prep"), lang, { hall = DONE, stop = false })), t.complete)
		T.eq(flat(row(rec("prep"), lang, {})), t.unread)
		T.eq(flat(row(rec("open"), lang, { hall = DONE, stop = true })), t.open)
		T.eq(flat(row(rec("closed", { levelTo = 7 }), lang)), t.closed, "no word of the level")
		T.eq(flat(row(rec("closed"), lang, { month = at(1967, 2) })), t.closed)
		T.eq(row(rec("closed"), lang, { month = at(1967, 3) }), nil)
	end
	for _, phase in ipairs({ "wait", "declined", "cancelled", "none" }) do T.eq(row(rec(phase, { offerAt = 1 }), "en"), nil, phase) end
	T.eq(row(nil, "en"), nil); T.eq(#papers.rows(nil, live(), 1, "en"), 0); T.eq(#papers.rows({ kinds = 5 }, live(), 1, "en"), 0)
	-- the stations of the map are gone through only where a row needs them
	local asked = 0
	papers.rows({ kinds = { expo = rec("closed") } }, function() asked = asked + 1 return {} end, at(1966, 3), "en")
	T.eq(asked, 0)
end)

T.test("every text in every language: filled, none left in English, the month whole", function()
	local function said(lang)
		local out = {}
		for _, k in ipairs(kinds.LIST) do
			local n = #out
			local function add(...) for _, s in ipairs({ ... }) do out[#out + 1] = s end end
			for _, x in ipairs({ true, false }) do
				local p = papers.offer(k, rec("offer"), { lang = lang, free = x, falls = x, tab = true })
				add(p.sub, p.head, p.subhead, p.body, p.keep.text, p.keep.note, p.force.text, p.force.note, p.later)
			end
			for _, r in ipairs({ rec("open"), rec("closed", { levelTo = 7 }), rec("closed", { how = "removed", visitors = 0 }), rec("cancelled", { fell = { from = 0.8, to = 0.4 } }) }) do
				local p = popup(r, lang, { kind = k, live = { hall = DONE, stop = false } })
				add(p.heading, p.paper.headline, p.paper.subhead, p.button)
				for _, l in ipairs(p.sections[1].lines) do add(l) end
			end
			for _, x in ipairs({ { "offer" }, { "prep", { hall = false } }, { "prep", { hall = HALL, progress = { share = 0.4 } } }, { "prep", { hall = DONE, stop = false } }, { "open", { hall = DONE } }, { "closed" } }) do
				local o = x[2] or {}
				o.kind = k
				local r = row(rec(x[1]), lang, o)
				add(r.text, r.button or r.text, r.warn or r.text, (r.lines or {})[1] or r.text)
			end
			T.truthy(#out - n > 50)
		end
		return out
	end
	local en = said("en")
	for _, lang in ipairs(l10n.LANGS) do
		for i, s in ipairs(said(lang)) do
			T.truthy(s ~= "" and not s:find("{%d}"), lang .. ": " .. s)
			if lang ~= "en" then T.truthy(s ~= en[i], lang .. " is the English: " .. s) end
		end
		local seen = {}
		for m = 1, 12 do
			local s = months.text({ y = 1965, m = m }, lang)
			T.truthy(s:find("1965", 1, true) and not seen[s], lang .. " " .. s)
			seen[s] = true
		end
	end
	T.eq(months.text({ y = 1965, m = 3 }, "xx"), "March 1965"); T.eq(months.text(nil, "en"), "")
end)

T.test("the texts: none that is never used, and every kind has each", function()
	local used = {}
	local f = assert(io.popen("cat '" .. T.root .. "'/content/features/expo/*.lua '" .. T.root .. "'/content/features/expo/site/*.lua '" .. T.root .. "'/content/features/expo.lua"))
	local code = f:read("*a"):gsub("%f[%w_]M%.runtime = .-\n}\n", "", 1):gsub("%f[%w_]M%.strings = .-\n}\n", "", 1)
	f:close()
	for _, list in ipairs({ words.strings, words.runtime }) do
		for key, t in pairs(list) do
			T.truthy(#t.ja > 0 and #t.en > 0, key)
			local name = key:gsub("^%l+_", "", 1)
			-- (the papers' are put together: <paper>_head, _sub, _button)
			local tail = name:match("^open_(%l+)$") or name:match("^closed_(%l+)$") or name:match("^cancelled_(%l+)$")
			T.truthy(code:find('"' .. name .. '"', 1, true) or tail and code:find('"_' .. tail .. '"', 1, true) or code:find(key, 1, true), "not used: " .. key)
			local id = key:match("^(%l+)_")
			if id ~= "any" then
				T.truthy(kinds.byId[id], key)
				for _, k in ipairs(kinds.LIST) do T.truthy(list[words.key(k.id, name)], k.id .. " has no " .. name) end
			end
			used[key] = true
		end
	end
	T.truthy(next(used))
end)

------------------------------------------------------------------------
-- when the papers come
------------------------------------------------------------------------

T.test("X10: each paper once, of where the event is now; one overtaken is not told any more", function()
	local function due(r, a, b) return papers.due({ kinds = { expo = r } }, a, b) end
	for _, p in ipairs({ "open", "closed", "cancelled" }) do
		T.eq(due(rec(p)), "expo_" .. p); T.eq(due(rec(p), { ["expo_" .. p] = true }), nil); T.eq(due(rec(p), nil, { ["expo_" .. p] = true }), nil)
	end
	for _, p in ipairs({ "wait", "offer", "prep", "declined", "none" }) do T.eq(due(rec(p, { offerAt = 1 })), nil, p) end
	T.eq(papers.due(nil), nil); T.eq(papers.due({ kinds = { expo = { phase = 5 } } }), nil)
	-- another offer in the same game, by a test: papers of its own
	T.eq(due(rec("open", { n = 2 }), { expo_open = true }), "expo_open:2")
	T.eq(papers.valid("expo_open:2"), true); T.eq(papers.valid("expo_open"), true)
	for _, key in ipairs({ "expo_offer", "opera_open", "expo", "", "extra_express", "strawberries" }) do T.eq(papers.valid(key), false, key) end
	T.eq(papers.valid(nil), false); T.eq(papers.valid(5), false)
	T.eq(popup(rec("open", { n = 2 }), "en", { event = "expo_open" }), nil, "the other offer's")
	T.eq(popup(rec("closed"), "en", { event = "expo_open" }), nil)
	T.eq(popup(rec("open"), "en", { event = "strawberries" }), nil)
	T.eq(popup(rec("open"), "en", { pending = "expo_open" }).pending, "expo_open"); T.eq(popup(rec("open"), "en", { pending = "expo_closed" }).pending, nil)
	local s = { kinds = { expo = rec("closed", { days = { open = {}, closed = {} } }) } }
	T.eq(papers.come(s, "expo_open"), true); T.eq(papers.come(s, "expo_closed"), true); T.eq(papers.come(s, "expo_cancelled"), false); T.eq(papers.come(s, "expo_open:2"), false)
	T.eq(papers.come(nil, "expo_open"), false); T.eq(papers.come(s, "x"), false)
end)

T.test("a test view of a paper: without an event in the save, with what it is asked for", function()
	local function test(event, v) return papers.popup({ lang = "en", title = "T", event = event, live = live(), dateText = function(d) return d.y .. "/" .. d.m end, test = v }) end
	T.eq(test("expo_open", {}).paper.subhead, "The gates open in Aytown"); T.eq(#test("expo_open", {}).sections[1].lines, 1); T.eq(#test("expo_open", { noStop = true }).sections[1].lines, 2)
	T.eq(test("expo_open", { town = "Beeford" }).paper.subhead, "The gates open in Beeford")
	T.truthy(test("expo_closed", {}).sections[1].lines[1]:find("from \"Town\" to \"City\"", 1, true))
	T.eq(test("expo_closed", { visitors = 0 }).paper.subhead, "Nobody came")
	T.truthy(test("expo_closed", { removed = true, to = 5 }).sections[1].lines[1]:find("closed early", 1, true))
	T.truthy(test("expo_cancelled", {}).sections[1].lines[1]:find("80%% to 40%%")); T.eq(test("expo_cancelled", { fell = false }).sections[1].lines[1]:find("%%"), nil)
	T.eq(test("expo_closed", { visitors = "x", from = {}, to = "7" }).paper.subhead, "12,345 visitors")
end)

------------------------------------------------------------------------
-- the saved state behind them
------------------------------------------------------------------------

T.test("the days and the offer's number are kept with the event", function()
	local w, S = opened()
	T.eq(w.rec().n, 1); T.eq(w.rec().days.open.y, 1965); T.eq(w.rec().days.open.m, 3); T.eq(w.rec().days.closed, nil)
	S.to(1966, 3)
	T.eq(w.rec().days.closed.y, 1966); T.eq(w.rec().days.open.y, 1965)
	T.eq(S.event("expo.offer", { town = 3 }), true)
	T.eq(w.rec().n, 2); T.eq(w.rec().days, nil)
	w, S = prepared()
	S.to(1965, 3)
	T.eq(w.rec().phase, "cancelled"); T.eq(w.rec().days.cancelled.m, 3)
end)

T.test("X2: closed by the player it is seen, but not without the AoM window; the town is looked at when the window asks", function()
	for _, there in ipairs({ true, false }) do
		local w = world(1960, 3)
		w.modParams.aom_window = there and 2 or 1
		local S = session(w, nil, 2, there and { "dev_tests", "expo", "aom_window" } or nil)
		T.eq(w.rec().phase, "offer"); T.eq(w.rec().falls, true)
		T.eq(S.event("expo.seen", { kind = "expo" }), there or nil)
		T.eq(w.rec().seen, there or nil)
		T.eq(S.event("expo.seen", { kind = "expo" }), nil, "once")
		T.eq(S.event("expo.look", { kind = "expo" }), nil, "nothing new, nothing written")
		w.sensitivity = 0
		T.eq(S.event("expo.look", { kind = "expo" }), true); T.eq(w.rec().falls, false)
		S.event("expo.choose", { kind = "expo", how = "accept" })
		T.eq(S.event("expo.look", { kind = "expo" }), nil); T.eq(S.event("expo.seen", { kind = "expo" }), nil)
	end
end)
