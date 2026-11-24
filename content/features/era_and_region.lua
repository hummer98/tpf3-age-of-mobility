-- Region preset (social model) and era: the base the expected speed,
-- pollution sensitivity and historical events read. The region is decided
-- once per save (setting, or the map's name list) and kept in the state, so
-- a later change of the mapping or of the mod does not flip a running
-- game; a change of the setting is announced and blended in over a few
-- years. Every new decade (1900, 1910, ...) is introduced once: recorded
-- as s.pending for the AoM window (aom_window opens it), a notification, or
-- both (setting "notices", logic.noticeMode).
-- Other features: region.current(slice) / region.mix(slice, year) on this
-- feature's slice (features/era_and_region/region.lua).
local engine = require "hummer_age_of_mobility::/core/engine.lua"
local logic = require "hummer_age_of_mobility::/features/era_and_region/logic.lua"
local region = require "hummer_age_of_mobility::/features/era_and_region/region.lua"
local texts = require "hummer_age_of_mobility::/features/era_and_region/texts.lua"

local F = {}

F.id = "era_and_region"
F.name = { ja = "時代と文化圏", en = "Era and cultural region" }
F.description = {
	ja = "欧州・北米・日本（文化圏）を決めてセーブに記録し、10年ごとに時代の紹介を出す（時代紹介の専用のポップアップか通知）。期待速度や住民の公害の感度などの文化圏・時代の値はこの記録を参照する（期待速度は文化圏で上がる時期が違い、1990年代までにどの文化圏も同じ値。公害の感度は2010年代までにどの文化圏も現代の水準）。経済の数値は動かさない。",
	en = "Picks the cultural region (Europe, North America, Japan), records it in the save and introduces each new decade (in a dedicated era popup or as a notification). Cultural region and era values such as the expected speed and residents' pollution sensitivity read this record (the expected speed rises at different times in each cultural region and is the same everywhere by the 1990s; the pollution sensitivity reaches the modern level everywhere by the 2010s). Changes no economic numbers.",
}
F.defaultEnabled = true

F.params = {
	{
		key = "region",
		name = { ja = "文化圏", en = "Cultural region" },
		tooltip = {
			ja = "自動はマップの町の名前リストから決める。セーブの途中で変えると通知が出る。期待速度は次の月から新しい文化圏の値になり、公害の評価は数年かけて新しい文化圏へ移る。",
			en = "Auto follows the map's name list (where town names come from). Changing it in a running save is announced: the expected speed takes the new cultural region's values from the next month, and the pollution rating moves to the new cultural region over a few years.",
		},
		values = {
			{ value = "auto", ja = "自動（名前リストから）", en = "Auto (from the name list)" },
			{ value = "europe", ja = "欧州", en = "Europe" },
			{ value = "north_america", ja = "北米", en = "North America" },
			{ value = "japan", ja = "日本", en = "Japan" },
		},
		default = 1,
	},
	{
		key = "notices",
		name = { ja = "時代紹介の出し方", en = "Era introductions" },
		tooltip = {
			ja = "新しい年代になったとき、時代紹介を専用のポップアップで開くか、バニラの通知で出すか。最初の文化圏の解説は「出さない」以外なら通知で出る。文化圏の記録と、設定を変えたときの通知はどの値でも行う。これまでの年代の紹介は、AoM ウィンドウの「時代と文化圏」タブの年代ボタンから読み直せる。",
			en = "Whether each new decade opens a dedicated era-introduction popup or comes as a vanilla notification. The first cultural region explanation comes as a notification unless this is Off. The cultural region is recorded, and a setting change announced, either way. Past decades' introductions can be reread from the decade buttons on the AoM window's \"Era & region\" tab.",
		},
		-- index 1 and 2 keep what "Show" / "Hide" were before (saves keep
		-- the index): shown, now in the era popup, and off
		values = {
			{ value = "window", ja = "専用のポップアップで開く", en = "Open the era popup" },
			{ value = "off", ja = "出さない", en = "Off" },
			{ value = "both", ja = "ポップアップと通知", en = "Popup and notification" },
			{ value = "notification", ja = "通知だけ", en = "Notification only" },
		},
		default = 1,
	},
}

-- the notices' texts and the notification type's name, for strings.json
F.strings = texts.strings(region.NAMES)
-- the run-time lines' pieces, for the translation files (texts.lua)
F.runtimeStrings = texts.runtimeStrings()

-- the last decade line and the game time it was written at: one line per
-- load and per change (a load in the same Lua state sends the clock back),
-- so a missing era introduction can be told from the log (2026-11-16)
local lastLine, lastLineAt = nil, nil

F.gameScript = {
	stateVersion = 1,
	-- region and decade are filled on the first update, where api is there
	init = function(_ctx)
		return {}
	end,
	update = function(ctx, _dt)
		if not logic.due(engine.gameTime()) then return end
		local y = logic.year()
		if not y then return end
		local s = ctx.state:get()
		-- an unreadable state looks like a save with no region yet, and
		-- nothing recorded here would be written: the region notice would
		-- go out again on every look of this worker
		if ctx.state:broken() then return end
		local changed = logic.decideRegion(ctx, s, y)
		if logic.checkDecade(ctx, s, y) then changed = true end
		if logic.settle(s, y) then changed = true end
		if changed then ctx.state:set(s) end
		local now = engine.gameTime()
		if now ~= nil and lastLineAt ~= nil and now < lastLineAt then lastLine = nil end
		lastLineAt = now
		local p = type(s.pending) == "table" and tonumber(s.pending.decade) or nil
		local line = "decade record " .. tostring(s.decade or "none") .. " (pending " .. (p and tostring(p) or "none") ..
			", notices=" .. tostring(logic.noticeMode(ctx.options)) .. ", region " .. tostring(s.region or "none") .. ")"
		if line ~= lastLine then
			lastLine = line
			ctx.log.info(line)
		end
	end,
}

return F
