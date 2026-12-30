-- The development test tools (off by default): the tests kept in the
-- release for development, all behind this one switch (dev_tests/switch.lua):
-- - industry_upgrades.stock_test: the stock limit test (stock_test.lua),
-- - industry_window.show: an industry's window opened and scrolled to the
--   upgrades' cards, for an automated in-game test's frames
--   (industry_upgrades/show_test.lua),
-- - aom_store.open { depot } / aom_store.close: vanilla's vehicle shop
--   opened for a depot through its own "buyVehicles" (and closed), for an
--   automated in-game test's frames of vehicle_emissions' shop rows
--   (vehicle_emissions/store_test.lua); aom_store.state logs its record
--   with the tools off as well,
-- - aom_window.show with tab / page / from / open / record, or a decade with from /
--   open: the test views; aom_window.show
--   with { event = "strawberries", test = true }: the strawberry event's
--   window at any time (aom_window/events.lua), nothing marked seen,
-- - aom_window.show with { hint = key, test = true }: a rule hint's window
--   at any time (aom_window/hints.lua), nothing marked seen;
--   aom_window.hint_reset / hints_set: a hint's seen mark cleared, the
--   hints' switch set; aom_window.seen_test: the welcome, the decade due,
--   an event or an extra edition and a hint marked seen as closing them
--   would (handed to the game script by the AoM button, as below),
-- - the AoM window's and the era popup's line per fold click,
-- - strawberries.place / strawberries.demand, and its town window card
--   (with its own developer setting as well),
-- - emission_factors' test factor and passenger_speed_xp's "full" method
--   (their own settings, effective only with this one on).
-- - price_index's booking probe (a log line on the cost bookings for a
--   few months after a load).
-- - industry_upgrades.workers_test: N workers' arrivals made up at an
--   industry (the workers script's, industry_upgrades/workers_script.lua
--   M.TEST_EV), sent as a game script event (script-event, id
--   hummer_age_of_mobility), as the test maps have no lines.
-- - industry_spawn_weights.probe (vanilla's placement asked, nothing
--   built) and that feature's developer setting "weights".
--   Fired as a react event it is handed to the game script by the AoM
--   button (switch.RELAYED / relay).
-- - industry_closure.attract_dialog / attract_confirm (the attraction's
--   confirmation opened for a town and its button pressed, react events
--   the AoM button hears) and industry_closure.attract_skip (the wait and
--   the next attraction's time limit skipped; handed to the game script
--   as above).
-- - industry_unlock.report_test (the town pyramid, the unlocks and every
--   town's slots in one log line) and industry_unlock.raise_test (the
--   pyramid one step higher, its unlock at the next month's look), and
--   industry_unlock.level_test ({ town, level }: a town's level raised
--   through base's own experience event), sent as game script events.
-- - heritage_train's test events heritage_train.add_months ({ id, months }),
--   heritage_train.place and heritage_train.reset, sent as game script events, and
--   heritage_train.petition_test ({ act = "open" / "keep" / "force" /
--   "close" }), a react event: the petition's clicks.
-- - expo's test events expo.offer ({ town }), expo.opens_in and
--   expo.closes_in ({ months }), expo.finish_site and expo.allow_cars
--   ({ on }), sent as game script events, and expo.offer_test ({ act =
--   "open" / "accept" / "decline" / "close", sample }), a react event: the
--   offer's window and its clicks. Each with kind, which event it is for;
--   the papers are aom_window.show's ({ event = "expo_open" ..., test =
--   true, values }) (docs/expo_ingame.md).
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
	ja = table.concat({
		"開発用です。試験用のイベント・ログ・設定を有効にします。",
		"ふだんのプレイでは、オフのままにしてください。",
	}, "\n"),
	en = table.concat({
		"For development. Enables test events, logs and settings.",
		"Leave it off for normal play.",
	}, "\n"),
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
