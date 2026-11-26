-- The development test tools (off by default): the tests kept in the
-- release for development, all behind this one switch (dev_tests/switch.lua):
-- - industry_upgrades.stock_test: the stock limit test (stock_test.lua),
-- - industry_window.show: an industry's window opened and scrolled to the
--   upgrades' cards, for an automated in-game test's frames
--   (industry_upgrades/show_test.lua),
-- - aom_window.show with tab / page / from / open, or a decade with from /
--   open: the test views; aom_window.show
--   with { event = "strawberries", test = true }: the strawberry event's
--   window at any time (aom_window/events.lua), nothing marked seen,
-- - aom_window.show with { hint = key, test = true }: a rule hint's window
--   at any time (aom_window/hints.lua), nothing marked seen;
--   aom_window.hint_reset / hints_set: a hint's seen mark cleared, the
--   hints' switch set; aom_window.seen_test: the welcome, the decade due
--   and a hint marked seen as closing them would (handed to the game
--   script by the AoM button, as below),
-- - the AoM window's and the era popup's line per fold click,
-- - strawberries.place / strawberries.demand, and its town window card
--   (with its own developer setting as well),
-- - emission_factors' test factor and passenger_speed_xp's "full" method
--   (their own settings, effective only with this one on).
-- - price_index's booking probe (a log line on the cost bookings for a
--   few months after a load).
-- - industry_spawn_weights.probe (vanilla's placement asked, nothing
--   built) and that feature's developer setting "weights".
--   Fired as a react event it is handed to the game script by the AoM
--   button (switch.RELAYED / relay).
-- Not behind it: aom_window.hide, the test hide (aom_window/window.script.lua
-- hideAll). It only closes the AoM windows, marking nothing, so an
-- automated in-game test on a map loaded without the tools can still clear
-- the screen for its frames.
-- The feature itself only answers the react side's question (EV_READ):
-- while it is off its hooks do not run, so nothing answers. The react side
-- goes by the game script's record first (aom_window's TICK, switch.guiOn)
-- and takes this answer last: alone it read "off" for the test events an
-- outside tool sent with the switch on (2026-11-18).
local switch = require "hummer_age_of_mobility::/features/dev_tests/switch.lua"

local F = {}

F.id = "dev_tests"
F.name = { ja = "開発用の試験の機能", en = "Development test tools" }
F.description = {
	ja = "開発用。外部の道具から送る試験用のイベント（AoM ウィンドウの試験の表示、産業の在庫の試験、いちごの手動の配置など）、試験用のログ（折りたたみのクリックごとの行、読み込み後の費用の記録の調べ）、各機能の開発用の設定（排出の係数の試験、乗客の経験値の全数計算、いちごの町ウィンドウのセクション）を有効にします。ふだんのプレイではオフのままにしてください。",
	en = "Development only. Enables the test events sent from outside tools (the AoM window's test views, the industry stock test, placing strawberries by hand, ...), the test log lines (one per fold click, the check of the cost bookings after a load) and the features' development settings (the emission factor test, the full passenger experience count, the strawberry town window section). Leave it off for normal play.",
}
F.defaultEnabled = false

F.gameScript = {
	-- a GUI event (fireGuiScriptEvent) reaches guiHandleEvent only when its
	-- name is subscribed on the engine side (aom_window's EV_READ)
	events = { switch.EV_READ },
	handleEvent = function(_ctx, _src, _id, _name, _param)
		return nil
	end,
}

F.gui = {
	handleEvent = function(_ctx, _src, _id, name, _param)
		if name == switch.EV_READ then return { on = true } end
		return nil
	end,
}

return F
