-- The container event's text: the window that opens once per save when
-- the container yard comes (aom_window/events.lua; ship_rework's slice,
-- 1966 or at once in a game started later; not while ship_rework is off).
-- The same text in every cultural region, shaped as the super express
-- event's (express_fare/event_text.lua): title, background, game (one line
-- each), artCredit, button, buttonTooltip (the keys are aom_window's
-- event_container_<field>).
-- The title (after Marc Levinson's book The Box), the background, the
-- picture's credit and the button, a quotation of Malcom McLean's, as
-- chosen with the player 2026-11-22; the game lines are the ship rework's
-- stage 2, approved 2026-11-23. Sources: Levinson, The Box and The Box That
-- Shrank the World (Works That Work 2); BLG Logistics, 50 Jahre
-- Containerumschlag in Deutschland; Hummels, JEP 21(3), 2007; UNCTAD,
-- Review of Maritime Transport 2025; Ebeling, Evolution of a Box, 2009.
-- The picture is ship_rework/event_art.tga (named in events.lua); the
-- credit is shown only with a picture.
local text = require "hummer_age_of_mobility::/core/text.lua"
local tbl = require "hummer_age_of_mobility::/features/ship_rework/table.lua"

-- {1} in the game lines: the yard's goods factor, from the ship table, so a
-- playtest change of the table keeps the window true
local FACTOR = tbl.YARD.loadSpeedModifier

local function filled(lines)
	local out = {}
	for i, l in ipairs(lines) do out[i] = text.fill(l, FACTOR) end
	return out
end

return {
	title = { ja = "The Box", en = "The Box" },
	background = {
		ja = "1950年代の港の荷役は、袋や樽、木箱を一つずつ人の手で扱うものでした。1954年、アメリカから西ドイツへ渡った在来型の貨物船“ウォリアー号”は、19万4582個もの貨物を積んでいました。貨物はトラックや貨車から一つずつ倉庫へ移され、船倉へ下ろして固定され、着いた港ではその逆が繰り返されました。大西洋の航海そのものは10日半でしたが、倉庫での保管や積み替えに日数を取られ、発送から到着まで3か月以上かかった貨物もありました。これより前の1953年、アメリカでトラック運送会社を営んでいたマルコム・マクリーンは、幹線道路の混雑で自社のトラックが遅れることを案じ、トレーラーを船に載せて東海岸沿いに運ぶことを考えました。やがて彼は、トレーラーを車輪ごと船に積むという最初の案を改め、台車と車輪を外した箱だけを積み重ねて運ぶことにしました。車輪が付いたままでは積み重ねられず、船の場所を無駄にするためでした。そこで彼は、第二次世界大戦中に大量に造られ、戦後に余っていたT2型タンカーを2隻買い取り、甲板に箱を載せる台を取り付けました。1956年4月26日、そのうちの1隻“アイデアルX号”が、58個のアルミ製の箱、“コンテナ”を積んで、ニューアークからヒューストンへ向けて出港しました。マクリーンの会社の会計担当は、港で貨物1トンを船に積み込む費用を、在来型の貨物船の平均5.83ドルに対し、およそ37分の1の15.8セントと見積もりました。それから10年後の1966年4月、マクリーンの海運会社シーランド社は、コンテナ船だけで大西洋を渡る定期航路を開設しました。5月5日、この航路の船“フェアランド号”がロッテルダムを経て西ドイツのブレーメンに入港しました。船に備え付けのクレーンが箱をトレーラーの台車に降ろし、港は朝6時ごろから2交代で荷揚げを続けて、およそ100個をその日の夜10時までに降ろし終えました。在来型の貨物船なら、同じほどの貨物の荷揚げに何日もかかるのが当たり前でした。コンテナの荷役を目にした海運関係者の多くは、これが広まれば港の仕事は無くなり、海運のすべてが変わってしまうと受け止めました。しかしながら、コンテナ革命によっても運送コストは期待したほど下がらず、浮いた費用は1970年代の燃料費や船価の高騰に打ち消されて、海上運賃が品物の値段に占める割合は、2000年代に入っても1950年代と大きくは変わりませんでした。変わったのは、時間と正確さでした。荷揚げは劇的に速くなり、貨物が港や倉庫で船を待つ日数も短くなって、品物は予定した日に届くようになりました。コンテナとコンピューターの組み合わせは、トヨタ自動車や本田技研工業のような日本の自動車会社が、必要な部品を必要なときに届けさせる“ジャスト・イン・タイム”の生産を進めるのを支えました。届く日が正確になるほど、企業は安く作れる場所を求めて遠い国にまで手を伸ばすようになり、アジアが“世界の工場”となる道が開かれました。アイデアルX号のたった58個の箱から始まったコンテナの物語は、今日、1日に約47万TEU（長さ20フィートのコンテナに換算した数）が世界の海を行き交い、世界の物流を支えるまでになりました。コンテナの登場は物流の革命にとどまらず、どこで何を作るかを変え、世界の工業地帯の地図そのものを書き換えるほどの影響を及ぼしました。",
		en = "In the ports of the 1950s, cargo handling meant moving sacks, barrels and crates one by one, by hand. In 1954 the break-bulk freighter Warrior, crossing from the United States to West Germany, carried 194,582 separate bags, barrels, wooden crates and paperboard cartons. Each item was moved from truck or railcar into a warehouse, lowered into the hold and wedged in place, and at the far end the process was reversed. The Atlantic crossing itself took ten and a half days, but with days lost to storage in warehouses and transfers, some of the cargo took more than three months from dispatch to arrival. A year earlier, in 1953, Malcom McLean, who ran a trucking company in America, worried that congested highways would delay his trucks, and thought of carrying the trailers along the East Coast by ship. Later he dropped his first plan of shipping the trailers on their wheels: the ships would carry only the trailer bodies, stacked, leaving the chassis and wheels behind, since wheels could not be stacked and wasted space aboard. He bought two T2 tankers, built in great numbers during the Second World War and left over after it, and fitted their decks to carry the boxes. On 26 April 1956 one of them, the Ideal X, sailed from Newark for Houston with 58 aluminium boxes, containers, aboard. McLean's accountants put the cost of loading a ton of cargo aboard at 15.8 cents, about a thirty-seventh of the $5.83 on an average break-bulk freighter. Ten years on, in April 1966, McLean's shipping line, Sea-Land, opened a regular transatlantic service carried by container ships alone. On 5 May its Fairland, by way of Rotterdam, put into Bremen in West Germany. The ship's own cranes lowered the boxes onto trailer chassis; working two shifts from about six in the morning, the port had unloaded about a hundred by ten that night. On a break-bulk freighter, unloading that much cargo usually took days. Many in shipping who saw containers handled this way felt that if it caught on, the work of the docks would disappear and everything in shipping would change. Yet even the container revolution did not cut transport costs as much as hoped: the savings were eaten up by the soaring fuel and ship prices of the 1970s, and ocean freight's share of the price of goods was, even in the 2000s, not much lower than in the 1950s. What changed was time and precision. Unloading became dramatically faster, cargo spent far fewer days waiting in ports and warehouses, and goods arrived on the day planned. The container, combined with the computer, helped Japanese carmakers such as Toyota and Honda develop just-in-time production, in which suppliers deliver parts only as they are needed. The more precise the day of arrival, the farther companies reached in search of cheaper places to make things, and the way opened for Asia to become the workshop of the world. The story of the container, which began with the Ideal X's mere 58 boxes, has grown until today about 470,000 TEU (twenty-foot equivalent units) cross the world's seas every day, carrying the world's trade. The container was more than a revolution in logistics: it changed where things are made, and redrew the very map of the world's industrial regions.",
	},
	-- what the mod does from now (as the era popup's game changes)
	game = {
		ja = filled({
			"港にコンテナヤードを建てられるようになります。",
			"コンテナヤードでは、商品貨物（本・衣類・工具・食料など）の積込速度が {1}倍になります。着けられるのは大型船だけです。",
			"ばら積み貨物は、コンテナヤードでは積込速度が下がります。",
			"この年から、商品貨物だけを運ぶコンテナ船のトラ・コースター・シップが買えます。",
		}),
		en = filled({
			"Container yards can now be added to ports.",
			"At a container yard, goods cargo (books, clothes, tools, food and the like) loads {1} times as fast. Only large ships can berth there.",
			"Bulk cargo loads more slowly at a container yard.",
			"The Tora Coaster Ship, a container ship for goods cargo only, is available from this year.",
		}),
	},
	-- the picture's credit (shown under the picture only)
	artCredit = {
		ja = "左：1946年、ロッテルダムで人手によるバナナの荷揚げ（Anefo / Nationaal Archief、CC0）。右：1966年、同じ港でコンテナの荷揚げ（Nederlandse Spoorwegen / Het Utrechts Archief、CC0）",
		en = "Left: unloading bananas by hand, Rotterdam, 1946 (Anefo / Nationaal Archief, CC0). Right: unloading containers in the same port, 1966 (Nederlandse Spoorwegen / Het Utrechts Archief, CC0)",
	},
	-- a quotation of McLean's, whose words it is in the tooltip (as the era
	-- texts' quotation buttons)
	button = { ja = "船は海の上でしか稼がない", en = "A ship earns money only when she's at sea" },
	buttonTooltip = {
		ja = "マルコム・マクリーンの言葉（C. W. Ebeling「Evolution of a Box」、Invention & Technology、2009年による）",
		en = "Malcom McLean, as quoted in C. W. Ebeling, \"Evolution of a Box\", Invention & Technology, 2009",
	},
}
