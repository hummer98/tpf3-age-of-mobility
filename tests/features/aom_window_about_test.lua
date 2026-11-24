-- aom_window: the About page (D-20261118-22): the AoM tag at the left of
-- the tab row is the first tab's indicator, its page the mod's version,
-- where to write, what a problem report needs, the recommended mods, the
-- thanks and the credits (about.lua's texts, view.aboutTab, ui.content).
-- The game flow (the test event opening it) is in aom_window_test.lua.
local T = ...

local f = T.feature("aom_window")
local view = require "hummer_age_of_mobility::/features/aom_window/view.lua"
local ui = require "hummer_age_of_mobility::/features/aom_window/ui.lua"
local tabs = require "hummer_age_of_mobility::/features/aom_window/tabs.lua"
local about = require "hummer_age_of_mobility::/features/aom_window/about.lua"
local logo = require "hummer_age_of_mobility::/features/aom_window/logo.lua"

-- builtin: every widget is a table { w = <name>, <params> }
local function mockBuiltin()
	local b = {
		type = {
			Orientation = { Horizontal = "h", Vertical = "v" },
			ScrollBarPolicy = { AlwaysOff = "off" },
			ImageViewScaling = { AutoFit = "fit" },
			TabOrientation = { North = "north" },
		},
	}
	return setmetatable(b, { __index = function(_, name)
		return function(p)
			local t = { w = name }
			for k, v in pairs(p or {}) do t[k] = v end
			return t
		end
	end })
end

-- the core's own reader (no _ in the tests: the fallback tables)
local text = require "hummer_age_of_mobility::/core/text.lua"
local function tr(id, key, fallback, lang) return text.get(id, key, fallback, lang or "ja") end

local function input(extra)
	local i = {
		lang = "ja",
		tr = function(id, key, fb) return tr(id, key, fb, "ja") end,
		isOn = function(id) if id == "aom_window" or id == "passenger_speed_xp" then return true end return nil end,
		featureName = function(id) return { ja = "名前:" .. id, en = "name:" .. id } end,
		year = 1923,
		version = "0.9.0", build = "1a2b3c4d",
	}
	for k, v in pairs(extra or {}) do i[k] = v end
	return i
end

-- a copy of about.lua's table (one level, blocks and rows copied too) to
-- change in a test
local function copyAbout(changes)
	local A = {}
	for k, v in pairs(about) do A[k] = v end
	A.blocks = {}
	for i, blk in ipairs(about.blocks) do
		local c = {}
		for k, v in pairs(blk) do c[k] = v end
		A.blocks[i] = c
	end
	for k, v in pairs(changes or {}) do A[k] = v end
	return A
end

local function kinds(tab)
	local out = {}
	for _, b in ipairs(tab.blocks) do out[#out + 1] = b.kind end
	return table.concat(out, ",")
end

local function textOf(tab)
	local out = {}
	for _, b in ipairs(tab.blocks) do out[#out + 1] = b.text end
	return table.concat(out, "\n")
end

local function hasClass(t, cls)
	local c = type(t) == "table" and t.meta and t.meta.class
	if type(c) ~= "string" then return false end
	for x in c:gmatch("[^,%s]+") do if x == cls then return true end end
	return false
end

local function texts_of(tree, out)
	out = out or {}
	if type(tree) ~= "table" then return out end
	if tree.w == "TextView" then out[#out + 1] = tree.text end
	for k, v in pairs(tree) do
		if type(v) == "table" and k ~= "type" then texts_of(v, out) end
	end
	return out
end

local function hasText(tree, needle)
	for _, s in ipairs(texts_of(tree)) do
		if tostring(s):find(needle, 1, true) then return true end
	end
	return false
end

local function winOf(b, snap, sel, cb) return { w = "Window", content = ui.content(b, snap, sel, cb or {}) } end
local function winTabs(tree) return tree.content.children[1].layout.children[1] end

------------------------------------------------------------------------
-- the page as data
------------------------------------------------------------------------

T.test("about: the page from top to bottom: head and version, opinions, problem reports, recommended mods, thanks, credits", function()
	local snap = view.snapshot(input())
	local a = snap.about
	T.truthy(a, "the snapshot has the About page")
	T.eq(a.key, "about"); T.eq(a.key, view.ABOUT_TAB); T.eq(ui.ABOUT_KEY, view.ABOUT_TAB)
	T.eq(a.tooltip, "この MOD について（版・連絡先）")
	-- as shipped: the GitHub address only (mod.io's comes with 0.9.1), so
	-- "where to write" holds the GitHub row alone
	T.eq(kinds(a), "h,note,h,p,p,h,rule,h,p,rule,rule,rule,rule,rule,h,rule,rule,rule,h,rule,rule,rule,rule,rule,note,h,note")
	local b = a.blocks
	T.eq(b[1].text, "Age of Mobility Rework")
	T.eq(b[2].text, "版 0.9.0（ビルド 1a2b3c4d）")
	T.eq(b[3].text, "ご意見をお寄せください")
	T.truthy(b[4].text:find("mod.io のコメントか GitHub の Issue", 1, true))
	T.eq(b[6].text, "連絡先")
	T.eq(b[7].cond, "GitHub の Issue"); T.eq(b[7].res, "https://github.com/hummer98/tpf3-age-of-mobility/issues")
	T.eq(b[8].text, "不具合を報告するときは")
	T.eq(b[10].cond, "版"); T.eq(b[10].res, "このページの一番上の版の行")
	T.eq(b[10].arrow, tabs.UI.rule_arrow.ja)
	T.eq(b[14].cond, "いっしょに使っている MOD")
	T.eq(b[15].text, "併用をおすすめする MOD")
	T.eq(b[16].cond, "Public Roads（mod.io 6460963）")
	T.eq(b[18].cond, "Industry Pollution Display（mod.io 6536959）")
	T.eq(b[19].text, "Special thanks")
	-- one row per mod or company, Public Roads and Speed Limit Tool sharing
	-- the last, broken between the two names; then the disclaimer, small
	T.eq(b[20].cond, "Urban Games（Transport Fever 3 の開発元）")
	T.eq(b[21].cond, "Industry Upgrades（Stardorn さん）")
	T.eq(b[22].cond, "Vehicle Emission Values（Stardorn さん）")
	T.eq(b[23].cond, "Industry Remover（missionautopilot さん）")
	T.eq(b[24].cond, "Public Roads（Blacksteam さん）\nSpeed Limit Tool（Kamil さん、camzu98）")
	T.eq(b[24].res, "この MOD は、この2つと組み合わせて遊ぶ前提で作っています")
	T.eq(b[25].kind, "note"); T.eq(b[25].text, "この MOD は Urban Games が作ったものでも、認めたものでもありません。")
	T.eq(b[26].text, "クレジット"); T.truthy(b[27].text:find("ライセンス: MIT", 1, true))
	T.eq(textOf(a):find("作者の方々に感謝します", 1, true), nil, "the thanks to the authors went")
	local s = textOf(a)
	for _, blk in ipairs(a.blocks) do T.truthy(blk.cond ~= "mod.io のコメント", "no mod.io row without its address") end
	T.eq(s:find("未定", 1, true), nil)
	T.eq(s:find("nil", 1, true), nil)
	-- no features' on/off at its end (as the welcome)
	for _, blk in ipairs(a.blocks) do T.truthy(blk.kind ~= "feature", "no feature block") end
	-- English
	local en = view.snapshot(input({ lang = "en", tr = function(id, key, fb) return tr(id, key, fb, "en") end })).about
	T.eq(en.blocks[2].text, "Version 0.9.0 (build 1a2b3c4d)")
	T.eq(en.blocks[3].text, "Tell us what you think")
	T.eq(en.tooltip, "About this mod (version, contact)")
	T.eq(en.blocks[6].text, "Where to write"); T.eq(en.blocks[7].cond, "GitHub issues")
	T.eq(en.blocks[24].cond, "Public Roads (Blacksteam) and\nSpeed Limit Tool (Kamil, camzu98)")
	T.eq(en.blocks[25].text, "This mod is not made or endorsed by Urban Games.")
	T.eq(textOf(en):find("Thanks to their authors", 1, true), nil)
end)

T.test("about: the translation note: a text paragraph of its own right after the opinions, before where to write", function()
	local JA = "作者は日本語を話します。日本語以外の文（英語も含みます）は、日本語から AI で訳しています。訳や言い回しに違和感があれば、遠慮なく直して、mod.io のコメントか GitHub の Issue で知らせてください。"
	local EN = "The author is a Japanese speaker, and the texts in other languages, English included, are translated from Japanese with AI. If a translation or a phrase reads oddly, please don't hesitate to correct it and let us know in the mod.io comments or as a GitHub issue."
	-- about.lua: the third block, a text with no heading of its own, between
	-- the opinions' text and the heading of where to write
	local src = about.blocks
	T.eq(src[1].kind, "heading"); T.eq(src[1].ja, "ご意見をお寄せください")
	T.eq(src[2].kind, "text")
	T.eq(src[3].kind, "text"); T.eq(src[3].ja, JA); T.eq(src[3].en, EN)
	T.eq(src[4].kind, "heading"); T.eq(src[4].ja, "連絡先")
	-- strings.json carries it under the block's key, in both languages
	T.eq(f.strings.about_b3.ja, JA); T.eq(f.strings.about_b3.en, EN)
	local json = assert(io.open(T.root .. "/strings.json")):read("*a")
	T.truthy(json:find('"hummer_age_of_mobility_aom_window__s__about_b3": "' .. JA .. '"', 1, true), "ja in strings.json")
	T.truthy(json:find('"hummer_age_of_mobility_aom_window__s__about_b3": "' .. EN .. '"', 1, true), "en in strings.json")
	-- the page: the opinions' heading and text, this paragraph, then the
	-- heading of where to write
	for lang, want in pairs({ ja = JA, en = EN }) do
		local b = view.snapshot(input({ lang = lang, tr = function(id, key, fb) return tr(id, key, fb, lang) end })).about.blocks
		T.eq(b[3].kind, "h", lang); T.eq(b[4].kind, "p", lang)
		T.eq(b[5].kind, "p", lang); T.eq(b[5].text, want, lang)
		T.eq(b[6].kind, "h", lang); T.eq(b[6].text, lang == "ja" and "連絡先" or "Where to write")
	end
	-- with no address at all the heading of where to write goes, and the
	-- paragraph is followed by the problem report's heading
	local none = view.aboutTab(input(), copyAbout({ URL_GITHUB = false }))
	T.eq(none.blocks[5].text, JA); T.eq(none.blocks[6].text, "不具合を報告するときは")
end)

T.test("about: a row whose address is nil is left out, and the heading with it; each address shows as text", function()
	local function page(A) return view.aboutTab(input(), A) end
	-- false: no address (a nil in the changes would not replace the
	-- shipped GitHub address)
	local none = page(copyAbout({ URL_GITHUB = false }))
	T.eq(textOf(none):find("連絡先", 1, true), nil)
	for _, blk in ipairs(none.blocks) do
		T.truthy(blk.cond ~= "mod.io のコメント" and blk.cond ~= "GitHub の Issue", "no address row")
	end
	-- one address: the heading and that row only, the address as the row's text
	local one = page(copyAbout({ URL_MODIO = "https://mod.io/g/x/m/aom", URL_GITHUB = false }))
	local b = one.blocks
	T.eq(b[6].kind, "h"); T.eq(b[6].text, "連絡先")
	T.eq(b[7].kind, "rule"); T.eq(b[7].cond, "mod.io のコメント"); T.eq(b[7].res, "https://mod.io/g/x/m/aom")
	T.eq(b[8].kind, "h"); T.eq(b[8].text, "不具合を報告するときは")
	for _, blk in ipairs(one.blocks) do T.truthy(blk.cond ~= "GitHub の Issue", "the other row, without its address, left out") end
	-- both
	local both = page(copyAbout({ URL_MODIO = "https://a", URL_GITHUB = "https://b/issues" }))
	T.eq(both.blocks[7].res, "https://a"); T.eq(both.blocks[8].cond, "GitHub の Issue"); T.eq(both.blocks[8].res, "https://b/issues")
	T.eq(#both.blocks, #none.blocks + 3)
	-- an empty string or a number is no address
	local odd = page(copyAbout({ URL_MODIO = "", URL_GITHUB = 5 }))
	T.eq(#odd.blocks, #none.blocks)
	-- the address is not translated: tr is not asked for it
	local asked = {}
	view.aboutTab(input({ tr = function(id, key, fb) asked[key] = true; return tr(id, key, fb) end }), copyAbout({ URL_MODIO = "https://a" }))
	T.truthy(asked.about_b5_r1, "the row's label")
	T.eq(asked.about_b5_r1_res, nil, "no text key for an address")
end)

T.test("about: the shipped addresses: GitHub's issues page from 0.9.0, mod.io's not yet (0.9.1)", function()
	T.eq(about.URL_GITHUB, "https://github.com/hummer98/tpf3-age-of-mobility/issues")
	T.eq(about.URL_MODIO, nil)
end)

T.test("about: the version line from core.VERSION / core.BUILD; the short form without a build; none without a version", function()
	local function line(v, b)
		local i = input()
		i.version, i.build = v, b
		return view.aboutTab(i)
	end
	T.eq(line("0.9.0", "abcd1234").blocks[2].text, "版 0.9.0（ビルド abcd1234）")
	T.eq(line("1.2.3", nil).blocks[2].text, "版 1.2.3", "a release: no build")
	T.eq(line("1.2.3", "").blocks[2].text, "版 1.2.3")
	T.eq(line("1.2.3", 7).blocks[2].text, "版 1.2.3", "an odd build is none")
	local nov = line(nil, "abcd")
	T.eq(nov.blocks[2].kind, "h", "no version: no line, the next heading")
	T.eq(line("", "abcd").blocks[2].kind, "h")
	-- the snapshot reads what it is given each time (no copy kept)
	T.eq(view.snapshot(input({ version = "0.9.1" })).about.blocks[2].text, "版 0.9.1（ビルド 1a2b3c4d）")
	-- the mod's own version and build (core.lua), as aom_window.lua hands them in
	local core = require "hummer_age_of_mobility::/core/core.lua"
	T.truthy(type(core.VERSION) == "string" and core.VERSION:match("^%d+%.%d+%.%d+$"), tostring(core.VERSION))
	local src = assert(io.open(T.root .. "/content/features/aom_window.lua")):read("*a")
	T.truthy(src:find("version = core.VERSION,", 1, true) and src:find("build = core.BUILD,", 1, true), "the snapshot's input")
end)

T.test("about: nil and empty texts, odd blocks and rows are left out without raising", function()
	local A = {
		head = { ja = "", en = "" },
		versionLine = nil, versionLineRelease = nil,
		tabTooltip = nil,
		blocks = {
			"odd",
			{ kind = "heading", ja = "", en = "" },
			{ kind = "text" },
			{ kind = "small", ja = "小さい字", en = "small" },
			{ kind = "rows" },
			{ kind = "rows", rows = { "odd", { ja = "右なし" }, { ja = "", right = { ja = "右" } }, { ja = "左", right = { ja = "" } }, { ja = "左", right = { ja = "右" } } } },
			{ kind = "heading", ja = "見出し", ifAddress = true },
			{ kind = "rows", rows = { { ja = "x", url = "NOPE" } } },
			{ kind = "heading", ja = "最後", ifAddress = true },
		},
	}
	local ok, page = pcall(view.aboutTab, input(), A)
	T.truthy(ok, tostring(page))
	T.eq(kinds(page), "note,rule", "only the small text and the one whole row")
end)

T.test("about: an empty about table gives an empty page, a tooltip of \"\"", function()
	local i = input()
	i.version = nil
	local page = view.aboutTab(i, {})
	T.eq(#page.blocks, 0); T.eq(page.tooltip, ""); T.eq(page.key, "about")
	local b = mockBuiltin()
	local snap = view.snapshot(input())
	snap.about = page
	T.truthy(pcall(ui.content, b, snap, { tab = "about" }, {}), "an empty About page draws")
end)

T.test("about: its texts are in F.strings under their keys, and the page reads them there", function()
	local s = f.strings
	for _, k in ipairs({ "about_tip", "about_head", "about_version", "about_version_release", "about_b1", "about_b2", "about_b4", "about_b5_r1", "about_b5_r2", "about_b8_r1", "about_b8_r1_res", "about_b8_r5_res", "about_b10_r3_res", "about_b11", "about_b12_r1", "about_b12_r5", "about_b12_r5_res", "about_b13", "about_b14", "about_b15" }) do
		T.truthy(type(s[k]) == "table" and s[k].ja ~= "" and s[k].en ~= "", k)
	end
	T.eq(s.about_b5_r1_res, nil, "an address row has no text to translate")
	T.eq(s.about_b16, nil)
	T.eq(s.about_b5_r2_res, nil)
	-- every key of the page is one of F.strings: a page read through
	-- strings.json only (no fallback) is the same page
	for _, lang in ipairs({ "ja", "en" }) do
		local fromFallback = view.aboutTab(input({ lang = lang, tr = function(id, key, fb) return tr(id, key, fb, lang) end }))
		local fromStrings = view.aboutTab(input({ lang = lang, tr = function(id, key)
			T.eq(id, "aom_window")
			return s[key] and s[key][lang] or ("MISSING " .. key)
		end }))
		T.eq(textOf(fromStrings), textOf(fromFallback), lang)
		T.eq(textOf(fromStrings):find("MISSING", 1, true), nil)
	end
	-- the welcome's "where to look" ends its lines with the About line;
	-- only the rule hints' check (D-20261122-07) comes under it
	local intro = tabs.INTRO.pages[3]
	T.eq(intro.heading.ja, "どこを見ればよいか")
	T.eq(intro.paras[#intro.paras].check, "hints")
	local lastAt = #intro.paras - 1
	local last = intro.paras[lastAt]
	T.eq(last.ja, about.introLine.ja); T.eq(last.en, about.introLine.en); T.eq(last.item, true)
	T.eq(s[tabs.introKey(3, lastAt)].ja, about.introLine.ja)
	-- the items before it keep their keys
	T.eq(s[tabs.introKey(3, 1)].ja, "画面左上の AoM ボタンで、このウィンドウをいつでも開けます。")
	-- shown on the welcome's last page
	local snap = view.snapshot(input())
	local found = false
	for _, p in ipairs(snap.tabs[1].pages) do
		for _, blk in ipairs(p.blocks) do if blk.text == "・" .. about.introLine.ja then found = true end end
	end
	T.truthy(found, "the About line on the welcome")
end)

T.test("about: no page without the window's feature in the index", function()
	local snap = view.snapshot(input({ isOn = function(id) if id == "passenger_speed_xp" then return true end return nil end }))
	T.eq(snap.about, nil)
	-- the tag still heads the tab row; asking for about then shows the first tab
	local tree = winOf(mockBuiltin(), snap, { tab = "about" })
	local tw = winTabs(tree)
	T.eq(tw.tabs[1].value, "about")
	T.eq(tw.value, snap.tabs[1].key)
end)

------------------------------------------------------------------------
-- the tab of the AoM tag
------------------------------------------------------------------------

T.test("about tab: the AoM tag is the first tab's indicator with its tooltip; clicking it opens the page; the other tabs keep their order", function()
	local snap = view.snapshot(input({ isOn = function() return true end }))
	local b = mockBuiltin()
	local clicks = {}
	local cb = { onTab = function(k) clicks[#clicks + 1] = k end }
	-- the window opens on the welcome as before (no selection, an unknown one)
	for _, sel in ipairs({ {}, { tab = "nope" } }) do
		T.eq(winTabs(winOf(b, snap, sel, cb)).value, "intro")
	end
	local tree = winOf(b, snap, { tab = "speed" }, cb)
	local tw = winTabs(tree)
	T.eq(#tw.tabs, #snap.tabs + 1)
	local first = tw.tabs[1]
	T.eq(first.value, "about"); T.eq(first.localKey, "aom-tab-about")
	T.truthy(hasClass(first.indicator, "aom-logo-badge") and hasClass(first.indicator, "aom-about-badge"))
	T.eq(first.indicator.layout.children[1].path, logo.PATH)
	-- the tooltip on the lettering (an ImageView's lets the click through)
	T.eq(first.indicator.layout.children[1].meta.tooltip, "この MOD について（版・連絡先）")
	T.eq(first.indicator.meta.tooltip, nil)
	T.truthy(hasClass(first.indicator.layout.children[1], "aom-logo-badge-image"))
	T.eq(first.item.w, "Component"); T.truthy(hasClass(first.item, "aom-tab-item"))
	-- the others after it, in snap.tabs' order, as text tabs
	for i, t in ipairs(snap.tabs) do
		T.eq(tw.tabs[i + 1].value, t.key)
		T.eq(tw.tabs[i + 1].indicator.w, "TextView"); T.eq(tw.tabs[i + 1].indicator.text, t.title)
	end
	-- the header row holds the tabs only (the tag no longer beside them)
	T.eq(#tree.content.children[1].layout.children, 1)
	-- a click on the tag
	tw.onValueChange("about")
	T.eq(clicks[1], "about")
	local page = winOf(b, snap, { tab = "about" }, cb)
	local ptw = winTabs(page)
	T.eq(ptw.value, "about")
	T.truthy(hasText(page.content, "ご意見をお寄せください"))
	T.truthy(hasText(page.content, "版 0.9.0（ビルド 1a2b3c4d）"))
	T.eq(hasText(page.content, "家から目的地までの速さ"), false, "not the speed tab")
	-- the same tabs in the same order whichever is shown
	for i, c in ipairs(ptw.tabs) do T.eq(c.value, tw.tabs[i].value) end
	-- its value handed back on a redraw does not call back
	ptw.onValueChange("about")
	T.eq(#clicks, 1)
	-- the page draws in the tall scroll area (no footer), the rows in a rule box
	local scroll = page.content.children[2].layout.children[1]
	T.eq(scroll.w, "ScrollArea"); T.eq(scroll.meta.class, "aom-scroll-tall")
	local box = 0
	for _, c in ipairs(scroll.content.layout.children) do if hasClass(c, "aom-rule-box") then box = box + 1 end end
	T.eq(box, 4, "where to write, the report rows, the recommended mods and the thanks")
	-- the waiting frame has the tag tab too (the window's first size)
	local wait = winTabs(winOf(b, nil, {}, cb))
	T.eq(wait.tabs[1].value, "about"); T.eq(wait.tabs[1].indicator.layout.children[1].meta.tooltip, nil)
	-- the badge without a tooltip as before
	for _, tag in ipairs({ logo.badge(b), logo.badge(b, nil, "") }) do
		T.eq(tag.meta.tooltip, nil); T.eq(tag.layout.children[1].meta.tooltip, nil)
	end
end)

T.test("about tab: in base's builtin as the game has it, every node made is in the tree", function()
	local snap = view.snapshot(input({ isOn = function() return true end }))
	snap.about = view.aboutTab(input(), copyAbout({ URL_MODIO = "https://a", URL_GITHUB = "https://b" }))
	local tabItems = {}
	for _, key in ipairs({ "intro", "about", "speed", "about" }) do
		local B = T.mock.builtin({ tabItems = tabItems })
		local root = ui.content(B.b, snap, { tab = key, page = 1 }, {})
		T.eq(#B.outside(root), 0, key .. ": nothing made and dropped")
	end
	local B = T.mock.builtin()
	local root = ui.content(B.b, nil, {}, {})
	T.eq(#B.outside(root), 0, "the waiting frame")
end)

-- window.css.lua's rules (as aom_window_test.lua reads them)
local function windowCss()
	local env = setmetatable({}, { __index = _G })
	local rules = {}
	env.require = function(name)
		if name == "::/gui/main/stylesheetutil.lua" then
			return { makeAdder = function() return function(sel, props) rules[sel] = props end end }
		end
		return require(name)
	end
	assert(loadfile(T.root .. "/content/features/aom_window/window.css.lua", "t", env))()
	env.data()
	return rules
end

-- logo.css.lua's rules
local function logoCss()
	local env = setmetatable({}, { __index = _G })
	local rules = {}
	env.require = function(name)
		if name == "::/gui/main/stylesheetutil.lua" then
			return { makeAdder = function() return function(sel, props) rules[sel] = props end end }
		end
		error("no " .. name)
	end
	assert(loadfile(T.root .. "/content/features/aom_window/logo.css.lua", "t", env))()
	env.data()
	return rules
end

T.test("about tab: the first tab is as wide as the tag and its gap were beside the tabs (40 + 8); its lettering keeps its colour", function()
	local css = windowCss()
	local r = css["Window!aom-window !aom-header !aom-logo-badge"]
	T.truthy(r, "the tag's rule in the header")
	T.eq(r.margin[1] + r.margin[2] + r.margin[3] + r.margin[4], 0)
	T.eq(r.gravity[2], 0.5, "centred in the tab's height")
	-- base pads every indicator 18 left and right (builtin.css.lua): the
	-- About tab (always the first) only 4 + 4
	local tab = css["Window!aom-window TabWidget!aom-tabs TabWidget::IndicatorLayout!north TabWidget::Indicator!first"]
	T.truthy(tab, "the first tab's padding")
	local lc = logoCss()
	local img = lc["ImageView!aom-logo-badge-image"]
	local tagW = img.size[1] + img.margin[2] + img.margin[4]
	T.eq(tagW, 40)
	T.eq(tagW + tab.padding[2] + tab.padding[4], 40 + 8, "no wider than before")
	-- and no taller than the tab row
	T.truthy(img.size[2] + img.margin[1] + img.margin[3] + tab.padding[1] + tab.padding[3] <= 48)
	-- base tints a tab's ImageView: the lettering's own colour
	local c = lc["TabWidget::Indicator ImageView!aom-logo-badge-image"].color
	for k = 1, 4 do T.eq(c[k], img.color[k]); T.eq(c[k], logo.INK[k]) end
end)

