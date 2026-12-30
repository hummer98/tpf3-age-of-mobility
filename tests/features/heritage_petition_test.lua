-- heritage_train, the player's choice once the train was given up: what the
-- petition says, keeping the train (paid once), going through with the sale
-- (the town's reputation once), and what the GUI script tells the window.
-- The window itself: aom_window_test.lua, "petition".
local T = ...

local ROOT = "hummer_age_of_mobility::/features/heritage_train/"
local AOM = "hummer_age_of_mobility"
local petition = require(ROOT .. "petition.lua")
local PRICE = 1200000
-- whatever the files before this one left: the texts are asked for in English
_G.app = { getUserProfile = function() return { getLanguage = function() return { code = "en" } end } end }

------------------------------------------------------------------------
-- a save in which the train was given up
------------------------------------------------------------------------

local function slice(o)
	local s = { phase = "choice",
		train = { id = 10, num = 1, lead = "loco.mdl", bought = 5, parts = "loco.mdl,5,0;", price = 7, line = 50, months = 145, counted = 23000,
			lineName = "静岡〜浜松線", town = 70, townName = "静岡", month = 22000, name = "Old Loco" },
		given = { how = "sold", price = PRICE, month = 23798, date = { y = 1983, m = 3, d = 10 }, display = { lead = "loco.mdl", turned = false } } }
	for k, v in pairs(o or {}) do s[k] = v end
	return s
end

local function world(s, params)
	local w = T.mock.world()
	w.modParams = params or { dev_tests = 2 }
	w.balance, w.clock, w.sensitivity = 5000000, 100, 1
	w.state.data = { f = { heritage_train = s or slice() }, v = { heritage_train = 1 } }
	api.engine.util.finance = { getPlayersBalance = function()
		if w.noBalance then error("no balance") end
		return w.balance
	end }
	api.engine.util.getCalendarDate = function() return { year = 1983, month = 3, day = 10 } end
	api.util.getApplicationTime = function() return w.clock end
	api.util.formatMoney = function(v) return "$" .. tostring(v):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "") end
	api.util.formatDate = function(d, f) return f .. " " .. d.y .. "-" .. d.m .. "-" .. d.d end
	api.type.enum.DateFormat = { LONG = "long" }
	api.type.Date = { new = function(y, m, d) return { y = y, m = m, d = d } end }
	api.type.Vec3f = { new = function() return {} end }
	api.type.JournalEntry = { Type = { OTHER = "other" }, new = function() return { category = {} } end }
	api.cmd.makeJournalBookAssetCmd = function(player, entry) return { kind = "book", player = player, amount = entry.amount, type = entry.category.type } end
	w.models = { ["loco.mdl"] = { name = "新幹線0系", icon3d = "loco3d.tga" } }
	api.res.modelRep = { find = function(n) w.asked = n return w.models[n] and 1 or -1 end,
		get = function() return { metadata = { description = w.models[w.asked] } } end }
	w.town = { developmentActive = true }
	w.add(70, "TOWN", w.town)
	w.add(71, "TOWN", { developmentActive = true })
	w.asks = { externalGetTownState = 0, externalGetTownStateViaNative = 0 }
	local function townState(name)
		return function(town)
			T.eq(town, 70, "only its own town is asked for")
			w.asks[name] = w.asks[name] + 1
			return w.noTownState and nil or { of = town }
		end
	end
	w.util = {
		externalGetTownState = townState("externalGetTownState"),
		externalGetTownStateViaNative = townState("externalGetTownStateViaNative"),
		getRatingSensitivity = function(st, key)
			T.eq(type(st), "table"); T.eq(key, "urban_care")
			if w.noSensitivity then error("no config") end
			if w.inGui and w.guiSensitivity then return w.guiSensitivity end
			return w.sensitivity
		end,
	}
	w.modules["/game_mechanics/towns/town_util.tl"] = w.util
	api.engine.system.gameScriptSystem = { getEntityForGameScript = function() return 500 end }
	w.components[500] = { GAME_SCRIPT = setmetatable({}, { __index = function(_, k) if k == "state" then return w.state:get() end end }) }
	function w.slice() return w.state:get().f.heritage_train end
	-- what was sent to the game: bookings, and events to the towns
	function w.booked() local out = {} for _, c in ipairs(w.sent) do if c.kind == "book" then out[#out + 1] = c end end return out end
	function w.towns() local out = {} for _, c in ipairs(w.sent) do if c.id == "Towns" then out[#out + 1] = c end end return out end
	return w
end

local MODULES = { ROOT .. "logic.lua", ROOT .. "world.lua" }
local function session(w, workers)
	local S = { all = {}, turn = 0, react = {} }
	require("hummer_age_of_mobility::/core/perf.lua").shared().heritageWindow = nil
	w.guiState = T.mock.engineState()
	-- (the AoM window's own events are not looked at here)
	api.gui = { fireReactEvent = function(name, p) if name == petition.SHOW then S.react[#S.react + 1] = { name = name, p = p } end end }
	for i = 1, workers or 3 do S.all[i] = T.worker({ "dev_tests", "heritage_train", "aom_window" }, w, { modules = MODULES }) end
	-- (the game is paused: its time stands still)
	function S.update(n)
		for _ = 1, n or 1 do
			S.turn = S.turn % #S.all + 1
			S.all[S.turn].update(nil, w.state, 0)
		end
	end
	function S.event(name, p, worker) return S.all[worker or 1].handleEvent(nil, w.state, "", AOM, name, p) end
	function S.choose(how, falls, worker) return S.event(petition.CHOOSE, { how = how, falls = falls }, worker) end
	function S.gui(name, p)
		w.inGui = true
		local res = S.all[1].guiHandleEvent(nil, w.state, w.guiState, "", AOM, name, p)
		w.inGui = nil
		return res
	end
	function S.read() return S.gui(petition.READ, {}) end
	-- GUI frames until a second has passed; how often the window was asked for
	function S.second()
		local n = #S.react
		w.clock = w.clock + 1.1
		S.all[1].guiUpdate(nil, w.state, w.guiState)
		S.all[1].guiUpdate(nil, w.state, w.guiState)
		local due = 0
		for i = n + 1, #S.react do if S.react[i].name == petition.SHOW and S.react[i].p.due then due = due + 1 end end
		return due
	end
	S.update()
	return S
end

local LONG = 60 -- updates enough for every worker to look again

------------------------------------------------------------------------
-- what it says
------------------------------------------------------------------------

T.test("C14: the petition's texts are the ones agreed on, letter for letter, in both languages", function()
	for lang, want in pairs({
		ja = { title = "署名運動", head = "あの列車を残してほしい", sub = "静岡で署名運動",
			body = "路線「静岡〜浜松線」を12年走り続けた列車が、役目を終えました。静岡の人々が、保存を求める署名を集めています。",
			keep = "保存する（$1,200,000）", keepNote = "記念展示を好きな場所に1つ設置できます。最寄りの町は、評判が1.5倍の速さで回復し、経験値が5%増えます。",
			force = "売却を強行する", forceNote = "静岡の評判が0%になります。",
			later = "閉じても、AoMウィンドウの「時代と文化圏」タブから選び直せます。", why = "資金が足りません（$1,200,000が必要です）。",
			row = "静岡で、列車の保存を求める署名運動が起きています。", button = "選ぶ", place = "記念展示を設置できます。建設メニューから選んでください。" },
		en = { title = "Petition", head = "Please save that train", sub = "A petition in Shizuoka",
			body = "A train that ran on the line \"Shizuoka–Hamamatsu\" for 12 years has been retired. The people of Shizuoka are collecting signatures to have it preserved.",
			keep = "Preserve it ($1,200,000)", keepNote = "You can place one heritage display wherever you like. In the nearest town, your reputation recovers 1.5 times as fast, and the town gains 5% more experience.",
			force = "Go through with the sale", forceNote = "Your reputation in Shizuoka drops to 0%.",
			later = "You can close this window and choose later from the \"Era & region\" tab of the AoM window.", why = "Not enough money ($1,200,000 needed).",
			row = "A petition in Shizuoka is calling for a train to be preserved.", button = "Choose", place = "You can now place the heritage display. Select it in the build menu." },
	}) do
		local s = slice()
		if lang == "en" then s.train.lineName, s.train.townName = "Shizuoka–Hamamatsu", "Shizuoka" end
		local w = world(s)
		T.inLanguage(lang, function()
			local S = session(w)
			local p = S.read()
			T.eq(p.title, want.title); T.eq(p.head, want.head); T.eq(p.sub, want.sub); T.eq(p.body, want.body)
			T.eq(p.keep.text, want.keep); T.eq(p.keep.note, want.keepNote); T.eq(p.keep.why, nil); T.eq(p.keep.enabled, true)
			T.eq(p.force.text, want.force); T.eq(p.force.note, want.forceNote); T.eq(p.later, want.later)
			T.eq(p.line, s.train.lineName); T.eq(p.vehicle, "新幹線0系"); T.eq(p.picture, "loco3d.tga"); T.eq(p.date, "long 1983-3-10")
			w.balance = PRICE - 1
			p = S.read()
			T.eq(p.keep.enabled, false); T.eq(p.keep.why, want.why)
			local row = petition.row(s, lang)
			T.eq(row.text, want.row); T.eq(row.button, want.button)
			row = petition.row(slice({ phase = "place" }), lang)
			T.eq(row.text, want.place); T.eq(row.button, nil)
		end)
	end
end)

T.test("the petition in every language: each text its own, none left in English", function()
	local l10n = require "hummer_age_of_mobility::/core/l10n.lua"
	local s = slice()
	local function said(lang)
		local input = { lang = lang, font = "large", money = "$5", enough = false, falls = true, tab = true }
		local v, row, place = petition.view(s, input), petition.row(s, lang), petition.row(slice({ phase = "place" }), lang)
		return { title = v.title, sub = v.sub, head = v.head, body = v.body, keep = v.keep.text, why = v.keep.why, keepNote = v.keep.note, force = v.force.text,
			forceNote = v.force.note, later = v.later, row = row.text, button = row.button, place = place.text }
	end
	local en, n = said("en"), 0
	for _, lang in ipairs(l10n.LANGS) do
		for k, text in pairs(said(lang)) do
			T.truthy(text ~= "" and not text:find("{%d}"), lang .. " " .. k .. ": " .. text)
			if lang ~= "en" then T.truthy(text ~= en[k], lang .. " " .. k .. " is the English: " .. text) end
			n = n + 1
		end
	end
	T.eq(n, 13 * 13)
end)

T.test("the row of the AoM window's tab: only while the choice or the display is due", function()
	for _, phase in ipairs({ "watch", "named", "placed", "forced", "later" }) do T.eq(petition.row(slice({ phase = phase }), "en"), nil, phase) end
	for _, s in ipairs({ false, 5, {} }) do T.eq(petition.row(s, "en"), nil) end
	T.eq(petition.row(nil, "en"), nil)
	T.truthy(petition.row(slice(), "en").text:find("静岡", 1, true))
	-- a choice whose train is not in the save cannot be asked
	T.eq(petition.row({ phase = "choice" }, "en"), nil)
end)

T.test("the vehicles' mod gone: no picture, the name of before; no name at all: none", function()
	local s = slice()
	local w = world(s)
	w.models = {}
	local S = session(w)
	local p = S.read()
	T.eq(p.picture, nil); T.eq(p.vehicle, "Old Loco"); T.eq(p.keep.enabled, true)
	w.state.data.f.heritage_train.train.name = nil
	T.eq(S.read().vehicle, nil)
end)

T.test("C16: whatever became of the line and the town's name, the petition tells the kept ones", function()
	local w = world()
	api.engine.util.getEntityName = function() return "Else" end
	w.components[50] = nil
	local p = session(w).read()
	T.truthy(p.body:find("静岡〜浜松線", 1, true)); T.truthy(p.force.note:find("静岡", 1, true)); T.eq(p.line, "静岡〜浜松線")
end)

------------------------------------------------------------------------
-- C5: keeping it
------------------------------------------------------------------------

T.test("C5: kept: the price paid once, a display due, also while paused", function()
	local w = world()
	local S = session(w)
	T.eq(S.choose("keep", true), true)
	T.eq(w.slice().phase, "choice", "the update decides"); T.eq(#w.booked(), 0)
	S.update(LONG)
	T.eq(w.slice().phase, "place"); T.eq(w.slice().ask, nil)
	T.eq(#w.booked(), 1); T.eq(w.booked()[1].amount, -PRICE); T.eq(w.booked()[1].type, "other"); T.eq(w.booked()[1].player, 99)
	T.eq(#w.towns(), 0)
	T.eq(w.slice().given.display.lead, "loco.mdl", "what goes on display is as it was")
end)

T.test("C5: pressed twice, or both, in whichever workers: only the first counts", function()
	for i, c in ipairs({ { "keep", "keep" }, { "keep", "force" }, { "force", "keep" }, { "force", "force" } }) do
		for _, between in ipairs({ 0, LONG }) do
			local w = world()
			local S = session(w)
			S.choose(c[1], true, 1)
			S.update(between)
			T.eq(S.choose(c[2], true, 2), nil, i)
			S.update(LONG)
			local kept = c[1] == "keep"
			T.eq(w.slice().phase, kept and "place" or "forced", i); T.eq(#w.booked(), kept and 1 or 0, i); T.eq(#w.towns(), kept and 0 or 1, i)
		end
	end
end)

T.test("C5: saved and loaded between the press and the update: done once", function()
	local w = world()
	session(w).choose("keep", true)
	local S = session(w)
	S.update(LONG)
	T.eq(w.slice().phase, "place"); T.eq(#w.booked(), 1)
end)

T.test("C5: not enough money by the time it is pressed: nothing paid, nothing changed, and it can be pressed again", function()
	local w = world()
	local S = session(w)
	T.eq(S.read().keep.enabled, true)
	w.balance = PRICE - 1
	S.choose("keep", true)
	S.update(LONG)
	T.eq(w.slice().phase, "choice"); T.eq(#w.sent, 0); T.eq(w.slice().ask, nil)
	T.eq(S.read().refused, 1, "the window learns it")
	w.balance = PRICE
	T.eq(S.choose("keep", true), true)
	S.update(LONG)
	T.eq(w.slice().phase, "place"); T.eq(#w.booked(), 1)
end)

T.test("C5: a booking that fails: nothing changed", function()
	local w = world()
	api.cmd.makeJournalBookAssetCmd = function() error("refused") end
	local S = session(w)
	S.choose("keep", true)
	S.update(LONG)
	T.eq(w.slice().phase, "choice"); T.eq(S.read().refused, 1)
end)

T.test("infinite money: free, and nothing is booked; a balance or a price that cannot be read does not stand in the way", function()
	local s = slice()
	s.given.price = 0
	local w = world(s)
	w.balance = nil
	local S = session(w)
	T.eq(S.read().keep.text, "Preserve it ($0)"); T.eq(S.read().keep.enabled, true)
	S.choose("keep", true)
	S.update(LONG)
	T.eq(w.slice().phase, "place"); T.eq(#w.booked(), 0)
	-- free, in debt: the train of an infinite money game, whose money is
	-- counted since
	s = slice()
	s.given.price = 0
	w = world(s)
	w.balance = -5
	S = session(w)
	T.eq(S.read().keep.enabled, true)
	S.choose("keep", true)
	S.update(LONG)
	T.eq(w.slice().phase, "place"); T.eq(#w.booked(), 0)
	w = world()
	w.noBalance = true
	T.eq(session(w).read().keep.enabled, true)
	s = slice()
	s.given.price = nil
	T.eq(session(world(s)).read().keep.text, "Preserve it ($0)")
end)

------------------------------------------------------------------------
-- C6: going through with the sale
------------------------------------------------------------------------

T.test("C6: forced: its town's reputation once, no other town's, no money", function()
	local w = world()
	local S = session(w)
	T.eq(S.read().force.falls, true)
	S.choose("force", true)
	S.update(LONG)
	T.eq(w.slice().phase, "forced"); T.eq(#w.booked(), 0); T.eq(#w.sent, 1)
	local e = w.towns()[1]
	T.eq(e.name, "decreaseReputation"); T.eq(e.p.townEntity, 70); T.eq(e.p.amount, -1); T.eq(type(e.p.reason), "string")
end)

T.test("C6: a town that does not develop, is gone, or rates no reputation: nothing told and nothing sent", function()
	for tag, change in pairs({
		still = function(w) w.town.developmentActive = false end, off = function(w) w.sensitivity = 0 end,
		gone = function(w) w.components[70] = {} end,
	}) do
		local w = world()
		change(w)
		local S = session(w)
		local p = S.read()
		T.eq(p.force.falls, false, tag); T.eq(p.force.note, nil, tag); T.eq(p.force.text, "Go through with the sale", tag)
		S.choose("force", false)
		S.update(LONG)
		T.eq(w.slice().phase, "forced", tag); T.eq(#w.sent, 0, tag)
	end
end)

T.test("C6: a town that cannot be read is taken for one that rates it", function()
	for _, k in ipairs({ "noSensitivity", "noTownState" }) do
		local w = world()
		w[k] = true
		T.eq(session(w).read().force.falls, true, k)
	end
end)

T.test("C6: the town's state by the native call, by the older one, by none", function()
	for _, c in ipairs({ { drop = "externalGetTownState", asked = "externalGetTownStateViaNative" }, { drop = "externalGetTownStateViaNative", asked = "externalGetTownState" } }) do
		for _, sensitivity in ipairs({ 1, 0 }) do
			local w = world()
			w.util[c.drop], w.sensitivity = nil, sensitivity
			local S = session(w)
			T.eq(S.read().force.falls, sensitivity > 0, c.asked); T.truthy(w.asks[c.asked] > 0); T.eq(w.asks[c.drop], 0)
			S.choose("force", sensitivity > 0)
			S.update(LONG)
			T.eq(w.slice().phase, "forced"); T.eq(#w.towns(), sensitivity, c.asked)
		end
	end
	-- both there: the one that asks for one town only
	local w = world()
	session(w).read()
	T.eq(w.asks.externalGetTownState, 0)
	-- none: taken for a town that rates it
	w = world()
	w.util.externalGetTownState, w.util.externalGetTownStateViaNative, w.sensitivity = nil, nil, 0
	local S = session(w)
	T.eq(S.read().force.falls, true)
	S.choose("force", true)
	S.update(LONG)
	T.eq(w.slice().phase, "forced")
end)

T.test("C6: the GUI and the game script read the town differently: the game script's is told, and the press goes", function()
	local readout = require(ROOT .. "readout.lua").readout
	for _, c in ipairs({ { gui = 1, game = 0 }, { gui = 0, game = 1 } }) do
		local w = world()
		w.guiSensitivity, w.sensitivity = c.gui, c.game
		local S = session(w)
		S.gui(petition.STATE, { open = true })
		local p = S.read()
		T.eq(p.force.falls, c.game > 0); T.eq(p.force.note ~= nil, c.game > 0)
		T.eq(readout().window.falls.gui, c.gui > 0); T.eq(readout().window.falls.game, c.game > 0)
		S.gui(petition.STATE, { open = false })
		T.eq(readout().window.falls.gui, c.gui > 0, "closed: what was read last")
		S.choose("force", p.force.falls)
		S.update(LONG)
		T.eq(w.slice().phase, "forced"); T.eq(#w.towns(), c.game); T.eq(w.slice().refusals, nil)
	end
end)

T.test("C6: a town that changes at every press: refused once, then done as the window said, and never more than it said", function()
	for _, start in ipairs({ true, false }) do
		local w = world()
		w.town.developmentActive = start
		local S = session(w)
		w.town.developmentActive = not start
		S.choose("force", start)
		S.update(LONG)
		T.eq(w.slice().phase, "choice"); T.eq(S.read().force.falls, not start)
		w.town.developmentActive = start
		S.choose("force", not start)
		S.update(LONG)
		T.eq(w.slice().phase, "forced"); T.eq(w.slice().refusals, 1); T.eq(#w.towns(), 0)
	end
end)

T.test("C6: the town changes while the window waits: looked at again when the window asks, however many workers there are, and only then", function()
	for _, workers in ipairs({ 1, 4, 16 }) do
		local w = world()
		local S = session(w, workers)
		S.update(LONG)
		T.eq(S.read().force.falls, true)
		w.town.developmentActive = false
		T.eq(S.event(petition.LOOK, {}, workers), true)
		T.eq(S.read().force.falls, false, workers); T.eq(w.slice().refusals, nil)
		-- nothing new: nothing written
		T.eq(S.event(petition.LOOK, {}, 1), nil)
		w.town.developmentActive = true
		S.event(petition.LOOK, {}, 1)
		local asks = w.asks.externalGetTownStateViaNative
		S.update(1000)
		T.eq(w.asks.externalGetTownStateViaNative, asks, "no town read at the updates")
		-- between the press and the update: still one answer, one command
		S.choose("force", true, 1)
		w.town.developmentActive = false
		S.event(petition.LOOK, {}, workers)
		S.update(LONG)
		T.eq(w.slice().phase, "choice"); T.eq(#w.towns(), 0, "not taken once it cannot fall")
		S.choose("force", false, 1)
		S.update(LONG)
		T.eq(w.slice().phase, "forced"); T.eq(w.slice().refusals, 1); T.eq(#w.towns(), 0)
		T.eq(S.event(petition.LOOK, {}, 1), nil)
	end
end)

T.test("C5: done at the very next update of the worker that took the press", function()
	local w = world()
	local S = session(w, 1)
	S.choose("keep", true)
	S.update()
	T.eq(w.slice().phase, "place")
end)

T.test("C6: the town changed since the window was drawn: not done, the window tells the new state, pressed again it is", function()
	for _, now in ipairs({ true, false }) do
		local w = world()
		w.town.developmentActive = not now
		local S = session(w)
		local told = S.read().force.falls
		T.eq(told, not now)
		w.town.developmentActive = now
		S.choose("force", told)
		S.update(LONG)
		T.eq(w.slice().phase, "choice"); T.eq(#w.sent, 0); T.eq(S.read().refused, 1); T.eq(S.read().force.falls, now)
		S.choose("force", now)
		S.update(LONG)
		T.eq(w.slice().phase, "forced"); T.eq(#w.towns(), now and 1 or 0)
	end
end)

------------------------------------------------------------------------
-- C3, C4, C7, C11: when the window comes
------------------------------------------------------------------------

T.test("C3: asked for every second, the game paused too, until it has opened; then not again", function()
	local w = world()
	local S = session(w)
	T.eq(S.second(), 1); T.eq(S.second(), 1)
	S.gui(petition.STATE, { open = true })
	T.eq(S.second(), 0)
	S.gui(petition.STATE, { open = false })
	T.eq(S.second(), 0)
end)

T.test("told every second while the choice waits, also closed and seen: whether to open, whether it is thought open, and the test tools' switch", function()
	local w = world()
	local S = session(w)
	S.gui(petition.STATE, { open = true })
	local n = #S.react
	S.second()
	T.eq(#S.react, n + 1)
	local p = S.react[#S.react].p
	T.eq(p.due, false); T.eq(p.open, true); T.eq(p.devTests, true)
	S.gui(petition.STATE, { open = false })
	S.event(petition.SEEN, {})
	S.second()
	T.eq(#S.react, n + 2); T.eq(S.react[#S.react].p.open, false); T.eq(S.react[#S.react].p.due, false)
	-- chosen: told once more only if it is thought open
	S.gui(petition.STATE, { open = true })
	S.choose("force", true)
	S.update(LONG)
	S.second()
	T.eq(#S.react, n + 3); T.eq(S.react[#S.react].p.open, true)
	S.gui(petition.STATE, { open = false })
	S.second()
	T.eq(#S.react, n + 3)
end)

T.test("without the AoM window: no word of its tab, closed is not seen, and it comes again after a load, whatever was seen before", function()
	local off = { dev_tests = 2, aom_window = 1 }
	local w = world(nil, off)
	local S = session(w)
	T.eq(S.second(), 1); T.eq(S.read().later, nil)
	S.gui(petition.STATE, { open = true })
	S.gui(petition.STATE, { open = false })
	T.eq(S.event(petition.SEEN, {}), nil); T.eq(w.slice().given.seen, nil)
	T.eq(S.second(), 0, "not again in this session")
	S = session(w)
	T.eq(S.second(), 1)
	-- seen while the AoM window was on, that was switched off since
	w.state.data.f.heritage_train.given.seen = true
	S = session(w)
	T.eq(S.second(), 1)
	S.choose("keep", true)
	S.update(LONG)
	T.eq(w.slice().phase, "place")
	-- the GUI's own reading of the settings says otherwise: the game script's
	-- record decides, or the window's word and what its x does would differ
	for _, game in ipairs({ true, false }) do
		w = world(nil, game and off or nil)
		S = session(w)
		w.slice().given.seen = true
		w.state.data.f.heritage_train.given.seen = true
		w.state.data.core.on.aom_window = game
		T.eq(S.read().later ~= nil, game)
		T.eq(S.second(), game and 0 or 1)
	end
	-- on again: as ever
	w = world()
	S = session(w)
	T.truthy(S.read().later); T.truthy(petition.row(w.slice(), "en").button)
end)

T.test("C7: closed without a choice: not by itself again after a load, but the same when asked for", function()
	local w = world()
	local S = session(w)
	S.second()
	S.gui(petition.STATE, { open = true })
	local before = S.read()
	S.gui(petition.STATE, { open = false })
	S.event(petition.SEEN, {})
	T.eq(w.slice().phase, "choice"); T.eq(w.slice().given.seen, true)
	S = session(w)
	T.eq(S.second(), 0)
	w.models["loco.mdl"].price = 9
	local after = S.read()
	T.eq(after.body, before.body); T.eq(after.keep.text, before.keep.text); T.eq(after.date, before.date)
	T.eq(petition.row(w.slice(), "ja").button, "選ぶ")
	S.choose("keep", true)
	S.update(LONG)
	T.eq(w.booked()[1].amount, -PRICE)
end)

T.test("saved with the window open: it comes again after the load", function()
	local w = world()
	local S = session(w)
	S.second()
	S.gui(petition.STATE, { open = true })
	T.eq(session(w).second(), 1)
end)

T.test("C4: forced, due, placed: no window after a load, nothing to choose", function()
	for _, phase in ipairs({ "watch", "place", "placed", "forced" }) do
		local w = world(slice({ phase = phase, built = { entity = 5 } }))
		local S = session(w)
		T.eq(S.second(), 0, phase); T.eq(S.read().none, true, phase)
		T.eq(S.choose("keep", true), nil, phase); T.eq(S.choose("force", true), nil, phase); T.eq(S.event(petition.SEEN, {}), nil, phase)
		T.eq(w.slice().ask, nil, phase); T.eq(#w.sent, 0, phase)
	end
end)

T.test("C11: off in the settings: no window, no answer, no choice, with the test tools too; on: the window asks", function()
	T.eitherBuild(function()
		for _, params in ipairs({ { heritage_train = 1 }, { dev_tests = 2, heritage_train = 1 } }) do
			local w = world(nil, params)
			local S = session(w)
			T.eq(S.second(), 0); T.eq(S.read(), nil); T.eq(S.choose("keep", true), nil)
			S.update(LONG)
			T.eq(#w.sent, 0); T.eq(w.slice().phase, "choice")
		end
		for _, params in ipairs({ {}, { heritage_train = 2 } }) do
			local S = session(world(nil, params))
			T.eq(S.second(), 1); T.truthy(S.read().keep)
		end
	end)
end)

T.test("odd answers and odd saves: nothing raises, nothing is chosen", function()
	local w = world()
	local S = session(w)
	for _, p in ipairs({ 5, "keep", {}, { how = "x" }, { how = {} } }) do T.eq(S.event(petition.CHOOSE, p), nil) end
	T.eq(S.event(petition.CHOOSE, nil), nil)
	T.eq(w.slice().ask, nil)
	for i, o in ipairs({ { train = 5 }, { given = "x" }, { ask = 7 }, { ask = { how = "x" } }, { ask = { how = "keep" }, given = 5 }, { refusals = {} }, { falls = "x", corrected = 5 } }) do
		w = world(slice(o))
		S = session(w)
		S.update(LONG); S.second(); S.read()
		T.eq(w.slice().phase, "choice", i); T.eq(#w.sent, 0, i); T.eq(w.logsWith("failed"), 0, i)
	end
	w = world(slice({ falls = "x" }))
	S = session(w)
	T.eq(S.read().force.falls, true); T.eq(w.slice().falls, true)
	local cyc = {}
	cyc.train, cyc.given, cyc.ask, cyc.phase = cyc, cyc, cyc, "choice"
	T.truthy(petition.row(cyc, "en") == nil)
end)

T.test("a state that cannot be read: nothing is chosen", function()
	local w = world()
	local S = session(w)
	w.state.get = function() error("unreadable") end
	T.eq(S.choose("keep", true), nil)
	T.eq(#w.sent, 0)
end)

------------------------------------------------------------------------
-- the readout
------------------------------------------------------------------------

T.test("readout: the window: open or not, what it tells, why the button is grey, whether the fall is told; the tab's row", function()
	local readout = require(ROOT .. "readout.lua").readout
	local w = world()
	local S = session(w)
	T.eq(readout().window.open, false); T.eq(readout().window.shown, nil)
	T.truthy(readout().window.row.button)
	S.gui(petition.STATE, { open = true })
	w.balance = 5
	S.read()
	local r = readout().window
	T.eq(r.open, true); T.eq(r.shown.keep.enabled, false); T.eq(r.shown.keep.why, "Not enough money ($1,200,000 needed).")
	T.eq(r.shown.force.falls, true); T.truthy(r.shown.body:find("12 years", 1, true)); T.eq(readout().train.years, 12)
	S.gui(petition.STATE, { open = false })
	T.eq(readout().window.open, false); T.eq(readout().window.shown, nil)
	S.event(petition.SEEN, {})
	T.eq(readout().given.seen, true)
	S.choose("force", true)
	S.update(LONG)
	T.eq(readout().phase, "forced"); T.eq(readout().given.fell, true); T.eq(readout().window.row, nil)
end)
