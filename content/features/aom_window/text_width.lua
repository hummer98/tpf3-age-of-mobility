-- A text's width in UI px, for the names whose place in the window is too
-- narrow for some (values_view.lua breakName, extras.lua): the game clips a word wider
-- than its column, and we know no call of its for a text's width. The sum of
-- the advance widths: the game draws no kerning (e2e pictures, 144 lines in
-- 13 languages: within 1.3 px of the sum).
local l10n = require "hummer_age_of_mobility::/core/l10n.lua"

local M = {}

-- The advance widths (hmtx) of the Regular faces in base/content/locale.zip,
-- by first code point: ASCII, Latin-1 to Extended-A, Cyrillic. The four Noto
-- Sans CJK fonts have the same in these. Any other character counts as
-- "other": a full em for a CJK one, a W in Lato.
M.FONTS = {
	lato = { em = 2000, other = 2071,
		[0x20] = { 512, 538, 741, 1160, 1160, 1603, 1424, 408, 534, 534, 850, 1160, 454, 743, 472, 904, 1160, 1160, 1160, 1160, 1160, 1160, 1160, 1160, 1160, 1160, 500, 523, 1160, 1160, 1160, 895, 1673, 1354, 1293, 1336, 1521, 1155, 1131, 1461, 1527, 560, 845, 1325, 1027, 1857, 1527, 1601, 1201, 1601, 1253, 1085, 1181, 1471, 1354, 2071, 1298, 1248, 1204, 612, 904, 612, 1160, 918, 800, 994, 1120, 955, 1120, 1056, 701, 1040, 1116, 480, 480, 1016, 472, 1645, 1116, 1134, 1121, 1120, 728, 866, 717, 1115, 1032, 1571, 996, 1031, 904, 602, 501, 602, 1160 },
		[0xA0] = { 512, 504, 1160, 1160, 1160, 1160, 507, 990, 800, 1663, 735, 858, 1160, 743, 1663, 800, 829, 1160, 668, 668, 800, 1299, 1401, 520, 800, 668, 804, 859, 1468, 1451, 1484, 880, 1354, 1354, 1354, 1354, 1354, 1354, 1861, 1336, 1155, 1155, 1155, 1155, 560, 560, 560, 560, 1537, 1527, 1601, 1601, 1601, 1601, 1601, 1160, 1601, 1471, 1471, 1471, 1471, 1248, 1197, 1160, 994, 994, 994, 994, 994, 994, 1610, 956, 1056, 1056, 1056, 1056, 480, 480, 480, 480, 1132, 1116, 1134, 1134, 1134, 1134, 1134, 1160, 1133, 1115, 1115, 1115, 1115, 1031, 1121, 1031, 1354, 994, 1354, 994, 1352, 994, 1336, 955, 1336, 955, 1336, 955, 1336, 955, 1521, 1120, 1537, 1121, 1155, 1056, 1155, 1056, 1155, 1056, 1155, 1056, 1155, 1056, 1461, 1040, 1461, 1040, 1461, 1040, 1461, 1040, 1527, 1116, 1542, 1116, 560, 480, 560, 480, 560, 480, 561, 480, 560, 481, 1470, 990, 845, 480, 1325, 1016, 1016, 1027, 472, 1027, 472, 1027, 472, 1068, 743, 1056, 617, 1527, 1116, 1527, 1116, 1527, 1116, 1207, 1527, 1116, 1601, 1134, 1601, 1134, 1601, 1134, 2181, 1746, 1253, 728, 1253, 728, 1253, 728, 1085, 866, 1085, 866, 1085, 866, 1085, 866, 1181, 717, 1181, 715, 1210, 725, 1471, 1115, 1471, 1115, 1471, 1115, 1471, 1115, 1471, 1114, 1471, 1115, 2071, 1571, 1248, 1031, 1248, 1204, 905, 1204, 904, 1204, 904, 568 },
		[0x400] = { 1155, 1155, 1479, 1076, 1352, 1085, 560, 560, 845, 2108, 2184, 1494, 1341, 1527, 1251, 1471, 1350, 1240, 1293, 1076, 1572, 1155, 2077, 1151, 1527, 1527, 1341, 1451, 1857, 1527, 1601, 1471, 1201, 1336, 1181, 1251, 1565, 1298, 1560, 1322, 2153, 2242, 1474, 1799, 1216, 1351, 2088, 1330, 994, 1170, 993, 826, 1236, 1056, 1576, 898, 1151, 1151, 1035, 1170, 1411, 1126, 1134, 1126, 1120, 955, 1011, 1031, 1410, 996, 1209, 1030, 1645, 1729, 1168, 1443, 958, 965, 1565, 986, 1056, 1056, 1102, 826, 965, 866, 480, 480, 480, 1675, 1632, 1116, 1034, 1151, 1031, 1126 } },
	noto = { em = 1000, other = 1000,
		[0x20] = { 260, 269, 408, 646, 572, 831, 732, 225, 300, 300, 551, 572, 268, 322, 268, 372, 572, 572, 572, 572, 572, 572, 572, 572, 572, 572, 268, 268, 572, 572, 572, 434, 899, 639, 650, 632, 730, 556, 519, 728, 741, 339, 273, 619, 524, 907, 760, 781, 605, 781, 622, 549, 556, 731, 600, 930, 586, 566, 572, 329, 372, 329, 572, 444, 281, 561, 615, 480, 615, 564, 344, 615, 618, 258, 258, 534, 258, 935, 618, 605, 615, 615, 413, 479, 361, 618, 508, 786, 529, 510, 470, 380, 551, 380, 572 },
		[0xA0] = { 260, 269, 572, 572, 572, 572, 551, 513, 580, 832, 357, 509, 572, 322, 832, 500, 428, 572, 350, 350, 281, 623, 655, 268, 225, 350, 376, 509, 745, 771, 781, 434, 639, 639, 639, 639, 639, 639, 881, 632, 556, 556, 556, 556, 339, 339, 339, 339, 730, 760, 781, 781, 781, 781, 781, 572, 781, 731, 731, 731, 731, 566, 605, 631, 561, 561, 561, 561, 561, 561, 864, 480, 564, 564, 564, 564, 258, 258, 258, 258, 605, 618, 605, 605, 605, 605, 605, 572, 605, 618, 618, 618, 618, 510, 615, 510, 639, 561, 639, 561, 639, 561, 632, 480, 632, 480, 632, 480, 632, 480, 730, 615, 730, 617, 556, 564, 556, 564, 556, 564, 556, 564, 556, 564, 728, 615, 728, 615, 728, 615, 728, 615, 741, 618, 741, 618, 339, 258, 339, 258, 339, 258, 339, 258, 339, 258, 612, 516, 273, 258, 619, 534, 534, 524, 258, 524, 258, 524, 258, 524, 268, 524, 258, 760, 618, 760, 618, 760, 618, 688, 760, 618, 781, 605, 781, 605, 781, 605, 928, 946, 622, 413, 622, 413, 622, 413, 549, 479, 549, 479, 549, 479, 549, 479, 556, 361, 556, 361, 556, 361, 731, 618, 731, 618, 731, 618, 731, 618, 731, 618, 731, 618, 930, 786, 566, 510, 566, 572, 470, 572, 470, 572, 470, 326 },
		[0x400] = { 556, 556, 716, 509, 639, 549, 284, 284, 273, 1010, 1027, 715, 625, 756, 616, 731, 638, 614, 650, 509, 729, 556, 905, 577, 756, 756, 625, 698, 907, 743, 761, 733, 605, 640, 556, 616, 817, 588, 740, 673, 1035, 1026, 685, 849, 607, 647, 999, 638, 556, 597, 564, 438, 607, 551, 759, 488, 621, 621, 531, 587, 768, 614, 594, 606, 608, 493, 465, 509, 737, 511, 612, 589, 894, 897, 623, 759, 545, 494, 799, 577, 551, 551, 619, 438, 493, 468, 258, 258, 258, 859, 890, 621, 531, 621, 509, 606 } },
}

