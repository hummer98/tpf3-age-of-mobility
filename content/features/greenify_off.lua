-- Removes the company reward "industry greenify" (one ECO_INDUSTRY permit
-- cuts an industry's pollution by 80 % for good). Pollution is to be fought
-- through a steady supply of goods instead, a mechanism of this mod; a
-- permanent one-off fix would bypass it.
-- Scope: the tool disappears from the rewards list and the menu. Industries
-- greenified before stay greenified here; emission_factors (which wraps the
-- emissions update) ignores their records while it is on.
-- consumedPermits["ECO_INDUSTRY"] left in a save is harmless.
local M = require "hummer_age_of_mobility::/features/greenify_off/match.lua"

local F = {}

F.id = "greenify_off"
F.name = { ja = "産業の緑化を無効化", en = "No industry greenify" }
F.description = {
	ja = "会社報酬の「産業の緑化」（許可1つで産業の公害を80%永続削減）を報酬の一覧とメニューから外します。「公害の係数」がオンなら、こちらがオフでもツールは隠れ、緑化済みの産業の効果も消えます（両方オフならバニラどおり）。",
	en = "Removes the company reward \"industry greenify\" (one permit cuts an industry's pollution by 80% for good) from the rewards list and the menu. While \"Pollution factors\" is on, the tool is hidden even with this off, and greenified industries lose the effect (both off: vanilla).",
}
F.defaultEnabled = true

-- construction_react_util.tl (2816-2838) skips a construction_tool whose
-- isDisabledFn returns true: its getDefinitionFn is never called, and both
-- the rewards list and the menu are built from that definition.
-- emission_factors hides the tool the same way (match.lua hideTool): while
-- it is on a greenify has no effect, so the tool goes even with this off.
F.modifiers = {
	loadGameRes = function(fileName, res, ctx)
		return M.hideTool(fileName, res, ctx.log)
	end,
}

return F
