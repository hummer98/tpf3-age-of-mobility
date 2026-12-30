-- Template for an Age of Mobility Rework feature. Copy to content/features/<name>.lua,
-- set id = "<name>", keep only the hooks you need (every one is optional
-- except id and name). tests/run.lua checks this template stays valid.
--
-- Every hook gets ctx:
--   ctx.id       this feature's id
--   ctx.options  { enabled = true, <param key> = <value of the chosen entry> }
--   ctx.log      .info(msg) .warn(msg) .over(label, value, limit, detail)
--   ctx.state    game script only: :get() -> this feature's saved table
--                (never nil), :set(t) -> save it. Not set = not saved.
--   ctx.gameState / ctx.guiState   GUI only (game state read-only)
-- engine.vec(list): userdata lists read by index (ipairs sees nothing);
-- engine.entitiesWith(kind): ids copied out before any engine call
local engine = require "hummer_age_of_mobility::/core/engine.lua"

local F = {}

F.id = "template"
F.name = { ja = "テンプレート", en = "Template" }
-- tooltip of the on/off switch
-- The game does not wrap the settings' tooltips: break a longer text into
-- short lines with "\n" (tests/core/settings_tips_test.lua has the width).
F.description = { ja = "機能の説明（設定画面のツールチップ）。", en = "What the feature does (settings tooltip)." }
-- false: off until the player switches it on
F.defaultEnabled = true

-- settings shown under the switch; ctx.options.<key> holds the value of the
-- chosen entry. default: 1-based index into values.
F.params = {
	{
		key = "strength",
		name = { ja = "強さ", en = "Strength" },
		tooltip = { ja = "効果の倍率。", en = "Multiplier of the effect." },
		values = {
			{ value = 1, ja = "×1", en = "x1" },
			{ value = 2, ja = "×2", en = "x2" },
		},
		default = 1,
	},
}

-- texts other than settings (notices, window labels): written to
-- strings.json by tools/generate.lua; read them with core/text.lua's
-- text.get(F.id, key, F.strings[key], lang)
F.strings = {
	notice_title = { ja = "お知らせ", en = "Notice" },
}

-- load time: one entry per addModifier kind (loadModel, loadConstruction,
-- loadModule, loadEconomy, ...). Return data, or nil after patching in
-- place. An error passes the resource on unchanged and is logged once.
F.modifiers = {
	loadModel = function(_fileName, data, _ctx)
		return data
	end,
}

-- after all resources are loaded: config rewrites (config_util,
-- genericRep) go here: called from runFn they froze the simulation
-- (2026-11-15)
function F.postRunFn(_ctx)
end

F.gameScript = {
	-- event names handleEvent receives; the core subscribes to them
	events = { "OnCalcTicketPrice" },
	-- bump when the saved table's layout changes; migrate (or init when
	-- there is no migrate) then runs once on the old table
	stateVersion = 1,
	init = function(_ctx)
		return { count = 0 }
	end,
	migrate = function(old, _oldVersion, _ctx)
		return old
	end,
	update = function(ctx, _dt)
		local s = ctx.state:get()
		if s.month == nil then
			s.month = 0
			ctx.state:set(s)
		end
	end,
	-- frequent events: touch ctx.state only when needed (each get copies
	-- the whole state once per event). Numbers in the returned table
	-- multiply with other features' answers.
	handleEvent = function(ctx, _src, _id, _name, _param)
		if ctx.options.strength == 1 then return nil end
		return { [0] = ctx.options.strength }
	end,
	-- once, on the first update after the player switched it off: undo what
	-- the feature left in the save
	onDisable = function(_ctx)
	end,
}

F.gui = {
	update = function(_ctx)
	end,
}

return F