-- The width of s at a font size (px) in the regular font of lang. (Korean
-- and Chinese are drawn at 0.9 of it, locale/<lang>.lang.lua: counted a
-- little wide.)
function M.px(s, lang, size)
	local f = l10n.hasCjkFont(lang) and M.FONTS.noto or M.FONTS.lato
	local u = 0
	for ch in s:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
		local cp = ch:byte()
		if #ch == 2 then cp = (cp - 0xC0) * 64 + ch:byte(2) - 0x80 elseif #ch > 2 then cp = -1 end
		u = u + (f[0x20][cp - 0x1F] or f[0xA0][cp - 0x9F] or f[0x400][cp - 0x3FF] or f.other)
	end
	return u * size / f.em
end

-- For names cut at the end of their line (M.fit) the width as it is drawn;
-- M.px, which counts these wide, stays as the town names' breaks have it.
-- The advance widths of the punctuation from U+2010 a name may have, and of
-- a Hangul syllable (the same in the four Noto Sans CJK fonts)
M.DRAWN = {
	lato = { [0x2010] = 743, [0x2013] = 1160, [0x2014] = 1587, [0x2018] = 428, [0x2019] = 427, [0x201A] = 431, [0x201C] = 731, [0x201D] = 731,
		[0x201E] = 735, [0x2022] = 1160, [0x2026] = 1500 },
	noto = { [0x2010] = 322, [0x2013] = 500, [0x2014] = 1000, [0x2018] = 175, [0x2019] = 175, [0x201A] = 250, [0x201C] = 359, [0x201D] = 359,
		[0x201E] = 416, [0x2022] = 376, [0x2026] = 791, hangul = 920 },
}
local SMALLER = { ko = true, zh_CN = true, zh_TW = true }

