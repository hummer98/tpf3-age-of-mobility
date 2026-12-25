-- Ship rework: one sentence added after vanilla's description of the ships
-- whose role the mod changes, so the store says what changed: the three
-- container ships (goods cargo only, table.lua's goods_only rows; stage 2,
-- words approved on 2026-11-23), and, with the roles by the speed in port
-- (D-20261124-09, words approved on 2026-11-24), the bulk-only Votrans
-- Towboat Cargo, the five general cargo ships that are slow in port and
-- the three fishing boats. The five share one sentence, as do the three
-- boats, so a translator translates each once.
--
-- How: the .mdl's description is _("VEHICLE_SHIP_..._DESCRIPTION"), and _
-- runs when the file is read, so the loadModel modifier gets the text in
-- the player's language (a published mod, tf3_buy_industries, appends to a
-- construction's description the same way). The sentence comes from
-- strings.json by the feature's key (text.get), in the same language, and
-- goes after vanilla's: with no space in Japanese and Chinese (they put
-- none between sentences), in any other language with one space.
-- Called by apply.loadModel, which is
-- installed only while ship_rework is on: off, nothing is added.
local text = require "hummer_age_of_mobility::/core/text.lua"
local cargo = require "hummer_age_of_mobility::/features/ship_rework/cargo.lua"

local M = {}

-- by the model's file name (table.lua's row file or id) -> its key
M.KEYS = {
	tora_typ = "goods_note_tora_typ",
	virgo_universal = "goods_note_virgo_universal",
	yara_birkeland = "goods_note_yara_birkeland",
	votrans_universal = "bulk_note_votrans_universal",
	-- the general cargo ships (table.lua's loadSpeed below vanilla's)
	wilhelm_v02 = "general_note",
	dunara_castle = "general_note",
	sydfart = "general_note",
	terra_nova = "general_note",
	wopper = "general_note",
	-- the fishing boats (fish_only)
	british_columbia = "fish_note",
	kakadua = "fish_note",
	baltica = "fish_note",
}

M.STRINGS = {
	goods_note_tora_typ = {
		ja = "この MOD では、商品貨物だけを運ぶコンテナ船です。",
		en = "In this mod it is a container ship that carries goods cargo only.",
	},
	goods_note_virgo_universal = {
		ja = "この MOD では、コンテナを積んだはしけ船を押し、商品貨物だけを運びます。",
		en = "In this mod it pushes container barges and carries goods cargo only.",
	},
	goods_note_yara_birkeland = {
		ja = "この MOD では、商品貨物だけを運びます。",
		en = "In this mod it carries goods cargo only.",
	},
	bulk_note_votrans_universal = {
		ja = "この MOD では、ばら積み貨物だけを運びます。",
		en = "In this mod it carries bulk cargo only.",
	},
	general_note = {
		ja = "いろいろな貨物を積めるので、この MOD では港での積み下ろしに時間がかかります。",
		en = "It takes many kinds of cargo, so in this mod it is slow to load and unload in port.",
	},
	fish_note = {
		ja = "この MOD では、魚だけを運ぶ漁船です。積める量を増やし、港での積み下ろしも速くしてあります。",
		en = "In this mod it is a fishing boat for fish only; it carries more and loads and unloads faster.",
	},
}

-- per sentence, the parts of apply.loadModel that must have worked for it
-- to be true: "cargo" for what the ship carries, "stats" for its capacity
-- and speed in port. The fishing boats' sentence says both (fish only;
-- carries more and loads faster)
M.NEEDS = {
	goods_note_tora_typ = { "cargo" },
	goods_note_virgo_universal = { "cargo" },
	goods_note_yara_birkeland = { "cargo" },
	bulk_note_votrans_universal = { "cargo" },
	general_note = { "stats" },
	fish_note = { "stats", "cargo" },
}

-- true when every part the row's sentence needs is true in done
-- ({ stats = bool, cargo = bool }); nil done: all worked (a direct call).
-- A table with neither field (the ctx, were notes.apply handed to step as
-- the other parts are) counts as nil, so that slip cannot silently drop
-- every sentence. A sentence missing from NEEDS needs both
function M.partsDone(row, done)
	if type(done) ~= "table" or (done.stats == nil and done.cargo == nil) then return true end
	local key = type(row) == "table" and M.KEYS[row.file or row.id] or nil
	for _, part in ipairs(key and M.NEEDS[key] or { "stats", "cargo" }) do
		if not done[part] then return false end
	end
	return true
end

-- the sentence for a row of table.lua (nil for any other ship), in lang
-- (nil: the player's language)
function M.note(row, lang)
	local key = type(row) == "table" and M.KEYS[row.file or row.id] or nil
	if not key then return nil end
	-- with cargo's FISH_ONLY off the boats carry what vanilla's do: the
	-- sentence would say fish only of a boat that takes more
	if row.cargo == "fish_only" and not cargo.FISH_ONLY then return nil end
	local s = text.get("ship_rework", key, M.STRINGS[key], lang or text.language())
	return s ~= "" and s or nil
end

-- what goes between vanilla's description and the sentence in lang. note:
-- the sentence; one that starts in ASCII gets its space in Chinese too (the
-- English one, shown until it is translated)
function M.joiner(lang, note)
	local first = type(note) == "string" and note:byte(1) or 128
	return text.isCjk(lang) and first >= 128 and "" or " "
end

-- Adds the row's sentence to data's description; a description that
-- already ends with it (the modifier run again on the same data) is left
-- as it is. done: which parts of apply.loadModel worked (M.partsDone); a
-- sentence whose part failed is not added. Returns the list of changes
-- for the log.
function M.apply(_fileName, data, row, done)
	if not M.partsDone(row, done) then return {} end
	-- one language for the sentence and its joining, the one text.get is given
	local lang = text.language()
	local note = M.note(row, lang)
	if not note then return {} end
	local md = type(data) == "table" and data.metadata or nil
	local d = type(md) == "table" and md.description or nil
	if type(d) ~= "table" then return {} end
	local old = d.description
	if type(old) ~= "string" or old == "" then
		d.description = note
	elseif old:sub(-#note) == note then
		return {}
	else
		d.description = old .. M.joiner(lang, note) .. note
	end
	return { "description + note" }
end

return M
