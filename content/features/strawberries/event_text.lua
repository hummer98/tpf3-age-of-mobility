-- The strawberry event's text: the window that opens once per save when
-- strawberries first come into the game (aom_window/events.lua; the
-- strawberries feature, from 1910 or at once in a game started later).
-- The same text in every cultural region. Shaped as an era introduction:
-- title (the heading), background (the period's story), game (what the mod
-- does with it, one line each), art + artCredit (the picture and its
-- credit, always shown under it), button (the close button's flavour
-- text), gameNeeds (the feature each game line needs, by its number).
-- sources are kept for reference only: the window shows the
-- picture's credit, not the source list.
-- The whole table may be replaced by a new version of the text; nothing
-- else reads these fields (a missing field is left out of the window).
-- The facts: S. W. Fletcher, The Strawberry in North America (1917),
-- pp. 54-74, which quotes the period's journals and papers.
return {
	title = { ja = "いちご急行、北へ", en = "The strawberry express heads north" },
	background = {
		ja = "冷蔵貨車が普及する前、いちごはとりわけ運ぶのが難しい果物の一つでした。1871年の園芸誌は「果物列車の到着が1時間違えば、積んでいる果物すべてが1クォートあたり5〜10セント値下がりする」と書き、ある列車では1時間の遅れで生産者の損失が1万〜2万ドルに上ったと伝えています。朝の市場に間に合わなかったいちごは、翌朝の市場まではもたなかったのです。そこで鉄道は、果物の貨車を旅客列車に連結し、やがて旅客列車並みのダイヤで走る果物専用の急行列車を仕立てました。1867年には、イリノイ・セントラル鉄道が南イリノイからシカゴへ、いちご専用の直通列車「サンダーボルト急行」を旅客列車のダイヤで走らせています。遠い南部の産地と北の都市をつないだのは、氷を積んだ冷蔵貨車でした。1887年、途中の給氷まで一貫して受け持つ冷蔵貨車の専用便がわずか6両で始まりました。この方式は多くの会社や鉄道に広まり、1901年には冷蔵便の貨車が6万両を超えました。沿線の給氷所で氷を積み足しながら、いちごは1,000〜3,000マイル先まで良い状態で届くようになりました。1906年5月5日には、チャドボーンを含むノースカロライナの産地から、1日で226両のいちごの貨車が出たと伝えられています。それでもこの年は鉄道と冷蔵貨車が追いつかず、何千ブッシェルものいちごが、貨車が来ないまま畑や駅で腐りました。",
		en = "Before the refrigerator car came into wide use, strawberries were among the hardest fruit to carry. \"An hour's difference in the arrival of a fruit train is sufficient to cause a decline in the price of 5 to 10 cents a quart upon all the fruit it carries,\" a horticultural journal wrote in 1871, telling of one train whose hour's delay cost the growers $10,000 to $20,000. Berries that missed the early morning market would not keep until the next. So the railways first attached fruit cars to passenger trains, and then put on special fast fruit trains, run as nearly as possible on passenger schedule; in 1867 the Illinois Central put on a through strawberry train from southern Illinois to Chicago, the \"Thunderbolt Express\", on passenger train schedule. What tied the distant southern fields to the northern cities was the ice-cooled refrigerator car. A through refrigerator service, re-icing its cars on the way under one management, began with six cars in 1887. The method was taken up by many private lines and railroads, and by 1901 refrigerator service ran over 60,000 cars. Taking on fresh ice at icing stations along the way, berries were carried 1,000 to 3,000 miles and arrived in excellent condition. On 5 May 1906, it was reported, 226 cars of strawberries moved in one day from the North Carolina district that included Chadbourn. Even so the railways and the refrigerator cars could not keep pace that year, and thousands of bushels were left to rot in the fields and at the depots for want of cars.",
	},
	-- what the mod does from now (as the era popup's game changes)
	game = {
		ja = {
			"一番大きい町が、いちごを求めるようになりました。産地のいちご農園は、少し離れたほかの町のそばに1つだけあります。",
			"いちごは期限の短い生鮮貨物です。期限の残りが多いうちに町の建物に届けるほど、割増運賃と町の経験値が増え、半分以上残っていれば最大になります。1個あたりの町の経験値は、バニラの野菜の8倍です。",
		},
		en = {
			"The biggest town now asks for strawberries. There is a single strawberry farm, near another town some way off.",
			"Strawberries are a fresh cargo with a short deadline: the more of the deadline left when they reach the town's buildings, the higher the fare bonus and the town experience, at their highest with half or more left. Each item earns eight times the town experience of vanilla's vegetables.",
		},
	},
	-- the feature each game line tells of, by its number (a line whose
	-- feature is off is left out of the window): the second line is
	-- cargo_freshness's fare bonus and town experience
	gameNeeds = { nil, "cargo_freshness" },
	-- the 1907 postcard trimmed of its border and caption, 720x405 like the
	-- era art (24-bit uncompressed TGA, rows bottom-up)
	art = "hummer_age_of_mobility::/features/strawberries/event_art.tga",
	artCredit = {
		ja = "1907年、ノースカロライナ州チャドボーンで、いちごを貨車に積む。絵はがき（発行：Paul E. Trouche、UNC Libraries、Flickr の UNC Libraries Commons 経由）、パブリックドメイン",
		en = "Loading strawberries at Chadbourn, North Carolina, 1907. Postcard published by Paul E. Trouche (UNC Libraries, via UNC Libraries Commons on Flickr), public domain",
	},
	button = { ja = "朝の市場に間に合わせよう！", en = "Make the morning market!" },
	sources = {
		{ title = "S. W. Fletcher, The Strawberry in North America (Macmillan, 1917), pp. 54-74: The Horticulturist 1871 on an hour's delay (5-10 cents a quart, $10,000-20,000 on one train), fruit trains on passenger schedule, the Illinois Central's Thunderbolt Express of 1867, F. A. Thomas's through refrigerator service from 6 cars (1887); refrigerator service, taken up by many private lines and railroads, over 60,000 cars operated (1901), icing stations, 1,000-3,000 miles, North Carolina district (Chadbourn) reported 226 cars on 5 May 1906 (Wilmington Messenger, 6 May 1906), berries left to rot for want of cars", url = "https://archive.org/details/strawberryinnort01flet" },
		{ title = "Loading strawberries in Chadbourn, 1907 (Wikimedia Commons, public domain; UNC Libraries Commons)", url = "https://commons.wikimedia.org/wiki/File:Loading_strawberries_in_Chadbourn,_1907.jpg" },
	},
}
