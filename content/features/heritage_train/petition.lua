-- The petition for the heritage train as plain data: what its window says
-- (petition_window.lua, petition_ui.lua) and the row of the AoM window's era
-- tab while the choice waits. No game call in here: what is read comes in
-- (heritage_train.lua).
--
-- The texts are agreed on word for word, in both languages: a change of one
-- is asked about first.
local logic = require "hummer_age_of_mobility::/features/heritage_train/logic.lua"
local text = require "hummer_age_of_mobility::/core/text.lua"
local width = require "hummer_age_of_mobility::/features/aom_window/text_width.lua"

local M = {}

local ID = "heritage_train"
M.UI_ID = "hummer_age_of_mobility"
-- the window -> the game script, as commands: { how = "keep" / "force",
-- falls = whether it told of the fall in reputation }; closed by the player;
-- whether the town's reputation can fall is to be looked at again
M.CHOOSE = "heritage_train.choose"
M.SEEN = "heritage_train.seen"
M.LOOK = "heritage_train.look"
-- the window -> the GUI script (fireGuiScriptEvent): what to show; whether
-- it is open ({ open })
M.READ = "heritage_train.petition_read"
M.STATE = "heritage_train.petition_state"
-- the GUI script -> the window (fireReactEvent), every second while there is
-- a choice: { due (it is to open by itself), open (it is thought open),
-- devTests (the test tools' switch) }; an open one reads again
M.SHOW = "heritage_train.petition_show"
-- by hand (dev_tests), a react event: { act = "open" / "keep" / "force" /
-- "close" }, as the row's button, the window's buttons and its x
M.TEST = "heritage_train.petition_test"

M.STRINGS = {
	petition_title = { ja = "署名運動", en = "Petition" },
	petition_head = { ja = "あの列車を残してほしい", en = "Please save that train" },
	petition_sub = { ja = "{1}で署名運動", en = "A petition in {1}" },
	petition_body = {
		ja = "路線「{1}」を{2}年走り続けた列車が、役目を終えました。{3}の人々が、保存を求める署名を集めています。",
		en = "A train that ran on the line \"{1}\" for {2} years has been retired. The people of {3} are collecting signatures to have it preserved.",
	},
	petition_keep = { ja = "保存する（{1}）", en = "Preserve it ({1})" },
	petition_keep_note = {
		ja = "記念展示を好きな場所に1つ設置できます。最寄りの町は、評判が1.5倍の速さで回復し、経験値が5%増えます。",
		en = "You can place one heritage display wherever you like. In the nearest town, your reputation recovers 1.5 times as fast, and the town gains 5% more experience.",
	},
	petition_poor = { ja = "資金が足りません（{1}が必要です）。", en = "Not enough money ({1} needed)." },
	petition_force = { ja = "売却を強行する", en = "Go through with the sale" },
	petition_force_note = { ja = "{1}の評判が0%になります。", en = "Your reputation in {1} drops to 0%." },
	petition_later = {
		ja = "閉じても、AoMウィンドウの「時代と文化圏」タブから選び直せます。",
		en = "You can close this window and choose later from the \"Era & region\" tab of the AoM window.",
	},
	row_choice = { ja = "{1}で、列車の保存を求める署名運動が起きています。", en = "A petition in {1} is calling for a train to be preserved." },
	row_button = { ja = "選ぶ", en = "Choose" },
	row_place = { ja = "記念展示を設置できます。建設メニューから選んでください。", en = "You can now place the heritage display. Select it in the build menu." },
}

-- the page's width (paper.css.lua INNER) and the size the names stand in on
-- it (annotation, base's gui/main/font_scaling.css.lua)
M.NAME_W = 524
M.NAME_PX = { small = 12, medium = 15, large = 17 }

local function words(lang)
	return function(key, ...) return text.fill(text.runtime(ID, key, M.STRINGS[key], lang), ...) end
end

local function str(v) return type(v) == "string" and v ~= "" and v or nil end

-- whether the slice has a choice that can be asked (its train is in it)
function M.waits(s)
	return type(s) == "table" and s.phase == "choice" and type(s.train) == "table" and type(s.given) == "table"
		and str(s.train.townName) ~= nil and str(s.train.lineName) ~= nil
end

-- what keeping the train costs: fixed when it was given up
function M.price(s)
	local v = tonumber(s.given.price)
	return v and v == v and v > 0 and v < math.huge and v or 0
end

-- The row on top of the era tab: { text, button (nil: none) }; nil for none
function M.row(s, lang)
	local w = words(lang)
	if M.waits(s) then return { text = w("row_choice", s.train.townName), button = w("row_button") } end
	if type(s) == "table" and s.phase == "place" then return { text = w("row_place") } end
	return nil
end

-- What the window shows. s: the slice (M.waits); input: { lang, font (the
-- player's text size), money (the price as text), enough (whether it can be
-- paid), falls (whether the reputation will fall), date, vehicle, picture
-- (nil: none), tab (whether the AoM window is there to choose from later) }
function M.view(s, input)
	local w, town = words(input.lang), s.train.townName
	local function name(v) return width.fit(str(v), input.lang, M.NAME_PX[input.font] or M.NAME_PX.large, M.NAME_W) end
	return {
		title = w("petition_title"), sub = w("petition_sub", town), head = w("petition_head"),
		date = input.date, vehicle = name(input.vehicle), line = name(s.train.lineName), picture = str(input.picture),
		body = w("petition_body", s.train.lineName, logic.years(s.train), town),
		keep = { text = w("petition_keep", input.money), enabled = input.enough == true,
			why = input.enough ~= true and w("petition_poor", input.money) or nil, note = w("petition_keep_note") },
		force = { text = w("petition_force"), falls = input.falls == true, note = input.falls == true and w("petition_force_note", town) or nil },
		later = input.tab and w("petition_later") or nil,
		-- for the window's own use: a press under way, and how many were
		-- refused so far (heritage_train.lua answer)
		asked = s.ask ~= nil, refused = tonumber(s.refusals) or 0,
	}
end

return M
