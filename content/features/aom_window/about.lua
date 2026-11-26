-- The About page of the AoM window (D-20261118-22): its texts as data,
-- read by view.lua (M.aboutTab) and laid out with the window's own parts.
-- Kept in the shape of the page's draft, so a new draft replaces this
-- file as it is. The page is the tab of the AoM tag at the far left of
-- the tab row; it holds the version, where to write, what a problem
-- report needs, the recommended mods, and the thanks and credits.
-- URL_GITHUB is set from the first release (0.9.0), as the repository's
-- name is fixed beforehand; URL_MODIO stays nil until the first upload
-- gives the mod.io page its address (0.9.1). A row whose address is nil
-- is left out (no "to be decided"), as is a heading marked ifAddress with
-- no address under it.
-- Pure data: no game API.

local M = {}

M.URL_MODIO = nil  -- the mod.io page of Age of Mobility Rework
M.URL_GITHUB = "https://github.com/hummer98/tpf3-age-of-mobility/issues" -- the GitHub repository's issues page

-- the tooltip of the AoM badge, now the About tab
M.tabTooltip = { ja = "この MOD について（版・連絡先）", en = "About this mod (version, contact)" }
-- the line added to the welcome page's "where to look"
M.introLine = {
	ja = "左端の AoM のタブで、この MOD の版と連絡先を見られます。",
	en = "The AoM tab at the far left shows this mod's version and where to write to us.",
}
-- the page head: the mod's name, then the version line ({1} version, {2} the
-- build hash; a release has no hash and takes the short form)
M.head = { ja = "Age of Mobility Rework", en = "Age of Mobility Rework" }
M.versionLine = { ja = "版 {1}（ビルド {2}）", en = "Version {1} (build {2})" }
M.versionLineRelease = { ja = "版 {1}", en = "Version {1}" }

