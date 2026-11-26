-- Switch and setting of the time measurement in the core (core/perf.lua):
-- the core reads opts.perf_meter on every engine call. Off by default, a
-- development setting like dev_tests (D-20261119-19): the months go to the
-- telemetry mod only, which players do not have. On, one measured call
-- costs two clock reads and a table update (0.4-0.55 us in game, the load
-- line "perf ... cost=").
--
-- The hooks here carry the GUI's numbers to the game script's state, the
-- one place the telemetry (another mod) can read: a GUI Lua state shares
-- nothing with another mod's scripts that is known to work, and the
-- sandbox has no rawget (the shared table was not read, 2026-11-16). The
-- GUI sends its closed months and the load's report (from the load
-- marker) as one script event when there is something to send; the game
-- script keeps them in this feature's slice: { gui = months, load = report }.
local perf = require "hummer_age_of_mobility::/core/perf.lua"

local F = {}

F.id = "perf_meter"
F.name = { ja = "処理時間の計測", en = "Processing time meter" }
F.description = {
	ja = "開発用。重さを調べるために、機能ごと・処理の種類ごと（ゲームスクリプトの更新・イベント、GUI の更新・イベント、ウィンドウのセクション、読み込み時の変更）に、ゲームの月ごとの回数・合計時間・最長時間をメモリで集計します。集計は画面には出ず、ゲームの動きも変えません。ゲームスクリプトの集計は直近3か月分をセーブ（AoM の state）に入れます（オフにすると消えます）。ふだんのプレイではオフのままにしてください。",
	en = "Development only. To look into slowdowns, sums in memory, per feature and kind of call (game script update / events, GUI update / events, window sections, load-time modifiers), the calls, total and longest time of each game month. Nothing is shown in game and nothing in how the game runs changes; the game script's last 3 months are kept in the save (AoM's state; removed when switched off). Leave it off for normal play.",
}
F.defaultEnabled = false

F.params = {
	{
		key = "detail",
		name = { ja = "細かい計測", en = "Detailed measuring" },
		tooltip = {
			ja = "オン: 2 ms を超えた呼び出しを1回ずつログに書き（月に50行まで）、ゲームスクリプトの集計を月の途中でも（ワーカーごとに約250回の呼び出しに1回）セーブの state に渡します。その分 state の書き戻しが増えるので、調べるときだけオンに。オフ: 月ごとの集計だけ。",
			en = "On: each call over 2 ms is logged (up to 50 lines a month), and the game script hands its sums to the saved state during the month too (about once per 250 calls of a worker, each a write of the whole state: on only while looking into something). Off: monthly sums only.",
		},
		values = {
			{ value = false, ja = "オフ", en = "Off" },
			{ value = true, ja = "オン", en = "On" },
		},
		default = 1,
	},
}

local EVENT = "perf_meter.gui"
-- GUI calls between looks for something to send (the months close in the
-- core every PERF_CHECK_EVERY calls); with detail on the running month goes
-- along every DETAIL_SEND_EVERY calls (about 10 s at 60 fps). A packet not
-- seen in the game state RESEND_EVERY calls after it went is sent again:
-- a command can be lost without an error (the game script not subscribed
-- yet after a load, as price_index's ledger learned).
local SEND_EVERY = 30
local DETAIL_SEND_EVERY = 600
local RESEND_EVERY = 600

F.gameScript = {
	stateVersion = 1,
	events = { EVENT },
	-- { sid, seq: the last packet taken (sid = the GUI's load), gui =
	-- months, load = the load report (at = os.time the GUI read it),
	-- clock, calibUs, resUs, via }. A packet seen twice (a resend, or an
	-- event that reached two workers) is not added again.
	handleEvent = function(ctx, _src, _id, name, param)
		if name ~= EVENT or type(param) ~= "table" then return nil end
		local s = ctx.state:get()
		local seq = tonumber(param.seq) or 0
		if param.sid ~= nil and s.sid == param.sid and seq <= (tonumber(s.seq) or 0) then return nil end
		s.sid, s.seq = param.sid, seq
		s.gui = perf.mergeMonths(s.gui, param.months)
		if type(param.load) == "table" then s.load = param.load end
		s.clock, s.calibUs, s.resUs, s.via = param.clock, param.calibUs, param.resUs, param.via
		ctx.state:set(s)
		return nil
	end,
	-- switched off: the GUI's months and the load report leave the save, as
	-- the game script's core.perf does
	onDisable = function(ctx)
		ctx.state:set({})
	end,
}

-- GUI: one Lua state, so module locals are the GUI's own (new each load)
local guiCalls = 0
local sendWarned = false
local sid = nil
local seq = 0
local pending = nil

local function send(ctx, p)
	p.sentAt = guiCalls
	local ok, err = pcall(function()
		api.cmd.sendCommand(api.cmd.makeScriptingSendEventCmd("", "hummer_age_of_mobility", EVENT, p))
	end)
	-- kept as pending either way: tried again after RESEND_EVERY
	if not ok and not sendWarned then
		sendWarned = true
		ctx.log.warn("GUI times not sent (tried again later): " .. tostring(err))
	end
end

-- the game state has taken the pending packet
local function taken(ctx)
	local okG, slice = pcall(function() return ctx.gameState and ctx.gameState:get() end)
	return okG and type(slice) == "table" and slice.sid == sid and (tonumber(slice.seq) or 0) >= pending.seq
end

F.gui = {
	update = function(ctx)
		guiCalls = guiCalls + 1
		if guiCalls % SEND_EVERY ~= 0 then return nil end
		if pending then
			if taken(ctx) then
				pending = nil
			elseif guiCalls - pending.sentAt >= RESEND_EVERY then
				send(ctx, pending)
			end
			return nil
		end
		local p = perf.guiPacket(perf.isDetail() and guiCalls % DETAIL_SEND_EVERY == 0)
		if p == nil then return nil end
		if sid == nil then sid = string.format("%d-%d", os.time(), math.random(1, 1000000000)) end
		seq = seq + 1
		p.sid, p.seq = sid, seq
		pending = p
		send(ctx, p)
		return nil
	end,
}

return F
