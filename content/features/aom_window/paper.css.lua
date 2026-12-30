-- The extra edition's front page (paper_ui.lua) in the era popup's window:
-- the page is as wide as that window's picture (era_popup.css.lua IMAGE_W)
-- and a little higher, and everything on it has a fixed size, by the
-- player's text size where the words take their room from the picture. In
-- the popup's own two colours, turned about: the ground is its text's, the
-- ink its ground's.
local ssu = require "::/gui/main/stylesheetutil.lua"

local PAPER = { 0.96, 0.92, 0.82, 1.0 }
local INK = { 0.20, 0.14, 0.08, 1.0 }

-- A size leaves out the padding and the border: they are added outside it
-- (measured in the game, 2026-12-26). The page is 326 high with them.
local W, H = 556, 313
-- the limited express's at the large text size is higher, by what three
-- milestones before it need beside the picture (Japanese, the highest
-- lines); its figures have the height of those three whatever they are, so
-- the picture and the line's name stay where they are
local PAST_MORE, PAST_H = 19, 189
local PAD_V, PAD_H = 7, 16
local INNER = W - 2 * PAD_H
local PLATE_W, PLATE_H = 242, 18
local GAP = 16
-- the columns beside the pictures: the speed, the company's way so far (by
-- the text size: "Limited express" and "September 30, 1926" in one line)
-- and the record
local SIDE = 180
local PASTS = { small = 196, medium = 242, large = 274 }
local RECORD = 180
-- the speed's place at the front form's foot, its label in one line with
-- room for longer languages; the names have the rest
local FOOT = { small = 160, medium = 200, large = 230 }
local FOOT_GAP = 12

