-- Rule hints (D-20261122-07): a small window that tells, in a few lines,
-- a rule AoM changed from vanilla at the moment it starts to matter (the
-- player's first rail depot: the express fare; the first shipyard: the
-- ships' rules), instead of one long rule text up front. Once per save and
-- hint; the player can turn them off (the welcome page's check, the
-- window's "Don't show again"), saved in aom_window's slice (hintsOn, and
-- hints = { [key] = true } for the ones closed). The mod setting only gives
-- a new game its first hintsOn (the game script copies it once): a mod
-- setting cannot change in a running game.
-- Plain data, no api, no react (testable alone).
local text = require "hummer_age_of_mobility::/core/text.lua"

local M = {}

local function readable(t) return type(t) == "table" end

-- Every text of the hints, in one table, so the writers (aom-text) find
-- and replace them in one place. F.strings takes them
-- as "hint_<key>" (aom_window.lua), so a translation file can carry them.
M.TEXTS = {
	-- the window
	title = { ja = "ルールのヒント", en = "Rule hint" },
	ok = { ja = "OK", en = "OK" },
	never = { ja = "今後は出さない", en = "Don't show again" },
	-- the check on the welcome page's last page, and the line under it
	-- (check_note and setting_tip name both depots the hints start at)
	check = { ja = "ルールのヒントを出す", en = "Show rule hints" },
	check_note = {
		ja = "鉄道の車庫と船舶格納庫を、それぞれ最初に建てたときに、バニラと違う決まりを短く出します。",
		en = "When you build your first rail depot, and your first ship depot, a short note shows a rule that differs from vanilla.",
	},
	-- the mod setting (a new game's first state only)
	setting = { ja = "ルールのヒント", en = "Rule hints" },
	setting_tip = {
		ja = "新しいゲームを始めるときに、ルールのヒントをオンにするかを決めます。ヒントは、鉄道の車庫と船舶格納庫をそれぞれ最初に建てたときに出る、バニラと違う決まりの短い説明です。始めた後は、この設定ではなく、AoM ウィンドウの「はじめに」の「どこを見ればよいか」のページのチェックで切り替えます。",
		en = "Whether a new game starts with rule hints on. A hint is a short note on a rule that differs from vanilla, shown when you build your first rail depot and your first ship depot. Once the game has begun, this setting no longer changes it: use the check on the \"Where to look\" page of \"Getting started\" in the AoM window.",
	},
	-- the rail hint (express_fare's rules)
	rail_heading = { ja = "速い列車には特急料金", en = "Express fares for fast trains" },
	rail_1 = {
		ja = "鉄道の路線は、毎月、走行時の平均速度で認定されます。",
		en = "Every month, each railway line is rated by its average running speed.",
	},
	rail_2 = {
		ja = "特急の基準以上なら「特急」、急行の基準以上なら「急行」になり、乗客全員の運賃に割増が付きます。",
		en = "At or above the limited express threshold a line is a limited express, at or above the express threshold an express; either way every passenger's fare gets a surcharge.",
	},
	rail_3 = {
		ja = "特急の基準は時代とともに上がります。届かなくなったら、停車駅を減らすか、速い新型の車両に入れ替えましょう。",
		en = "The limited express threshold rises with the era; when a line falls short, cut its stops or move it to faster new trains.",
	},
	rail_4 = {
		ja = "路線ウィンドウの「特急料金」のセクションで、今の認定・基準・割増率が見られます。",
		en = "The line window's \"Express fare\" section shows the line's rating, the thresholds and the surcharge.",
	},
	-- the ship hint (ship_rework's rules)
	ship_heading = { ja = "大きい船は割安、ただし港で長く止まる", en = "Big ships are cheap to run but slow in port" },
	ship_1 = {
		ja = "貨物船とタンカーの積載量は、その時代の実際の船に合わせて直してあります。港での積み下ろしは、積載量の多い船ほど時間がかかります。同じ大きさなら、何でも積める貨物船の多くは遅く、積むものが決まった船は速く済みます。",
		en = "Cargo ships and tankers carry what the real ships of their era did. The more a ship carries, the longer it spends loading and unloading in port; for the same size, most ships that take almost anything are slow and ships built for one cargo are quick.",
	},
	ship_2 = {
		ja = "速い船ほど運行費が高く、大きい船ほど運ぶ量あたりの運行費が安くなります。",
		en = "Faster ships cost more to run; bigger ships cost less per unit carried.",
	},
	ship_3 = {
		ja = "漁場に着けるのは、小型船だけです。魚には、港での積み下ろしが速い漁船が向いています。",
		en = "Only small ships can berth at fishing grounds. Fishing boats load and unload quickly, so they suit fish best.",
	},
	ship_4 = {
		ja = "1966年から、港にコンテナヤードを建てられます。そこでは、大型船の商品貨物の積み下ろしが速くなります。",
		en = "From 1966 you can add a container yard to a port, where large ships load and unload goods cargo faster.",
	},
	ship_5 = {
		ja = "路線を作るときは、停留所として、コンテナヤードと、相手の港の大型船の乗り場を選んでください。",
		en = "When you make the line, pick the container yard and a large-ship berth at the other port as its stops.",
	},
}

-- the depots' transport modes (api.type.enum.TransportMode names): a
-- depot's VEHICLE_DEPOT.transportModes, indexed by the enum's value, as
-- base's HUD reads it (entity_window_hud.tl). Its carrier is not used: it
-- read OTHER for every depot in the game.
local RAIL = { "TRAIN", "ELECTRIC_TRAIN" }
local WATER = { "SHIP", "SMALL_SHIP" }

-- The hints, a row each: what starts it (trigger: "depot", the player's
-- first depot of these modes), the feature it tells about (off: the hint
-- is not shown; nil: none), its heading and lines (keys of M.TEXTS);
-- enabled = false keeps a row that must not be shown yet (its rules are
-- not in the mod: the test event still opens it, to see the window). A
-- new hint is one more row here and in M.ORDER.
M.LIST = {
	rail = { trigger = "depot", modes = RAIL, feature = "express_fare", heading = "rail_heading", lines = { "rail_1", "rail_2", "rail_3", "rail_4" } },
	ship = { trigger = "depot", modes = WATER, feature = "ship_rework", heading = "ship_heading", lines = { "ship_1", "ship_2", "ship_3", "ship_4", "ship_5" } },
}
-- the order two due hints open in (one at a time)
M.ORDER = { "rail", "ship" }

function M.valid(key) return type(key) == "string" and M.LIST[key] ~= nil end

-- F.strings key of a text
function M.stringKey(k) return "hint_" .. k end

-- every text as { "hint_<key>" = { ja, en } }, for aom_window's F.strings
function M.strings()
	local out = {}
	for k, t in pairs(M.TEXTS) do out[M.stringKey(k)] = { ja = t.ja, en = t.en } end
	return out
end

-- The hints that may still come, in order: shown at all (not enabled =
-- false), hints on (on == true: the
-- save's switch; nil, before the game script copied the setting, is not
-- on), the hint's feature on (isOn(id) == true) or none, and neither the
-- save (seenGame) nor this GUI session (seenGui: shown, not closed yet)
-- has it. Empty: nothing to look for (the depots are not counted then).
function M.needed(isOn, on, seenGame, seenGui)
	local out = {}
	if on ~= true then return out end
	seenGame = readable(seenGame) and seenGame or {}
	seenGui = readable(seenGui) and seenGui or {}
	for _, key in ipairs(M.ORDER) do
		local h = M.LIST[key]
		local featureOn = h.feature == nil or (type(isOn) == "function" and isOn(h.feature) == true)
		if h.enabled ~= false and featureOn and not seenGame[key] and not seenGui[key] then out[#out + 1] = key end
	end
	return out
end

-- The first hint due: needed (M.needed's list) and its trigger met
-- (found[key], the player's depots counted)
function M.due(needed, found)
	found = readable(found) and found or {}
	for _, key in ipairs(readable(needed) and needed or {}) do
		if found[key] == true then return key end
	end
	return nil
end

-- the length of an engine list (a userdata vector or a table); 0 when it
-- cannot be read
local function len(v)
	if v == nil then return 0 end
	local ok, n = pcall(function() return #v end)
	return ok and tonumber(n) or 0
end

-- Whether depot (a VEHICLE_DEPOT component) counts for hint key: a depot
-- with a track or water connection (in or out nodes; base's line manager
-- lists the player's depots with the same test, manager_window.tl: the
-- maintenance buildings, which carry the component too, have none) taking
-- one of the hint's modes. enum: api.type.enum.TransportMode. Never raises.
function M.depotIs(key, depot, enum)
	local h = M.LIST[key]
	if not h or h.trigger ~= "depot" or depot == nil or enum == nil then return false end
	local ok, nodes = pcall(function() return len(depot.inNodes) + len(depot.outNodes) end)
	if not ok or nodes == 0 then return false end
	local okM, modes = pcall(function() return depot.transportModes end)
	if not okM or modes == nil then return false end
	for _, name in ipairs(h.modes) do
		local okV, v = pcall(function() return enum[name] end)
		if okV and v ~= nil then
			local okT, on = pcall(function() return modes[v] end)
			if okT and on == true then return true end
		end
	end
	return false
end

-- The hint's window as data: { hint, title (the title bar), heading,
-- lines, bullet (the lines' head, core/text.lua bullet), ok, never, test }.
-- tr(key, fallback): the text in the player's language (text.get on
-- aom_window's F.strings); lang: that language. test: opened by the test
-- event (marks nothing). nil for an unknown hint.
function M.popup(key, tr, test, lang)
	if not M.valid(key) then return nil end
	local h = M.LIST[key]
	local function t(k) return tr(M.stringKey(k), M.TEXTS[k]) end
	local lines = {}
	for _, k in ipairs(h.lines) do
		local s = t(k)
		if type(s) == "string" and s ~= "" then lines[#lines + 1] = s end
	end
	return { hint = key, title = t("title"), heading = t(h.heading), lines = lines, bullet = text.bullet(lang), ok = t("ok"), never = t("never"), test = test == true or nil }
end

return M
