-- Closing and attracting industries for money, at once (decisions
-- D-20261115-47, D-20261115-59, D-20261116-31). A one-off event, so money
-- alone settles it (the exception to D-20261115-29): no cargo. An
-- attraction then waits as long as vanilla's marketing campaign before the
-- next one (D-20261117-10, industry_closure/cooldown.lua: 5 years for the
-- whole map, x the setting); a closure never waits.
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
-- click a town on the map, click the same town again within 5 s. Vanilla
-- picks the spot near the town (makeIndustrySpawnProposal(type, town), as
-- the company reward's prospection does). Nothing is billed when vanilla
-- finds no place or nothing is built. The wait starts only when one is
-- built. The outcome comes as a notification (industry_closure/notice).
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
-- construction gone (closed) or one more industry of the type (attracted);
-- only then is the cost billed, so a failure costs nothing. The money is
-- checked when the request starts.
--
-- Not handled here: vanilla may place a new industry of a type when the
-- last supplier of a demanded cargo is gone (seen once in a test game,
-- the month after); the in-game check list asks for it
-- (docs/industry_closure_check.md).
local engine = require "hummer_age_of_mobility::/core/engine.lua"
local priceIndex = require "hummer_age_of_mobility::/core/price_index.lua"
local text = require "hummer_age_of_mobility::/core/text.lua"
local cost = require "hummer_age_of_mobility::/features/industry_closure/cost.lua"
local cooldown = require "hummer_age_of_mobility::/features/industry_closure/cooldown.lua"
local world = require "hummer_age_of_mobility::/features/industry_closure/world.lua"
local panel = require "hummer_age_of_mobility::/features/industry_closure/panel.lua"
local attract = require "hummer_age_of_mobility::/features/industry_closure/attract_tool.lua"

local F = {}

F.id = "industry_closure"
F.name = { ja = "産業の閉鎖と誘致", en = "Closing and attracting industries" }
F.description = {
	ja = "産業ウィンドウに「閉鎖する」を、建設メニューのパーク（トロフィー）に産業の誘致を足す。どちらもお金だけで即時。閉鎖は産業を買い取って取り壊し（道路の後片付けはバニラの閉鎖と同じ）、費用は 基準額 × 産業のレベル × 物価指数。誘致は、原料の産業（鉱山・農場など）は「資源調査」のタブ、加工の産業は「産業の誘致」のタブで産業を選び、地図で町を2回クリックすると、置き場所はバニラが町の近くに決め、費用は 基準額 × 誘致の割合 × 物価指数（閉鎖よりかなり安い）。置けなかったときは請求しない。誘致できるのは、今のマップに需要か使い道がある種類だけ（その産物を町が求めている、マップの産業が原料として使っている、またはその種類がもうマップにある。ほかは押せない灰色で、理由が出る）。誘致が建つと、次の誘致までマップ全体で待ち時間（クールダウン）がある（2つのタブで共通。初期設定はバニラのマーケティングキャンペーンと同じ5年。閉鎖には待ち時間はない）。所持金が足りなければできない。",
	en = "Adds \"Close\" to the industry window and attracting industries to the build menu's perks (the trophy), both at once and for money alone. Closing buys the works and pulls them down (the roads are cleared as in vanilla's own closure) for the base amount x the industry's level x the price index. Attracting: pick an industry, a raw one (mines, farms, ...) in the \"Prospecting\" tab or a processing works in the \"Industry attraction\" tab, and click a town on the map twice; vanilla picks the spot near the town, for the base amount x the attraction share x the price index (much less than a closure). Nothing is billed when it cannot be placed. Only the types the map has a demand or a use for can be attracted (a town demands their cargo, an industry on the map takes it in, or one of the type is on the map already; the rest are greyed, with the reason). Once one is built, the next attraction anywhere on the map, in either tab, waits a cooldown (by default 5 years, as vanilla's marketing campaign; closures do not wait). Not possible without the money.",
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
		key = "attract_cooldown",
		name = { ja = "誘致の待ち時間（クールダウン）", en = "Attraction cooldown" },
		tooltip = {
			ja = "誘致が建ってから、次の誘致ができるまでの時間（マップ全体で1つ。「資源調査」と「産業の誘致」のタブで共通）。×1 はバニラのマーケティングキャンペーンのクールダウンと同じ5年（ゲーム内の時間。カレンダーの速さを変えると表示される年月が変わるのは、バニラと同じ）。置けなかったとき・建たなかったときは数えない。閉鎖には待ち時間はない。",
			en = "The time from an attraction being built until the next one (one wait for the whole map, shared by the \"Prospecting\" and \"Industry attraction\" tabs). x1 is vanilla's marketing campaign cooldown, 5 years (game time; with another calendar speed the years and months shown change, as in vanilla). An attraction that could not be placed or was not built does not count. Closures do not wait.",
		},
		values = {
			{ value = 0, ja = "なし", en = "None" },
			{ value = 0.5, ja = "×0.5（2年6か月）", en = "x0.5 (2 years 6 months)" },
			{ value = 1, ja = "×1（5年）", en = "x1 (5 years)" },
			{ value = 2, ja = "×2（10年）", en = "x2 (10 years)" },
		},
		default = 3,
	},
}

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
	attract_noplace = { ja = "置き場所が見つからなかったときは、請求しません。", en = "Nothing is billed if no place is found." },
	item_name = { ja = "産業を誘致： {1}", en = "Attract Industry: {1}" },
	item_desc = { ja = "町の近くに {1} を誘致します。置き場所はゲームが決めます。", en = "Attracts the industry \"{1}\" near a town. The game picks the spot." },
	list_sep = { ja = "、", en = ", " },
	tip_choose = { ja = "産業を誘致する町を選択", en = "Select Town to Attract the Industry" },
	tip_here = { ja = "{1} の近くに {2} を誘致", en = "Attract {2} near {1}" },
	tip_here_note = { ja = "クリックで選び、もう一度クリックで誘致", en = "Click to select, click again to attract" },
	tip_armed = { ja = "もう一度クリックすると、{1} の近くに {2} を誘致します", en = "Click again to attract {2} near {1}" },
	tip_armed_note = { ja = "置き場所はゲームが町の近くに決めます。置けなかったときは請求しません。", en = "The game picks the spot near the town. Nothing is billed if it cannot be placed." },
	-- vanilla's cost line (SimpleTooltipRecipe "Cost: {cost}", base ja
	-- "コスト： {cost}")
	tip_cost = { ja = "コスト： {1}", en = "Cost: {1}" },
	tip_poor = { ja = "所持金が {1} 足りません", en = "{1} short of money" },
	tip_pending = { ja = "誘致の手続き中です", en = "An attraction is being processed" },
	tip_year = { ja = "{1} は今年は建てられません", en = "{1} cannot be built this year" },
	-- no town demands its cargo and no industry on the map takes it in,
	-- and none of the type is on the map (D-20261119-10; provisional words)
	tip_demand = { ja = "まだ{1}を求める町や、原料に使う産業がありません", en = "No town or industry wants {1} yet" },
	tip_demand_none = { ja = "まだ、この産物を求める町や、原料に使う産業がありません", en = "Nothing on the map wants its cargo yet" },
	tip_failed = { ja = "この産業はここには誘致できません", en = "This industry cannot be attracted here" },
	notice_label = { ja = "産業の誘致", en = "Industry attraction" },
	notice_title = { ja = "産業の誘致", en = "Industry attraction" },
	notice_attracted = { ja = "{1} の近くに {2} を誘致しました（{3}）", en = "{2} attracted near {1} ({3})" },
	notice_next = { ja = "次の誘致まで {1}", en = "Until the next attraction: {1}" },
	notice_noplace = { ja = "置き場所が見つからなかったので、誘致しませんでした。請求はありません。", en = "No place was found, so nothing was attracted. Nothing is billed." },
	notice_poor = { ja = "所持金が足りず、{1} の近くに {2} を誘致しませんでした。請求はありません。", en = "Not enough money, so {2} was not attracted near {1}. Nothing is billed." },
	notice_failed = { ja = "{1} の近くに {2} は建ちませんでした。請求はありません。", en = "{2} was not built near {1}. Nothing is billed." },
	res_pending = { ja = "処理中です。", en = "In progress." },
	res_closed = { ja = "閉鎖しました（{1} を支払い）。", en = "Closed ({1} paid)." },
	res_attracted = { ja = "誘致しました（{1} を支払い）。", en = "Attracted ({1} paid)." },
	res_poor = { ja = "所持金が足りず、行いませんでした（費用 {1}）。", en = "Not done: not enough money (cost {1})." },
	res_noplace = { ja = "置き場所が見つからず、誘致できませんでした。請求はありません。", en = "No place was found, nothing attracted and nothing billed." },
	res_upgrading = { ja = "アップグレードの建て替え中なので、閉鎖しませんでした。請求はありません。終わってからもう一度どうぞ。", en = "Not closed: an upgrade is rebuilding it. Nothing billed; try again once it is done." },
	res_failed = { ja = "うまくいきませんでした。請求はありません。", en = "It did not work; nothing billed." },
	res_cooldown = { ja = "クールダウン中なので誘致しませんでした。請求はありません。", en = "Not attracted: the cooldown is still running. Nothing billed." },
	-- vanilla's words for a tool waiting its permit (base ja: "Cooldown:
	-- {remainingTime}" = "クールダウン： {remainingTime}", "%s Year(s)" =
	-- "%s 年", "%s Month(s)" = "%s ヶ月", "%s Day(s)" = "%s 日")
	cooldown = { ja = "クールダウン： {1}", en = "Cooldown: {1}" },
	dur_year = { ja = "{1} 年", en = "{1} Year" },
	dur_years = { ja = "{1} 年", en = "{1} Years" },
	dur_month = { ja = "{1} ヶ月", en = "{1} Month" },
	dur_months = { ja = "{1} ヶ月", en = "{1} Months" },
	dur_day = { ja = "{1} 日", en = "{1} Day" },
	dur_days = { ja = "{1} 日", en = "{1} Days" },
	dur_less = { ja = "1日未満", en = "less than a day" },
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
local PRE_BUILD = "onPreBuildProposal"
local POST_BUILD = "onPostBuildProposal"