-- the page from top to bottom: { kind = "heading" | "text" | "small", ja, en }
-- or { kind = "rows", rows = { { ja, en, right = { ja, en } | url = field } } }
M.blocks = {
	{ kind = "heading", ja = "ご意見をお寄せください", en = "Tell us what you think" },
	{ kind = "text",
		ja = "Age of Mobility Rework は、いまもゲームバランスを調整しています。遊んでみて感じたこと、数値の手応え（町が育ちすぎる・育たない、儲かりすぎる・赤字が続くなど）、思いどおりに動かない所があれば、mod.io のコメントか GitHub の Issue で教えてください。いただいた声は、次の版の調整に生かします。",
		en = "Age of Mobility Rework is still having its game balance tuned. If something feels off as you play (towns growing too fast or not at all, lines earning too much or never breaking even) or something does not work as it should, please tell us in the mod.io comments or as a GitHub issue. What you tell us goes into the tuning of the next version.",
	},
	-- the translations (decided 2026-11-20): the author writes in Japanese
	-- and the other languages are translated with AI, so readers are asked
	-- to correct what reads oddly; English is named as an AI translation
	-- too, so the text holds when more languages come
	{ kind = "text",
		ja = "作者は日本語を話します。日本語以外の文（英語も含みます）は、日本語から AI で訳しています。訳や言い回しに違和感があれば、遠慮なく直して、mod.io のコメントか GitHub の Issue で知らせてください。",
		en = "The author is a Japanese speaker, and the texts in other languages, English included, are translated from Japanese with AI. If a translation or a phrase reads oddly, please don't hesitate to correct it and let us know in the mod.io comments or as a GitHub issue.",
	},
	-- ifAddress: this heading is shown only when a row of the next rows block
	-- has its address; with both addresses nil the heading is left out too,
	-- so no heading stands alone
	{ kind = "heading", ja = "連絡先", en = "Where to write", ifAddress = true },
	-- url: the field holding the address (the right side); nil: row left out
	{ kind = "rows", rows = {
		{ ja = "mod.io のコメント", en = "mod.io comments", url = "URL_MODIO" },
		{ ja = "GitHub の Issue", en = "GitHub issues", url = "URL_GITHUB" },
	} },
	{ kind = "heading", ja = "不具合を報告するときは", en = "Reporting a problem" },
	{ kind = "text",
		ja = "次のものを添えてもらえると、原因を早く見つけられます。",
		en = "These help us find the cause quickly:",
	},
	{ kind = "rows", rows = {
		{ ja = "版", en = "Version", right = { ja = "このページの一番上の版の行", en = "The version line at the top of this page" } },
		{ ja = "年と文化圏", en = "Year and cultural region", right = { ja = "起きたときのゲームの年と、文化圏（欧州・北米・日本）", en = "The game year when it happened, and the cultural region (Europe, North America, Japan)" } },
		{ ja = "していた操作", en = "What you were doing", right = { ja = "何をしたときに起きたか（例: 産業ウィンドウでアップグレードを導入した）", en = "What you did when it happened (e.g. installed an upgrade in an industry window)" } },
		{ ja = "ログの行", en = "Log lines", right = { ja = "ゲームのログ（stdout.txt）の、[AgeOfMobility] で始まる行", en = "The lines starting with [AgeOfMobility] in the game log (stdout.txt)" } },
		{ ja = "いっしょに使っている MOD", en = "Other mods", right = { ja = "有効にしているほかの MOD の名前", en = "The names of the other mods you have enabled" } },
	} },
	{ kind = "heading", ja = "併用をおすすめする MOD", en = "Recommended mods" },
	{ kind = "rows", rows = {
		{ ja = "Public Roads（mod.io 6460963）", en = "Public Roads (mod.io 6460963)", right = {
			ja = "車だけの道路は建設・維持費が無料、バス・トラムの道路と線路は有料になります。一般道は公共のもの、公共交通の設備は事業者の負担、という考え方がこの MOD と合います。",
			en = "Car-only roads are free to build and maintain; bus and tram roads and tracks are paid. Public roads belong to everyone, transit infrastructure to the operator, which fits this mod." } },
		{ ja = "Speed Limit Tool（mod.io 6432974）", en = "Speed Limit Tool (mod.io 6432974)", right = {
			ja = "区間ごとに制限速度を変えられます。この MOD では車両の騒音が速さとともに大きくなるので、町の中だけ速度を落とせば、町を静かに保てます。",
			en = "Sets speed limits per section. In this mod a vehicle's noise grows with its speed, so slowing traffic through towns keeps them quieter." } },
		{ ja = "Industry Pollution Display（mod.io 6536959）", en = "Industry Pollution Display (mod.io 6536959)", right = {
			ja = "産業と車庫・メンテナンス設備の公害と騒音を数字で出します。この MOD が変えた後の値が見えます。",
			en = "Shows the pollution and noise of industries, depots and maintenance buildings as numbers, after this mod's changes." } },
	} },
	{ kind = "heading", ja = "Special thanks", en = "Special thanks" },
	-- one row per mod or company (05's layout, 2026-11-19: the small
	-- paragraph read as one grey block); Public Roads and Speed Limit Tool
	-- share one row, as they share one sentence (decided 2026-11-19);
	-- "Thanks to their authors" went, as the heading says it. The long left
	-- side of that row breaks between the two names (\n: a TextView breaks
	-- there, as base's credits screen relies on)
	{ kind = "rows", rows = {
		{ ja = "Urban Games（Transport Fever 3 の開発元）", en = "Urban Games, the developer of Transport Fever 3", right = {
			ja = "ゲームそのものと、MOD でここまで手を入れられる作りに感謝します", en = "For the game and for opening so much of it to modding" } },
		{ ja = "Industry Upgrades（Stardorn さん）", en = "Industry Upgrades (Stardorn)", right = {
			ja = "産業のアップグレードの着想のもとです。すばらしいアイデアをありがとうございます", en = "The inspiration for the industry upgrades; many thanks for a great idea" } },
		{ ja = "Vehicle Emission Values（Stardorn さん）", en = "Vehicle Emission Values (Stardorn)", right = {
			ja = "車両の公害と騒音を作り直す出発点になりました", en = "The starting point for the vehicle pollution and noise" } },
		{ ja = "Industry Remover（missionautopilot さん）", en = "Industry Remover (missionautopilot)", right = {
			ja = "産業の閉鎖と誘致の出発点になりました", en = "The starting point for closing and attracting industries" } },
		{ ja = "Public Roads（Blacksteam さん）\nSpeed Limit Tool（Kamil さん、camzu98）", en = "Public Roads (Blacksteam) and\nSpeed Limit Tool (Kamil, camzu98)", right = {
			ja = "この MOD は、この2つと組み合わせて遊ぶ前提で作っています", en = "This mod is designed to be played with them" } },
	} },
	{ kind = "small",
		ja = "この MOD は Urban Games が作ったものでも、認めたものでもありません。",
		en = "This mod is not made or endorsed by Urban Games.",
	},
	{ kind = "heading", ja = "クレジット", en = "Credits" },
	{ kind = "small",
		ja = "作者: hummer。ライセンス: MIT。時代紹介とイベントの絵は MIT ではなく、それぞれの許諾に従います（出典と許諾は各絵の下に表示）。AI 生成の絵は、そこにそう書いてあります。",
		en = "Author: hummer. Licence: MIT. The era introduction and event pictures are not under MIT; each keeps its own licence (the credit and licence are shown under each picture). AI-generated pictures say so there.",
	},
}

return M
