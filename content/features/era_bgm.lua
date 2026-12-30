-- Era music: one playlist per decade (content/music/aom_era_<d>/, three
-- tracks each, 1900s to 2020s, the same for every cultural region), and
-- the GUI switches to the decade's playlist when the game enters it, at the
-- start of a game and after a load. A playlist the player picked by hand
-- (vanilla's others, another mod's) is kept unless the setting says
-- "always".
local engine = require "hummer_age_of_mobility::/core/engine.lua"
local logic = require "hummer_age_of_mobility::/features/era_bgm/logic.lua"

local F = {}

F.id = "era_bgm"
F.name = { ja = "時代の BGM", en = "Era music" }
F.description = {
	ja = table.concat({
		"10年ごとに、その時代に流行した様式の BGM に切り替えます。",
		"1900年代から2020年代まで、各年代に3曲あります。",
		"ゲームのジュークボックスで、年代のプレイリストを選ぶこともできます。",
	}, "\n"),
	en = table.concat({
		"Every ten years, the music changes to a style popular in that era.",
		"There are three tracks for each decade from the 1900s to the 2020s.",
		"You can also pick a decade's playlist in the game's jukebox.",
	}, "\n"),
}
F.defaultEnabled = true

F.params = {
	{
		key = "follow",
		name = { ja = "切り替える場合", en = "When to switch" },
		tooltip = {
			ja = "「手で選んだものは残す」では、バニラのデフォルトのプレイリストか AoM の年代のプレイリストを流しているときだけ切り替える。ジュークボックスで別のプレイリスト（バニラの他のもの・他の MOD のもの）を選ぶと、それを流し続ける。「常に」では、新しい年代のたびに年代のプレイリストへ戻す。",
			en = "\"Keep a hand-picked one\" switches only while vanilla's default playlist or one of AoM's era playlists is playing: another playlist picked in the jukebox (vanilla's others, another mod's) keeps playing. \"Always\" goes back to the era playlist at every new decade.",
		},
		values = {
			{ value = "aom_or_default", ja = "手で選んだものは残す", en = "Keep a hand-picked one" },
			{ value = "always", ja = "常に", en = "Always" },
		},
		default = 1,
	},
}

-- the playlists' names in the jukebox (content/music/*/*.plist.lua)
F.strings = {}
for d = logic.FIRST, logic.LAST, 10 do
	F.strings["playlist_" .. d] = { ja = "AoM " .. d .. "年代", en = "AoM " .. d .. "s" }
end

F.gui = {
	update = function(ctx)
		logic.step(ctx, engine.gameTime, ctx.options.follow)
	end,
}

return F