-- requests waiting at most (a click sends one; more is a stuck queue)
local QUEUE_MAX = 8
-- real seconds a sent command may take before it counts as failed (and
-- nothing is billed)
local TIMEOUT_SECONDS = 30
-- real seconds a build's pre event may hold the work back: a pre without
-- its post must not stop it for good (price_index)
local BUILD_HOLD_SECONDS = 30
-- metres between the spawn proposal's spot and the new industry that
-- still count as the same (the construction is placed where proposed)
local MATCH_METRES = 50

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
		elseif result == "cooldown" then
			-- refused for the wait, apart from the failures (a month
			-- summary of a save from before the wait has no count yet)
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
-- type + param, so the outcomes are not merged into one
local function notifyAttract(ctx, result, about, amount, industry)
	about = about or {}
	local params = { kind = result, param = result, town = about.name, tag = about.tag, cost = amount, industry = industry }
	-- the wait it starts, for "until the next attraction" (0: none)
	if result == "attracted" then params.wait = cooldown.length(ctx.options.attract_cooldown) end
	local ok, err = pcall(function()
		api.cmd.sendCommand(api.cmd.makeScriptingSendEventCmd("", "Notifications", "add", {
			type = NOTICE_TYPE, params = params, autoDismissDuration = NOTICE_SHOW_MS,
		}))
	end)
	if not ok then ctx.log.warn("attract notice " .. tostring(result) .. " near " .. tostring(about.name) .. " not sent: " .. tostring(err)) end
	return ok
