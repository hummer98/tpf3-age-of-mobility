-- GUI side of core/restart_notice.res: params { load, core, here } (build
-- ids) to title and text. Core texts are not in strings.json (generate.lua
-- writes the features' F.strings only), so ja and en are here and the
-- other languages come from the translation files under the run-time keys
-- of id "core" (M.runtimeStrings).
local text = require "hummer_age_of_mobility::/core/text.lua"
-- pcall: this notice is for a mod updated while the game runs, when a file
-- added by the update may not load; without it the notice shows, silent
local okSound, noticeSound = pcall(require, "hummer_age_of_mobility::/core/notice_sound.lua")
if not okSound or type(noticeSound) ~= "table" then noticeSound = nil end

local M = {}

M.ICON = "::/game_mechanics/notifications/gui/icons/settings.tga"

M.TEXT = {
	title = { ja = "AoM: ゲームを再起動してください", en = "AoM: restart the game" },
	body = {
		ja = "ゲームの起動中に MOD が更新されたため、読み込み時の機能（モデル・経済・設定の書き換え）がこのロードでは適用されていません。ゲームを終了して起動し直し、セーブを読み込み直してください。（ビルド {1}、古いコア {2}）",
		en = "The mod was updated while the game was running, so its load-time features (models, economy, config rewrites) were not applied in this load. Quit and start the game again, then load the save again. (build {1}, old core {2})",
	},
}

local function fill(s, ...)
	local args = { ... }
	return (s:gsub("{(%d)}", function(i) return tostring(args[tonumber(i)] or "?") end))
end

local function tr(key, lang)
	return text.runtime("core", "restart_" .. key, M.TEXT[key], lang)
end

function M.build(params, lang)
	params = type(params) == "table" and params or {}
	return {
		title = tr("title", lang),
		description = fill(tr("body", lang), params.load, params.core),
		icon = M.ICON,
		soundOnMount = noticeSound and noticeSound.initialize() or nil,
	}
end

-- M.TEXT as { key = { ja, en } } under id "core" (tools/generate.lua)
function M.runtimeStrings()
	return { restart_title = M.TEXT.title, restart_body = M.TEXT.body }
end

M.useDataState = function(params)
	local ok, r = pcall(M.build, params, text.language())
	return ok and r or nil
end

function data()
	return M
end

return M
