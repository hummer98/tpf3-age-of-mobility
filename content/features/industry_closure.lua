-- Closing and attracting industries for money (decisions D-20261115-47,
-- D-20261115-59, D-20261116-31). A one-off event, so money alone settles
-- it (the exception to D-20261115-29): no cargo. A closure is done at
-- once. An attraction (refined, D-20261128-07) is paid when
-- applied for and built 30 to 45 days later on the edge of the town
-- (industry_closure/job.lua, band.lua), or refunded in full when no spot
-- takes it; one at a time for the whole map.
--
-- Close: a card in the industry window ("Close for x", with a
-- confirmation). The game script pulls the industry down as vanilla's own
-- closure does (industry_util.removeIndustries: the construction's removal
-- proposal, then the dead-end road pieces it leaves) and bills the cost.
-- Attract: two tabs of the build menu's perks (D-20261118-11,
-- D-20261119-07; industry_closure/attract_tool.lua and its .script): raw
-- industries in vanilla's "Prospecting" (vanilla's prospecting itself is
-- gone, prospecting_off), processing works in "Industry attraction"; one
-- item per industry type the climate can place, shown in the years its
-- constructions can be built (their availability, as vanilla's build
-- menu tells it; the game script does not check the year) and greyed
-- while the map has no demand or use for it (D-20261119-10: base's
-- industries have no years; world.demand, read once a calendar month; the
-- game script does not check it either); pick one,
-- click a town on the map and confirm in the dialog (dialog.lua). Vanilla
-- offers the spots near the town (makeIndustrySpawnProposal(type, town), as
-- the company reward's prospection does), drawn once a game day, kept
-- when they fall in the band (job.lua). The wait to the next attraction
-- starts only when one is built. The outcome comes as a notification
-- (industry_closure/notice).
-- The costs: industry_closure/cost.lua (closure = several attractions,
-- both x the price index).
--
-- Threads and commands: the card and the tool ask the GUI script for a quote
-- (fireGuiScriptEvent, gui.handleEvent on the main thread) and send the
-- request as a script event; the game script's handleEvent only queues it,
-- and update does the work, one request at a time: commands go from
-- update only, without a callback, and not between a build's pre and post
-- event (a command sent from inside a build asserts "!m_betweenChanges",
-- Public Roads 6460963; price_index holds its bookings the same way).
-- Without a callback the result is read on the next looks: the
-- construction gone (closed; only then is it billed, so a failed closure
-- costs nothing) or a new industry of the type at the spot (attracted,
-- within job.BUILD_DAYS game days, else refused). The money is checked
-- when the request starts.
--
-- A closed industry's type is kept from spawning again for 0.5 to 1
-- year, as vanilla keeps a type it closed itself (D-20261211-02 (2),
-- industry_closure/forbid.lua); attracting it stays possible.
local engine = require "hummer_age_of_mobility::/core/engine.lua"
local priceIndex = require "hummer_age_of_mobility::/core/price_index.lua"
local text = require "hummer_age_of_mobility::/core/text.lua"
local clock = require "hummer_age_of_mobility::/core/clock.lua"
local devTests = require "hummer_age_of_mobility::/features/dev_tests/switch.lua"
local cost = require "hummer_age_of_mobility::/features/industry_closure/cost.lua"
local world = require "hummer_age_of_mobility::/features/industry_closure/world.lua"
local panel = require "hummer_age_of_mobility::/features/industry_closure/panel.lua"
local attract = require "hummer_age_of_mobility::/features/industry_closure/attract_tool.lua"
local job = require "hummer_age_of_mobility::/features/industry_closure/job.lua"
local band = require "hummer_age_of_mobility::/features/industry_closure/band.lua"
local pace = require "hummer_age_of_mobility::/features/industry_closure/pace.lua"
local forbid = require "hummer_age_of_mobility::/features/industry_closure/forbid.lua"
-- the provisional numbers the texts give (the wait's days, the time
-- limit's years, the shipping's default years), from where they are set
local N = { lo = job.WAIT_DAYS[1], hi = job.WAIT_DAYS[2], cap = pace.CAP_YEARS, years = pace.DEFAULT_YEARS }

local F = {}

F.id = "industry_closure"
F.name = { ja = "産業の閉鎖と誘致", en = "Closing and attracting industries" }
F.description = {
	ja = "産業ウィンドウに「閉鎖する」を、建設メニューのパーク（トロフィー）に産業の誘致を追加する。どちらもお金だけ。閉鎖はすぐで、産業を買い取って取り壊し（道路の後片付けはバニラの閉鎖と同じ）、費用は 基準額 × 産業のレベル × 物価指数。誘致は、原料の産業（鉱山・農場など）は「資源調査」のタブ、加工の産業は「産業の誘致」のタブで産業を選び、地図で町をクリックして確認のダイアログで申し込む。費用は 基準額 × 誘致の割合 × 物価指数（閉鎖よりかなり安い）で、申し込んだときに払う。" .. N.lo .. "〜" .. N.hi .. " 日ほどで町の外れに建ち、建たなかったときは費用を返す。誘致中は、ほかの誘致を申し込めない。誘致できるのは、今のマップに需要か使い道がある種類だけ（その産物を町が求めている、マップの産業が原料として使っている、またはその種類がもうマップにある。「町のピラミッドで産業を解禁」がオンなら、解禁された種類だけ。ほかは押せない灰色で、理由が出る）。誘致した産業が建ってから " .. N.cap .. " 年たつと、次を誘致できる。直前に誘致した産業から、生産能力の設定の年数分（初期設定 " .. N.years .. " 年）を運び出せば、それより早く誘致できる。増産やブースターで増えた分も数える。次の誘致の条件は、資源調査と産業の誘致のタブで共通。所持金が足りなければできない。",
	en = "Adds \"Close\" to the industry window and attracting industries to the build menu's perks (the trophy), both for money alone. A closure is done at once: it buys the works and pulls them down (the roads are cleared as in vanilla's own closure) for the base amount x the industry's level x the price index. Attracting: pick an industry, a raw one (mines, farms, ...) in the \"Prospecting\" tab or a processing works in the \"Industry attraction\" tab, click a town on the map and confirm in the dialog; the cost, the base amount x the attraction share x the price index (much less than a closure), is paid then. The industry is built on the edge of town in about " .. N.lo .. "-" .. N.hi .. " days; if it cannot be built, the cost is refunded. While one is under way, no other can be attracted. Only the types the map has a demand or a use for can be attracted (a town demands their cargo, an industry on the map takes it in, or one of the type is on the map already; with \"Industries unlocked by the town pyramid\" on, unlocked types only; the rest are greyed, with the reason). The next industry can be attracted " .. N.cap .. " years after the last one attracted was built, or sooner once the setting's years of its capacity (" .. N.years .. " by default) have been shipped from it. What boosts and boosters add counts too. This condition is the same in the Prospecting and Industry attraction tabs. Not possible without the money.",
}
F.defaultEnabled = true

F.params = {
	{
		key = "close_cost",
		name = { ja = "閉鎖の基準額（1900年の額、レベル1あたり）", en = "Closure base amount (1900 money, per level)" },
		tooltip = {
			ja = "閉鎖の費用 = この額 × 産業のレベル × 物価指数。初期設定の 2,000,000 は、バニラの最初の融資（500万〜1000万）の2〜4割。序盤に払えるが、気軽には払えない額の目安。",
			en = "Closure cost = this x the industry's level x the price index. The default, 2,000,000, is a fifth to two fifths of vanilla's first loan offer (5-10 million), payable early on but not lightly.",
		},
		values = {
			{ value = 1000000, ja = "1,000,000", en = "1,000,000" },
			{ value = 2000000, ja = "2,000,000", en = "2,000,000" },
			{ value = 4000000, ja = "4,000,000", en = "4,000,000" },
		},
		default = 2,
	},
	{
		key = "attract_share",
		name = { ja = "誘致の費用（閉鎖の基準額に対して）", en = "Attraction cost (share of the closure base)" },
		tooltip = {
			ja = "誘致の費用 = 閉鎖の基準額 × この割合 × 物価指数。閉鎖は買い取りと取り壊しなので、誘致より高い。",
			en = "Attraction cost = the closure base x this share x the price index. A closure buys and pulls down the works, so it costs more than an attraction.",
		},
		values = {
			{ value = 0.25, ja = "1/4", en = "1/4" },
			{ value = 0.125, ja = "1/8", en = "1/8" },
		},
		-- no 1/2: a closure is to cost "much more" than an attraction
		-- (D-20261115-59), at least four times at level 1
		default = 1,
	},
	{
		-- the next attraction (D-20261128-07, pace.lua): years of the last
		-- attracted industry's capacity shipped, or 5 years after it was
		-- built, whichever first
		key = "attract_ship_years",
		name = { ja = "次の誘致に要る運び出し（生産能力の年数）", en = "Next attraction: shipping needed (years)" },
		tooltip = {
			ja = "直前に誘致した産業から、生産能力のこの年数分を運び出すと、建ってから " .. N.cap .. " 年たつ前でも次を誘致できます。",
			en = "Shipping this many years of the last attracted industry's capacity lets you attract the next one before " .. N.cap .. " years have passed since it was built.",
		},
		values = {
			{ value = 2, ja = "2", en = "2" },
			{ value = 3, ja = "3", en = "3" },
			{ value = 4, ja = "4", en = "4" },
			{ value = 5, ja = "5", en = "5" },
		},
		-- (pace.DEFAULT_YEARS's index, set below)
		default = 3,
	},
}

-- the shipping setting's default: pace.DEFAULT_YEARS, one place
for _, p in ipairs(F.params) do
	if p.key == "attract_ship_years" then
		for i, v in ipairs(p.values) do
			if v.value == pace.DEFAULT_YEARS then p.default = i end
		end
	end
end

F.strings = {
	-- the cards' words (UI design, tone A, D-20261117-12): the cost
	-- leads a paying button ("{cost} で閉鎖", D-20261116-83)
	close_title = { ja = "閉鎖", en = "Closure" },
	close_lead = { ja = "買い取って取り壊します。行き止まりになる道路も片付けます。", en = "Buys the works and pulls them down. Road pieces left as dead ends are cleared too." },
	close_button = { ja = "{1} で閉鎖", en = "Close for {1}" },
	close_confirm = { ja = "「{1}」を閉鎖します。元に戻せません。", en = "\"{1}\" will be closed. This cannot be undone." },
	close_sent = { ja = "閉鎖を依頼しました。数秒で取り壊され、そのときに請求されます。", en = "Closure requested. It is pulled down in a few seconds and billed then." },
	cancel = { ja = "やめる", en = "Cancel" },
	-- a paying button's tooltip when it is greyed (with the shortfall)
	poor = { ja = "所持金が足りません（{1} 不足）", en = "Not enough money ({1} short)" },
	-- an upgrade rebuild of the industry waiting or under way (the game
	-- script refuses the closure then): the upgrades' own words
	rebuilding = { ja = "建て替えの最中です", en = "The industry is being rebuilt" },
	result = { ja = "結果を見る", en = "See the result" },
	not_closable = { ja = "この産業は閉鎖できません。", en = "This industry cannot be closed." },
	why_player = { ja = "プレイヤーの持ち物なので、ここでは閉鎖できません。", en = "It is the player's own, so it cannot be closed here." },
	why_manual = { ja = "シナリオが管理する産業なので閉鎖できません。", en = "A scenario manages this industry, so it cannot be closed." },
	why_protected = { ja = "車庫・町の建物・ほかの施設と一体なので閉鎖できません。", en = "It is one with a depot, town buildings or another site, so it cannot be closed." },
	why_gone = { ja = "この産業はもうありません。", en = "This industry is gone." },
	-- the attraction tool (UI design: ui spec "attract_perks", D-20261118-11):
	-- the perks tab, an item per type, the map's tooltip, the notices
	attract_title = { ja = "産業の誘致", en = "Industry attraction" },
	item_name = { ja = "産業を誘致： {1}", en = "Attract Industry: {1}" },
	item_desc = { ja = "町の外れに{1}を誘致します。", en = "Attracts the {1} to the edge of a town." },
	list_sep = { ja = "、", en = ", " },
	tip_choose = { ja = "産業を誘致する町を選択", en = "Select Town to Attract the Industry" },
	-- the confirmation (texts 2, provisional; dialog.lua): {1} the town,
	-- {2} the type, {3}-{4} the days in the current calendar
	dlg_text = { ja = "{1} に{2}を誘致します。{3}〜{4} 日ほどで、町の外れに建ちます。建たなかったときは、費用を返します。",
		en = "{2} will be attracted to {1} and built on the edge of town in about {3}–{4} days. If it cannot be built, the cost is refunded." },
	dlg_ok = { ja = "{1} で誘致", en = "Attract for {1}" },
	dlg_cancel = { ja = "やめる", en = "Cancel" },
	-- the town window's line (texts 1, provisional): {1} the type
	banner = { ja = "誘致中: {1}", en = "Attracting: {1}" },
	-- what stops every attraction on the map (texts 3, provisional): one
	-- under way, the next attraction's condition ({3} items, or the date
	-- the 5 years end)
	tip_busy = { ja = "誘致中: {1} の{2}", en = "Attracting: {2} in {1}" },
	tip_next = { ja = "次の誘致: {1} の{2}の出荷 あと {3} 個、または {4}から", en = "Next attraction: {3} more shipped from the {2} in {1}, or from {4}" },
	-- the capacity unread: the date only
	tip_next_date = { ja = "次の誘致: {1}から", en = "Next attraction: from {1}" },
	tip_year = { ja = "{1} は今年は建てられません", en = "{1} cannot be built this year" },
	-- no town demands its cargo and no industry on the map takes it in,
	-- and none of the type is on the map (D-20261119-10; provisional words)
	tip_demand = { ja = "まだ{1}を求める町や、原料に使う産業がありません", en = "No town or industry wants {1} yet" },
	tip_demand_none = { ja = "まだ、この産物を求める町や、原料に使う産業がありません", en = "Nothing on the map wants its cargo yet" },
	tip_failed = { ja = "この産業はここには誘致できません", en = "This industry cannot be attracted here" },
	-- the type not unlocked yet by the town pyramid (D-20261129-22; the
	-- words D-20261129-23, before tip_demand when both apply): {1} the
	-- cargo whose unlock opens it (the first to come), or without a name
	tip_locked = { ja = "{1}が解禁されると誘致できます。地図の町をそろえて育てると、町のピラミッドが高くなり、解禁されます（「町の成長」）", en = 'Needs {1} unlocked: grow the map\'s towns together to raise the town pyramid ("Town growth")' },
	tip_locked_none = { ja = "この産業は、まだ解禁されていません。地図の町をそろえて育てると、町のピラミッドが高くなり、解禁されます（「町の成長」）", en = 'Not unlocked yet: grow the map\'s towns together to raise the town pyramid ("Town growth")' },
	notice_label = { ja = "産業の誘致", en = "Industry attraction" },
	notice_title = { ja = "産業の誘致", en = "Industry attraction" },
	-- the refined attraction's notices (provisional texts): built;
	-- failed with the reason the most
	-- draws fell in (job.reason) and the refund. The failed title is fixed
	-- words: a notice's title does not wrap, and long names ran past its
	-- width (D-20261224-01), so {1} the town and {2} the type are a line of the body
	notice_built = { ja = "誘致した{2}が {1} に建ちました。", en = "The {2} attracted to {1} has been built." },
	notice_fail_title = { ja = "誘致できませんでした", en = "Attraction failed" },
	notice_fail_what = { ja = "{1} の{2}", en = "{2} in {1}" },
	fail_none = { ja = "{1} の周りに、{2}を建てられる土地がありませんでした。別の町で誘致してください。", en = "There was no land around {1} where the {2} could be built. Try another town." },
	fail_near = { ja = "町の建物から十分に離れた空き地が見つかりませんでした。別の町で誘致してください。", en = "No free land far enough from the town's buildings was found. Try another town." },
	fail_refused = { ja = "線路・道路・建物に重なり、建てられませんでした。町の周りを空けるか、別の町で誘致してください。", en = "Tracks, roads or buildings were in the way. Clear some space around the town, or try another town." },
	fail_refund = { ja = "費用 {1} を返しました。", en = "The cost of {1} has been refunded." },
	fail_again = { ja = "次の誘致は、すぐに申し込めます。", en = "You can attract an industry again right away." },
	res_pending = { ja = "処理中です。", en = "In progress." },
	res_closed = { ja = "閉鎖しました（{1} を支払い）。", en = "Closed ({1} paid)." },
	res_poor = { ja = "所持金が足りず、行いませんでした（費用 {1}）。", en = "Not done: not enough money (cost {1})." },
	res_upgrading = { ja = "アップグレードの建て替え中なので、閉鎖しませんでした。請求はありません。終わってからもう一度どうぞ。", en = "Not closed: an upgrade is rebuilding it. Nothing billed; try again once it is done." },
	res_failed = { ja = "うまくいきませんでした。請求はありません。", en = "It did not work; nothing billed." },
	res_none = { ja = "まだ結果がありません。", en = "No result yet." },
}

-- game script events: the card's and the tool's requests (commands) and
-- vanilla's build events; the quotes are GUI events, which reach
-- guiHandleEvent only when subscribed on the engine side (aom_window).
-- EV_ATTRACT is also what the town window's card sent before the tool
-- (a save's queue may hold one; the same request)
local EV_CLOSE = "industry_closure.close"
local EV_ATTRACT = "industry_closure.attract"
local EV_QUOTE_CLOSE = "industry_closure.quote_close"
local EV_QUOTE_TOOL = "industry_closure.quote_tool"
local EV_RESULT = "industry_closure.result"
-- the map-wide reasons no attraction can go now (the build menu's grey)
local EV_STATUS = "industry_closure.attract_status"
-- the town window's line (town_banner.script.lua) and its re-read
local EV_BANNER = "industry_closure.town_banner"
local EV_BANNER_STATE = "industry_closure.banner_state"
local EV_TICK = "industry_closure.tick"
-- e2e only (the development test tools on): the wait and the next
-- attraction's condition skipped, so a test need not run 30-45 days or
-- years (sent as a react event, handed on by the AoM button,
-- dev_tests/switch.lua RELAYED; or as a script event)
local EV_SKIP = "industry_closure.attract_skip"
local PRE_BUILD = "onPreBuildProposal"
local POST_BUILD = "onPostBuildProposal"

-- requests waiting at most (a click sends one; more is a stuck queue)
local QUEUE_MAX = 8
-- real seconds a sent removal may take before it counts as failed (and
-- nothing is billed)
local TIMEOUT_SECONDS = 30
-- real seconds a build's pre event may hold the work back: a pre without
-- its post must not stop it for good (price_index)
local BUILD_HOLD_SECONDS = 30

local function index(ctx)
	return priceIndex.value(ctx)
end

------------------------------------------------------------------------
-- game script
------------------------------------------------------------------------

local function same(a, b)
	return type(a) == "table" and type(b) == "table" and a.k == b.k and tonumber(a.e) == tonumber(b.e)
end

-- a request already waiting or running: the same kind and entity (and,
-- for an attraction, type: another type for the same town is another
-- request)
local function sameReq(a, b)
	return same(a, b) and (a.k ~= "attract" or a.tag == b.tag)
end

-- recent results kept for the cards' "see the result", and for the
-- telemetry recorder, which reads them once a game month (its aom_event
-- records): 16 so a busy month's actions are still there when it looks;
-- the card only looks one up, so the length costs it nothing
local RECENT_MAX = 16

-- the game month as the other features count it (core month lines)
local function monthOf(now)
	local ok, y = pcall(api.util.getDefaultYearDuration)
	y = ok and tonumber(y) or nil
	if not now or not y or y <= 0 then return nil end
	return math.floor(now / (y / 12))
end

local function enqueue(ctx, req)
	local s = ctx.state:get()
	-- nothing set here would be written: the click is lost, the card says
	-- "see the result" and the player can ask again
	if ctx.state:broken() then return end
	local q = type(s.queue) == "table" and s.queue or {}
	if sameReq(s.busy, req) then return end
	for _, r in ipairs(q) do
		if sameReq(r, req) then return end
	end
	if #q >= QUEUE_MAX then
		ctx.log.warn("request dropped, " .. #q .. " waiting already: " .. req.k .. " " .. tostring(req.e))
		return
	end
	q[#q + 1] = req
	s.queue = q
	ctx.state:set(s)
end

-- about: { town, name } of the request when known (for the telemetry's
-- events: the industry's name for a closure, the town for an attraction)
local function finish(s, k, e, result, amount, about)
	s.seq = (tonumber(s.seq) or 0) + 1
	local now = engine.gameTime()
	local month = monthOf(now)
	about = about or {}
	s.last = { k = k, e = e, r = result, cost = amount, n = s.seq, t = now, month = month,
		town = about.town, name = about.name, tag = about.tag }
	-- the month's results in numbers for the telemetry recorder (this
	-- feature has no month line): successes and what they billed, the rest
	-- as failed; started afresh when the month changes
	if month then
		local ms = type(s.month_summary) == "table" and s.month_summary.month == month and s.month_summary
		if not ms then
			-- the month before stays one month: the recorder reads once a
			-- game month (the 8th), so results late in one month and early
			-- in the next would otherwise replace the first month unread
			if type(s.month_summary) == "table" then s.month_summary_prev = s.month_summary end
			ms = { month = month, v = { closed = 0, attracted = 0, close_cost = 0, attract_cost = 0, failed = 0, cooldown = 0 } }
		end
		local v = ms.v
		if result == "closed" then
			v.closed = v.closed + 1
			v.close_cost = v.close_cost + (tonumber(amount) or 0)
		elseif result == "attracted" then
			v.attracted = v.attracted + 1
			v.attract_cost = v.attract_cost + (tonumber(amount) or 0)
		elseif result == "cooldown" or result == "busy" or result == "gated" then
			-- refused for the wait (the next attraction's condition, or one
			-- under way), apart from the failures (a month summary of a save
			-- from before the wait has no count yet)
			v.cooldown = (tonumber(v.cooldown) or 0) + 1
		else
			v.failed = v.failed + 1
		end
		s.month_summary = ms
	end
	local recent = type(s.recent) == "table" and s.recent or {}
	recent[#recent + 1] = s.last
	while #recent > RECENT_MAX do table.remove(recent, 1) end
	s.recent = recent
	s.busy = nil
end

-- The notification of an attraction's outcome (industry_closure/notice,
-- as strawberries' notices): the card's "see the result" is gone with the
-- card, and the tool only learns the outcome when the mouse moves again.
-- Names travel, not ids (a notice kept in the log must not depend on the
-- town still being there), but for the new industry's id the notice
-- takes the camera to. Sent from update (without a callback, as every
-- command here); the log line is the fallback when it cannot be sent.
local NOTICE_TYPE = "hummer_age_of_mobility::/features/industry_closure/notice.script"
-- game ms a notice stays in the popup area (base's default)
local NOTICE_SHOW_MS = 60000

-- params.param = the outcome: UI Overhaul's notification ridge groups by
-- type + param, so the outcomes are not merged into one. kind: "built",
-- "failed" (extra.reason: job.reason's), "poor" (extra.short: what the
-- money lacked)
local function notifyAttract(ctx, kind, about, amount, industry, extra)
	about = about or {}
	local params = { kind = kind, param = kind, town = about.name, tag = about.tag, cost = amount, industry = industry }
	for k, v in pairs(type(extra) == "table" and extra or {}) do params[k] = v end
	local ok, err = pcall(function()
		api.cmd.sendCommand(api.cmd.makeScriptingSendEventCmd("", "Notifications", "add", {
			type = NOTICE_TYPE, params = params, autoDismissDuration = NOTICE_SHOW_MS,
		}))
	end)
	if not ok then ctx.log.warn("attract notice " .. tostring(kind) .. " near " .. tostring(about.name) .. " not sent: " .. tostring(err)) end
	return ok
end

local function startClose(ctx, s, req, P)
	local info, why = world.closable(req.e)
	if not info then
		ctx.log.info(string.format("close industry %s: not done (%s), nothing billed", tostring(req.e), why))
		-- nameOf falls back to the id as text, and a gone entity has no name
		finish(s, "close", req.e, why == "gone" and "failed" or why, nil, { name = engine.exists(req.e) and engine.nameOf(req.e) or nil })
		return
	end
	local amount = cost.closure(info.level, P, ctx.options)
	local balance = world.balance()
	-- unreadable money (false): the card's check stands
	if balance ~= nil and balance ~= false and not cost.enough(balance, amount) then
		ctx.log.info(string.format("close %s (industry %d): not enough money (balance %s, cost %s), nothing billed",
			tostring(info.name), info.industry, cost.money(balance), cost.money(amount)))
		finish(s, "close", req.e, "poor", amount, { name = info.name, tag = info.tag })
		return
	end
	-- an industry_upgrades rebuild of this construction waiting or sent:
	-- it may replace the construction under a new id, and checkClose takes
	-- the old id gone as closed, so a removal racing it could bill a
	-- closure while the industry stands (review of the merge, 2026-11-16)
	local up = ctx.peek and ctx.peek("industry_upgrades")
	if type(up) == "table" and type(up.jobs) == "table" and up.jobs[tostring(info.construction)] ~= nil then
		ctx.log.info(string.format("close %s (industry %d): an upgrade rebuild of it is under way, not done, nothing billed", tostring(info.name), info.industry))
		finish(s, "close", req.e, "upgrading", nil, { name = info.name, tag = info.tag })
		return
	end
	local segs = world.segments(info.construction)
	local ok, err = world.sendRemove(info.construction)
	if not ok and err == "protected" then
		ctx.log.info(string.format("close %s (industry %d): the removal would take more than the industry's own construction, not done, nothing billed", tostring(info.name), info.industry))
		finish(s, "close", req.e, "protected", nil, { name = info.name, tag = info.tag })
		return
	end
	if not ok then
		ctx.log.warn(string.format("close %s (industry %d): removal not sent (%s), nothing billed", tostring(info.name), info.industry, tostring(err)))
		finish(s, "close", req.e, "failed", nil, { name = info.name, tag = info.tag })
		return
	end
	s.busy = { k = "close", e = info.industry, c = info.construction, file = info.fileName, segs = segs, cost = amount, at = os.time(),
		name = info.name, level = info.level, tag = info.tag, P = P, balance = balance }
end

local function checkClose(ctx, s, b, now)
	local standing = world.standing(b.c, b.file)
	if standing ~= false then
		-- nil: the engine could not be asked; looked at again (until the
		-- timeout), never billed on a failed read
		if now - (tonumber(b.at) or now) < TIMEOUT_SECONDS then return end
		ctx.log.warn(string.format("close %s (industry %s): still standing after %d s, nothing billed", tostring(b.name), tostring(b.e), TIMEOUT_SECONDS))
		finish(s, "close", b.e, "failed", nil, { name = b.name, tag = b.tag })
		return
	end
	-- the result is written before the bill goes: a hook that raised after
	-- the bill would otherwise bill again a second later (a lost bill is
	-- less harm than a doubled one, price_index)
	finish(s, "close", b.e, "closed", b.cost, { name = b.name, tag = b.tag })
	-- the type kept from spawning again as after vanilla's own closure
	-- (forbid.lua; written by step)
	forbid.add(s, b.tag, engine.gameTime())
	ctx.state:set(s)
	local booked, err = world.book(b.cost)
	local roads, rerr = world.sendSegmentsRemove(b.segs)
	ctx.log.info(string.format("closed %s (industry %s, %s, level %s): billed %s (%s x level %d x price index %.3f)%s, balance before %s, road pieces cleared %d of %d%s",
		tostring(b.name), tostring(b.e), tostring(b.tag), tostring(b.level), cost.money(b.cost), cost.money(ctx.options.close_cost),
		cost.stage(b.level), tonumber(b.P) or 1, booked and "" or (" - BILL NOT SENT: " .. tostring(err)),
		b.balance == nil and "infinite" or b.balance == false and "unreadable" or cost.money(b.balance), roads, #(b.segs or {}), rerr and (" (" .. tostring(rerr) .. ")") or ""))
end

-- The application (the spec's 3.1): every check, then the cost is paid at
-- once and the wait starts (job.lua). Refused, nothing is paid: another
-- attraction under way (one for the whole map), the wait of the last one
-- built, not enough money. The tool and the dialog check the same first.
local function startAttract(ctx, s, req, P)
	local tag = req.tag
	if not world.isTown(req.e) or type(tag) ~= "string" or not world.isType(tag) then
		ctx.log.info(string.format("attract %s near town %s: not a town or not a type of this climate, nothing paid", tostring(tag), tostring(req.e)))
		finish(s, "attract", req.e, "failed", nil, { town = req.e, name = world.isTown(req.e) and engine.nameOf(req.e) or nil, tag = type(tag) == "string" and tag or nil })
		return
	end
	local town = engine.nameOf(req.e)
	local about = { town = req.e, name = town, tag = tag }
	-- one at a time for the whole map; a second request queued behind the
	-- first (two clicks in a row) is refused here
	if type(s.job) == "table" then
		ctx.log.info(string.format("attract %s near %s (town %s): %s near %s is under way, nothing paid",
			tag, town, tostring(req.e), tostring(s.job.tag), tostring(s.job.name)))
		finish(s, "attract", req.e, "busy", nil, about)
		return
	end
	-- the next attraction's condition (pace.lua): the last one shipped
	-- enough, or 5 years have gone by since it was built
	local gate = pace.state(s.prev, engine.gameTime(), ctx.options.attract_ship_years)
	if not gate.open then
		ctx.log.info(string.format("attract %s near %s (town %s): the last one (%s near %s) has shipped %.0f of %s, the time limit at %s, nothing paid",
			tag, town, tostring(req.e), tostring(s.prev.tag), tostring(s.prev.name), tonumber(s.prev.shipped) or 0,
			tostring(pace.need(s.prev, ctx.options.attract_ship_years) or "?"), tostring(gate.untilMs)))
		finish(s, "attract", req.e, "gated", nil, about)
		return
	end
	local amount = cost.attraction(P, ctx.options)
	local balance = world.balance()
	if balance ~= nil and balance ~= false and not cost.enough(balance, amount) then
		ctx.log.info(string.format("attract %s near %s (town %s): not enough money (balance %s, cost %s), nothing paid",
			tag, town, tostring(req.e), cost.money(balance), cost.money(amount)))
		finish(s, "attract", req.e, "poor", amount, about)
		notifyAttract(ctx, "poor", about, amount, nil, { short = amount - balance })
		return
	end
	local j = job.new({ town = req.e, tag = tag, name = town, cost = amount, P = P }, engine.gameTime(), job.dayMs(), job.random)
	if not j then
		ctx.log.warn(string.format("attract %s near %s: game time or the day's length unreadable, nothing paid", tag, town))
		finish(s, "attract", req.e, "failed", nil, about)
		return
	end
	-- the job is written before the bill goes: a hook that raised after
	-- the bill would otherwise bill again a second later (price_index)
	s.job = j
	ctx.state:set(s)
	local booked, err = world.book(amount)
	-- what a failure refunds: only a bill that went out (paid)
	j.paid = booked == true
	ctx.state:set(s)
	ctx.log.info(string.format("attract %s near %s (town %s): paid %s (%s x %s x price index %.3f)%s, balance before %s, the search in %d days",
		tag, town, tostring(req.e), cost.money(amount), cost.money(ctx.options.close_cost), tostring(ctx.options.attract_share), tonumber(P) or 1,
		booked and "" or (" - BILL NOT SENT: " .. tostring(err)), balance == nil and "infinite" or balance == false and "unreadable" or cost.money(balance), j.days))
end

-- the towns' buildings for the band, read once a search round
local function pointsFor(j)
	return (world.pointsFor(tostring(j.at) .. ":" .. tostring(j.round)))
end

-- the job's engine (job.lua advance): vanilla's spot, the band, the build,
-- the new industry
local ENV = {
	draw = function(j)
		-- the town gone (merged, removed): no spot near it
		if not world.isTown(j.town) then return nil end
		local p = world.spawnProposal(j.tag, j.town)
		if not p then return nil end
		local x, y = world.proposalPos(p)
		-- a spot that cannot be read is no spot (never built on blindly)
		if not x then return nil, "unread" end
		return { p = p, x = x, y = y }
	end,
	judge = function(j, spot)
		return band.judge(spot.x, spot.y, pointsFor(j), j.town, j.round == 1)
	end,
	send = function(j, spot)
		j.before = world.idsOfType(j.tag)
		return (world.sendBuild(spot.p))
	end,
	built = function(j)
		local id, unsure = world.newIndustry(j.tag, j.before, j.x, j.y)
		if id then j.unsure = unsure or nil end
		return id
	end,
}

local function aboutJob(j)
	return { town = j.town, name = j.name, tag = j.tag }
end

-- the attraction built: the result kept, the wait started, the notice
-- (finish ends the busy request: a closure running beside the job is
-- not the job's to end)
local function jobFinish(s, result, j)
	local busy = s.busy
	finish(s, "attract", j.town, result, j.cost, aboutJob(j))
	s.busy = busy
	s.job = nil
end

local function jobBuilt(ctx, s, j, ev)
	local n = #world.idsOfType(j.tag)
	jobFinish(s, "attracted", j)
	-- the next attraction waits on this one (pace.lua), followed by its
	-- construction's seed through rebuilds
	local now = engine.gameTime()
	s.prev = pace.new({ industry = ev.industry, seed = world.seedOf(ev.industry), tag = j.tag, town = j.town, name = j.name,
		at = now, capacity = world.capacityOf(ev.industry), month = monthOf(now) })
	if now == nil then ctx.log.warn("attracted " .. tostring(j.tag) .. ": game time unreadable, the next attraction is not held back") end
	ctx.state:set(s)
	ctx.log.info(string.format("attracted %s (industry %s) near %s (town %s) at %s: %s, built %.1f days after it was sent, %d days waited, %s now %d%s",
		j.tag, tostring(ev.industry), tostring(j.name), tostring(j.town), j.x and string.format("x %.0f y %.0f", j.x, j.y) or "unknown position",
		job.roundLine(j.round, j.r), tonumber(ev.days) or 0, j.days or 0, j.tag, n,
		j.unsure and " (position not compared: taken as the first new one)" or ""))
	-- after the state: a notice that fails must not undo it
	notifyAttract(ctx, "built", aboutJob(j), j.cost, ev.industry)
end

-- the attraction failed after both rounds: the money paid goes back
-- (the spec's 3.6: as paid, whatever the price index did since)
local function jobFailed(ctx, s, j, ev)
	jobFinish(s, "noplace", j)
	s.last.why = ev.reason
	ctx.state:set(s)
	-- (a bill that never went out is not refunded; paid nil: an older job)
	local paid = j.paid ~= false
	local booked, err = false, "not paid"
	if paid then booked, err = world.book(-(tonumber(j.cost) or 0)) end
	ctx.log.info(string.format("attract %s near %s (town %s): nothing built (most draws: %s; none %d, near %d, refused %d), %s%s",
		j.tag, tostring(j.name), tostring(j.town), tostring(ev.reason), j.fails.none, j.fails.near, j.fails.refused,
		paid and ("refunded " .. cost.money(j.cost)) or "nothing refunded (the bill had not gone out)",
		(paid and not booked) and (" - REFUND NOT SENT: " .. tostring(err)) or ""))
	notifyAttract(ctx, "failed", aboutJob(j), j.cost, nil, { reason = ev.reason })
end

-- Once a game month: the last attracted industry's shipping counted
-- (pace.lua), the industry found again by its seed, or marked gone. True
-- when the record changed.
local function prevDue(s, now)
	local p = s.prev
	if type(p) ~= "table" or p.gone then return false end
	local month = monthOf(now)
	return month ~= nil and month ~= p.month
end

-- the test skip (EV_SKIP): wait = the attraction under way searches on
-- the next look; gate = the next attraction's time limit taken as past
local function skip(ctx, p)
	p = type(p) == "table" and p or {}
	local s = ctx.state:get()
	s = type(s) == "table" and s or {}
	local now = engine.gameTime()
	local done = {}
	if p.wait and type(s.job) == "table" and s.job.phase == "wait" and now then
		s.job.due = now
		done[#done + 1] = "wait"
	end
	if p.gate and type(s.prev) == "table" and now then
		s.prev.at = now - pace.CAP_MS
		done[#done + 1] = "gate"
	end
	ctx.state:set(s)
	ctx.log.info("attract: test skip " .. (#done > 0 and table.concat(done, ", ") or "nothing to skip"))
end

local function stepPrev(ctx, s)
	local p = s.prev
	local now = engine.gameTime()
	if not prevDue(s, now) then return false end
	local month = monthOf(now)
	local months = tonumber(p.month) and math.max(0, month - p.month) or 0
	p.month = month
	local id, why = world.track(p)
	if not id then
		if why == "gone" then
			p.gone = true
			ctx.log.info(string.format("attract: the last attracted %s near %s is gone, the next attraction is free", tostring(p.tag), tostring(p.name)))
		end
		return true
	end
	p.industry = id
	if not p.capacity then p.capacity = world.capacityOf(id) end
	pace.credit(p, world.shippedOf(id), months)
	return true
end

-- one look at the attraction under way (game time: a paused game moves
-- nothing); commands from update only, as everything here
-- True when the job changed (the state is written only then: a look in
-- the wait or between two draws writes nothing)
local function stepJob(ctx, s)
	local j = s.job
	local now = engine.gameTime()
	if type(j) ~= "table" or now == nil then return false end
	local events, changed = job.advance(j, now, ENV)
	for _, ev in ipairs(events) do
		if ev.kind == "round" then
			ctx.log.info(string.format("attract %s near %s: %s, %d town points", j.tag, tostring(j.name), job.roundLine(ev.round, ev.r), world.pointsCount()))
		elseif ev.kind == "built" then
			jobBuilt(ctx, s, j, ev)
		elseif ev.kind == "failed" then
			jobFailed(ctx, s, j, ev)
		end
	end
	return changed == true
end

-- per worker, only to skip work: one look at the state a second
local lastLook = nil

local function step(ctx, dt)
	local now = os.time()
	if lastLook == now then return end
	lastLook = now
	local s = ctx.state:get()
	if ctx.state:broken() then return end
	local q = type(s.queue) == "table" and s.queue or {}
	local monthly = prevDue(s, engine.gameTime())
	if not s.busy and #q == 0 and type(s.job) ~= "table" and not monthly and not forbid.open(s) then return end
	-- written only when something changed (as industry_upgrades' step):
	-- the wait of an attraction is a look a second that changes nothing
	local changed = false
	if monthly and stepPrev(ctx, s) then changed = true end
	if s.inBuild then
		local since = tonumber(s.inBuild)
		if since and now >= since and now - since < BUILD_HOLD_SECONDS then
			if changed then ctx.state:set(s) end
			return
		end
		ctx.log.warn("a build's pre event came without its post: work held back " .. BUILD_HOLD_SECONDS .. " s, now done")
		s.inBuild = nil
		changed = true
	end
	-- the attraction under way goes on beside a closure in progress
	if type(s.job) == "table" and stepJob(ctx, s) then changed = true end
	if s.busy or #q > 0 then changed = true end
	if s.busy then
		local b = s.busy
		-- an attraction is never busy any more: applied, it is the job
		if b.k == "close" then checkClose(ctx, s, b, now) else s.busy = nil end
	elseif #q > 0 then
		local req = table.remove(q, 1)
		s.queue = #q > 0 and q or nil
		local P = index(ctx)
		if req.k == "close" then startClose(ctx, s, req, P) else startAttract(ctx, s, req, P) end
	end
	if forbid.step(s, dt, function(level, line) ctx.log[level](line) end) then changed = true end
	if changed then ctx.state:set(s) end
end

local function markBuild(ctx, name)
	local s = ctx.state:get()
	if ctx.state:broken() then return end
	if name == PRE_BUILD then
		-- nothing to send: the player's builds cost no state write (an
		-- attraction still waiting sends nothing either)
		local searching = type(s.job) == "table" and s.job.phase ~= "wait"
		if not s.busy and not searching and not (type(s.queue) == "table" and #s.queue > 0) then return end
		s.inBuild = os.time()
	else
		if not s.inBuild then return end
		s.inBuild = nil
	end
	ctx.state:set(s)
end

F.gameScript = {
	-- the GUI's reads are listed too: a GUI event reaches guiHandleEvent
	-- only when the game script subscribes its name (CONTRIBUTING; the
	-- menu's status and the town window's line went unanswered without it,
	-- seen in an e2e)
	events = { EV_CLOSE, EV_ATTRACT, EV_QUOTE_CLOSE, EV_QUOTE_TOOL, EV_RESULT, PRE_BUILD, POST_BUILD, EV_SKIP,
		EV_STATUS, EV_BANNER, EV_BANNER_STATE },
	-- queue: requests waiting ({ k = "close", e = industry } / { k =
	-- "attract", e = town, tag = type }); busy: the one sent, waiting for
	-- its result (what to bill); last: the last result ({ k, e, r, cost, n,
	-- t, month, town, name, tag }); month_summary: the month's results in
	-- numbers (telemetry), month_summary_prev the month before it; recent: the last RECENT_MAX results, for the card's "see the
	-- result"; seq: results so far; inBuild:
	-- os.time of a build's pre event without its post yet; job: the
	-- attraction under way (job.lua: paid, waiting or searching; one for
	-- the whole map; paid: its bill went out); prev: the last attraction
	-- built, which the next one waits on (pace.lua); forbid: the last
	-- closures' types kept from spawning ({ tag, at, years, status, tries,
	-- tick, dt, untilTick, wroteTick, err }, forbid.lua)
	stateVersion = 1,
	init = function(_ctx)
		return {}
	end,
	update = function(ctx, dt)
		step(ctx, dt)
	end,
	handleEvent = function(ctx, _src, _id, name, param)
		if name == PRE_BUILD or name == POST_BUILD then
			markBuild(ctx, name)
		elseif name == EV_CLOSE and type(param) == "table" and tonumber(param.industry) then
			enqueue(ctx, { k = "close", e = tonumber(param.industry) })
		elseif name == EV_ATTRACT and type(param) == "table" and tonumber(param.town) and type(param.type) == "string" then
			enqueue(ctx, { k = "attract", e = tonumber(param.town), tag = param.type })
		elseif name == EV_SKIP then
			if not devTests.on(ctx) then
				devTests.refuse(name)
			else
				skip(ctx, param)
			end
		end
		return nil
	end,
	-- what waits is dropped (a closure sent but not billed yet stays free);
	-- the attraction under way and the last one's record stay, so turning
	-- the feature off and on again neither loses what was paid nor ends
	-- the next attraction's condition
	onDisable = function(ctx)
		local s = ctx.state:get()
		s = type(s) == "table" and s or {}
		-- the attraction paid for and the last one's record stay
		-- (and the record of the types kept from spawning, read from outside)
		ctx.state:set({ job = type(s.job) == "table" and s.job or nil, prev = type(s.prev) == "table" and s.prev or nil,
			forbid = type(s.forbid) == "table" and s.forbid or nil })
		lastLook = nil
	end,
}

------------------------------------------------------------------------
-- GUI: the closure card's and the attraction tool's quotes
------------------------------------------------------------------------

local function labels(lang)
	local t = {}
	for k, v in pairs(F.strings) do t[k] = text.get(F.id, k, v, lang) end
	return t
end

local function moneyText(v)
	local ok, s = pcall(function() return api.util.formatMoney(v) end)
	if ok and type(s) == "string" and s ~= "" then return s end
	return cost.money(v, text.language())
end

-- the map editor has no money and no game to play
local function mapEditor()
	local ok, v = pcall(function() return api.engine.config.getModParams()[""]["isMapEditor"] end)
	return ok and v == true
end

-- how much the money is short of an amount, as the card writes money;
-- nil when it is not short or cannot be told
local function shortText(balance, amount)
	if type(balance) ~= "number" or balance >= (tonumber(amount) or 0) then return nil end
	return moneyText(amount - balance)
end

local function quoteClose(ctx, param)
	local lang = text.language()
	local t = labels(lang)
	local industry = type(param) == "table" and tonumber(param.industry) or nil
	local info, why = world.closable(industry)
	if not info then
		return { entity = industry, ok = false, why = t["why_" .. tostring(why)] or t.not_closable, t = t }
	end
	local amount = cost.closure(info.level, index(ctx), ctx.options)
	local balance = world.balance()
	-- an upgrade rebuild of it waiting or sent: refused in the game script
	-- (closeNow), so the card greys its button with that reason
	local up = ctx.peek and ctx.peek("industry_upgrades")
	local upgrading = type(up) == "table" and type(up.jobs) == "table" and up.jobs[tostring(info.construction)] ~= nil
	return {
		upgrading = upgrading or nil,
		entity = industry, ok = true, name = info.name, level = info.level, cost = amount, costText = moneyText(amount),
		-- unreadable money: the game script decides (it checks again)
		enough = balance == false or cost.enough(balance, amount), shortText = shortText(balance, amount), t = t,
	}
end

-- a type's name as the build menu has it (its first construction's with
-- a name), the tag when none
local function typeNameOf(tag)
	local list = type(tag) == "string" and world.typeInfos()[tag] or nil
	for _, e in ipairs(type(list) == "table" and list or {}) do
		if e.name then return e.name end
	end
	return tag
end

-- a game time as the game bar writes a date (getCalendarDate, formatDate
-- MEDIUM), year-month when the format cannot be had; "?" when no date
local function dateText(ms)
	ms = tonumber(ms)
	if not ms then return "?" end
	local ok, d = pcall(function() return api.engine.util.getCalendarDate(math.floor(ms)) end)
	if not ok or type(d) ~= "table" and type(d) ~= "userdata" then return "?" end
	local okY, y, m, day = pcall(function() return tonumber(d.year), tonumber(d.month), tonumber(d.day) end)
	if not okY or not y then return "?" end
	local okF, txt = pcall(function()
		return api.util.formatDate(api.type.Date.new(y, m or 1, day or 1), api.type.enum.DateFormat.MEDIUM)
	end)
	if okF and type(txt) == "string" and txt ~= "" then return txt end
	return string.format("%d-%02d", y, m or 1)
end

-- The types industry_unlock has not unlocked yet (D-20261129-22,
-- attract.lockedTypes), for the build menu's grey (the status read) and
-- the tool's quote. nil while industry_unlock is off (nothing changes,
-- as before it) or nothing is locked. Its record is read as the AoM
-- window reads it (ctx.peek); the set is made again only when the record's
-- unlocks change, and the same table is handed out until then. A change is
-- one log line (a handful a game: the e2e reads the greyed types there).
-- No record: nothing unlocked yet (a new game before industry_unlock's
-- first look), unless one was read before: peek cannot tell "none yet"
-- from "unreadable now", and a record once read does not go away, so a
-- call that cannot read it keeps the last set (no flicker, no log line).
local lockedSeen = { key = nil, set = nil, read = false }
local function lockedNow(ctx)
	if type(ctx.isOn) ~= "function" or ctx.isOn("industry_unlock") ~= true then return nil end
	local rec = type(ctx.peek) == "function" and ctx.peek("industry_unlock") or nil
	if type(rec) ~= "table" then
		if lockedSeen.read then return lockedSeen.set end
		rec = {}
	else
		lockedSeen.read = true
	end
	-- (an unread table is asked again: it may be readable a second later;
	-- so are the economy's cargo categories, which pick the names)
	local chains = world.chains()
	local cargo, cargoRead = world.cargoCategories()
	local key = attract.setText(rec.unlocked) .. "|" .. tostring(rec.done) .. "|" .. tostring(rec.allDone) .. "|" .. (chains and "c" or "-")
		.. (cargoRead and "k" or "-")
	if key == lockedSeen.key then return lockedSeen.set end
	-- each type with the name of the cargo that opens it (the tooltip's
	-- {1}, D-20261129-23), true when it has none to name
	local set = attract.lockedTypes(chains, rec, function(cat)
		local c = cargo[cat]
		if c == nil then return nil end
		return c.demandable
	end)
	for tag, cat in pairs(set or {}) do
		local c = type(cat) == "string" and cargo[cat] or nil
		set[tag] = c and c.name or true
	end
	lockedSeen.key, lockedSeen.set = key, set
	ctx.log.info("attraction: not unlocked yet: " .. (set and attract.setText(set) or "none")
		.. (chains == nil and " (no chain table read)" or ""))
	return set
end

-- What stops every attraction on the map now, in the player's words: one
-- under way ("Attracting: steel mill in Bewdley") and the next
-- attraction's condition ("Next attraction: 320 more shipped from ..., or
-- from <date>"). For the tool's quote, the dialog and the build menu's
-- grey (the status read). own: the game script's state.
local function mapReasons(ctx, own, t)
	local out = {}
	own = type(own) == "table" and own or {}
	local j = own.job
	if type(j) == "table" then
		out[#out + 1] = panel.fill(t.tip_busy, tostring(j.name or "?"), typeNameOf(j.tag) or "?")
	end
	local gate = pace.state(own.prev, engine.gameTime(), ctx.options.attract_ship_years)
	if not gate.open then
		local p = own.prev
		if gate.left then
			out[#out + 1] = panel.fill(t.tip_next, tostring(p.name or "?"), typeNameOf(p.tag) or "?",
				tostring(gate.left), dateText(gate.untilMs))
		else
			-- the capacity not read yet: no count to give, the date only
			out[#out + 1] = panel.fill(t.tip_next_date, dateText(gate.untilMs))
		end
	end
	return out, type(j) == "table", not gate.open
end

-- is an attraction request on its way (queued or taken, before it is the
-- job: a click within the last second)
local function attractPending(own)
	if type(own) ~= "table" then return nil end
	if type(own.busy) == "table" and own.busy.k == "attract" then return own.busy end
	for _, r in ipairs(type(own.queue) == "table" and own.queue or {}) do
		if type(r) == "table" and r.k == "attract" then return r end
	end
	return nil
end

-- The attraction tool's quote (industry_closure/attract_tool.script.lua,
-- on the map): param = { town, type } (town nil: the mouse is on no
-- town; the cost and the wait still told). Every reason that stops it, in
-- the player's words, for the tooltip (D-20261117-45): the type not
-- buildable this year, not unlocked yet by the town pyramid
-- (D-20261129-22), no demand or use for it on the map, the wait, the
-- money, one on its way. ok: the town
-- is a town and nothing stops it. The game script checks again.
-- seq / last: the results counted so far and the newest attraction's
-- ({ k, e, r, n }), so the tool sees its own outcome.
local function quoteTool(ctx, param)
	local lang = text.language()
	local t = labels(lang)
	local tag = type(param) == "table" and type(param.type) == "string" and param.type or nil
	local town = type(param) == "table" and tonumber(param.town) or nil
	local own = ctx.gameState and ctx.gameState:get() or nil
	own = type(own) == "table" and own or {}
	local amount = cost.attraction(index(ctx), ctx.options)
	local balance = world.balance()
	local enough = balance == false or cost.enough(balance, amount)
	local q = {
		entity = town, tag = tag, cost = amount, costText = moneyText(amount), enough = enough,
		shortText = shortText(balance, amount), t = t, seq = tonumber(own.seq) or 0,
	}
	if type(own.last) == "table" and own.last.k == "attract" then
		q.last = { k = "attract", e = tonumber(own.last.e), r = own.last.r, n = tonumber(own.last.n) }
	end
	local list = tag and world.typeInfos()[tag] or nil
	local named = nil
	for _, e in ipairs(type(list) == "table" and list or {}) do
		if e.name then named = e.name; break end
	end
	q.typeName = named or tag
	local reasons = {}
	if tag == nil or not world.isType(tag) or type(list) ~= "table" or #list == 0 then
		reasons[#reasons + 1] = t.tip_failed
	else
		if not world.typeInfo(tag, world.year()) then
			reasons[#reasons + 1] = panel.fill(t.tip_year, q.typeName)
		end
		-- not unlocked yet (D-20261129-22): that line alone, the demand's
		-- not after it (D-20261129-23; the build menu's grey says the same)
		local locked = attract.unlockReason({ tag = tag }, lockedNow(ctx), t)
		if locked then
			q.locked = true
			reasons[#reasons + 1] = locked
		end
		-- no demand or use on the map (D-20261119-10): the build menu greys
		-- the item with the same words; the cargo of all the type's
		-- constructions, as the slot asks (attract_tool.slots)
		local why = not locked and attract.demandReason({ tag = tag, outs = list[1].outs, made = attract.outsOf(list) }, world.demand(), t) or nil
		if why then
			q.noDemand = true
			reasons[#reasons + 1] = why
		end
	end
	local map, busy, gated = mapReasons(ctx, own, t)
	for _, r in ipairs(map) do reasons[#reasons + 1] = r end
	q.busy, q.gated = busy or nil, gated or nil
	if not enough then reasons[#reasons + 1] = panel.fill(t.poor, q.shortText or q.costText) end
	-- the wait as the dialog tells it, in the current calendar's days
	local spans, day = world.calendarSpans(), job.dayMs()
	q.days = { job.shownDays(job.WAIT_DAYS[1], day, spans), job.shownDays(job.WAIT_DAYS[2], day, spans) }
	local pend = attractPending(own)
	if pend and not busy then
		q.pending = true
		reasons[#reasons + 1] = panel.fill(t.tip_busy, engine.nameOf(pend.e) or "?", typeNameOf(pend.tag) or "?")
	end
	q.reasons = reasons
	if world.isTown(town) then q.town = engine.nameOf(town) end
	q.ok = q.town ~= nil and #reasons == 0
	return q
end

-- the card's "see the result": the last result for this entity, or "in
-- progress" while it waits or runs
local function result(ctx, param)
	local lang = text.language()
	local function tr(key) return text.get(F.id, key, F.strings[key], lang) end
	local own = ctx.gameState and ctx.gameState:get() or nil
	if type(own) ~= "table" or type(param) ~= "table" then return { text = tr("res_none") } end
	local req = { k = param.kind, e = tonumber(param.entity) }
	if same(own.busy, req) then return { text = tr("res_pending") } end
	for _, r in ipairs(type(own.queue) == "table" and own.queue or {}) do
		if same(r, req) then return { text = tr("res_pending") } end
	end
	local last = nil
	for _, r in ipairs(type(own.recent) == "table" and own.recent or {}) do
		if same(r, req) then last = r end
	end
	if not last then return { text = tr("res_none") } end
	local key = ({ closed = "res_closed", poor = "res_poor", upgrading = "res_upgrading" })[last.r]
	if not key then
		if last.r == "player" or last.r == "manual" or last.r == "protected" then return { text = tr("why_" .. last.r) } end
		key = "res_failed"
	end
	return { text = panel.fill(tr(key), last.cost and moneyText(last.cost) or "") }
end

-- what the town window asked so far (the in-game check: banner_probe)
local bannerSeen = { asked = 0 }

-- The town window's line: the attraction under way, for its town only.
-- With the development test tools on the answer is always there (dev:
-- the plugin logs its first read), the first ask is logged once.
local function banner(ctx, param)
	local town = type(param) == "table" and tonumber(param.town) or nil
	local own = ctx.gameState and ctx.gameState:get() or nil
	local j = type(own) == "table" and own.job or nil
	local dev = devTests.on(ctx)
	bannerSeen.asked = bannerSeen.asked + 1
	bannerSeen.lastTown = type(param) == "table" and param.town or nil
	local out = nil
	if town and type(j) == "table" and tonumber(j.town) == town then
		out = { text = panel.fill(labels(text.language()).banner, typeNameOf(j.tag) or "?") }
	end
	bannerSeen.lastAnswer = out and out.text or nil
	if dev and not bannerSeen.said then
		bannerSeen.said = true
		ctx.log.info(string.format("town banner: first ask from the town window (the plugin is loaded): town %s (%s), job town %s, line %s",
			tostring(bannerSeen.lastTown), type(bannerSeen.lastTown), type(j) == "table" and tostring(j.town) or "none", out and "shown" or "none"))
	end
	if dev then
		out = out or {}
		out.dev = true
	end
	return out
end

-- the in-game check's GUI side (banner_probe.EV_STATE): what the town
-- window asked and the job as this GUI reads it; dev only
local function bannerState(ctx)
	if not devTests.on(ctx) then return nil end
	local own = ctx.gameState and ctx.gameState:get() or nil
	local j = type(own) == "table" and own.job or nil
	return { asked = bannerSeen.asked, lastTown = bannerSeen.lastTown, lastAnswer = bannerSeen.lastAnswer,
		jobTown = type(j) == "table" and j.town or nil, jobTownType = type(j) == "table" and type(j.town) or "no job",
		phase = type(j) == "table" and j.phase or nil }
end

-- the town window's line re-read every few real seconds (a react event:
-- the plugin asks again), as prosperity_xp's card
local TICK_SECONDS = 3
local TICK_FRAMES = 120
local tick = clock.ticker(TICK_SECONDS, TICK_FRAMES, { firstFrame = true })

F.gui = {
	update = function(_ctx)
		if not tick() then return end
		pcall(api.gui.fireReactEvent, EV_TICK, {})
	end,
	handleEvent = function(ctx, _src, _id, name, param)
		if (name == EV_QUOTE_CLOSE or name == EV_QUOTE_TOOL or name == EV_STATUS or name == EV_BANNER) and mapEditor() then return nil end
		if name == EV_BANNER then return banner(ctx, param) end
		if name == EV_BANNER_STATE then return bannerState(ctx) end
		if name == EV_STATUS then
			local own = ctx.gameState and ctx.gameState:get() or nil
			local reasons = mapReasons(ctx, own, labels(text.language()))
			-- and the types not unlocked yet (D-20261129-22), for each item's own grey
			return { reasons = reasons, locked = lockedNow(ctx) }
		end
		if name == EV_QUOTE_CLOSE then return quoteClose(ctx, param) end
		if name == EV_QUOTE_TOOL then return quoteTool(ctx, param) end
		if name == EV_RESULT then return result(ctx, param) end
		return nil
	end,
}

return F
