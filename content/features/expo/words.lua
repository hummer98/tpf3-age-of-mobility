-- The big events' texts, all of them agreed on word for word in Japanese and
-- English: a change of one is asked about first. A kind's own begin with its
-- id, those every kind has with "any".
--   strings   in the game's own catalogue: the building's file is read with
--             them
--   runtime   the papers, the AoM window's row and the build menu's reasons
-- What goes into the {n} is said where each is used (papers.lua). A month is
-- one of them, year and all (months.lua).
local M = {}

M.strings = {
	expo_place_name = { ja = "万国博覧会の会場", en = "World's fair site" },
	expo_place_desc = {
		ja = "万国博覧会の会場です。鋼鉄と板を運び込むと完成します。",
		en = "The site of the world's fair. Deliver steel and planks to complete it.",
	},
	games_place_desc = { ja = "国際大会の競技場です。鋼鉄と板を運び込むと完成します。", en = "The stadium of the International Games. Deliver steel and planks to complete it." },
	games_place_name = { ja = "国際大会の競技場", en = "International Games stadium" },
	any_supply = { ja = "鋼鉄と板を運び込んでください。", en = "Deliver steel and planks." },
}

M.runtime = {
	-- the offer
	expo_kind = { ja = "万国博覧会", en = "World's fair" },
	expo_offer_head = { ja = "万博を、わが町へ！", en = "Bring the fair to our town!" },
	any_offer_sub = { ja = "{1}が開催に名乗り", en = "{1} bids to be the host" },
	expo_offer_body = {
		ja = "{1}が、{2}から1年間の万国博覧会を開こうとしています。会場づくりと来場者の輸送を、あなたの会社に任せたいそうです。",
		en = "{1} wants to host a world's fair for one year from {2}, and is asking your company to build the site and carry the visitors.",
	},
	games_offer_body = {
		ja = "{1}が、{2}から1年間、スポーツの国際大会を開こうとしています。会場づくりと観客の輸送を、あなたの会社に任せたいそうです。",
		en = "{1} wants to host the International Games for one year from {2}, and is asking your company to build the stadium and carry the spectators.",
	},
	games_offer_head = { ja = "国際大会を、わが町へ！", en = "Bring the Games to our town!" },
	games_kind = { ja = "国際大会", en = "International Games" },
	any_materials = { ja = "建設に必要な資材", en = "Materials needed for construction" },
	any_accept = { ja = "引き受ける", en = "Accept" },
	-- its note: one of the first two, "grow", one of the last two
	expo_note_place = {
		ja = "開幕までに{1}の近くに会場を設置し、鋼鉄と板を運び込んで完成させます。",
		en = "Place the site near {1} and deliver steel and planks to complete it before the opening.",
	},
	games_note_place = { ja = "開幕までに{1}の近くに会場を設置し、鋼鉄と板を運び込んで完成させます。", en = "Place the stadium near {1} and deliver steel and planks to complete it before the opening." },
	expo_note_free = { ja = "開幕までに{1}の近くに会場を設置します。", en = "Place the site near {1} before the opening." },
	any_note_grow = {
		ja = "路線でつないだ町から来る人が多いほど、{1}が成長します。",
		en = "The more people come from the towns you connect, the more {1} grows.",
	},
	games_note_free = { ja = "開幕までに{1}の近くに会場を設置します。", en = "Place the stadium near {1} before the opening." },
	any_note_fail = {
		ja = "間に合わないと開催は中止になり、{1}の評判が今の半分に下がります。",
		en = "If it is not ready in time, the event is cancelled and your reputation in {1} is halved.",
	},
	any_note_fail_only = { ja = "間に合わないと、開催は中止になります。", en = "If it is not ready in time, the event is cancelled." },
	any_decline = { ja = "断る", en = "Decline" },
	any_decline_note = { ja = "断っても、評判は下がりません。", en = "Declining does not affect your reputation." },
	any_later = {
		ja = "閉じても、{1}までは、AoMウィンドウの「時代と文化圏」タブから選べます。",
		en = "You can close this window and choose later, until {1}, from the \"Era & region\" tab of the AoM window.",
	},

	-- the opening
	expo_open_head = { ja = "万博、開幕！", en = "The fair opens!" },
	any_open_sub = { ja = "{1}で、門が開く", en = "The gates open in {1}" },
	expo_open_body = {
		ja = "これから1年間、路線でつながった町から、人々が会場を訪れます。",
		en = "For the next year, people will come to the site from the towns you have connected.",
	},
	games_open_body = { ja = "これから1年間、路線でつながった町から、人々が会場を訪れます。", en = "For the next year, people will come to the stadium from the towns you have connected." },
	games_open_head = { ja = "国際大会、開幕！", en = "Let the Games begin!" },
	expo_open_button = { ja = "いざ、会場へ！", en = "Off to the fair!" },

	-- the closing
	expo_closed_head = { ja = "万博、閉幕", en = "The fair closes" },
	any_closed_sub = { ja = "来場者は{1}人", en = "{1} visitors" },
	any_closed_none = { ja = "来場者はいませんでした", en = "Nobody came" },
	any_closed_xp = { ja = "{1}は、経験値を{2}獲得しました。", en = "{1} gained {2} experience." },
	any_closed_level = { ja = "会期中に、町は「{1}」から「{2}」に成長しました。", en = "During the event, the town grew from \"{1}\" to \"{2}\"." },
	expo_closed_stays = { ja = "会場は、記念の施設として残ります。", en = "The site stays as a reminder of the fair." },
	expo_closed_removed = { ja = "会場の撤去により、会期の途中で閉幕しました。", en = "The site was removed, so the fair closed early." },
	any_closed_button = { ja = "また会う日まで！", en = "Until we meet again!" },

	-- called off
	expo_cancelled_head = { ja = "万博、開催中止", en = "The fair is cancelled" },
	expo_cancelled_sub = { ja = "会場の完成が間に合わず", en = "The site was not ready in time" },
	any_cancelled_body = { ja = "{1}での開催は取りやめになりました。", en = "{1} will no longer host the event." },
	any_cancelled_fell = { ja = "{1}の評判が、{2}から{3}に下がりました。", en = "Your reputation in {1} fell from {2} to {3}." },
	any_cancelled_button = { ja = "この悔しさは、忘れない！", en = "We won't forget this one!" },

	-- the AoM window's row
	expo_row_offer = {
		ja = "{1}が、万国博覧会の開催への協力を求めています（{2}まで）。",
		en = "{1} is asking for your help to host a world's fair (answer by {2}).",
	},
	games_row_offer = { ja = "{1}が、国際大会の開催への協力を求めています（{2}まで）。", en = "{1} is asking for your help to host the International Games (answer by {2})." },
	games_cancelled_sub = { ja = "会場の完成が間に合わず", en = "The stadium was not ready in time" },
	games_cancelled_head = { ja = "国際大会、開催中止", en = "The Games are cancelled" },
	games_closed_removed = { ja = "会場の撤去により、会期の途中で閉幕しました。", en = "The stadium was removed, so the Games closed early." },
	games_closed_stays = { ja = "会場は、町の競技場として使われ続けます。", en = "The stadium stays in use by the town." },
	games_closed_head = { ja = "国際大会、閉幕", en = "The Games close" },
	games_open_button = { ja = "いざ、会場へ！", en = "Off to the Games!" },
	any_row_button = { ja = "選ぶ", en = "Choose" },
	expo_row_prep = { ja = "万国博覧会（{1}）：{2}に開幕", en = "World's fair ({1}): opens {2}" },
	expo_row_none = { ja = "会場：未設置。建設メニューから選んでください。", en = "Site: not placed. Select it in the build menu." },
	expo_row_building = { ja = "会場：建設中（{1}）。鋼鉄と板を運び込んでください。", en = "Site: under construction ({1}). Deliver steel and planks." },
	expo_row_complete = { ja = "会場：完成", en = "Site: complete" },
	expo_row_open = { ja = "万国博覧会（{1}）：開催中、{2}に閉幕", en = "World's fair ({1}): open, closes {2}" },
	any_row_figures = { ja = "来場者 {1}人、町の経験値 +{2}", en = "{1} visitors, town experience +{2}" },
	expo_row_closed = { ja = "万国博覧会（{1}）：来場者 {2}人、町の経験値 +{3}", en = "World's fair ({1}): {2} visitors, town experience +{3}" },
	expo_stop = {
		ja = "会場の入口の近くに、旅客用の停留所か駅を設置してください。",
		en = "Place a passenger stop or station near the entrance of the site.",
	},
	games_stop = { ja = "会場の入口の近くに、旅客用の停留所か駅を設置してください。", en = "Place a passenger stop or station near the entrance of the stadium." },
	games_row_closed = { ja = "国際大会（{1}）：来場者 {2}人、町の経験値 +{3}", en = "International Games ({1}): {2} visitors, town experience +{3}" },
	games_row_open = { ja = "国際大会（{1}）：開催中、{2}に閉幕", en = "International Games ({1}): open, close {2}" },
	games_row_complete = { ja = "会場：完成", en = "Stadium: complete" },
	games_row_building = { ja = "会場：建設中（{1}）。鋼鉄と板を運び込んでください。", en = "Stadium: under construction ({1}). Deliver steel and planks." },
	games_row_none = { ja = "会場：未設置。建設メニューから選んでください。", en = "Stadium: not placed. Select it in the build menu." },
	games_row_prep = { ja = "国際大会（{1}）：{2}に開幕", en = "International Games ({1}): opens {2}" },

	-- the build menu's item
	expo_tip_not_accepted = { ja = "引き受けた万国博覧会がありません", en = "No world's fair has been accepted" },
	games_tip_not_accepted = { ja = "引き受けた国際大会がありません", en = "You have not accepted the International Games" },
	any_tip_placed = { ja = "すでに設置しています", en = "Already placed" },
	expo_tip_over = { ja = "万国博覧会は終わりました", en = "The world's fair is over" },
	games_tip_over = { ja = "国際大会は終わりました", en = "The International Games are over" },
	expo_tip_cancelled = { ja = "万国博覧会は中止になりました", en = "The world's fair was cancelled" },
	games_tip_cancelled = { ja = "国際大会は中止になりました", en = "The International Games were cancelled" },
	any_tip_wrong_town = { ja = "最寄りの町が{1}になる場所に設置してください", en = "Place it where {1} is the nearest town" },
}

-- the key of a kind's text in either table: its own, or every kind's
function M.key(id, name)
	local own = id .. "_" .. name
	return (M.runtime[own] or M.strings[own]) and own or "any_" .. name
end

return M