end

-- an attraction's end: the result kept (finish) and the notice sent
local function attractDone(ctx, s, e, result, amount, about, industry)
	finish(s, "attract", e, result, amount, about)
	notifyAttract(ctx, result, about, amount, industry)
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
	ctx.state:set(s)
	local booked, err = world.book(b.cost)
	local roads, rerr = world.sendSegmentsRemove(b.segs)
	world.journalClosed(b.tag)
	ctx.log.info(string.format("closed %s (industry %s, %s, level %s): billed %s (%s x level %d x price index %.3f)%s, balance before %s, road pieces cleared %d of %d%s",
		tostring(b.name), tostring(b.e), tostring(b.tag), tostring(b.level), cost.money(b.cost), cost.money(ctx.options.close_cost),
		cost.stage(b.level), tonumber(b.P) or 1, booked and "" or (" - BILL NOT SENT: " .. tostring(err)),
		b.balance == nil and "infinite" or b.balance == false and "unreadable" or cost.money(b.balance), roads, #(b.segs or {}), rerr and (" (" .. tostring(rerr) .. ")") or ""))
end

local function startAttract(ctx, s, req, P)
	local tag = req.tag
	if not world.isTown(req.e) or type(tag) ~= "string" or not world.isType(tag) then
		ctx.log.info(string.format("attract %s near town %s: not a town or not a type of this climate, nothing billed", tostring(tag), tostring(req.e)))
		attractDone(ctx, s, req.e, "failed", nil, { town = req.e, name = world.isTown(req.e) and engine.nameOf(req.e) or nil, tag = type(tag) == "string" and tag or nil })
		return
	end
	local town = engine.nameOf(req.e)
	local about = { town = req.e, name = town, tag = tag }
	-- the card shows the wait and its button cannot be pressed; a card
	-- drawn before the last attraction was built (or a second request
	-- queued behind it) still sends, so the wait is checked here too
	local left = cooldown.remaining(s.attracted_at, engine.gameTime(), ctx.options.attract_cooldown)
	if left > 0 then
		ctx.log.info(string.format("attract %s near %s (town %s): cooldown, %d game ms left of %d, nothing sent or billed",
			tag, town, tostring(req.e), left, cooldown.length(ctx.options.attract_cooldown)))
		attractDone(ctx, s, req.e, "cooldown", nil, about)
		return
	end
	local amount = cost.attraction(P, ctx.options)
	local balance = world.balance()
	if balance ~= nil and balance ~= false and not cost.enough(balance, amount) then
		ctx.log.info(string.format("attract %s near %s (town %s): not enough money (balance %s, cost %s), nothing billed",
			tag, town, tostring(req.e), cost.money(balance), cost.money(amount)))
		attractDone(ctx, s, req.e, "poor", amount, about)
		return
	end
	local p = world.spawnProposal(tag, req.e)
	if not p then
		ctx.log.info(string.format("attract %s near %s (town %s): vanilla found no place, nothing billed", tag, town, tostring(req.e)))
		attractDone(ctx, s, req.e, "noplace", nil, about)
		return
	end
	local before = world.idsOfType(tag)
	local x, y = world.proposalPos(p)
	local ok, err = world.sendBuild(p)
	if not ok then
		ctx.log.warn(string.format("attract %s near %s: build not sent (%s), nothing billed", tag, town, tostring(err)))
		attractDone(ctx, s, req.e, "failed", nil, about)
		return
	end
	s.busy = { k = "attract", e = req.e, tag = tag, before = before, cost = amount, at = os.time(), town = town,
		x = x, y = y, P = P, balance = balance }
end

local function checkAttract(ctx, s, b, now)
	-- a new industry of the type, not one more: a vanilla closure in the
	-- same seconds must not hide it. Of the new ones, the one at the
	-- proposal's spot: vanilla may place one of the same type by itself in
	-- the same seconds (a demanded cargo without supplier), which must not
	-- be taken for ours. When either position cannot be read, the first
	-- new one is taken (and the log says so); a vanilla spawn of the same
	-- type in those 30 s would then be billed as ours, a rare mix-up left
	-- as it is.
	local ids = world.idsOfType(b.tag)
	local known = {}
	for _, id in ipairs(type(b.before) == "table" and b.before or {}) do known[id] = true end
	local new, unsure = nil, false
	for _, id in ipairs(ids) do
		if not known[id] then
			local x, y = world.positionOf(id)
			if b.x and x then
				if math.abs(x - b.x) <= MATCH_METRES and math.abs(y - b.y) <= MATCH_METRES then new = id; break end
			elseif not new then
				new, unsure = id, true
			end
		end
	end
	local n = #ids
	if not new then
		if now - (tonumber(b.at) or now) < TIMEOUT_SECONDS then return end
		ctx.log.info(string.format("attract %s near %s (town %s): nothing built after %d s, nothing billed", b.tag, tostring(b.town), tostring(b.e), TIMEOUT_SECONDS))
		attractDone(ctx, s, b.e, "failed", nil, { town = b.e, name = b.town, tag = b.tag })
		return
	end
	finish(s, "attract", b.e, "attracted", b.cost, { town = b.e, name = b.town, tag = b.tag })
	-- the wait starts with the one built (cooldown.lua); no game time, no
	-- wait (it could not be counted)
	s.attracted_at = engine.gameTime()
	if s.attracted_at == nil then ctx.log.warn("attracted " .. tostring(b.tag) .. ": game time unreadable, the cooldown does not start") end
	ctx.state:set(s)
	local booked, err = world.book(b.cost)
	ctx.log.info(string.format("attracted %s (industry %s) near %s (town %s) at %s: billed %s (%s x %s x price index %.3f)%s, balance before %s, %s now %d",
		b.tag, tostring(new), tostring(b.town), tostring(b.e), b.x and string.format("x %.0f y %.0f", b.x, b.y) or "unknown position",
		cost.money(b.cost), cost.money(ctx.options.close_cost), tostring(ctx.options.attract_share), tonumber(b.P) or 1,
		booked and "" or (" - BILL NOT SENT: " .. tostring(err)), b.balance == nil and "infinite" or b.balance == false and "unreadable" or cost.money(b.balance), b.tag, n)
		.. (unsure and " (position not compared: taken as the first new one)" or ""))
	-- after the state and the bill: a notice that fails must not undo them
	notifyAttract(ctx, "attracted", { town = b.e, name = b.town, tag = b.tag }, b.cost, new)
end

-- per worker, only to skip work: one look at the state a second
local lastLook = nil

local function step(ctx)
	local now = os.time()
	if lastLook == now then return end
	lastLook = now
	local s = ctx.state:get()
	if ctx.state:broken() then return end
	local q = type(s.queue) == "table" and s.queue or {}
	if not s.busy and #q == 0 then return end
	if s.inBuild then
		local since = tonumber(s.inBuild)
		if since and now >= since and now - since < BUILD_HOLD_SECONDS then return end
		ctx.log.warn("a build's pre event came without its post: work held back " .. BUILD_HOLD_SECONDS .. " s, now done")
		s.inBuild = nil
	end
	if s.busy then
		local b = s.busy
		if b.k == "close" then checkClose(ctx, s, b, now) else checkAttract(ctx, s, b, now) end
	else
		local req = table.remove(q, 1)
		s.queue = #q > 0 and q or nil
		local P = index(ctx)
		if req.k == "close" then startClose(ctx, s, req, P) else startAttract(ctx, s, req, P) end
	end
	ctx.state:set(s)
end

local function markBuild(ctx, name)
	local s = ctx.state:get()
	if ctx.state:broken() then return end
	if name == PRE_BUILD then
		-- nothing to send: the player's builds cost no state write
		if not s.busy and not (type(s.queue) == "table" and #s.queue > 0) then return end
		s.inBuild = os.time()
	else
		if not s.inBuild then return end
		s.inBuild = nil
	end
	ctx.state:set(s)
end

F.gameScript = {
	events = { EV_CLOSE, EV_ATTRACT, EV_QUOTE_CLOSE, EV_QUOTE_TOOL, EV_RESULT, PRE_BUILD, POST_BUILD },
	-- queue: requests waiting ({ k = "close", e = industry } / { k =
	-- "attract", e = town, tag = type }); busy: the one sent, waiting for
	-- its result (what to bill); last: the last result ({ k, e, r, cost, n,
	-- t, month, town, name, tag }); month_summary: the month's results in
	-- numbers (telemetry), month_summary_prev the month before it; recent: the last RECENT_MAX results, for the card's "see the
	-- result"; seq: results so far; inBuild:
	-- os.time of a build's pre event without its post yet; attracted_at:
	-- the game time of the last attraction built (the wait's start; nil in
	-- a save from before the wait: no wait)
	stateVersion = 1,
	init = function(_ctx)
		return {}
	end,
	update = function(ctx, _dt)
		step(ctx)
	end,
	handleEvent = function(ctx, _src, _id, name, param)
		if name == PRE_BUILD or name == POST_BUILD then
			markBuild(ctx, name)
		elseif name == EV_CLOSE and type(param) == "table" and tonumber(param.industry) then
			enqueue(ctx, { k = "close", e = tonumber(param.industry) })
		elseif name == EV_ATTRACT and type(param) == "table" and tonumber(param.town) and type(param.type) == "string" then
			enqueue(ctx, { k = "attract", e = tonumber(param.town), tag = param.type })
		end
		return nil
	end,
	-- what waits is dropped (a closure sent but not billed yet stays free);
	-- the wait's start stays, so turning the feature off and on again does
	-- not end the wait
	onDisable = function(ctx)
		local s = ctx.state:get()
		local at = type(s) == "table" and tonumber(s.attracted_at) or nil
		ctx.state:set({ attracted_at = at })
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
	return cost.money(v)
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

-- a wait in ms as vanilla writes a waiting tool ("Cooldown: 4 Years 11
-- Months 3 Days"), in the current calendar's years and months
local function waitText(t, ms)
	return cooldown.text(ms, world.calendarSpans(), t)
end

-- is an attraction waiting or running (any town: the wait is the whole
-- map's, so a second one would be refused once the first is built)
local function attractPending(own)
	if type(own) ~= "table" then return false end
	if type(own.busy) == "table" and own.busy.k == "attract" then return true end
	for _, r in ipairs(type(own.queue) == "table" and own.queue or {}) do
		if type(r) == "table" and r.k == "attract" then return true end
	end
	return false
end

-- The attraction tool's quote (industry_closure/attract_tool.script.lua,
-- on the map): param = { town, type } (town nil: the mouse is on no
-- town; the cost and the wait still told). Every reason that stops it, in
-- the player's words, for the tooltip (D-20261117-45): the type not
-- buildable this year, no demand or use for it on the map, the wait, the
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
		-- no demand or use on the map (D-20261119-10): the build menu greys
		-- the item with the same words; the cargo of all the type's
		-- constructions, as the slot asks (attract_tool.slots)
		local why = attract.demandReason({ tag = tag, outs = list[1].outs, made = attract.outsOf(list) }, world.demand(), t)
		if why then
			q.noDemand = true
			reasons[#reasons + 1] = why
		end
	end
	local left = cooldown.remaining(own.attracted_at, engine.gameTime(), ctx.options.attract_cooldown)
	if left > 0 then
		q.waitMs = left
		q.waitText = waitText(t, left)
		reasons[#reasons + 1] = q.waitText
	end
	if not enough then reasons[#reasons + 1] = panel.fill(t.tip_poor, q.shortText or q.costText) end
	if attractPending(own) then
		q.pending = true
		reasons[#reasons + 1] = t.tip_pending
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
	local key = ({ closed = "res_closed", attracted = "res_attracted", poor = "res_poor", noplace = "res_noplace", upgrading = "res_upgrading", cooldown = "res_cooldown" })[last.r]
	if not key then
		if last.r == "player" or last.r == "manual" or last.r == "protected" then return { text = tr("why_" .. last.r) } end
		key = "res_failed"
	end
	return { text = panel.fill(tr(key), last.cost and moneyText(last.cost) or "") }
end

F.gui = {
	handleEvent = function(ctx, _src, _id, name, param)
		if (name == EV_QUOTE_CLOSE or name == EV_QUOTE_TOOL) and mapEditor() then return nil end
		if name == EV_QUOTE_CLOSE then return quoteClose(ctx, param) end
		if name == EV_QUOTE_TOOL then return quoteTool(ctx, param) end
		if name == EV_RESULT then return result(ctx, param) end
		return nil
	end,
}

return F