-- the heights of the pictures (frame included) by the player's text size:
-- what the words leave of the page (tests/features/extra_editions_test.lua
-- adds the lines' heights up in every language). side: beside the figures, front: across the page, figures: the
-- figures in the picture's place
local HEIGHTS = {
	small = { side = 176, front = 180, figures = 176 },
	medium = { side = 157, front = 161, figures = 157 },
	large = { side = 143, front = 148, figures = 143 },
}

local function fixed(w, h, more)
	local t = { size = { w, h }, minSize = { w, h }, maxSize = { w, h } }
	for k, v in pairs(more or {}) do t[k] = v end
	return t
end

function data()
	local result = {}
	local add = ssu.makeAdder(result)
	local function a(sel, t) add("Window!aom-era-window " .. sel, t) end
	a("!aom-xt-paper", { padding = { PAD_V, PAD_H, PAD_V - 1, PAD_H }, margin = { 0, 0, 2, 0 }, backgroundColor = PAPER })
	a("!aom-xt-page", fixed(INNER, H))
	a("!aom-xt-spacer", { gravity = { -1, 0.5 } })
	-- the nameplate, and the day at its right
	a("!aom-xt-plate-row", { gravity = { -1, 0 } })
	a("ImageView!aom-xt-plate", fixed(PLATE_W, PLATE_H, { gravity = { 0, 0.5 } }))
	a("TextView!aom-xt-date", { gravity = { 1, 0.5 }, color = INK })
	-- the rules: 1 thick, the two under the nameplate 1 apart
	a("!aom-xt-rule", fixed(INNER, 1, { backgroundColor = INK }))
	a("!aom-xt-rule-top", { margin = { 5, 0, 0, 0 } })
	a("!aom-xt-rule-under", { margin = { 1, 0, 3, 0 } })
	a("!aom-xt-rule-gap", { margin = { 6, 0, 0, 0 } })
	-- the words
	local function centred(more)
		local t = { gravity = { 0.5, 0 }, textAlignment = { 0.5, 0.5 }, color = INK }
		for k, v in pairs(more or {}) do t[k] = v end
		return t
	end
	a("TextView!aom-xt-text", { gravity = { 0, 0.5 }, color = INK })
	a("TextView!aom-xt-bold", { gravity = { 0, 0.5 }, color = INK, fontWeight = "Bold" })
	a("TextView!aom-xt-unit", { gravity = { 0, 1 }, margin = { 0, 0, 2, 5 }, color = INK })
	a("TextView!aom-xt-foot-label", { gravity = { -1, 0 }, textAlignment = { 1, 0.5 }, color = INK })
	a("!aom-xt-foot-value", { gravity = { 1, 0 } })
	a("TextView!aom-xt-foot-unit", { gravity = { 0, 0.5 }, margin = { 0, 0, 0, 5 }, color = INK })
	a("TextView!aom-xt-headline", centred({ maxSize = { INNER, -1 }, fontWeight = "Bold" }))
	a("TextView!aom-xt-middle", centred())
	-- the line under a headline that has a town's name in it: it may wrap
	a("TextView!aom-xt-subhead", centred({ textAutoWrap = true, maxSize = { INNER, -1 }, margin = { 4, 0, 4, 0 } }))
	-- a page of words alone: room over and under them
	a("!aom-xt-page-words", { minSize = { INNER, -1 }, maxSize = { INNER, -1 } })
	a("TextView!aom-xt-words-first", { margin = { 18, 0, 0, 0 } })
	a("TextView!aom-xt-words-last", { margin = { 4, 0, 22, 0 } })
	-- its story under it (era_popup.css.lua's aom-era-text has 1 over a line and
	-- 3 under it): 8 at both ends
	a("!aom-xt-story", { margin = { 7, 0, 5, 0 } })
	a("TextView!aom-xt-middle-bold", centred({ fontWeight = "Bold" }))
	a("!aom-xt-middle-row", { gravity = { 0.5, 0 } })
	-- across its column: a column is only as wide as its words, at the
	-- left of its box, unless something in it stretches
	a("TextView!aom-xt-across", centred({ gravity = { -1, 0 } }))
	-- the same, its words at the right
	a("TextView!aom-xt-right", { gravity = { -1, 0 }, textAlignment = { 1, 0.5 }, color = INK })
	-- under the headline
	a("!aom-xt-body", { margin = { 6, 0, 0, 0 } })
	a("!aom-xt-photo-column", { margin = { 0, GAP, 0, 0 }, gravity = { 0, 0 } })
	a("!aom-xt-record", { minSize = { RECORD, -1 }, maxSize = { RECORD, -1 }, margin = { 0, GAP, 0, 0 }, gravity = { 0, 0.5 } })
	a("!aom-xt-cells", { gravity = { 0.5, 0 }, margin = { 8, 0, 0, 0 } })
	local CELL = { minSize = { 56, -1 }, maxSize = { 56, -1 }, margin = { 0, 2, 0, 2 }, padding = { 2, 0, 2, 0 },
		borderWidth = { 1, 1, 1, 1 }, borderColor = INK }
	a("!aom-xt-cell", CELL)
	local on = { backgroundColor = INK }
	for k, v in pairs(CELL) do on[k] = v end
	a("!aom-xt-cell-on", on)
	local function inCell(color) return { minSize = { 54, -1 }, maxSize = { 54, -1 }, textAlignment = { 0.5, 0.5 }, color = color } end
	a("TextView!aom-xt-cell-text", inCell(INK))
	a("TextView!aom-xt-cell-text-on", inCell(PAPER))
	a("!aom-xt-caption-line", { minSize = { INNER, -1 }, maxSize = { INNER, -1 } })
	a("!aom-xt-foot", { minSize = { INNER, -1 }, maxSize = { INNER, -1 }, margin = { 1, 0, 0, 0 } })
	-- the pictures
	for font, heights in pairs(HEIGHTS) do
		local widths = { side = INNER - SIDE - GAP, past = INNER - PASTS[font] - GAP, record = INNER - RECORD - GAP, front = INNER }
		-- (without a font class: the large one's, the smallest pictures)
		local function sized(sel, t)
			if font == "large" then a(sel, t) end
			add("!font-" .. font .. " Window!aom-era-window " .. sel, t)
		end
		for form, w in pairs(widths) do
			local h = form == "front" and heights.front or heights.side
			sized("!aom-xt-frame-" .. form, fixed(w - 2, h - 2, { borderWidth = { 1, 1, 1, 1 }, borderColor = INK }))
			sized("ImageView!aom-xt-photo-" .. form, fixed(w - 2, h - 2))
			-- (extras.lua NAME_W has the names' widths too)
			sized("!aom-xt-caption-" .. form, { minSize = { w, -1 }, maxSize = { w, -1 }, margin = { 2, 0, 0, 0 } })
		end
		for form, w in pairs({ side = SIDE, past = PASTS[font] }) do
			sized("!aom-xt-column-" .. form, { minSize = { w, -1 }, maxSize = { w, -1 }, gravity = { 0, 0.5 } })
			sized("!aom-xt-rule-speed-" .. form, fixed(w, 1, { margin = { 8, 0, 4, 0 }, backgroundColor = INK }))
		end
		sized("!aom-xt-page-past", fixed(INNER, font == "large" and H + PAST_MORE or H))
		sized("!aom-xt-past", { minSize = { PASTS[font], -1 }, maxSize = { PASTS[font], -1 }, padding = { 2, 0, 2, 0 } })
		sized("!aom-xt-rule-side", fixed(PASTS[font], 1, { margin = { 2, 0, 2, 0 }, backgroundColor = INK }))
		sized("!aom-xt-caption-figures", { minSize = { INNER, -1 }, maxSize = { INNER, -1 } })
		local names = INNER - FOOT_GAP - FOOT[font]
		sized("!aom-xt-foot-names", { minSize = { names, -1 }, maxSize = { names, -1 }, margin = { 0, FOOT_GAP, 0, 0 }, gravity = { 0, 0 } })
		sized("!aom-xt-foot-speed", { minSize = { FOOT[font], -1 }, maxSize = { FOOT[font], -1 }, gravity = { 0, 0 } })
		-- (a layout lower than its box stands in the middle of it)
		sized("!aom-xt-figures", fixed(INNER, heights.figures))
	end
	-- (for the large class alone: the smaller ones set no height over it)
	add("!font-large Window!aom-era-window !aom-xt-column-past", fixed(PASTS.large, PAST_H, { gravity = { 0, 0.5 } }))
	-- the story's title under the page
	a("TextView!aom-xt-title", { textAutoWrap = true, maxSize = { W, -1 }, margin = { 8, 0, 4, 0 }, color = { 0.93, 0.76, 0.42, 1.0 }, fontWeight = "Bold" })
	return result
end
