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
	ja = table.concat({
		"マップの文化圏（欧州・北米・日本）を決めます。",
		"期待速度や住民の公害の感度が上がる時期は、文化圏で変わります。",
		"10年ごとに、その時代の交通の出来事を紹介します。",
		"オフだと、期待速度と公害の感度は、欧州の時期に上がります。",
		"詳しくは、AoM ウィンドウの「時代と文化圏」タブで見られます。",
	}, "\n"),
	en = table.concat({
		"Sets the map's cultural region: Europe, North America or Japan.",
		"It decides when the expected speed and residents' pollution sensitivity rise.",
		"Every ten years, an era introduction presents the transport events of that time.",
		"When off, both rise at Europe's pace.",
		"See the \"Era & region\" tab of the AoM window for details.",
	}, "\n"),
}
F.defaultEnabled = true

F.params = {
	{
		key = "region",
		name = { ja = "文化圏", en = "Cultural region" },
		tooltip = {
			ja = "「自動」にすると、マップの町の名前のリストから決める。",
			en = "Auto follows the map's name list (where town names come from).",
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
			ja = "新しい年代になったとき、時代紹介を専用のポップアップで開くか、バニラの通知で出すか。最初の文化圏の解説は「出さない」以外なら通知で出る。この設定がどの値でも、文化圏は記録する。1900年代から今の年代までの紹介は、AoM ウィンドウの「時代と文化圏」タブの年代ボタンを押すと開く。",
			en = "Whether each new decade opens a dedicated era-introduction popup or comes as a vanilla notification. The first cultural region explanation comes as a notification unless this is Off. The cultural region is recorded either way. The introduction of every decade from the 1900s to the current one opens from the decade buttons on the AoM window's \"Era & region\" tab.",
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