-- the size a font size is drawn at: Korean and Chinese at 0.81 of it, to the
-- nearest half (measured on e2e pictures, build 40464; the era introductions
-- had 12 at 10, not 9.5: the wider one is taken)
function M.drawnSize(size, lang)
	if not SMALLER[lang] then return size end
	return size == 12 and 10 or math.floor(size * 0.81 * 2 + 0.5) / 2
end

local LETTER = "[%z\1-\127\194-\244][\128-\191]*"

-- the width of s as it is drawn at a font size in the regular font of lang
function M.drawn(s, lang, size)
	local kind = l10n.hasCjkFont(lang) and "noto" or "lato"
	local own, em = M.DRAWN[kind], M.FONTS[kind].em
	size = M.drawnSize(size, lang)
	local w = 0
	for ch in s:gmatch(LETTER) do
		local cp = #ch == 3 and (ch:byte() - 0xE0) * 4096 + (ch:byte(2) - 0x80) * 64 + ch:byte(3) - 0x80 or nil
		local u = cp and (own[cp] or cp >= 0xAC00 and cp <= 0xD7A3 and own.hangul)
		w = w + (u and u * size / em or M.px(ch, lang, size))
	end
	return w
end

-- The width of s in one line as the game's wrap counts it: every piece up to
-- where the line may break (a space, a hyphen, any character of Chinese,
-- Japanese and Korean) rounded up to a half (worked out from e2e pictures,
-- 2026-12-26). More breaks than the game has only count it a little wide.
function M.oneLine(s, lang, size)
	local w, piece = 0, ""
	local function add()
		if piece ~= "" then w = w + math.ceil(M.drawn(piece, lang, size) * 2 - 1e-9) / 2 end
		piece = ""
	end
	for ch in s:gmatch(LETTER) do
		if #ch > 2 then add() end
		piece = piece .. ch
		if #ch > 2 or ch == " " or ch == "-" then add() end
	end
	add()
	return w
end

-- room a line keeps free: the game's lines were within 1.3 of the sum (above)
M.SLACK = 2

-- s in one line no wider than w: as it is when it fits, else its beginning
-- and an ellipsis (the game cuts a line at the edge, in the middle of a
-- letter, and shows no sign of it). nil stays nil
function M.fit(s, lang, size, w)
	w = w - M.SLACK
	if s == nil or M.drawn(s, lang, size) <= w then return s end
	local list = {}
	for ch in s:gmatch(LETTER) do list[#list + 1] = ch end
	-- (not UTF-8: nothing to cut safely)
	if table.concat(list) ~= s then return s end
	local out
	repeat
		list[#list] = nil
		out = table.concat(list):gsub(" +$", "") .. "…"
	until #list == 0 or M.drawn(out, lang, size) <= w
	return out
end

return M
