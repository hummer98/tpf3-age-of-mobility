-- tools/tip_wrap.lua: the breaks put into the settings' tooltips as
-- strings.json is written (D-20261229-01)
local T = ...
local G = dofile(T.root .. "/tools/generate.lua")
local W = dofile(T.root .. "/tools/tip_wrap.lua")
local L = dofile(T.root .. "/tools/locale.lua")
local l10n = require "hummer_age_of_mobility::/core/l10n.lua"
local width = require "hummer_age_of_mobility::/features/aom_window/text_width.lua"

local list = T.registry.loadIndex().list

local function linesOf(s)
	local out = {}
	for l in (s .. "\n"):gmatch("(.-)\n") do out[#out + 1] = l end
	return out
end

-- Whether out is text with breaks put in: each new one in the place of a
-- space, or (CJK) between two characters; the breaks text has are all there
local function onlyBroken(text, out, cjk)
	local i = 1
	for j = 1, #out do
		local a, b = text:sub(i, i), out:sub(j, j)
		if a == b then i = i + 1
		elseif b == "\n" and a == " " then i = i + 1
		elseif not (b == "\n" and cjk) then return false end
	end
	return i == #text + 1
end

T.test("tip_wrap: every settings tooltip, in every language: nothing changed but the breaks, lines that fit left alone", function()
	local locales, wrapped = G.locales(), 0
	for _, p in ipairs(G.params(list, true)) do
		if p.tooltip then
			for _, lang in ipairs(l10n.LANGS) do
				local text = p.tooltip[lang] or L.textFor(locales[lang] or {}, G.STRING_PREFIX .. p.key .. "_tip", p.tooltip.en)
				local out, what = W.wrap(text, lang), p.key .. " " .. lang
				T.truthy(onlyBroken(text, out, lang == "ja" or lang == "zh_CN" or lang == "zh_TW"), what .. ": " .. out)
				T.eq(W.wrap(out, lang), out, what .. ": broken once, it stays")
				local kept, fits = {}, true
				for _, l in ipairs(linesOf(out)) do kept[l] = true end
				for _, l in ipairs(linesOf(text)) do
					if width.px(l, lang, W.SIZE) <= W.WIDEST then T.truthy(kept[l], what .. ": a line that fits: " .. l) else fits = false end
				end
				if fits then T.eq(out, text, what) else wrapped = wrapped + 1 end
			end
		end
	end
	T.truthy(wrapped > 500, "tooltips broken: " .. wrapped)
end)

T.test("tip_wrap: no line begins with a closing mark or ends with an opening one", function()
	local function has(s, ch) return s:find(ch, 1, true) ~= nil end
	for _, p in ipairs(G.params(list, true)) do
		for _, lang in ipairs({ "ja", "zh_CN", "zh_TW" }) do
			local t = p.tooltip and (p.tooltip[lang] or L.textFor(G.locales()[lang], G.STRING_PREFIX .. p.key .. "_tip", p.tooltip.en))
			-- (a line written so by hand may: price_index's list begins with "・")
			local byHand = {}
			for _, l in ipairs(t and linesOf(t) or {}) do byHand[l] = true end
			for _, l in ipairs(t and linesOf(W.wrap(t, lang)) or {}) do
				local first, last = l:match("^[%z\1-\127\194-\244][\128-\191]*"), l:match("[%z\1-\127\194-\244][\128-\191]*$")
				T.truthy(byHand[l] or not has("、。，；：）」』】》”・ー", first), p.key .. " " .. lang .. ": " .. l)
				T.truthy(not has("（「『【《“", last), p.key .. " " .. lang .. ": " .. l)
			end
		end
	end
end)

T.test("tip_wrap: where a text is broken: a sentence's end, then a comma, then a space", function()
	local a, b = string.rep("word ", 11) .. "end", string.rep("text ", 11) .. "stop"
	T.eq(W.wrap(a .. ". A" .. b .. ".", "en"), a .. ".\nA" .. b .. ".")
	T.eq(W.wrap(a .. ", " .. b .. ".", "en"), a .. ",\n" .. b .. ".")
	T.eq(#linesOf(W.wrap(a .. " " .. b .. ".", "en")), 2)
	-- a comma does not win over the end of a sentence near it
	T.eq(W.wrap(a .. ", so. A" .. b .. ".", "en"), a .. ", so.\nA" .. b .. ".")
	-- Japanese: the same, without spaces
	local j, k = string.rep("駅", 28), string.rep("町", 28)
	T.eq(W.wrap(j .. "。" .. k .. "。", "ja"), j .. "。\n" .. k .. "。")
	T.eq(W.wrap(j .. "、" .. k .. "。", "ja"), j .. "、\n" .. k .. "。")
	-- not the end of a sentence: "p. 5", a point before a small letter
	T.eq(W.wrap(a .. " No. 5 and then " .. b, "en"):find("No.\n5", 1, true), nil)
	-- as many lines as it takes
	T.truthy(#linesOf(W.wrap(string.rep(j, 4), "ja")) >= 3)
	for _, l in ipairs(linesOf(W.wrap(string.rep(j, 4), "ja"))) do T.truthy(width.px(l, "ja", W.SIZE) <= W.WIDEST) end
end)

T.test("tip_wrap: a name in quotes, a number and its unit and a no-break space are kept together; Korean breaks at spaces", function()
	-- slid along so that the line's end falls on every part of the name
	for n = 6, 16 do
		local head = string.rep("abcd ", n)
		for _, name in ipairs({ '"Lines rated here"', "«Lines rated here»", "‘Lines rated here’", "a\194\160b\194\160c\194\160d", "150 km/h" }) do
			local out = W.wrap(head .. name .. string.rep(" efgh", 14), "en")
			T.truthy(out:find("\n", 1, true) and out:find(name, 1, true), n .. ": " .. out)
		end
		T.truthy(W.wrap(string.rep("abcd ", n) .. "„Lines rated here“" .. string.rep(" efgh", 14), "de"):find("„Lines rated here“", 1, true))
	end
	for n = 20, 44 do
		T.truthy(W.wrap(string.rep("駅", n) .. "「公害と産業」" .. string.rep("町", 30), "ja"):find("「公害と産業」", 1, true), n)
		T.truthy(W.wrap(string.rep("駅", n) .. "1900年" .. string.rep("町", 30), "ja"):find("1900年", 1, true), n)
	end
	local ko = W.wrap(string.rep("노선을 ", 30) .. "끝", "ko")
	T.eq((ko:gsub("\n", " ")), string.rep("노선을 ", 30) .. "끝")
	-- a word wider than the line stays whole, as does what is not too wide
	local long = string.rep("x", 200)
	T.eq(W.wrap("a " .. long .. " b", "en"):find(long, 1, true) ~= nil, true)
	T.eq(W.wrap("Short. Two sentences.\nAnd a line.", "en"), "Short. Two sentences.\nAnd a line.")
	T.eq(W.wrap("", "ja"), "")
end)

T.test("tip_wrap: strings.json: the settings' tooltips only; every other text as it was", function()
	local wide = string.rep("word ", 60) .. "end"
	local f = { id = "wt", name = { en = wide, ja = wide }, description = { en = wide, ja = wide }, index = 1,
		strings = { a_tip = { en = wide, ja = wide } },
		params = { { key = "p", name = { en = wide, ja = wide }, tooltip = { en = wide, ja = wide }, values = { { en = wide, ja = wide } }, defaultIndex = 0 } } }
	local js = G.stringsJson({ f }, {})
	local broken = 0
	for key, text in js:gmatch('\n\t\t"([^"\n]+)": "([^"\n]*)"') do
		if key:find("wt", 1, true) then
			local tip = key == G.STRING_PREFIX .. "wt_tip" or key == G.STRING_PREFIX .. "wt__p_tip"
			T.eq(text:find("\\n", 1, true) ~= nil, tip, key)
			if tip then broken = broken + 1 else T.eq(text, wide, key) end
		end
	end
	T.eq(broken, 2 * #l10n.LANGS)
	-- the texts the translations are held to keep their lines
	for _, r in ipairs(G.rows({ f }, "en")) do if r[1]:find("wt", 1, true) then T.eq(r[2], wide, r[1]) end end
end)
