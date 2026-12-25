-- Texts of era_and_region's notices: { ja = ..., en = ... } like the
-- feature's own name and params. M.strings() flattens them into the
-- feature's F.strings, so tools/generate.lua writes them to strings.json and
-- the notice script reads them through _() (core/text.lua); these tables
-- stay the fallback where _ does not know a key.
-- History only: the texts describe, the feature changes no numbers.
local psx = require "hummer_age_of_mobility::/features/passenger_speed_xp/model.lua"
local vem = require "hummer_age_of_mobility::/features/vehicle_emissions/model.lua"
local epx = require "hummer_age_of_mobility::/features/exposure_pollution_rating/exposure.lua"
local upol = require "hummer_age_of_mobility::/features/industry_upgrades/pollution.lua"
local uboost = require "hummer_age_of_mobility::/features/industry_upgrades/boost.lua"
local cmaint = require "hummer_age_of_mobility::/features/clean_maintenance/logic.lua"
local cdepot = require "hummer_age_of_mobility::/features/clean_depot/logic.lua"
local priceIndex = require "hummer_age_of_mobility::/core/price_index.lua"
local text = require "hummer_age_of_mobility::/core/text.lua"
local l10n = require "hummer_age_of_mobility::/core/l10n.lua"
local number = require "hummer_age_of_mobility::/core/number.lua"

local M = {}

M.FIRST_DECADE = 1900
-- the game is taken to end about 2035 (D-20261116-68): no
-- outlook texts for the 2040s and 2050s; a save played on past 2039 sees
-- no new introduction (logic.lua: d <= LAST_DECADE)
M.LAST_DECADE = 2030

-- A region without its own text for a decade (an unknown region, or a
-- decade missing from its list) borrows Europe's, marked in the notice
M.FALLBACK = "europe"

M.decades = {}

-- One entry per decade a game can start in or reach (starts are 1900-2020).
-- Shape (M.isRich): title, impacts = { vehicles, systems }, background,
-- button, buttonTooltip (optional: whose words the button quotes), sources =
-- { { title, url } }, image (optional) with imageCredit, endingExceptions
-- (optional: background sentences allowed another ending), each text { ja, en }
-- and each list { ja = {lines}, en = {lines} } with as many lines in both.
--   vehicles: new and ended vanilla vehicles, made by
--     an external tool from a vehicle inventory (the
--     generator says "base game"; the player-facing word here is vanilla)
--   systems: what this mod's own rules change that decade ({} when nothing);
--     the expected speed lines are not written here but made from
--     passenger_speed_xp's table for the player's region (M.expectedLines)
-- Present-day money: the converters named in each decade's sources, yen at
-- the November 2026 rate (1 EUR ~ 177 JPY, 1 GBP ~ 212 JPY). Decades from
-- 2030 are outlooks as of November 2026. The 1850s-1890s of the draft
-- are not used: no game starts then.
M.decades.europe = {}
local E = M.decades.europe

E[1900] = {
	title = { ja = "蒸気の乗合自動車、パリへ", en = "A steam omnibus drives to Paris" },
	impacts = {
		vehicles = {
			ja = {
				"1900年: 販売終了 — ロシア鉄道 Class V Type 1",
				"1901年: Ce 2/2 SchSt（トラム、電気、40 km/h、旅客 21）",
				"1902年: Dux（バス、内燃、30 km/h、旅客 5）",
				"1903年: 販売終了 — D 1/3",
				"1905年: ロベサント（バス、蒸気、25 km/h、旅客 6） — バニラで最初の蒸気のバス。時代背景の蒸気の乗合自動車",
				"1905年: 蒸気トラック（トラック、蒸気、25 km/h、貨物 10） — バニラで最初の蒸気のトラック",
				"1905年: 販売終了 — アメリカ製四輪馬車、路面馬車、四輪馬車、トロイカ",
				"1906年: 4-4-2 アトランティック（機関車、蒸気、100 km/h）",
				"1906年: ロシア鉄道 Class SCH（機関車、蒸気、75 km/h）",
				"1907年: 樽付き馬車（トラック、馬、20 km/h、貨物 10）",
				"1907年: 販売終了 — ヨーロッパの四輪馬車、ロシア鉄道 Class T Type 1、Stagecoach",
				"1908年: 販売終了 — 4-4-0 The General",
				"1909年: Gaggenau C40（バス、内燃、40 km/h、旅客 8）",
			},
			en = {
				"1900: off sale — Russian Class V Type 1",
				"1901: Ce 2/2 SchSt (tram, electric, 40 km/h, 21 passengers)",
				"1902: Dux (bus, combustion, 30 km/h, 5 passengers)",
				"1903: off sale — D 1/3",
				"1905: L'Obéissante (bus, steam, 25 km/h, 6 passengers) — vanilla's first steam bus; the steam omnibus of the background",
				"1905: Steam Truck (truck, steam, 25 km/h, 10 cargo) — vanilla's first steam truck",
				"1905: off sale — American Horse-Drawn Carriage, Horse-Drawn Streetcar, Horse-drawn Carriage, Troika",
				"1906: 4-4-2 Atlantic (locomotive, steam, 100 km/h)",
				"1906: Russian Class SCH (locomotive, steam, 75 km/h)",
				"1907: Horse Carriage with Barrels (truck, horse, 20 km/h, 10 cargo)",
				"1907: off sale — European Horse-Drawn Carriage, Russian Class T Type 1, Stagecoach",
				"1908: off sale — 4-4-0 The General",
				"1909: Gaggenau C40 (bus, combustion, 40 km/h, 8 passengers)",
			},
		},
		systems = {
			ja = {},
			en = {},
		},
	},
	background = {
		ja = "1875年10月9日、フランス西部の町ル・マンから、蒸気で走る乗合自動車“ロベサント”がパリへ向けて走り出しました。造ったのは、ル・マンで代々教会の鐘を鋳造してきたアメデ・ボレーでした。ロベサントという車の名前は、フランス語で“従順なもの”という意味で、思いどおりに曲がる操縦のよさから付けられました。車は1873年の末に完成し、重さは4.8トン、2列の長椅子に12人が座れました。ボイラーにはパリの消防ポンプで評判のよかった型を選び、左右に1基ずつ置いた2気筒の蒸気機関が、それぞれ鎖で後輪を回しました。前輪は左右が別々に向きを変える仕組みで、曲がるときに内と外の車輪が正しい角度になるよう作られていました。平地では最高で時速40kmほど、長い道のりでも平均時速約19kmを保ち、120‰の坂も登れました。1kmを走るごとに、石炭を4.5kg、水を20リットル使いました。当時のフランスでは、蒸気で道路を走る車にも農業・商業・公共事業省の省令による規制があり、人であれ、貨物であれ、運行には許可を得なければなりませんでした。走る範囲が一つの県の中なら県知事が、二つ以上の県にまたがるなら公共事業大臣が許可を出し、速さは時速20km以下と定められていました。ロベサントは1873年にサルト県知事の許可を得ていましたが、それで走れるのは県の中だけでした。公共事業大臣ウジェーヌ・カイヨーが自ら試乗して満足したのを機に、ボレーはもっと広い範囲を走れる許可を願い出ました。県や技師、省のあいだで何度も書類がやり取りされ、1875年8月26日、大臣はパリと9つの県を走る許可に署名しました。約230kmの道のりは、給水と食事の休みを含めて約18時間かかりました。大臣の許可があったにもかかわらず、75通もの違反の調書を取られたと、後にボレーは語りました。ただ、そのどれも罪に問われることはありませんでした。最終目的地であるパリに到着したロベサントは、パリを走ることを許された最初の個人の自動車になり、町で大評判になりました。当時の道を行き交うのはほとんどが馬車で、道を走る車にとって、馬を驚かせないことは何より大事でした。新聞『フィガロ』の10月17日版では、前日の土曜の午後、ブーローニュの森の大通りを散歩していた人々が、馬もなしに走ってくる車に目を丸くした様子が伝えられました。車は音も立てずに急に止まり、その場で見事に向きを変え、すれ違う馬車の馬は少し驚いても、怯える馬は1頭もいませんでした。凱旋門の前の高台からは大勢の群衆がその走りを見守り、車はひとしきり走ったあと、凱旋門の広場でしばらく止まりました。道中どこでも人々は熱狂に近い好奇心で見つめ、拍手する人も多くいました。造りを詳しく記した論文は科学アカデミーに出され、高く評価されました。それでも、この車を注文する人は一人も現れませんでした。半世紀近くたった1923年、初めての24時間レースが開かれたその年に、息子のアメデは、ル・マンのサーキットで50歳になったロベサントを自ら運転してみせました。車はのちに、パリの国立工芸院の博物館に収められました。",
		en = "On 9 October 1875 a steam-driven omnibus, L'Obéissante, set off from Le Mans in western France for Paris. It was built by Amédée Bollée, whose family had cast church bells in Le Mans for generations. Its name means \"the obedient one\", for the way it turned exactly where its driver wanted. Finished at the end of 1873, it weighed 4.8 tonnes and seated twelve on two benches. Its boiler was of a type well regarded on Paris fire engines, and two two-cylinder steam engines, one on each side, each drove a rear wheel by chain. The front wheels turned on separate pivots, so that on a bend the inner and outer wheels each took the right angle. It reached about 40 km/h on the level, held an average of about 19 km/h over long distances, and climbed grades of 120‰. Every kilometre it burned 4.5 kg of coal and used 20 litres of water. In France at the time, steam vehicles on the roads came under an order (arrêté) of the Ministry of Agriculture, Commerce and Public Works: whether it carried passengers or goods, a service needed a permit. The prefect granted it when the service stayed within one department, the Minister of Public Works when it crossed two or more, and the speed was limited to 20 km/h. L'Obéissante had had the Sarthe prefect's permit since 1873, but that covered only the department. When the Minister of Public Works, Eugène Caillaux, took a ride in the car himself and declared himself satisfied, Bollée seized the moment to ask for a wider permit. Prefects, engineers and ministry offices exchanged papers again and again, and on 26 August 1875 the minister signed a permit to drive in Paris and nine departments. The 230 km took about eighteen hours, with stops for water and meals. Bollée later said that, ministerial permit or not, he had been handed some seventy-five police reports. None of them, though, ever led to a prosecution. On reaching Paris, its final destination, L'Obéissante became the first private motor vehicle allowed to drive in the city, and the talk of the town. Nearly everything on the roads then was horse-drawn, so for a road vehicle nothing mattered more than not frightening horses. On 17 October the newspaper Le Figaro reported that the afternoon before, a Saturday, strollers on the avenue du Bois-de-Boulogne had been astonished to see a carriage coming along with no horses at all. It made no noise, stopped short, and turned on the spot with wonderful precision; the horses of the passing carriages looked a little surprised, but not one took fright. From the terrace of the Arc de Triomphe a large crowd followed its moves, and after a brisk run it stopped for a while in the square around the Arc. Everywhere along the way people watched it with a curiosity close to enthusiasm, and many applauded. A paper describing its construction was presented to the Académie des sciences and well received. Yet not one was ever ordered. Nearly half a century later, in 1923, the year of the first 24-hour race there, his son Amédée drove the fifty-year-old L'Obéissante himself on the racing circuit at Le Mans. It went on to the museum of the Conservatoire national des arts et métiers in Paris.",
	},
	button = { ja = "ひとりでに走る馬車！", en = "A carriage that drove itself!" },
	buttonTooltip = { ja = "1875年10月17日の『フィガロ』紙が、ブーローニュの森の大通りに現れたロベサントを書いた言葉（« un break qui marchait tout seul »）", en = "Le Figaro, 17 October 1875, describing L'Obéissante on the Avenue du Bois-de-Boulogne" },
	image = "hummer_age_of_mobility::/features/era_and_region/art/europe_1900.tga",
	imageCredit = { ja = "1923年9月23日、ル・マンのサーキットを走るロベサント。写真：Agence Rol（フランス国立図書館 Gallica）、パブリックドメイン", en = "L'Obéissante at the Le Mans circuit, 23 September 1923. Photo: Agence Rol (Bibliothèque nationale de France, Gallica), public domain" },
	sources = {
		{ title = "L'Obéissante (Wikipédia: 9 octobre 1875, 230 km en 18 h, 75 contraventions, préfet de police, autorisation Caillaux du 26 août, 4 800 kg, 12 places, 40 km/h, aucune commande)", url = "https://fr.wikipedia.org/wiki/L%27Ob%C3%A9issante" },
		{ title = "Arrêté du 20 avril 1866, circulation des locomotives sur les routes ordinaires (Annales des ponts et chaussées 1866: art. 2 voyageurs ou marchandises, préfet / ministre selon le nombre de départements; art. 12 20 km/h)", url = "https://archive.org/details/annalesdesponts29chaugoog" },
		{ title = "Pierre Souvestre, Histoire de l'automobile, 1907 (arrêté du préfet de la Sarthe 1873, essai et permis de Caillaux du 26 août 1875, Paris et neuf départements, via Chartres; « fit sensation », sans effrayer les chevaux; Le Figaro du 17 octobre 1875 cité: avenue du Bois-de-Boulogne, « un break qui marchait tout seul », aucun cheval effrayé, foule à l'Étoile, applaudissements; pp. 129-130)", url = "https://archive.org/details/bnf-bpt6k5495467j" },
		{ title = "Histoire de la locomotion terrestre, L'Illustration 1936 (Bollée « prétendait » 75 contraventions malgré l'autorisation ministérielle)", url = "https://archive.org/details/histoiredelaloco0000vari" },
		{ title = "Naissance du code de la route (Jean Orselli, ONISR: loi du 30 mai 1851 sur la police du roulage; locomotives routières, décret du 25 janvier 1865, arrêté du 20 avril 1866, circulaire du 30 avril 1866)", url = "https://www.onisr.securite-routiere.gouv.fr/sites/default/files/2019-11/Naissance%20code%20de%20la%20route%20Jean%20Orselli.pdf" },
		{ title = "Amédée Bollée (Wikipedia: bellfounder, Field boiler, two V-twin engines, chain drive, double-pivot steering, 12 mph average, 4.5 kg coal and 20 l water per km, horses not disturbed, no orders, 1923 drive at the Circuit de la Sarthe \"during its inaugural year\", CNAM)", url = "https://en.wikipedia.org/wiki/Am%C3%A9d%C3%A9e_Boll%C3%A9e" },
		{ title = "1923 24 Hours of Le Mans (Wikipedia: 26-27 May 1923, the first 24 Hours of Le Mans, Circuit de la Sarthe)", url = "https://en.wikipedia.org/wiki/1923_24_Hours_of_Le_Mans" },
		{ title = "L'Obéissante steam-powered omnibus (Musée des arts et métiers, Google Arts & Culture: welcome in Paris, about 75 police reports, never prosecuted, Inv. 16851-0001)", url = "https://artsandculture.google.com/asset/l-ob%C3%A9issante-steam-powered-omnibus/1AEtYSOCVBmKuA" },
	},
}

E[1910] = {
	title = { ja = "マルヌのタクシー", en = "The taxis of the Marne" },
	impacts = {
		vehicles = {
			ja = {
				"1910年: AEG動力車（トラム、電気、25 km/h、旅客 11）",
				"1910年: PS トリリウム（船、20 km/h、旅客 50）",
				"1910年: ロシア鉄道 Class S（機関車、蒸気、115 km/h）",
				"1910年: シドニー市電 24形（トラム、電気、35 km/h、貨物 10）",
				"1910年: 販売終了 — Borsig、小型馬車、Wilhelm I",
				"1912年: Benz 3-Ton（トラック、内燃、30 km/h、貨物 12）",
				"1913年: 郵便バス ET 13（バス、内燃、30 km/h、旅客 8）",
				"1913年: シャフハウゼン（船、32 km/h、旅客 66）",
				"1913年: 販売終了 — ロシア鉄道 Class GV",
				"1914年: バーデン クラス VI c（機関車、蒸気、90 km/h）",
				"1915年: ロシア鉄道 Class YE（機関車、蒸気、70 km/h）",
				"1915年: スターンウィーラー（船、20 km/h、旅客 30、貨物 56）",
				"1915年: 販売終了 — ドロシュキー、鉄道馬車",
				"1916年: Mack AC（トラック、内燃、30 km/h、貨物 12）",
				"1918年: 中国国鉄 JF1形（機関車、蒸気、80 km/h）",
				"1919年: ダイムラー デッキ席車（バス、内燃、35 km/h、旅客 12）",
			},
			en = {
				"1910: AEG Motor Car (tram, electric, 25 km/h, 11 passengers)",
				"1910: PS Trillium (ship, 20 km/h, 50 passengers)",
				"1910: Russian Class S (locomotive, steam, 115 km/h)",
				"1910: Sydney 24s Motor Car (tram, electric, 35 km/h, 10 cargo)",
				"1910: off sale — Borsig, Small Horse Carriage, Wilhelm I",
				"1912: Benz 3-Ton (truck, combustion, 30 km/h, 12 cargo)",
				"1913: Postbus ET 13 (bus, combustion, 30 km/h, 8 passengers)",
				"1913: Schaffhausen (ship, 32 km/h, 66 passengers)",
				"1913: off sale — Russian Class GV",
				"1914: Baden Class VI c (locomotive, steam, 90 km/h)",
				"1915: Russian Class YE (locomotive, steam, 70 km/h)",
				"1915: Sternwheeler (ship, 20 km/h, 30 passengers, 56 cargo)",
				"1915: off sale — Droshky, Horse Tram",
				"1916: Mack AC (truck, combustion, 30 km/h, 12 cargo)",
				"1918: Chinese Class JF1 (locomotive, steam, 80 km/h)",
				"1919: Daimler Deck Seat Car (bus, combustion, 35 km/h, 12 passengers)",
			},
		},
		systems = {
			ja = {},
			en = {},
		},
	},
	background = {
		ja = "1914年6月28日、サラエボで放たれた銃弾をきっかけに、欧州の列強は次々と戦争に加わり、8月には欧州じゅうが戦火に包まれました。多くの人は、戦争は「クリスマスまでには終わる」と考えていました。英国の作家H・G・ウェルズは、ドイツの軍国主義を打ち倒せば世界から戦争が無くなると説き、これを「戦争を終わらせる戦争」と呼びました。そう、第一次世界大戦が始まったのです。ドイツ軍はベルギーを経てフランスへ侵攻しました。9月の初めにはパリの北東わずか数十キロまで迫り、政府はボルドーへ移っていました。ところがドイツ軍の右翼（クルック将軍の第1軍）はパリを攻めずに、その東をかすめて南東へ向きを変え、パリの側に横腹をさらしました。これを好機とみたパリ軍事総督ガリエニ将軍は、急遽編成されたモヌリー将軍の第6軍をもって、ウルク川方面からその側面を攻撃するよう、総司令官ジョッフルを説き伏せました。反攻は9月6日に開始と決まり、第6軍への増援を一刻も早く前線へ送らなければなりませんでした。ところがパリのまわりの鉄道は混乱していて、前線へ兵員を送るには列車だけでは輸送力が足りませんでした。そこで9月6日の夜10時、廃兵院前の広場に、町じゅうから集められたタクシーが並びました。共和国親衛隊と警察官が街頭で片っ端からタクシーを徴発し、その数は630台にのぼりました。車はルノー社の小型タクシー（AG1）で、2気筒のエンジンで最高で時速35kmほどでした。タクシーは郊外の町ヴィルモンブルとガニーで第7歩兵師団の将兵を1台に4〜5人ずつ乗せ、約50km先の前線に近い町ナントゥイユ＝ル＝オードゥアンの近くまで運びました。料金はメーターどおりに国が払い、総額は約7万フラン、いまの価値でおよそ25万ユーロ（約4,400万円）でした。とはいえ、運ばれた兵は数千人にとどまり、第6軍の大半はそれまでに鉄道で前線に着いていたので、タクシーの軍事的な役割はごく小さなものでした。反攻そのものは実を結び、ドイツ軍は9月9日から北のエーヌ川まで退いて、パリは救われました。前線へ駆けつけたパリのタクシーの話は、この“マルヌの奇跡”とともに、ドイツ軍の進撃に立ち向かうフランスの決意の象徴になりました。ガリエニはのちに、タクシーを使ったことを「ごく単純な思いつき」と語りました。ただ、「クリスマスまでには終わる」と言われた戦争は、塹壕戦となって4年にわたり続き、兵士だけで約1,000万人が命を落としました。",
		en = "On 28 June 1914 shots fired in Sarajevo set the great powers of Europe falling into war one after another, and by August the whole continent was ablaze. Most people expected it to be \"over by Christmas\"; the English writer H. G. Wells, arguing that the defeat of German militarism would rid the world of war, called it \"the war that will end war\". Yes: the First World War had begun. The German armies swept through Belgium into France. By early September they had come within a few dozen kilometres of Paris, to its north-east, and the government had left for Bordeaux. But the German right wing, General Kluck's First Army, did not attack Paris: it swung south-east, passing east of the city, and laid its flank open to Paris. Seeing his chance, the military governor of Paris, General Gallieni, persuaded the commander-in-chief, Joffre, to throw the hastily formed Sixth Army of General Maunoury against that flank by the river Ourcq, north-east of the city. The counter-attack was to open on 6 September, and reinforcements for the Sixth Army had to reach the front at once; but the railways around Paris were in disorder, and trains alone lacked the capacity to move the troops to the front. So at ten o'clock on the night of 6 September, taxis gathered from all over Paris lined up on the Esplanade des Invalides, the square before the old soldiers' home. Republican Guards and policemen had commandeered every cab they could stop in the streets, 630 of them in all. The cars were small Renault cabs, the AG1, whose two-cylinder engine gave a top speed of about 35 km/h. At the suburbs of Villemomble and Gagny they took on men of the 7th Infantry Division, four or five to a cab, and drove them some 50 km to the area of Nanteuil-le-Haudouin, a town near the front. The state paid the fares on the meter, about 70,000 francs in all, roughly 250,000 euros today. That said, only a few thousand soldiers went by taxi; most of the Sixth Army had already reached the front by rail, and the cabs' military part was small. The counter-attack itself succeeded: from 9 September the Germans fell back north to the river Aisne, and Paris was saved. Together with this \"miracle of the Marne\", the taxis that rushed to the front became a symbol of France's determination to resist the German advance. Gallieni later called using the taxis \"a very simple idea\". But the war that was to be \"over by Christmas\" became a trench war that went on for four years and cost the lives of some ten million soldiers alone.",
	},
	button = { ja = "まあ、少なくともこれはありきたりではないな！", en = "Well, here at least is something out of the ordinary!" },
	buttonTooltip = { ja = "タクシーの列を見たガリエニ将軍の言葉とされる（バーバラ・タックマン『八月の砲声』）", en = "Attributed to General Gallieni on seeing the taxis (Barbara Tuchman, The Guns of August)" },
	image = "hummer_age_of_mobility::/features/era_and_region/art/europe_1910.tga",
	imageCredit = { ja = "1914年8月5日、パリのアンヴァリッド前に集められた徴発の自動車。写真：Agence Rol（フランス国立図書館 Gallica）、パブリックドメイン", en = "Requisitioned cars gathered at the Invalides, Paris, 5 August 1914. Photo: Agence Rol (Bibliothèque nationale de France, Gallica), public domain" },
	endingExceptions = {
		"そう、第一次世界大戦が始まったのです。",
	},
	sources = {
		{ title = "World War I casualties (Wikipedia: nine to 11 million military deaths, 15 to 22 million deaths in all)", url = "https://en.wikipedia.org/wiki/World_War_I_casualties" },
		{ title = "War to end war (Wikipedia: H. G. Wells, newspaper articles of August 1914, book The War That Will End War, defeat of German militarism to end war)", url = "https://en.wikipedia.org/wiki/War_to_end_war" },
		{ title = "Benoist Couliou, the short-war idea in France before 1914 (Francia, Heidelberg)", url = "https://journals.ub.uni-heidelberg.de/index.php/fr/article/download/40970/34631/131703" },
		{ title = "Musée de l'Armée: Taxi de la Marne (630 taxis, AG1, rôle « très secondaire »)", url = "https://www.musee-armee.fr/fileadmin/user_upload/Ressources_pedagogiques/2025/FicheObjet_TaxiVF.pdf" },
		{ title = "Taxis de la Marne (Wikipédia: 70 102 F ≈ 247 430 € de 2025)", url = "https://fr.wikipedia.org/wiki/Taxis_de_la_Marne" },
		{ title = "Renault Taxi de la Marne (Wikipedia: 50 km, rail)", url = "https://en.wikipedia.org/wiki/Renault_Taxi_de_la_Marne" },
		{ title = "First Battle of the Marne (Wikipedia: Germans 40 km from Paris, Kluck turns south-east and crosses the Marne east of Paris, German right flank vulnerable, counter-attack 6 Sept, retreat to the Aisne from 9 Sept, miracle de la Marne; race to the sea, four-year stalemate of trench warfare on the Western Front)", url = "https://en.wikipedia.org/wiki/First_Battle_of_the_Marne" },
		{ title = "Hérodote: 6 septembre 1914 (gouvernement à Bordeaux, Gallieni convainc Joffre, VIe armée de Maunoury)", url = "https://www.herodote.net/6_septembre_1914-evenement-19140906.php" },
		{ title = "Musée de l'Armée: Marne taxi (to reinforce Maunoury's 6th Army)", url = "https://www.musee-armee.fr/en/collections/museum-treasures/marne-taxi.html" },
	},
}

E[1920] = {
	title = { ja = "自動車だけの道", en = "A road for motor cars only" },
	impacts = {
		vehicles = {
			ja = {
				"1920年: ユンカース F.13 ヘルタ（飛行機、135 km/h、旅客 4） — バニラで最初の飛行機",
				"1920年: ニュルンベルクF形電動車（トラム、電気、35 km/h、旅客 12）",
				"1920年: レーティッシュ鉄道 Ge 2/2形（トラム、電気、40 km/h）",
				"1920年: 販売終了 — 馬車、プロイセン クラス T 3",
				"1921年: Ce 6/8 II クロコダイル（機関車、電気、90 km/h） — バニラで最初の電気の鉄道車両",
				"1921年: Schneider PB2（バス、内燃、35 km/h、旅客 9）",
				"1921年: 販売終了 — ロシア鉄道 Class B",
				"1922年: ヴィッカーズ J6860 ヴィクトリア（飛行機、150 km/h、貨物 8）",
				"1922年: 販売終了 — Ivan",
				"1924年: ACF M-300（気動車、ディーゼル、100 km/h） — バニラで最初のディーゼルの鉄道車両",
				"1924年: AMO F-15（トラック、内燃、40 km/h、貨物 12）",
				"1925年: フォッカー F VII A（飛行機、175 km/h、旅客 8）",
				"1925年: ソビエト路面電車 Xシリーズ（トラム、電気、40 km/h、貨物 13）",
				"1925年: テラノヴァ（船、30 km/h、貨物 200）",
				"1925年: イエロー コーチ モデル W（バス、内燃、40 km/h、旅客 10）",
				"1925年: 販売終了 — Stagecoach",
				"1926年: 販売終了 — 米国の路面馬車",
				"1927年: Ae 4/7（機関車、電気、100 km/h）",
				"1927年: Russian Class SU（機関車、蒸気、115 km/h）",
				"1927年: 販売終了 — BR 53 preuss. G 3、ロシア鉄道 Class PV",
				"1928年: フォード モデル 77（トラック、内燃、40 km/h、貨物 10）",
				"1928年: ゴータ車両製造 T1動力車（トラム、電気、60 km/h、旅客 14）",
			},
			en = {
				"1920: Junkers F 13 Herta (aircraft, 135 km/h, 4 passengers) — vanilla's first aircraft",
				"1920: Nuremberg F Motor Car (tram, electric, 35 km/h, 12 passengers)",
				"1920: Swiss Ge 2/2 (tram, electric, 40 km/h)",
				"1920: off sale — Horse Carriage, Prussian Class T 3",
				"1921: Ce 6/8 II Crocodile (locomotive, electric, 90 km/h) — vanilla's first electric rail vehicle",
				"1921: Schneider PB2 (bus, combustion, 35 km/h, 9 passengers)",
				"1921: off sale — Russian Class B",
				"1922: Vickers J6860 Victoria (aircraft, 150 km/h, 8 cargo)",
				"1922: off sale — Ivan ",
				"1924: ACF M-300 (diesel train set, diesel, 100 km/h) — vanilla's first diesel rail vehicle",
				"1924: AMO F-15 (truck, combustion, 40 km/h, 12 cargo)",
				"1925: Fokker F VII A (aircraft, 175 km/h, 8 passengers)",
				"1925: Russian X-Series (tram, electric, 40 km/h, 13 cargo)",
				"1925: Terra Nova (ship, 30 km/h, 200 cargo)",
				"1925: Yellow Coach Model W (bus, combustion, 40 km/h, 10 passengers)",
				"1925: off sale — Stagecoach",
				"1926: off sale — Horse-Drawn Streetcar USA",
				"1927: Ae 4/7 (locomotive, electric, 100 km/h)",
				"1927: Russian Class SU (locomotive, steam, 115 km/h)",
				"1927: off sale — BR 53 preuss. G 3, Russian Class PV",
				"1928: Ford Model 77 (truck, combustion, 40 km/h, 10 cargo)",
				"1928: Gotha T1 Motor Car (tram, electric, 60 km/h, 14 passengers)",
			},
		},
		systems = {
			ja = {},
			en = {},
		},
	},
	background = {
		ja = "1924年9月21日、イタリア国王ヴィットーリオ・エマヌエーレ3世を乗せた高級車ランチア・トリカッパが、ミラノから北へ延びる新しい道を走り出しました。ミラノと北の湖水地方の町を結ぶ、自動車だけが走れる有料の道（アウトストラーダ・デイ・ラーギ）のうち、ミラノ〜ヴァレーゼの区間の開通でした。同じ車には、この道を考えた技師ピエロ・ピュリチェッリが乗っていました。1920年代のミラノでは、近くの町コモやヴァレーゼと結ぶ道が求められていました。ピュリチェッリは、荷車や馬車、自転車や歩行者を入れずに車だけが速く走れる道を造り、その費用を通行料でまかなおうと考えたのでした。とはいえ、そのころイタリアの自動車は全国で8万台あまりにすぎず、お金を払ってまで車だけの道を走る人がどれだけいるかは、まだ分かりませんでした。それでもピュリチェッリは1921年に会社を作り、国の許可を得て工事を進めました。建設費は9,000万リラ、いまの価値でおよそ1億ユーロ（約177億円）でした。道は片側1車線の対面通行で、厚さ18〜20cmのコンクリートで舗装され、カーブの半径は400m以上、勾配は30‰以下に抑えられていました。1925年の通行料は17馬力までの車で12リラ、いまの約12ユーロでした。この値段にもかかわらず、1926年には、1日平均1,115台がこの道を利用し、計画のときに見込まれた1日1,000台を上回りました。ローマの新聞『ラ・トリブーナ』の記者は「寄木の床のように滑らかなコンクリートの上の、実に魅力的な旅」と書きました。この道は、町を避けて目的地どうしを速く結ぶ、近代的な高速道路の始まりと見なされ、各国の技術者が見学に訪れては手本にしました。",
		en = "On 21 September 1924 a Lancia Trikappa luxury car carrying King Victor Emmanuel III of Italy set off along a new road running north from Milan. It was the opening of the Milan-Varese stretch of a toll road for motor vehicles only, linking Milan with the towns of the northern lakes: the Autostrada dei Laghi, the \"motorway of the lakes\". With the King rode the engineer who had dreamed it up, Piero Puricelli. In the 1920s Milan wanted a better link to the nearby towns of Como and Varese. Puricelli's idea was a road for cars alone, with no carts, carriages, cyclists or walkers, paid for by tolls. Yet Italy then had only some 80,000 motor vehicles in the whole country, and no one could yet tell how many drivers would pay to use a road for cars alone. Even so, in 1921 Puricelli founded a company and went on to win government approval for the works. It cost 90 million lire, roughly 100 million euros today. It had one lane each way, a concrete slab 18-20 cm thick, curves of at least 400 m radius and grades of no more than 30‰. In 1925 a car of up to 17 hp paid 12 lire, about 12 euros today. Despite the price, by 1926 the road carried 1,115 vehicles a day on average, more than the 1,000 a day its planners had counted on. A reporter of the Rome newspaper La Tribuna called it \"a most attractive journey on concrete as smooth as a parquet floor\". The road came to be seen as the beginning of the modern motorway, a fast link between destinations that bypassed the towns, and engineers from many countries came to see it and took it as their model.",
	},
	button = { ja = "アクセルを踏み込め！", en = "Foot down!" },
	image = "hummer_age_of_mobility::/features/era_and_region/art/europe_1920.tga",
	imageCredit = { ja = "AI 生成のイメージ（実際の写真ではありません）", en = "AI-generated image (not a real photograph)" },
	sources = {
		{ title = "Autostrada dei Laghi (Wikipedia italiana: costi, pedaggi, traffico, La Tribuna, modello per le autostrade di altri paesi)", url = "https://it.wikipedia.org/wiki/Autostrada_dei_Laghi" },
		{ title = "La prima autostrada al mondo compie 100 anni (Motor1)", url = "https://it.motor1.com/news/734572/autostrada-milano-varese-laghi-anniversario-centenario/" },
		{ title = "Geopop: la prima autostrada (orari, pubblicità, ~80.000 veicoli)", url = "https://www.geopop.it/la-prima-autostrada-del-mondo-e-italiana-e-il-21-settembre-compie-102-anni/" },
		{ title = "換算: ISTAT, Il valore della moneta in Italia dal 1861 al 2024", url = "https://www.rivaluta.it/wp-content/uploads/2025/10/IL-VALORE-DELLA-MONETA-IN-ITALIA-DAL-1861-AL-2024-ISTAT.pdf" },
	},
}

E[1930] = {
	title = { ja = "マラード、蒸気の頂点", en = "Mallard, the summit of steam" },
	impacts = {
		vehicles = {
			ja = {
				"1930年: アルコ HH 600（機関車、ディーゼル、70 km/h）",
				"1930年: DL 3000 Witt（トラム、電気、30 km/h、旅客 19）",
				"1930年: フォード モデル AA（トラック、内燃、40 km/h、貨物 10）",
				"1930年: 快速艇（船、50 km/h、旅客 16）",
				"1930年: 販売終了 — 2-6-0 モーガル、ドゥナラ・キャッスル、樽付き馬車、蒸気トラム",
				"1931年: ロシア鉄道 Class FD（機関車、蒸気、85 km/h）",
				"1932年: 三菱ふそう B46（バス、内燃、50 km/h、旅客 8）",
				"1932年: 販売終了 — Dux",
				"1933年: ユンカース Ju 52 アイアン・アニー（飛行機、200 km/h、旅客 12、貨物 12）",
				"1934年: ペンシルベニア鉄道 GG1形（機関車、電気、160 km/h）",
				"1934年: 販売終了 — ロシア鉄道 Class F Fairlie",
				"1935年: イギリス国鉄 A4形（機関車、蒸気、145 km/h） — マラードはこの形式の1両",
				"1935年: CLe 2/4形 ローター・プファイル（電車、電気、125 km/h）",
				"1935年: ダグラス DC-3（飛行機、300 km/h、旅客 14）",
				"1935年: ミラノ市電 4000形（トラム、電気、40 km/h、旅客 25）",
				"1935年: ヴォトランス・トウボート・カーゴ（船、33 km/h、ばら積み 260）",
				"1935年: ヴォトランス・トウボート・タンカー（船、33 km/h、貨物 260）",
				"1935年: 販売終了 — ロベサント、Zoroaster",
				"1938年: GAZ MM（トラック、内燃、50 km/h、貨物 15）",
				"1938年: Gaz MM平台トラック（トラック、内燃、60 km/h、貨物 15）",
				"1939年: ザウアー・トゥッシャー（バス、内燃、50 km/h、旅客 10）",
				"1939年: 販売終了 — NW First Truck",
			},
			en = {
				"1930: ALCO HH 600 (locomotive, diesel, 70 km/h)",
				"1930: DL 3000 Witt (tram, electric, 30 km/h, 19 passengers)",
				"1930: Ford Model AA (truck, combustion, 40 km/h, 10 cargo)",
				"1930: Motor Launch (ship, 50 km/h, 16 passengers)",
				"1930: off sale — 2-6-0 Mogul, Dunara Castle, Horse Carriage with Barrels, Steam Tram",
				"1931: Russian Class FD (locomotive, steam, 85 km/h)",
				"1932: Mitsubishi Fuso B46 (bus, combustion, 50 km/h, 8 passengers)",
				"1932: off sale — Dux",
				"1933: Junkers JU-52 Iron Annie (aircraft, 200 km/h, 12 passengers, 12 cargo)",
				"1934: Pennsylvanian Class GG1 (locomotive, electric, 160 km/h)",
				"1934: off sale — Russian Class F Fairlie",
				"1935: British Class A4 (locomotive, steam, 145 km/h) — Mallard was one of the class",
				"1935: CLe 2/4 Roter Pfeil (electric train set, electric, 125 km/h)",
				"1935: Douglas DC-3 (aircraft, 300 km/h, 14 passengers)",
				"1935: Milano Series 4000 (tram, electric, 40 km/h, 25 passengers)",
				"1935: Votrans Towboat Cargo (ship, 33 km/h, 260 bulk)",
				"1935: Votrans Towboat Tanker (ship, 33 km/h, 260 cargo)",
				"1935: off sale — L'Obéissante, Zoroaster",
				"1938: GAZ MM (truck, combustion, 50 km/h, 15 cargo)",
				"1938: Gaz MM Flatbed Truck (truck, combustion, 60 km/h, 15 cargo)",
				"1939: Saurer Tüscher (bus, combustion, 50 km/h, 10 passengers)",
				"1939: off sale — NW First Truck",
			},
		},
		systems = {
			ja = {},
			en = {},
		},
	},
	background = {
		ja = "1938年7月3日、ロンドンとエディンバラを結ぶ幹線（イースト・コースト本線）のうち、イングランド東部の町グランサムの南に続くストーク・バンクと呼ばれる長い下り坂を、英国の鉄道会社ロンドン・アンド・ノース・イースタン鉄道（LNER）の蒸気機関車 A4 形の4468号“マラード”が駆け下りました。名目は、ブレーキの会社ウェスティングハウスの新しい急動ブレーキ（QSA 弁）の試験でした。本当の狙いは、ドイツの蒸気機関車05形002号が1936年に出した時速124.5マイル（約200.4km）の世界記録を破ることでした。計画は伏せられ、試験のために乗り込んだウェスティングハウスの技術者たちも、乗ってから初めて記録に挑むと告げられました。途中で止まったグランサムの北のバークストンで、降りたい人はタクシーでピーターバラの町へ向かってもよいと告げられましたが、誰も降りずに、そのまま挑戦に加わりました。秘密にしたのは、ライバルの鉄道会社ロンドン・ミッドランド・アンド・スコティッシュ鉄道（LMS）に前もって知られないためだったと言われました。リトル・バイサム駅とエッセンダイン駅の間で、公式の記録で時速125マイル（約201km）を出し、蒸気機関車の世界一の座は英国に移りました。ただ、記録を出したあと、車軸を回す中央の連接棒の軸受けが過熱して乗務員は速度を落とし、列車はピーターバラで別の機関車に引き継がれました。運転士ダディントンと LNER の検査官ジェンキンスは、エッセンダインの分岐で速度を落とさなければ、時速130マイル（約209km）も出せたと語りました。マラードを設計した LNER の主任技師ナイジェル・グレズリーは、1939年9月に再挑戦するつもりでした。ところが1939年9月1日にドイツがポーランドに攻め込み、3日には英国とフランスがドイツに宣戦を布告して、第二次世界大戦が始まりました。流線形の特急は8月31日を最後に運転を取りやめ、A4 形は重い戦時の列車を牽くことになって、記録への挑戦どころではなくなりました。こうして、再挑戦の機会がないまま残った時速125マイルは、その後も蒸気機関車の世界記録として破られることはありませんでした。",
		en = "On 3 July 1938 the A4 locomotive No. 4468 Mallard of the London and North Eastern Railway (LNER), one of Britain's big railway companies, came racing down Stoke Bank, a long descent south of the town of Grantham on the East Coast Main Line, the trunk route from London to Edinburgh. Officially it was a trial of Westinghouse's new quick-acting brake, the QSA valve. The real aim was the world record of 124.5 mph (200.4 km/h), set in 1936 by the German steam locomotive 05 002. The plan was kept quiet: the Westinghouse team on board for the brake trial were told only once aboard that they were going for the record, and when the train stopped at Barkston, north of Grantham, and they were told that anyone who wished could leave and take a taxi to Peterborough, not one got off; they all stayed for the attempt. One reason for the secrecy is said to have been to keep the rival London, Midland and Scottish Railway (LMS) from hearing of it beforehand. Between the stations of Little Bytham and Essendine, on the way down, Mallard reached an official 125 mph (about 201 km/h). The world title for steam had passed to Britain. But after the record the big-end bearing of the middle connecting rod, which drives the axle, overheated; the crew eased off, and at Peterborough another locomotive took over the train. Driver Duddington and LNER inspector Sid Jenkins said that, had they not had to slow for the junctions at Essendine, 130 mph (about 209 km/h) would have been possible. Nigel Gresley, the LNER's chief mechanical engineer who had designed Mallard, planned another attempt for September 1939. But on 1 September 1939 Germany invaded Poland, and on the 3rd Britain and France declared war on Germany: the Second World War had begun. The last streamlined expresses ran on 31 August, and the A4s were set to hauling wartime trains far heavier than they had been built for; record attempts were out of the question. Never challenged again, Mallard's 125 mph remained the world record for steam.",
	},
	button = { ja = "生き物のように跳び出した！", en = "She just jumped to it like a live thing!" },
	buttonTooltip = { ja = "マラードの運転士ジョー・ダディントンが、1944年に BBC ラジオで記録走行を振り返った言葉", en = "Driver Joe Duddington recalling the record run on BBC radio, 1944" },
	image = "hummer_age_of_mobility::/features/era_and_region/art/europe_1930.tga",
	imageCredit = { ja = "1948年5月5日、キングス・クロス駅のマラード。写真：Ben Brooksbank、CC BY-SA 2.0（16:9 に切り抜き・縮小）", en = "Mallard at King's Cross, 5 May 1948. Photo: Ben Brooksbank, CC BY-SA 2.0 (cropped to 16:9 and resized)" },
	sources = {
		{ title = "LNER Class A4 4468 Mallard (Wikipedia: trial of the Westinghouse QSA brake; middle big end overheated, replaced at Peterborough; crew thought 130 mph possible without slowing for the Essendine junctions)", url = "https://en.wikipedia.org/wiki/LNER_Class_A4_4468_Mallard" },
		{ title = "Science Museum Group: Mallard (125/126 mph, 1939 attempt)", url = "https://collection.sciencemuseumgroup.org.uk/objects/co205732" },
		{ title = "LNER Class A4 (Wikipedia: train of 7 vehicles, 240 t; 05 002)", url = "https://en.wikipedia.org/wiki/LNER_Class_A4" },
		{ title = "LNER encyclopedia: Gresley A4 (record attempt kept secret, Westinghouse team, Barkston taxi, LMS, 90 mph limit, last streamliners 31 Aug 1939, wartime loads)", url = "https://lner.info/locos/A/a4.php" },
		{ title = "Nigel Gresley (Wikipedia: Chief Mechanical Engineer of the LNER)", url = "https://en.wikipedia.org/wiki/Nigel_Gresley" },
		{ title = "Invasion of Poland (Wikipedia: 1 and 3 September 1939)", url = "https://en.wikipedia.org/wiki/Invasion_of_Poland" },
		{ title = "Stoke Bank (Wikipedia: on the East Coast Main Line, south of Grantham)", url = "https://en.wikipedia.org/wiki/Stoke_Bank" },
		{ title = "Essendine railway station (Wikipedia: record between Little Bytham and Essendine)", url = "https://en.wikipedia.org/wiki/Essendine_railway_station" },
		{ title = "Lincolnshire Life: A record-breaking run (Duddington interviewed by the BBC in 1944: \"I gave Mallard her head and she just jumped to it like a live thing\")", url = "https://www.lincolnshirelife.co.uk/heritage/a-record-breaking-run/" },
	},
}

E[1940] = {
	title = { ja = "空の架け橋", en = "The bridge in the sky" },
	impacts = {
		vehicles = {
			ja = {
				"1935年: ダグラス DC-3（飛行機、300 km/h、旅客 14） — ベルリン空輸の C-47 はこの機の軍用型（1935年から登場）",
				"1940年: ドイツ鉄道 E 94形（機関車、電気、90 km/h）",
				"1940年: 販売終了 — PLM 220、ロシアOB形蒸気機関車、ワイマリー",
				"1941年: ALCO 4-8-8-4 ビッグボーイ（機関車、蒸気、130 km/h）",
				"1942年: カーチス C-46 コマンドー（飛行機、280 km/h、貨物 20）",
				"1942年: ザウラー Cタイプ（トラック、内燃、60 km/h、貨物 15）",
				"1942年: Saurer C Typeダンプカー（トラック、内燃、60 km/h、貨物 13）",
				"1942年: Saurer C Typeトラック（トラック、内燃、60 km/h、貨物 13）",
				"1942年: Twin Coach 44-S（バス、内燃、50 km/h、旅客 14）",
				"1942年: 販売終了 — Landauer",
				"1943年: MS シュタット・キール（船、30 km/h、旅客 20）",
				"1944年: ダグラス DC-4（飛行機、365 km/h、旅客 25） — ベルリン空輸の主力 C-54 はこの機から生まれた軍用の輸送機",
				"1945年: GE 25トン スイッチャー（トラム、ディーゼル、45 km/h） — バニラで最初のディーゼルのトラム",
				"1945年: ピッツバーグ鉄道 1643形（トラム、電気、45 km/h、旅客 21）",
				"1945年: スカニア・ヴァビス H15（バス、内燃、50 km/h、旅客 13）",
				"1945年: 販売終了 — 郵便バス ET 13、San Diego Electric Trolley、蒸気トラック",
				"1946年: スイス連邦鉄道 Re 4/4 I形（機関車、電気、125 km/h）",
				"1946年: 販売終了 — DMG Cannstatt、Ten Wheeler",
				"1947年: KTM 1（トラム、電気、40 km/h、旅客 25）",
				"1947年: ZIS-150（トラック、内燃、60 km/h、貨物 15）",
				"1947年: ZIS-150タンクトラック（トラック、内燃、60 km/h、貨物 15）",
				"1948年: ボレアリス（船、38 km/h、魚 60）",
				"1948年: 販売終了 — カナディアン・トローラー",
				"1949年: ブリストル タイプ 170 フレイター（飛行機、350 km/h、旅客 20、貨物 20）",
				"1949年: EMD F A-ユニット（気動車、ディーゼル、130 km/h）",
				"1949年: ZIS-155（バス、内燃、60 km/h、旅客 12）",
			},
			en = {
				"1935: Douglas DC-3 (aircraft, 300 km/h, 14 passengers) — the C-47 of the Berlin Airlift was its military version (in service since 1935)",
				"1940: German Class E 94 (locomotive, electric, 90 km/h)",
				"1940: off sale — PLM 220, Russian Class OB, Waimarie",
				"1941: ALCO 4-8-8-4 Big Boy (locomotive, steam, 130 km/h)",
				"1942: Curtiss C-46 Commando (aircraft, 280 km/h, 20 cargo)",
				"1942: Saurer C Type (truck, combustion, 60 km/h, 15 cargo)",
				"1942: Saurer C Type Tipper Truck (truck, combustion, 60 km/h, 13 cargo)",
				"1942: Saurer C Type Truck with Side (truck, combustion, 60 km/h, 13 cargo)",
				"1942: Twin Coach 44-S (bus, combustion, 50 km/h, 14 passengers)",
				"1942: off sale — Landauer",
				"1943: MS Stadt Kiel (ship, 30 km/h, 20 passengers)",
				"1944: Douglas DC-4 (aircraft, 365 km/h, 25 passengers) — the C-54, workhorse of the Berlin Airlift, was its military version",
				"1945: GE 25-ton Switcher (tram, diesel, 45 km/h) — vanilla's first diesel tram",
				"1945: Pittsburgh PCC 1643 (tram, electric, 45 km/h, 21 passengers)",
				"1945: Scania-Vabis H15 (bus, combustion, 50 km/h, 13 passengers)",
				"1945: off sale — Postbus ET 13, San Diego Electric Trolley, Steam Truck",
				"1946: Swiss Re 4/4 I (locomotive, electric, 125 km/h)",
				"1946: off sale — DMG Cannstatt, Ten Wheeler",
				"1947: KTM 1 (tram, electric, 40 km/h, 25 passengers)",
				"1947: ZIS-150 (truck, combustion, 60 km/h, 15 cargo)",
				"1947: ZIS-150 Tank Truck (truck, combustion, 60 km/h, 15 cargo)",
				"1948: Borealis (ship, 38 km/h, 60 fish)",
				"1948: off sale — Canadian Trawler",
				"1949: Bristol Type 170 Freighter (aircraft, 350 km/h, 20 passengers, 20 cargo)",
				"1949: EMD F A-Unit (diesel train set, diesel, 130 km/h)",
				"1949: Zis-155 (bus, combustion, 60 km/h, 12 passengers)",
			},
		},
		systems = {
			ja = {},
			en = {},
		},
	},
	background = {
		ja = "第二次世界大戦のあと、ドイツは米英仏ソの4か国に分けて占領され、ソ連の占領地区のただ中、西の境から約160km奥にある首都ベルリンも、4か国で分けて占領されていました。1948年6月18日、米英仏は、西側の占領地区に新しい通貨ドイツ・マルクを導入すると発表しました。ソ連はこれを一方的な決定とみなしてベルリンでの通用を拒み、6月24日、西ベルリンへ通じる道路と鉄道と水路をすべて閉ざしました。約230万人の市民に、1人1日1,500キロカロリーの食べ物と、冬を越す石炭を届けなければなりませんでした。陸の道は閉ざされても、空には西ベルリンへ通じる3本の空の回廊が取り決められていました。米軍政長官ルシアス・クレイは6月25日に空輸作戦“ヴィトルズ”（食糧の意）を命じ、26日から空輸が始まりました。西ベルリンを支えるには1日4,000〜5,000トンの物資が要ると見積もられましたが、初日に C-47 32機が運べたのは約80トンでした。初めはダグラス DC-3 を軍用にした C-47 が多く飛びましたが、やがて、ダグラス DC-4 から生まれた大型輸送機 C-54 が主力になりました。C-54 は1機で約10トンを運べました。7月下旬に着任した空輸の指揮官ウィリアム・タンナーは、高度を段違いにして飛ばし、3分おきに着陸させる、ベルトコンベアのような運航を組み立てました。テンペルホーフ空港の柵ごしに子どもたちと出会った米軍の輸送機パイロット、ゲイル・ハルヴォーセンは、ハンカチのパラシュートで菓子を落とし始めました。数年前までベルリンに爆弾を落としていた米軍の飛行機は、“ロジーネンボンバー”（干しぶどう爆撃機）と呼ばれるようになりました。1948年9月9日、西ベルリンの政治家エルンスト・ロイターは大群衆を前に、世界の人々へ「この都市を、この市民を見捨ててはならない」と訴えました。空輸は冬を越えて量を増やし、1949年4月15日の正午からの24時間には、輸送機が1,383回飛んで、1日の必要量の2倍を超える12,941トンの石炭を運び込みました。空輸で西ベルリンが持ちこたえ、封鎖の痛手が東ベルリンの経済にも及んだため、ソ連は1949年5月12日に封鎖を解きましたが、米英の空輸は、封鎖がまた始まるのを警戒して9月30日まで続き、米英が運んだ物資は約233万トン、その約3分の2が石炭でした。",
		en = "After the Second World War, Germany was divided among American, British, French and Soviet occupiers, and its capital Berlin, some 160 km deep inside the Soviet zone, was itself divided among the four. On 18 June 1948 the United States, Britain and France announced a new currency, the Deutsche Mark, for their zones of Germany. The Soviets saw it as a unilateral decision and refused to let it circulate in Berlin, and on 24 June they closed every road, railway and waterway into West Berlin. Some 2.3 million people needed 1,500 calories each a day, and coal to get through the winter. The roads were shut, but three air corridors into West Berlin had been agreed. The American military governor Lucius Clay ordered Operation Vittles (\"food\") on 25 June, and the transports began flying the next day. West Berlin was reckoned to need 4,000 to 5,000 tons of supplies a day, but on the first day 32 C-47s could carry only about 80 tons. At first many of the aircraft were C-47s, the military version of the Douglas DC-3; the workhorse soon became the C-54, derived from the Douglas DC-4, carrying about ten tons. William Tunner, who took command of the airlift in late July, built a conveyor belt of aircraft landing three minutes apart at staggered heights. The US transport pilot Gail Halvorsen, who had met children at the fence of Tempelhof airport, began dropping sweets on handkerchief parachutes. American planes that had dropped bombs on Berlin only a few years before became known as \"Rosinenbomber\", raisin bombers. On 9 September 1948 the West Berlin politician Ernst Reuter told a huge crowd, calling on the peoples of the world: \"You cannot abandon this city and this people.\" The airlift grew through the winter: in the 24 hours from noon on 15 April 1949, 1,383 flights brought in 12,941 tons of coal, more than twice the city's daily requirement. With West Berlin holding out by air and the blockade hurting East Berlin's economy too, the Soviets lifted it on 12 May 1949, but, wary that the blockade might be imposed again, the Americans and British kept the airlift going until 30 September; together the Americans and British brought in about 2.33 million tons, about two thirds of it coal.",
	},
	button = { ja = "ベルリンを見捨てるな！", en = "Do not abandon Berlin!" },
	buttonTooltip = { ja = "西ベルリンの政治家エルンスト・ロイターが1948年9月9日の演説で世界に訴えた言葉から", en = "After Ernst Reuter's appeal to the world, speech of 9 September 1948" },
	image = "hummer_age_of_mobility::/features/era_and_region/art/europe_1940.tga",
	imageCredit = { ja = "1948〜49年、テンペルホーフ空港で荷を降ろす C-47 の列。写真：米空軍（米陸軍工兵隊デジタルライブラリ）、パブリックドメイン", en = "C-47s unloading at Tempelhof, 1948-49. Photo: United States Air Force (USACE Digital Library), public domain" },
	sources = {
		{ title = "Berlin Blockade (Wikipedia: Deutsche Mark, tonnage, early estimate 4,000-5,000 t/day, 32 C-47s with 80 t on the first day, requirement raised to 5,620 t/day in October 1948, Easter 15-16 April 1949 12,941 t of coal in 1,383 flights, airlift kept up for fear the blockade would resume, Reuter, Berlin 160 km inside the Soviet zone, blockade lifted as it hurt East Berlin's economy)", url = "https://en.wikipedia.org/wiki/Berlin_Blockade" },
		{ title = "U.S. Army Garrison Wiesbaden: Berlin Airlift 75 fact sheet (2.3 million people, 1,500 kcal)", url = "https://home.army.mil/wiesbaden/3617/1508/3557/BAL_75_Factsheet_2024_-_ENGLISH_Final_v3.pdf" },
		{ title = "Gail Halvorsen (Wikipedia: Berlin Candy Bomber, the American candy bombers known as Rosinenbomber)", url = "https://en.wikipedia.org/wiki/Gail_Halvorsen" },
		{ title = "Douglas C-54 Skymaster (Wikipedia: derived from the DC-4, backbone of the airlift)", url = "https://en.wikipedia.org/wiki/Douglas_C-54_Skymaster" },
		{ title = "Douglas C-47 Skytrain (Wikipedia: developed from the DC-3, replaced by C-54s in the airlift)", url = "https://en.wikipedia.org/wiki/Douglas_C-47_Skytrain" },
		{ title = "Ernst Reuter (Wikipedia DE: speech of 9 September 1948 before the Reichstag, about 300,000 people)", url = "https://de.wikipedia.org/wiki/Ernst_Reuter" },
	},
}

E[1950] = {
	title = { ja = "死の霧", en = "The killer fog" },
	impacts = {
		vehicles = {
			ja = {
				"1950年: ベル 47（ヘリコプター、150 km/h、旅客 2、貨物 2） — バニラで最初のヘリコプター",
				"1950年: ユルディンゲン・レールバス（気動車、ディーゼル、90 km/h）",
				"1950年: ヴォッパー（船、30 km/h、貨物 120）",
				"1950年: 販売終了 — 4-4-2 アトランティック、AEG動力車、ユンカース F.13 ヘルタ、シドファート、シドニー市電 24形",
				"1952年: ロッキード L-1049 スーパー・コニー（飛行機、486 km/h、旅客 30）",
				"1952年: ピアセッキ H-21 ワークホース（ヘリコプター、210 km/h、旅客 20、貨物 12）",
				"1952年: 販売終了 — Mack",
				"1954年: Mercedes-Benz O 6600（バス、内燃、70 km/h、旅客 14）",
				"1954年: NoHAB AA16（機関車、ディーゼル、120 km/h）",
				"1954年: ロシア鉄道 Class P36（機関車、蒸気、125 km/h）",
				"1954年: Toronto PCC A-7（トラム、電気、50 km/h、旅客 18）",
				"1955年: DUEWAG動力車（トラム、電気、50 km/h、旅客 16）",
				"1955年: 販売終了 — Ce 2/2 SchSt、Gaggenau C40、PS トリリウム",
				"1956年: シトロエン U55 シティラマ（バス、内燃、50 km/h、旅客 15）",
				"1956年: GMC 660 DFM（トラック、内燃、70 km/h、貨物 22）",
				"1956年: メリディアン・フェリー（船、30 km/h、旅客 60）",
				"1956年: ロシア鉄道 Class TE3（機関車、ディーゼル、100 km/h）",
				"1956年: 販売終了 — ロシア鉄道 Class SCH",
				"1958年: 中国国鉄 RM形（機関車、蒸気、110 km/h） — バニラで最後に登場する蒸気機関車",
				"1958年: ドイツ連邦鉄道 V 100形（機関車、ディーゼル、90 km/h）",
				"1959年: GM ニュー・ルック フィッシュボウル（バス、内燃、70 km/h、旅客 10）",
				"1959年: ロッキード L-1049D/H スーパー・コニー（飛行機、486 km/h、貨物 30）",
			},
			en = {
				"1950: Bell 47 (helicopter, 150 km/h, 2 passengers, 2 cargo) — vanilla's first helicopter",
				"1950: Uerdingen Railbus (diesel train set, diesel, 90 km/h)",
				"1950: Wopper (ship, 30 km/h, 120 cargo)",
				"1950: off sale — 4-4-2 Atlantic, AEG Motor Car, Junkers F 13 Herta, Sydfart, Sydney 24s Motor Car",
				"1952: Lockheed L-1049 Super Connie (aircraft, 486 km/h, 30 passengers)",
				"1952: Piasecki H-21 Workhorse (helicopter, 210 km/h, 20 passengers, 12 cargo)",
				"1952: off sale — Mack",
				"1954: Mercedes-Benz O 6600 (bus, combustion, 70 km/h, 14 passengers)",
				"1954: NoHAB AA16 (locomotive, diesel, 120 km/h)",
				"1954: Russian Class P36 (locomotive, steam, 125 km/h)",
				"1954: Toronto PCC A-7 (tram, electric, 50 km/h, 18 passengers)",
				"1955: DUEWAG Motor Car (tram, electric, 50 km/h, 16 passengers)",
				"1955: off sale — Ce 2/2 SchSt, Gaggenau C40, PS Trillium",
				"1956: Citroën U55 Cityrama (bus, combustion, 50 km/h, 15 passengers)",
				"1956: GMC 660 DFM (truck, combustion, 70 km/h, 22 cargo)",
				"1956: Meridian Ferry (ship, 30 km/h, 60 passengers)",
				"1956: Russian Class TE3 (locomotive, diesel, 100 km/h)",
				"1956: off sale — Russian Class SCH",
				"1958: Chinese Class RM (locomotive, steam, 110 km/h) — vanilla's last new steam locomotive",
				"1958: German Class V 100 (locomotive, diesel, 90 km/h)",
				"1959: GM New Look Fishbowl (bus, combustion, 70 km/h, 10 passengers)",
				"1959: Lockheed L-1049D/H Super Connie (aircraft, 486 km/h, 30 cargo)",
			},
		},
		systems = {
			ja = {},
			en = {},
		},
	},
	background = {
		ja = "1952年12月5日の金曜日、風の止んだロンドンに冷たい霧が居座り、暖炉と工場が吐き出す石炭の煙を閉じ込めました。寒さで人々はいつもより多くの石炭を焚き、町のまわりの石炭火力発電所も煙を吐いていました。そのうえ戦後の英国では、良質の石炭は戦争の借金を返すために輸出に回され、家庭では硫黄の多い質の悪い石炭が燃やされていました。霧は9日の火曜日まで晴れず、のちにロンドン大スモッグと呼ばれました。2階建てバスの前を車掌が懐中電灯を手に歩いて道を示すほどで、地下鉄を除く公共交通はほとんどが運転を見合わせました。当時の政府の推計で約4,000人、のちの研究では1万〜1万2,000人が、この霧のせいで命を落としました。ところが政府は、経済への影響を恐れて、初めは問題を小さく見せようとしました。政府の暫定の報告は、死者をインフルエンザの流行のせいにしていました。批判が収まらないなか、政府はビール会社ギネスの経営者ヒュー・ビーバーを長とする委員会を作り、委員会は1954年の報告で、清浄な空気は19世紀半ばの清浄な水と同じほど重要だと述べました。保守党の議員ジェラルド・ナバロらは、家庭の石炭の燃やし方を規制する議員立法の法案を出して政府に迫りました。こうして1956年7月5日、大気浄化法が成立しました。無煙の燃料しか燃やせない“煙規制区域”が設けられ、黒い煙を出すことが禁じられました。とはいえ、効き目はすぐには出ず、1962年12月にもスモッグが起きて約750人が亡くなりました。それでも家庭には、石炭の暖炉をガスの暖房などに替えるための補助が出され、ロンドンの石炭の煙は1956年から1966年までに76%減りました。1969年の米誌『タイム』は、ロンドンの霧はほとんど消え、冬の日差しは法律の前より5割増えたという政府の見積もりや、すすを洗い落とされて明るくなった建物、ほぼ1世紀ぶりに町へ戻ってきた小鳥のことを伝えました。",
		en = "On Friday 5 December 1952 a cold fog settled over a windless London and trapped the coal smoke pouring from its chimneys and factories. In the cold, Londoners burned more coal than usual, and coal-fired power stations around the city added their smoke. What is more, post-war Britain exported its better coal to pay off war debts, so homes burned a low-grade, sulphurous kind. The fog, later called the Great Smog of London, did not lift until Tuesday the 9th. It was so thick that bus conductors walked ahead of their double-deckers with torches to show the way, and almost all public transport except the Underground stopped. The government of the day put the deaths at about 4,000; later studies put them at 10,000 to 12,000. Yet the government, fearing the cost to the economy, at first tried to play the problem down; a preliminary official report blamed the deaths on an influenza epidemic. As criticism went on, it set up a committee under Sir Hugh Beaver, managing director of the Guinness brewery, which reported in 1954 that clean air was as important as clean water had been in the mid-nineteenth century. Backbench MPs led by the Conservative Gerald Nabarro pressed the government with a private member's bill on domestic coal burning, and on 5 July 1956 the Clean Air Act became law. It created smoke control areas where only smokeless fuel could be burned, and banned dark smoke. Still, the effect was not immediate: another smog in December 1962 killed some 750 people. But householders were given money to replace open coal fires with gas fires and the like, and coal smoke in London fell by 76% between 1956 and 1966. In 1969 Time magazine reported that London fog had virtually vanished, that the government reckoned the city got 50% more winter sunlight than before the Act, that public buildings had been scrubbed clean, and that songbirds missing for almost a century were coming back.",
	},
	button = { ja = "この害悪は、もう許されない", en = "An evil which should no longer be tolerated." },
	buttonTooltip = { ja = "1952年の大スモッグを受けたビーバー委員会の、1954年11月の報告から", en = "The Beaver Committee report on air pollution, November 1954" },
	image = "hummer_age_of_mobility::/features/era_and_region/art/europe_1950.tga",
	imageCredit = { ja = "1954年、霧のロンドン、ビッグ・ベンの前。写真：Willem van de Poll（オランダ国立公文書館）、CC0", en = "London in fog by Big Ben, 1954. Photo: Willem van de Poll (Nationaal Archief), CC0" },
	sources = {
		{ title = "Great Smog of London (Wikipedia: causes, low-grade coal, incentives to replace coal fires)", url = "https://en.wikipedia.org/wiki/Great_Smog_of_London" },
		{ title = "Historic England: The Great Smog of London (buses, La Traviata)", url = "https://heritagecalling.com/2022/12/01/the-great-smog-of-london-1952" },
		{ title = "Clean Air Act 1956 (Wikipedia: Beaver, 1962 smog 750 deaths)", url = "https://en.wikipedia.org/wiki/Clean_Air_Act_1956" },
		{ title = "National Geographic: The Great Smog of London (smoke in London -76% 1956-1966)", url = "https://www.nationalgeographic.com/history/article/great-smog-of-london-1952-coal-air-pollution-environmental-disaster" },
		{ title = "TIME, 12 Dec 1969: Environment: Out of the Fog (sunlight +50%, buildings, songbirds)", url = "https://time.com/archive/6634577/environment-out-of-the-fog" },
		{ title = "Wellcome Collection, London's Pulse: Wembley MOH report 1954, p. 28 (the Beaver Committee's report: air pollution \"a social and economic evil which should no longer be tolerated\")", url = "https://wellcomelibrary.org/moh/report/b19796420/33" },
	},
}

E[1960] = {
	title = { ja = "ビーチングの斧", en = "The Beeching Axe" },
	impacts = {
		vehicles = {
			ja = {
				"1960年: オーストリア連邦鉄道 1042形（機関車、電気、140 km/h）",
				"1960年: デ・ハビランド DH.106 コメット（飛行機、724 km/h、旅客 40）",
				"1960年: 販売終了 — A 3/5、バーデン クラス VI c、Benz 3-Ton、Ce 6/8 II クロコダイル、フォッカー F VII A、ニュルンベルクF形電動車、ロシア鉄道 Class S、小型連絡船、スターンウィーラー、ヴィッカーズ J6860 ヴィクトリア",
				"1962年: カナダエア CL-44 フレイター（飛行機、645 km/h、貨物 36）",
				"1962年: コンベア CV-990 コロナド（飛行機、917 km/h、旅客 50）",
				"1962年: シコルスキーS-64スカイクレーン（ヘリコプター、213 km/h、貨物 10）",
				"1963年: いすゞ・BU10P（バス、内燃、60 km/h、旅客 15）",
				"1964年: 新幹線0系（電車、電気、220 km/h）",
				"1964年: 販売終了 — AMO F-15",
				"1965年: ベル 206 ロングレンジャー（ヘリコプター、241 km/h、旅客 8）",
				"1965年: カプ アルコナ（船、40 km/h、旅客 50）",
				"1965年: MAN 19.304（トラック、内燃、80 km/h、貨物 18）",
				"1965年: 販売終了 — ACF M-300、中国国鉄 JF1形、ダイムラー デッキ席車、フォード モデル 77、Mack AC、ロシア鉄道 Class YE",
				"1966年: ロシア鉄道 Class CHS4（機関車、電気、160 km/h）",
				"1966年: トラ・コースター・シップ（船、40 km/h、商品 320）",
				"1966年: チューリッヒ市交通局 Be 4/6形（トラム、電気、60 km/h、旅客 27）",
				"1967年: いすゞ・エルフ TLD20（トラック、内燃、80 km/h、貨物 10）",
				"1968年: LM 68（トラム、電気、60 km/h、旅客 35）",
				"1968年: タトラ T4（トラム、電気、55 km/h、旅客 18、貨物 20）",
				"1969年: メトロライナー（電車、電気、193 km/h）",
			},
			en = {
				"1960: Austrian Class 1042 (locomotive, electric, 140 km/h)",
				"1960: De Havilland DH.106 Comet (aircraft, 724 km/h, 40 passengers)",
				"1960: off sale — A 3/5, Baden Class VI c, Benz 3-Ton, Ce 6/8 II Crocodile, Fokker F VII A, Nuremberg F Motor Car, Russian Class S, Small Ferry, Sternwheeler, Vickers J6860 Victoria",
				"1962: Canadair CL-44 Freighter (aircraft, 645 km/h, 36 cargo)",
				"1962: Convair CV 990 Coronado (aircraft, 917 km/h, 50 passengers)",
				"1962: Sikorsky S-64 Skycrane (helicopter, 213 km/h, 10 cargo)",
				"1963: Isuzu BU10P (bus, combustion, 60 km/h, 15 passengers)",
				"1964: Shinkansen 0 Series (electric train set, electric, 220 km/h)",
				"1964: off sale — AMO F-15",
				"1965: Bell 206 Long Ranger (helicopter, 241 km/h, 8 passengers)",
				"1965: Cap Arkona (ship, 40 km/h, 50 passengers)",
				"1965: MAN 19.304 (truck, combustion, 80 km/h, 18 cargo)",
				"1965: off sale — ACF M-300, Chinese Class JF1, Daimler Deck Seat Car, Ford Model 77, Mack AC, Russian Class YE",
				"1966: Russian Class CHS4 (locomotive, electric, 160 km/h)",
				"1966: Tora Coaster Ship (ship, 40 km/h, 320 goods)",
				"1966: Zurich Be 4/6 Mirage (tram, electric, 60 km/h, 27 passengers)",
				"1967: Isuzu Elf TLD20 (truck, combustion, 80 km/h, 10 cargo)",
				"1968: LM 68 (tram, electric, 60 km/h, 35 passengers)",
				"1968: Tatra T4 (tram, electric, 55 km/h, 18 passengers, 20 cargo)",
				"1969: Metroliner (electric train set, electric, 193 km/h)",
			},
		},
		systems = {
			ja = {},
			en = {},
		},
	},
	background = {
		ja = "戦後の英国では、トラックやバスによる道路輸送が伸び、1950年にガソリンの配給が終わると自家用車も急に増えました。こうして、1948年に国有化された英国の鉄道（ブリティッシュ・レールウェイズ）は、旅客と貨物を道路に奪われていきました。鉄道の赤字は、1960年の6,800万ポンドから、1962年には1億400万ポンドにふくらみました。この1億400万ポンドは、いまの価値で約28億ポンド、約5,900億円にあたりました。この赤字を前に、政府は、鉄道を利益の出る事業として営むべきだと考えました。その方針を担う運輸大臣は、1959年10月に就任したアーネスト・マープルズでした。就任してすぐ高速道路 M1 の最初の区間の開通式に臨み、道路の建設を進めた大臣でした。そのうえマープルズは、道路建設会社マープルズ・リッジウェイの株の約8割を持っていました。下院の利益相反の規則に反するので、就任にあたって売ると約束しました。しかしその売却は、大臣を辞めたあとで買い戻せる仕組みだったため、法務長官に止められました。結局マープルズは、同じ買い戻しの条件を付けたまま、株を妻の名義に移しただけでした。道路建設会社とのこの結び付きは、利益相反の疑いを招きました。そのマープルズが1961年に鉄道の立て直しを任せたのが、化学会社 ICI の重役で、鉄道の経験は無い物理学者、リチャード・ビーチング博士でした。1963年3月27日、ビーチングは報告書『英国鉄道の再編』を公表しました。報告書は、駅と路線の大幅な廃止を求めていました。駅は、1960年に旅客を扱っていた約4,300駅のうち、半分を超える2,363駅が廃止の対象でした。路線は、全体の3割にあたる約5,000マイル（約8,000km）が対象でした。人員も6万7,700人減らすとしていました。1961年の職員約47万人の、およそ7分の1にあたる数でした。あまりの規模に、この計画は“ビーチングの斧”と呼ばれるようになりました。駅や列車を失うことになる町々では、反対の声が上がりました。反対を受けて廃止を免れた駅や路線もありましたが、大半は計画どおりに廃止されました。1970年代の初めまでに姿を消した路線は、4,000マイルあまり（約6,500km）にのぼりました。これは、東海道新幹線の東京〜新大阪のおよそ13倍の長さでした。ところが、鉄道の赤字は思うように減りませんでした。1968年になっても鉄道は赤字のままでした。廃止で浮いたのは3,000万ポンドにすぎず、赤字はなお年1億ポンドを超えていたと指摘されました。さらに、廃止された路線の代わりに走ったバスも、大半は乗客が集まらず、2年ともたずに運行を打ち切られました。こうして広い地域から、公共交通そのものが無くなりました。後年には、ビーチングを見直す声も出ました。2008年、風刺雑誌の編集長イアン・ヒスロップは BBC の番組で、「英国で最も嫌われた公務員」ビーチングに、歴史は少し冷たかったと述べました。ビーチングは、はるかに充実したバスの運行を提案していたのに、大臣たちがそれを実現しなかったことが忘れられている、という指摘でした。",
		en = "In post-war Britain, road haulage and buses grew, and once petrol rationing ended in 1950 car ownership soared too. So the railways, nationalised in 1948 as British Railways, lost passengers and freight to the roads. Their deficit rose from 68 million pounds in 1960 to 104 million in 1962. That 104 million is some 2.8 billion pounds in today's money. Faced with this deficit, the government held that the railways should be run as a profitable business. The minister charged with that policy was Ernest Marples, Minister of Transport from October 1959. He was a road-building minister: shortly after taking office he had opened the first section of the M1 motorway. What is more, Marples held about 80% of the shares of the road-construction firm Marples Ridgway. As this broke the House of Commons' rules on conflicts of interest, he had undertaken on taking office to sell them. But the sale was arranged so that he could buy the shares back on leaving office, and the Attorney-General blocked it. In the end Marples only transferred nominal ownership of the shares to his wife, with the same buy-back clause. His tie to the road-construction firm led to concerns about a conflict of interest. It was Marples who, in 1961, entrusted the railways' recovery to Dr Richard Beeching, a physicist on the board of the chemicals company ICI, with no experience of railways. On 27 March 1963 Beeching published his report The Reshaping of British Railways. The report called for sweeping closures of stations and lines. Of the roughly 4,300 stations open to passengers in 1960, 2,363, more than half, were to close. So were about 5,000 miles (8,000 km) of line, 30% of the network. Staff were to be cut by 67,700 as well, about one in seven of the roughly 470,000 railway staff of 1961. Such was its scale that the programme came to be known as the Beeching Axe. Communities that stood to lose their stations and trains protested. The protests saved some stations and lines, but most were closed as planned. By the early 1970s more than 4,000 miles (6,500 km) of line had gone, about thirteen times the length of the Tokaido Shinkansen from Tokyo to Shin-Osaka. Yet the railways' deficit did not shrink as hoped. In 1968 the railways were still losing money: it has been suggested that the closures saved just 30 million pounds, while losses were still running at over 100 million pounds a year. Worse still, most of the buses that replaced closed lines were withdrawn within two years for lack of passengers. Large parts of the country were thus left with no public transport at all. In later years some came to see Beeching differently. In 2008 Ian Hislop, editor of a satirical magazine, said on a BBC programme that history had been a little unkind to \"Britain's most hated civil servant\": it was forgotten, he said, that Beeching had proposed a much better bus service, which ministers never delivered.",
	},
	button = { ja = "めった切りではない、外科手術だった", en = "It was surgery, not mad chopping." },
	buttonTooltip = { ja = "「斧の男」と見られ続けるだろうと語ったビーチング博士の言葉（ハンター・デイヴィス『A Walk Along the Tracks』1982年）", en = "Dr Richard Beeching, who supposed he would always be looked upon as the axe man (Hunter Davies, A Walk Along the Tracks, 1982)" },
	image = "hummer_age_of_mobility::/features/era_and_region/art/europe_1960.tga",
	imageCredit = { ja = "1968年7月、1963年に廃止されたハックナル・セントラル駅の跡。写真：Derek McKay、CC BY-SA 2.0（色を補正）（16:9 に切り抜き・縮小）", en = "The remains of Hucknall Central station, closed in 1963, in July 1968. Photo: Derek McKay, CC BY-SA 2.0 (colour corrected) (cropped to 16:9 and resized)" },
	sources = {
		{ title = "Beeching cuts (Wikipedia: road competition, end of petrol rationing in 1950 and growth in car ownership, nationalisation 1948, losses £68m in 1960 and £104m in 1962, to be run as a profitable business, Beeching appointed March 1961, report of 27 March 1963, 2,363 of 4,300 stations, 5,000 miles, 30% of route miles (Richard Beeching gives another loss for 1960, £42m), 67,700 jobs, staff 474,000 by 1961, protests from communities that would lose their trains, protests saved some but the majority closed as planned, closures by year 1963-73 about 4,065 miles (sum of the table) and a virtual halt by the early 1970s, came to be known as the Beeching Axe, by 1968 still losing money, a saving of just £30m with losses in excess of £100m a year (Henshaw 1994), most replacement buses lasted less than two years for lack of patronage, large parts of the country with no public transport; Hislop: history somewhat unkind, a much better bus service that ministers never delivered)", url = "https://en.wikipedia.org/wiki/Beeching_cuts" },
		{ title = "Richard Beeching (Wikipedia: appointed by Marples in 1961, first chairman of the British Railways Board from 1963, BBC, closures; \"I suppose I'll always be looked upon as the axe man, but it was surgery, not mad chopping\", citing Hunter Davies, A Walk Along the Tracks, 1982, p. 11)", url = "https://en.wikipedia.org/wiki/Richard_Beeching" },
		{ title = "Ernest Marples (Wikipedia: Minister of Transport from 14 October 1959, opened the first section of the M1 shortly after, 80% of Marples Ridgway, undertook to sell, in breach of the House of Commons' rules on conflicts of interest, first sale blocked by the Attorney-General over the buy-back upon leaving office, shares then to his wife with the same buy-back clause, concerns regarding conflict of interest)", url = "https://en.wikipedia.org/wiki/Ernest_Marples" },
		{ title = "換算: MeasuringWorth (1962 £104m → 2023, real price, RPI: £2,802m)", url = "https://www.measuringworth.com/calculators/ukcompare/relativevalue.php?use%5B%5D=CPI&year_early=1962&pound71=104000000&amount=104000000&year_source=1962&year_result=2023" },
		{ title = "Tokaido Shinkansen (Wikipedia: Tokyo-Shin-Osaka 515.4 km)", url = "https://en.wikipedia.org/wiki/Tokaido_Shinkansen" },
		{ title = "BBC News Magazine, 1 October 2008: Britain's most hated civil servant (Ian Hislop Goes off the Rails, BBC Four; Beeching a physicist with a business background at ICI and no experience in the rail industry, appointed in 1961; Hislop: history a little unkind, a much better bus service but ministers never delivered)", url = "https://news.bbc.co.uk/1/hi/magazine/7644630.stm" },
		{ title = "Ian Hislop (Wikipedia: editor of the satirical magazine Private Eye since 1986)", url = "https://en.wikipedia.org/wiki/Ian_Hislop" },
	},
}

E[1970] = {
	title = { ja = "車の無い日曜日", en = "Car-free Sundays" },
	impacts = {
		vehicles = {
			ja = {
				"1970年: BR 103.1（機関車、電気、200 km/h）",
				"1970年: MAN SL 192（バス、内燃、80 km/h、旅客 16）",
				"1970年: シェーマ Tm 2/2（トラム、ディーゼル、70 km/h）",
				"1970年: 新進マイクロバス（バス、内燃、65 km/h、旅客 15）",
				"1970年: 販売終了 — DL 3000 Witt、フォード モデル AA、ゴータ車両製造 T1動力車、Russian Class SU、レーティッシュ鉄道 Ge 2/2形、イエロー コーチ モデル W",
				"1971年: BR 218（機関車、ディーゼル、140 km/h）",
				"1972年: EMD SD40-2（機関車、ディーゼル、105 km/h）",
				"1974年: メルセデス・ベンツ O303（バス、内燃、90 km/h、旅客 15）",
				"1975年: インターシティ 125（気動車、ディーゼル、200 km/h）",
				"1975年: 販売終了 — アルコ HH 600、イギリス国鉄 A4形、CLe 2/4形 ローター・プファイル、三菱ふそう B46、ザウアー・トゥッシャー、Schneider PB2",
				"1976年: 北京BK670（バス、内燃、70 km/h、旅客 20）",
				"1976年: Chevrolet C60（バス、内燃、80 km/h、旅客 13）",
				"1976年: 中国国鉄 DF5形（機関車、ディーゼル、80 km/h）",
				"1976年: ロッキード L-100 ハーキュリーズ（飛行機、400 km/h、貨物 33）",
				"1978年: DUEWAG Typ N8C（トラム、電気、70 km/h、旅客 32）",
				"1978年: EMD AEM-7（機関車、電気、200 km/h）",
				"1978年: マクドネル・ダグラス DC-10-30（飛行機、960 km/h、旅客 100）",
				"1978年: McDonnell Douglas DC-10-30CF（飛行機、960 km/h、貨物 99）",
				"1978年: 販売終了 — GAZ MM、Gaz MM平台トラック",
				"1979年: トロント CRLV（トラム、電気、60 km/h、旅客 20）",
			},
			en = {
				"1970: BR 103.1 (locomotive, electric, 200 km/h)",
				"1970: MAN SL 192 (bus, combustion, 80 km/h, 16 passengers)",
				"1970: Schöma Tm 2/2 (tram, diesel, 70 km/h)",
				"1970: Shinjin Microbus (bus, combustion, 65 km/h, 15 passengers)",
				"1970: off sale — DL 3000 Witt, Ford Model AA, Gotha T1 Motor Car, Russian Class SU, Swiss Ge 2/2, Yellow Coach Model W",
				"1971: BR 218 (locomotive, diesel, 140 km/h)",
				"1972: EMD SD40-2 (locomotive, diesel, 105 km/h)",
				"1974: Mercedes-Benz O303 (bus, combustion, 90 km/h, 15 passengers)",
				"1975: Inter-City 125 (diesel train set, diesel, 200 km/h)",
				"1975: off sale — ALCO HH 600, British Class A4, CLe 2/4 Roter Pfeil, Mitsubishi Fuso B46, Saurer Tüscher, Schneider PB2",
				"1976: Beijing BK670 (bus, combustion, 70 km/h, 20 passengers)",
				"1976: Chevrolet C60 (bus, combustion, 80 km/h, 13 passengers)",
				"1976: Chinese Class DF5 (locomotive, diesel, 80 km/h)",
				"1976: Lockheed L-100 Hercules (aircraft, 400 km/h, 33 cargo)",
				"1978: DUEWAG Typ N8C (tram, electric, 70 km/h, 32 passengers)",
				"1978: EMD AEM-7 (locomotive, electric, 200 km/h)",
				"1978: McDonnell Douglas DC-10-30 (aircraft, 960 km/h, 100 passengers)",
				"1978: McDonnell Douglas DC-10-30CF (aircraft, 960 km/h, 99 cargo)",
				"1978: off sale — GAZ MM, Gaz MM Flatbed Truck",
				"1979: Toronto CRLV (tram, electric, 60 km/h, 20 passengers)",
			},
		},
		systems = {
			ja = {},
			en = {},
		},
	},
	background = {
		ja = "1973年10月、エジプトとシリアがイスラエルを攻めて第4次中東戦争が始まりました。これをきっかけに、アラブの産油国は戦争でイスラエルを支えた国々へ石油の禁輸に踏み切り、原油の値段は1974年までに1バレル約3ドルから12ドル近くへ、およそ4倍に跳ね上がりました。欧州共同体の9か国のうち、全面的な禁輸を受けたのは、外相が強くイスラエル寄りだったオランダだけでした。オランダ政府は日曜日の自動車の運転を禁じ、11月4日から翌年1月6日まで10回の“車の無い日曜日”が続きました。1月からは、ガソリンが配給券制になりました。首相ヨープ・デン・ウイルは12月1日の演説で、節約するほど経済を長く支え、失業を抑えられると訴えました。車の消えた道路では、子どもも大人も自転車やローラースケートを楽しみ、馬でパブへ向かう人も、6頭立ての馬車で町を走る人もいました。オランダの町ズヴォレでは、パーキングメーターに馬がつながれました。西ドイツも11月25日から4回、日曜日の自動車の運転を禁じましたが、特別な許可が約100万件も出され、運転禁止は多分に象徴的なものでした。また、その前日の11月24日から高速道路アウトバーンに時速100km、一般道に80kmの制限を、6か月を期限として設けました。高速道路の制限は期限を待たずに1974年3月に解かれ、守らなくても罰則のない“推奨速度”時速130kmに置き換えられました。一方、オランダの運輸大臣ヴェステルテルプは30年後、石油の備蓄は十分に足りていて実際の必要はなく、狙いは主に、産油国にそれ以上の措置を思いとどまらせることにあったと振り返りました。",
		en = "In October 1973 Egypt and Syria attacked Israel, starting the Yom Kippur War. In its wake the Arab oil producers declared an embargo on the countries that had backed Israel, and by 1974 crude had gone from about 3 dollars a barrel to nearly 12, roughly a fourfold rise. Of the nine EEC members, only the Netherlands, whose foreign minister was strongly pro-Israeli, faced a total embargo. The Dutch government banned driving on Sundays, and ten car-free Sundays followed from 4 November to 6 January. From January petrol was rationed by coupon. On 1 December Prime Minister Joop den Uyl told the nation that the more it saved, the longer the economy would hold and the fewer jobs would be lost. On the empty roads children and adults cycled and roller-skated; some rode horses to the pub, and a six-horse carriage drove through town. In the Dutch town of Zwolle horses were tied to parking meters. West Germany banned driving on four Sundays from 25 November, though it issued about a million special permits and the ban was largely symbolic; and, from the day before, limited its motorways, the Autobahn, to 100 km/h and other roads to 80, for at most six months. The motorway limit was lifted before its term ran out, in March 1974, and replaced by a recommended speed of 130 km/h that carried no penalty. For his part, the Dutch transport minister Westerterp recalled thirty years later that oil stocks had proved ample and there had been no practical need: the measures had been meant above all to deter the oil producers from going further.",
	},
	button = { ja = "危機の前の時代は、もう戻らない", en = "That time will never come back." },
	buttonTooltip = { ja = "石油危機のさなかのオランダ首相ヨープ・デン・ウイルの言葉（「Die tijd komt nooit meer terug」）。1970年代の名文句になった", en = "Dutch PM Joop den Uyl during the 1973 oil crisis (‘Die tijd komt nooit meer terug’); it became a catchphrase of the decade" },
	image = "hummer_age_of_mobility::/features/era_and_region/art/europe_1970.tga",
	imageCredit = { ja = "1973年11月4日、最初の車の無い日曜日、オランダの高速道路でピクニックをする若者たち。写真：Rob Mieremet / Anefo（オランダ国立公文書館）、CC0", en = "Young people picnicking on a Dutch motorway on the first car-free Sunday, 4 November 1973. Photo: Rob Mieremet / Anefo (Nationaal Archief), CC0" },
	sources = {
		{ title = "1973 oil crisis (Wikipedia: prices, embargo, Dutch foreign minister)", url = "https://en.wikipedia.org/wiki/1973_oil_crisis" },
		{ title = "MAX Vandaag: De autoloze zondagen in 1973 en 1974", url = "https://www.maxvandaag.nl/sessies/themas/terug-naar-toen/de-autoloze-zondagen-in-1973-en-1974/" },
		{ title = "NH Nieuws: fietsen op de snelweg en te paard naar de kroeg", url = "https://www.nhnieuws.nl/nieuws/330111/laatste-autoloze-zondag-50-jaar-geleden-fietsen-op-de-snelweg-en-te-paard-naar-de-kroeg" },
		{ title = "bpb: Vor 40 Jahren – erster autofreier Sonntag in Deutschland", url = "https://www.bpb.de/kurz-knapp/hintergrund-aktuell/172918/vor-40-jahren-erster-autofreier-sonntag-in-deutschland/" },
		{ title = "Autoloze zondag (Wikipedia NL: Westerterp)", url = "https://nl.wikipedia.org/wiki/Autoloze_zondag" },
		{ title = "Yom Kippur War (Wikipedia: Egypt and Syria attack, 6 October 1973)", url = "https://en.wikipedia.org/wiki/Yom_Kippur_War" },
		{ title = "GHDI: The West German ban on driving (24 Nov speed limits, permits)", url = "https://germanhistorydocs.org/en/two-germanies-1961-1989/the-west-german-ban-on-driving-motor-vehicles-november-20-1973" },
		{ title = "Motor1: Tempolimit in Deutschland – Gegenwart und Geschichte (Tempo 100 auf Autobahnen November 1973 bis März 1974, aufgehoben, stattdessen 1974 Richtgeschwindigkeit 130 km/h)", url = "https://de.motor1.com/features/713697/tempolimit-in-deutschland-gegenwart-geschichte/" },
		{ title = "autohaus.de, 29 Oct 2023: Die Autos der Ölkrise (statt Tempo 100 galt ab März 1974 auf Autobahnen Richtgeschwindigkeit 130 km/h)", url = "https://www.autohaus.de/nachrichten/autohersteller/die-autos-der-oelkrise-zwischen-stillstand-und-wahrheit-3443341" },
		{ title = "Richtgeschwindigkeit (Wikipedia DE: Überschreitung ist keine Verkehrsordnungswidrigkeit)", url = "https://de.wikipedia.org/wiki/Richtgeschwindigkeit" },
		{ title = "Clemens Raming, Ontwikkelingen in de Nederlandse politiek sinds 1973, Ons Erfdeel 23 (1980), DBNL (‘Die tijd (van vóór de oliecrisis) komt nooit meer terug’ zei Den Uyl, een van de gevleugelde woorden van de jaren '70)", url = "https://www.dbnl.org/tekst/_ons003198001_01/_ons003198001_01_0037.php" },
	},
}

E[1980] = {
	title = { ja = "オレンジ色の超特急", en = "The orange high-speed train" },
	impacts = {
		vehicles = {
			ja = {
				"1980年: AP1-88 ホーバークラフト（船、90 km/h、旅客 60）",
				"1980年: ボーイング バートル 234 チヌーク（ヘリコプター、269 km/h、旅客 20、貨物 20）",
				"1980年: 韶山4G（電車、電気、100 km/h）",
				"1980年: Kenworth K100E（トラック、内燃、120 km/h、貨物 30）",
				"1980年: 販売終了 — ALCO 4-8-8-4 ビッグボーイ、Ae 4/7、シトロエン U55 シティラマ、カーチス C-46 コマンドー、ミラノ市電 4000形、ペンシルベニア鉄道 GG1形、ザウラー Cタイプ、ZIS-150",
				"1981年: TGV PSE（電車、電気、300 km/h） — 時代背景のオレンジ色の超特急",
				"1981年: 販売終了 — ロシア鉄道 Class FD",
				"1982年: エアバス A310-300F フレイター（飛行機、850 km/h、貨物 40）",
				"1982年: ロシア鉄道 Class VL80S（機関車、電気、110 km/h）",
				"1982年: 販売終了 — ユンカース Ju 52 アイアン・アニー",
				"1984年: 中国国鉄 DF4B形（機関車、ディーゼル、120 km/h）",
				"1984年: ショート 330 シェルパ（飛行機、455 km/h、旅客 20、貨物 20）",
				"1985年: エアバス A320（飛行機、753 km/h、旅客 45）",
				"1985年: Br. エアロスペース 146（飛行機、753 km/h、旅客 28）",
				"1985年: ブリティッシュ・エアロスペース 146 フレイター（飛行機、753 km/h、貨物 24）",
				"1985年: イタリア国鉄 ETR 450形（電車、電気、250 km/h）",
				"1985年: メルセデス・ベンツ O405 G（バス、内燃、80 km/h、旅客 24）",
				"1985年: 販売終了 — 中国国鉄 RM形、ドイツ鉄道 E 94形、ピアセッキ H-21 ワークホース、ソビエト路面電車 Xシリーズ、シャフハウゼン",
				"1986年: Berkhof Duvedec（バス、内燃、90 km/h、旅客 23）",
				"1986年: サンクトペテルブルク市電 LVS-86形（トラム、電気、70 km/h、旅客 28）",
				"1986年: 販売終了 — ロッキード L-1049 スーパー・コニー",
				"1987年: 販売終了 — KTM 1、ZIS-150タンクトラック",
				"1988年: フォッカー 100（飛行機、845 km/h、旅客 40）",
				"1988年: TGV Atlantique（電車、電気、300 km/h）",
				"1989年: GAZ 3307（トラック、内燃、90 km/h、貨物 16）",
				"1989年: 日本国鉄 EF66形（機関車、電気、120 km/h）",
				"1989年: 販売終了 — Twin Coach 44-S",
			},
			en = {
				"1980: AP1-88 Hovercraft (ship, 90 km/h, 60 passengers)",
				"1980: Boeing Vertol 234 Chinook (helicopter, 269 km/h, 20 passengers, 20 cargo)",
				"1980: Chinese Class SS4G (electric train set, electric, 100 km/h)",
				"1980: Kenworth K100E (truck, combustion, 120 km/h, 30 cargo)",
				"1980: off sale — ALCO 4-8-8-4 Big Boy, Ae 4/7, Citroën U55 Cityrama, Curtiss C-46 Commando, Milano Series 4000, Pennsylvanian Class GG1, Saurer C Type, ZIS-150",
				"1981: TGV PSE (electric train set, electric, 300 km/h) — the orange high-speed train of the background",
				"1981: off sale — Russian Class FD",
				"1982: Airbus A310 300F Freighter (aircraft, 850 km/h, 40 cargo)",
				"1982: Russian Class VL80S (locomotive, electric, 110 km/h)",
				"1982: off sale — Junkers JU-52 Iron Annie",
				"1984: Chinese Class DF4B (locomotive, diesel, 120 km/h)",
				"1984: Short 330 Sherpa (aircraft, 455 km/h, 20 passengers, 20 cargo)",
				"1985: Airbus A320 (aircraft, 753 km/h, 45 passengers)",
				"1985: Br. Aerospace 146 (aircraft, 753 km/h, 28 passengers)",
				"1985: Br. Aerospace 146 Freighter (aircraft, 753 km/h, 24 cargo)",
				"1985: Italian Class ETR 450 (electric train set, electric, 250 km/h)",
				"1985: Mercedes-Benz O405 G (bus, combustion, 80 km/h, 24 passengers)",
				"1985: off sale — Chinese Class RM, German Class E 94, Piasecki H-21 Workhorse, Russian X-Series, Schaffhausen",
				"1986: Berkhof Duvedec (bus, combustion, 90 km/h, 23 passengers)",
				"1986: St.Petersburg LVS-86 (tram, electric, 70 km/h, 28 passengers)",
				"1986: off sale — Lockheed L-1049 Super Connie",
				"1987: off sale — KTM 1, ZIS-150 Tank Truck",
				"1988: Fokker 100 (aircraft, 845 km/h, 40 passengers)",
				"1988: TGV Atlantique (electric train set, electric, 300 km/h)",
				"1989: GAZ 3307 (truck, combustion, 90 km/h, 16 cargo)",
				"1989: Japanese Class EF66 (locomotive, electric, 120 km/h)",
				"1989: off sale — Twin Coach 44-S",
			},
		},
		systems = {
			ja = {},
			en = {},
		},
	},
	background = {
		ja = "1981年9月22日、フランスのミッテラン大統領はブルゴーニュ地方の町モンシャナンで、パリとリヨンを結ぶ高速新線の最初の区間の開業式に臨みました。パリから南東へ向かう在来の幹線は一部の区間で線路容量が限界に達していましたが、複々線にするには費用がかかりすぎ、19世紀のきついカーブのため、時速200kmに届く区間はまれでした。そこで政府は1974年3月6日、在来線とは別に、時速250km超で走れる新線を造る計画を認めたのでした。「この新線のおかげで、リヨンは今日2時間40分の所にある。まもなく2時間になる」と大統領は語りました。9月27日に営業運転が始まり、それまで最速でも4時間近くかかった道のりは2時間40分に縮まりました。走ったのは鮮やかなオレンジ色の高速列車 TGV で、動力車2両が付随車8両をはさむ、全長約200mの編成でした。営業の最高速度は時速260km、開業前の2月26日には試験で時速380kmの世界記録を出していました。新線と車両の建設費は1984年のフランで138億フラン、いまの価値でおよそ47億ユーロ（約8,200億円）でした。英紙ガーディアンは、パリ〜リヨンは約16ポンドで空路の約40ポンドより安く、2等車はジェット旅客機より快適だと伝えました。乗客数は最初の10か月で延べ1,000万人、フランス本土の人口（1982年に約5,400万人）の5人に1人ほどにあたる数に達し、1983年9月25日に北の区間が開業すると、パリ〜リヨンは2時間で結ばれました。",
		en = "On 22 September 1981, at the Burgundy town of Montchanin, French President Mitterrand opened the first section of the new high-speed line between Paris and Lyon. Parts of the old main line to the south-east were saturated, widening it to four tracks looked prohibitively costly, and its nineteenth-century curves seldom let trains reach 200 km/h. So on 6 March 1974 the government had approved a new line of its own, built for more than 250 km/h. \"Thanks to this line, Lyon is today two hours forty minutes away, and soon it will be two hours,\" the President said. Service began on 27 September, cutting a journey that had taken close to four hours even on the fastest trains to 2 hours 40. The trains were bright orange TGVs, high-speed trains of two power cars around eight trailers, about 200 m long. They ran at up to 260 km/h, and on 26 February one had set a world record of 380 km/h in testing. Line and trains cost 13.8 billion francs at 1984 prices, roughly 4.7 billion euros today. The Guardian reported that Paris-Lyon cost about 16 pounds against some 40 by air, and that second class was more comfortable than a jet. Ten million passenger journeys were made in the first ten months, a number equal to about one in five of the 54 million people of metropolitan France, and when the northern section opened on 25 September 1983, Paris-Lyon took two hours.",
	},
	button = { ja = "リヨンは今日、2時間40分の所に", en = "Lyon is today two hours forty away." },
	buttonTooltip = { ja = "1981年9月22日、TGV の開業の式典でのミッテラン大統領の言葉（「…まもなく2時間になる」と続く）", en = "President Mitterrand inaugurating the TGV, Montchanin, 22 September 1981 (\"...and soon it will be two hours\")" },
	image = "hummer_age_of_mobility::/features/era_and_region/art/europe_1980.tga",
	imageCredit = { ja = "1982年1月、パリ・リヨン駅の TGV。写真：Smiley.toerist、CC BY-SA 3.0（16:9 に切り抜き・縮小）", en = "TGV at Paris Gare de Lyon, January 1982. Photo: Smiley.toerist, CC BY-SA 3.0 (cropped to 16:9 and resized)" },
	sources = {
		{ title = "Allocution de François Mitterrand, inauguration du TGV, Montchanin, 22/09/1981 (Élysée: « Lyon est aujourd'hui à 2H40, et ne sera bientôt plus qu'à 2H de Paris »)", url = "https://www.elysee.fr/francois-mitterrand/1981/09/22/allocution-de-m-francois-mitterrand-president-de-la-republique-a-loccasion-de-linauguration-de-la-mise-en-service-du-train-a-grande-vitesse-tgv-montchanin-mardi-22-septembre-1981" },
		{ title = "LGV Sud-Est (Wikipedia: cost 13.8 bn F, 10 million in 10 months, 380 km/h)", url = "https://en.wikipedia.org/wiki/LGV_Sud-Est" },
		{ title = "TGV Sud-Est (Wikipédia: rame, orange, 260 km/h)", url = "https://fr.wikipedia.org/wiki/TGV_Sud-Est" },
		{ title = "The Guardian archive 1981 via Yahoo (fares, unions)", url = "https://uk.news.yahoo.com/france-high-speed-tgv-train-113532792.html" },
		{ title = "換算: INSEE 換算係数 Base 2025 (1984 = 45.22, 2025 = 100), 6.55957 F/€", url = "https://db.nomics.world/INSEE/COEFF-EURO-FRANC/A.IPC.INDICE.FE.SO.BRUT.2025" },
		{ title = "LGV Sud-Est (Wikipédia: saturation de la ligne impériale, décision du 6 mars 1974)", url = "https://fr.wikipedia.org/wiki/LGV_Sud-Est" },
		{ title = "Gérard-François Dumont, la population de la France (HAL: 54,335 millions au recensement de 1982)", url = "https://halshs.archives-ouvertes.fr/halshs-01527299v1/file/J38-252B-RDN%20POPFRANCE%20GFD.pdf" },
	},
}

E[1990] = {
	title = { ja = "島が陸続きになった日", en = "The day Britain stopped being an island" },
	impacts = {
		vehicles = {
			ja = {
				"1990年: アグスタウェストランド AW101 マーリン（ヘリコプター、278 km/h、旅客 15）",
				"1990年: ヘラクレス XI 曳航船（船、32 km/h、貨物 280）",
				"1990年: ニューフライヤー D40（バス、内燃、90 km/h、旅客 17）",
				"1990年: スイス連邦鉄道 Re 450形（電車、電気、140 km/h）",
				"1990年: Vienna Type LH（トラム、電気、70 km/h）",
				"1990年: 販売終了 — ベル 47、EMD F A-ユニット、GMC 660 DFM、MS シュタット・キール、ピッツバーグ鉄道 1643形、スカニア・ヴァビス H15、スイス連邦鉄道 Re 4/4 I形、テラノヴァ、ユルディンゲン・レールバス、ヴォトランス・トウボート・カーゴ、ZIS-155",
				"1991年: ICE 1（電車、電気、280 km/h）",
				"1993年: ミル Mi-26TC（ヘリコプター、295 km/h、貨物 30）",
				"1993年: 富山地方鉄道8000形（トラム、電気、60 km/h、旅客 20）",
				"1994年: バルティカ（船、40 km/h、魚 80）",
				"1994年: 販売終了 — ボレアリス",
				"1995年: ボンバルディア K4000形（トラム、電気、80 km/h、旅客 35）",
				"1995年: GE P42DC形（機関車、ディーゼル、160 km/h）",
				"1995年: HADAG タイプ 2000（船、35 km/h、旅客 25）",
				"1995年: TGV Duplex（電車、電気、320 km/h）",
				"1995年: ツポレフ Tu-204（飛行機、850 km/h、旅客 70）",
				"1995年: ツポレフ Tu-204C フレイター（飛行機、850 km/h、貨物 51）",
				"1995年: 販売終了 — DUEWAG動力車、ダグラス DC-3、GE 25トン スイッチャー、Saurer C Typeダンプカー、Saurer C Typeトラック",
				"1996年: デイメン・タンカー 800（船、28 km/h、貨物 180）",
				"1996年: Maz 103（バス、内燃、100 km/h、旅客 19）",
				"1996年: ノルウェー国鉄 El 18形（機関車、電気、200 km/h）",
				"1996年: タルボット タレント 1（気動車、ディーゼル、140 km/h）",
				"1996年: 販売終了 — ヴォトランス・トウボート・タンカー",
				"1997年: メルセデス・ベンツ シターロG1（バス、内燃、80 km/h、旅客 28）",
				"1997年: Volvo 5000（バス、内燃、100 km/h、旅客 17）",
				"1998年: ボーイング 737-700（飛行機、974 km/h、旅客 50）",
				"1998年: ボーイング 737-700C フレイター（飛行機、974 km/h、貨物 40）",
				"1998年: 中国鉄道 SS9G（機関車、電気、170 km/h）",
				"1998年: Eurocopter 120B Colibri（ヘリコプター、210 km/h、旅客 12）",
				"1998年: 販売終了 — ダグラス DC-4",
				"1999年: Freightliner FLD 112（トラック、内燃、100 km/h、貨物 38）",
				"1999年: Volvo FH12（トラック、内燃、100 km/h、貨物 34）",
			},
			en = {
				"1990: AgustaWestland AW101 Merlin (helicopter, 278 km/h, 15 passengers)",
				"1990: Hercules XI Towboat (ship, 32 km/h, 280 cargo)",
				"1990: New Flyer D40 (bus, combustion, 90 km/h, 17 passengers)",
				"1990: Swiss Re 450 DPZ (electric train set, electric, 140 km/h)",
				"1990: Vienna Type LH (tram, electric, 70 km/h)",
				"1990: off sale — Bell 47, EMD F A-Unit, GMC 660 DFM, MS Stadt Kiel, Pittsburgh PCC 1643, Scania-Vabis H15, Swiss Re 4/4 I, Terra Nova, Uerdingen Railbus, Votrans Towboat Cargo, Zis-155",
				"1991: ICE 1 (electric train set, electric, 280 km/h)",
				"1993: Mil Mi-26TC (helicopter, 295 km/h, 30 cargo)",
				"1993: Toyama 8000 (tram, electric, 60 km/h, 20 passengers)",
				"1994: Baltica (ship, 40 km/h, 80 fish)",
				"1994: off sale — Borealis",
				"1995: Bombardier K4000 (tram, electric, 80 km/h, 35 passengers)",
				"1995: GE P42DC (locomotive, diesel, 160 km/h)",
				"1995: HADAG Type 2000 (ship, 35 km/h, 25 passengers)",
				"1995: TGV Duplex (electric train set, electric, 320 km/h)",
				"1995: Tupolev Tu-204 (aircraft, 850 km/h, 70 passengers)",
				"1995: Tupolev Tu-204C Freighter (aircraft, 850 km/h, 51 cargo)",
				"1995: off sale — DUEWAG Motor Car, Douglas DC-3, GE 25-ton Switcher, Saurer C Type Tipper Truck, Saurer C Type Truck with Side",
				"1996: Damen Tanker 800 (ship, 28 km/h, 180 cargo)",
				"1996: Maz 103 (bus, combustion, 100 km/h, 19 passengers)",
				"1996: Norwegian Class El 18 (locomotive, electric, 200 km/h)",
				"1996: Talbot Talent 1 (diesel train set, diesel, 140 km/h)",
				"1996: off sale — Votrans Towboat Tanker",
				"1997: Mercedes-Benz Citaro G1 (bus, combustion, 80 km/h, 28 passengers)",
				"1997: Volvo 5000 (bus, combustion, 100 km/h, 17 passengers)",
				"1998: Boeing 737-700 (aircraft, 974 km/h, 50 passengers)",
				"1998: Boeing 737-700-C Freighter (aircraft, 974 km/h, 40 cargo)",
				"1998: China Railways SS9G (locomotive, electric, 170 km/h)",
				"1998: Eurocopter 120B Colibri (helicopter, 210 km/h, 12 passengers)",
				"1998: off sale — Douglas DC-4",
				"1999: Freightliner FLD 112 (truck, combustion, 100 km/h, 38 cargo)",
				"1999: Volvo FH12 (truck, combustion, 100 km/h, 34 cargo)",
			},
		},
		systems = {
			ja = {},
			en = {},
		},
	},
	background = {
		ja = "英仏海峡の下にトンネルを掘る案は1802年からあり、1880年代には実際に掘り始めましたが、敵の侵攻の道になると恐れた英国の軍部の反対で中止されました。1975年の計画も、費用の見積もりが倍にふくらみ、景気も悪かったため、英国政府が取りやめていました。英国のサッチャー首相は国の金は出さないものの、民間の資金で造るなら反対しない立場で、1981年にミッテラン大統領と、民間で賄う案を調べることで合意しました。1986年2月には、両国がカンタベリー大聖堂で条約に署名しました。トンネルは全長50.46km、そのうち37.9kmが海の下を通り、最も深い所は海面下75mにありました。1990年12月1日、両側から掘り進めた作業用のトンネルが海の下でつながり、最初に通り抜けた英国の作業員グレアム・ファッグは、BBC の中継で「8,000年ぶりに陸伝いに海峡を渡った最初の人」と呼ばれました。費用は見積もりを大きく超え、1985年の物価に直しても46.5億ポンド、いまの価値で約178億ポンド（約3.8兆円）に達しました。工事では、作業員10人が命を落としました。1994年5月6日、エリザベス女王とミッテラン大統領は、フランス側の町コケルと英国側の町フォークストンで開通を祝い、2人を乗せた2本の列車は、鼻先を突き合わせるように向かい合いました。11月14日にはロンドン・ウォータールー駅からパリとブリュッセルへ国際列車“ユーロスター”が営業運転を始め、パリまでは約3時間でした。車両は全長394m、750席で、最高速度は時速300kmでした。12月22日には車を載せる列車（ル・シャトル）も運行を始め、フォークストンからフランスのカレー近くのコケルのターミナルまで35分で海を渡れるようになりました。もっとも開業のころのある調査では、英国人の4人に3人が「トンネルを使うつもりはない」と答えていました。まる1年走った1995年にユーロスターに乗ったのは約300万人で、建設の前に見込まれた1年目の1,590万人の5分の1ほどにとどまりました。運営会社ユーロトンネルは、80億ポンドの借金を抱えることになりました。それでも海峡の下の道は使われ続け、ユーロトンネルは2007年に借金を株に替えるなどして立て直し、その年に初めての黒字を出しました。ユーロスターの乗客は、開業から30年余りの2025年に約1,180万人と、1995年のほぼ4倍に増え、過去最多を更新しました。",
		en = "A tunnel under the English Channel had been proposed as early as 1802, and digging actually began in the 1880s, only to be stopped by the British military, who feared it would open a road for invasion. The 1975 scheme, too, had been cancelled by the British government, after its estimated cost had doubled and the economy had turned bad. The British prime minister Margaret Thatcher would put no public money into it but did not object to a privately funded project, and in 1981 she and Mitterrand agreed to study one. In February 1986 the two governments signed the treaty in Canterbury Cathedral. The tunnel was 50.46 km long, 37.9 km of it under the sea, and 75 m below sea level at its deepest. On 1 December 1990 the service tunnel, dug from both sides, met under the sea, and the British worker who first passed through, Graham Fagg, was hailed on the BBC as \"the first man to cross the Channel by land for 8,000 years\". It cost far more than estimated: 4.65 billion pounds even at 1985 prices, about 17.8 billion pounds today. Ten workers were killed building it. On 6 May 1994 Queen Elizabeth and President Mitterrand opened it at Coquelles in France and Folkestone in England, and the trains carrying the two of them met nose to nose. On 14 November the international Eurostar trains began running from London Waterloo to Paris and Brussels, reaching Paris in about three hours. They were 394 m long with 750 seats, and ran at up to 300 km/h. On 22 December Le Shuttle, the car-carrying train, began crossing from Folkestone to the terminal at Coquelles near Calais in 35 minutes. Yet one survey at the time found three Britons in four saying they had no intention of using the tunnel. In 1995, its first full year, Eurostar carried some 3 million passengers, only about a fifth of the 15.9 million forecast for the first year before construction. Eurotunnel, the operating company, was left with 8 billion pounds of debt. Yet the road under the Channel stayed in use: Eurotunnel rebuilt itself in 2007, swapping much of its debt for shares, and made its first profit that year. In 2025, a little over thirty years after opening, Eurostar carried about 11.8 million passengers, nearly four times its 1995 figure and a new record.",
	},
	button = { ja = "ボンジュール、モナミ！", en = "Bonjour, mon ami!" },
	buttonTooltip = { ja = "1990年12月1日、海の下で貫通した瞬間に、英国の作業員グレアム・ファッグがフランスの作業員にかけた挨拶（フィリップ・コゼットの回想）", en = "Graham Fagg's greeting to his French counterpart at the breakthrough, 1 December 1990, as Philippe Cozette recalled it" },
	image = "hummer_age_of_mobility::/features/era_and_region/art/europe_1990.tga",
	imageCredit = { ja = "1992年、フォークストンの展示センターに置かれた英仏海峡トンネルの掘削機。写真：Ben Brooksbank、CC BY-SA 2.0（16:9 に切り抜き・縮小）", en = "A Channel Tunnel boring machine at the Folkestone exhibition centre, 1992. Photo: Ben Brooksbank, CC BY-SA 2.0 (cropped to 16:9 and resized)" },
	sources = {
		{ title = "Channel Tunnel (Wikipedia: 1802 scheme, 1880s digging stopped by military fears of invasion, 1975 scheme cancelled over doubled cost and economy, Thatcher and private finance, length, cost at 1985 prices, deaths; service tunnel breakthrough 1 December 1990, Graham Fagg called by a BBC commentator the first man to cross the Channel by land for 8000 years; 15.9 million Eurostar passengers predicted for the first year, forecasts made before construction overestimated)", url = "https://en.wikipedia.org/wiki/Channel_Tunnel" },
		{ title = "Eurostar / British Rail Class 373 (Wikipedia)", url = "https://en.wikipedia.org/wiki/British_Rail_Class_373" },
		{ title = "GIH: The Channel Tunnel (debt £8bn)", url = "https://www.gihub.org/connectivity-across-borders/case-studies/the-channel-tunnel/" },
		{ title = "CSMonitor 14 Nov 1994 (Mintel survey)", url = "https://csmonitor.com/1994/1114/14032.html" },
		{ title = "The Spectator: How have Eurostar passenger numbers changed? (3m passengers in 1995, the first full year)", url = "https://spectator.com/article/how-have-eurostar-passengers-numbers-changed-over-the-years/" },
		{ title = "換算: MeasuringWorth (1985 £4.65bn → 2023)", url = "https://www.measuringworth.com/calculators/ukcompare/relativevalue.php?use%5B%5D=CPI&year_early=1985&pound71=4650000000&amount=4650000000&year_source=1985&year_result=2023" },
		{ title = "Euronews, 5 May 2019: Irony of history - how Channel Tunnel breakthrough miner Graham Fagg became a Brexiteer (1 December 1990; Philippe Cozette recalls Fagg's \"Bonjour, mon ami\" and his own reply \"Welcome to France\")", url = "https://www.euronews.com/2019/05/05/irony-of-history-how-channel-tunnel-breakthrough-miner-graham-fagg-became-a-brexiteer" },
	},
}

E[2000] = {
	title = { ja = "部品を運ぶ路面電車", en = "The tram that delivered car parts" },
	impacts = {
		vehicles = {
			ja = {
				"2000年: ボンバルディア DHC-8（飛行機、648 km/h、旅客 30）",
				"2000年: ドレスデン市電 カーゴトラム（トラム、電気、60 km/h、貨物 60） — 時代背景の、部品を運んだトラム",
				"2000年: ドイツ鉄道 185形（機関車、電気、160 km/h）",
				"2000年: シュコダ 10 T（トラム、電気、70 km/h、旅客 25）",
				"2000年: 販売終了 — オーストリア連邦鉄道 1042形、デ・ハビランド DH.106 コメット、ドイツ連邦鉄道 V 100形、ロッキード L-100 ハーキュリーズ、ロッキード L-1049D/H スーパー・コニー、Mercedes-Benz O 6600、チューリッヒ市交通局 Be 4/6形",
				"2001年: Be 5/6 Cobra（トラム、電気、60 km/h、旅客 45）",
				"2003年: ダメン・ファスト・フェリー（船、75 km/h、旅客 55）",
				"2004年: 販売終了 — ロシア鉄道 Class P36、Toronto PCC A-7",
				"2005年: カマン K-MAX（ヘリコプター、190 km/h、貨物 15）",
				"2005年: 販売終了 — ブリストル タイプ 170 フレイター、カナダエア CL-44 フレイター、GM ニュー・ルック フィッシュボウル、新幹線0系、タトラ T4（旅客）",
				"2006年: 販売終了 — ロシア鉄道 Class TE3",
				"2007年: アイリスバス クロスウェイ LE（バス、内燃、120 km/h、旅客 20）",
				"2008年: ボンバルディア DHC-8 フレイター（飛行機、648 km/h、貨物 30）",
				"2008年: ドイツ鉄道 246形（機関車、ディーゼル、160 km/h）",
				"2008年: ライト ストリートカー（バス、内燃、70 km/h、旅客 28）",
				"2008年: 販売終了 — LM 68",
				"2009年: 中国国鉄 HXD3B形（機関車、電気、120 km/h）",
			},
			en = {
				"2000: Bombardier DHC-8 (aircraft, 648 km/h, 30 passengers)",
				"2000: Dresden CarGoTram (tram, electric, 60 km/h, 60 cargo) — the parts tram of the background",
				"2000: German Class 185 (locomotive, electric, 160 km/h)",
				"2000: Skoda 10 T (tram, electric, 70 km/h, 25 passengers)",
				"2000: off sale — Austrian Class 1042, De Havilland DH.106 Comet, German Class V 100, Lockheed L-100 Hercules, Lockheed L-1049D/H Super Connie, Mercedes-Benz O 6600, Zurich Be 4/6 Mirage",
				"2001: Be 5/6 Cobra (tram, electric, 60 km/h, 45 passengers)",
				"2003: Damen Fast Ferry (ship, 75 km/h, 55 passengers)",
				"2004: off sale — Russian Class P36, Toronto PCC A-7",
				"2005: Kaman K-MAX (helicopter, 190 km/h, 15 cargo)",
				"2005: off sale — Bristol Type 170 Freighter, Canadair CL-44 Freighter, GM New Look Fishbowl, Shinkansen 0 Series, Tatra T4 (passenger)",
				"2006: off sale — Russian Class TE3",
				"2007: Irisbus Crossway LE (bus, combustion, 120 km/h, 20 passengers)",
				"2008: Bombardier DHC-8 Freighter (aircraft, 648 km/h, 30 cargo)",
				"2008: German Class 246 (locomotive, diesel, 160 km/h)",
				"2008: Wright StreetCar (bus, combustion, 70 km/h, 28 passengers)",
				"2008: off sale — LM 68",
				"2009: Chinese Class HXD3B (locomotive, electric, 120 km/h)",
			},
		},
		systems = {
			ja = {},
			en = {},
		},
	},
	background = {
		ja = "2000年11月16日、ドイツ東部の都市ドレスデンで、車の部品を運ぶ貨物の路面電車（カーゴトラム）がお披露目されました。行き先は、ドイツの自動車会社フォルクスワーゲン（VW）が、町の中心にある大きな公園グローサー・ガルテンの一角に建てていた工場でした。壁のほとんどがガラスでできた“ガラスの工場”で、2002年から高級車フェートンを造ることになっていました。ところが、部品をトラックで町なかへ運び込む計画には激しい抗議が起きました。そこで市議会は、路面電車で部品を運ぶことを、この土地を使う条件にしたのでした。電車は VW の費用で2編成が造られ、運転と整備は市の交通公社（ドレスデン交通公社）が受け持ちました。全長は約59m、荷室は214m³で、1編成でトラック3台分の荷を運べました。電車は町の西のフリードリヒシュタット地区の物流センターから工場までの約4kmを、ふつうの路面電車にまじって走りました。ただ、フェートンの売れ行きは期待を大きく下回り、工場は年2万台を造れるところを年6,000台ほどしか造らず、1日に30便という見込みも外れ、2003年にはもう多くて10便、2015年には平均3便でした。2016年3月にフェートンの生産が終わると運行も休止されましたが、2017年3月、電気自動車 e-Golf の部品の輸送のために「電気の荷物がやって来る」という文字を付けて運行を再開しました。2020年に e-Golf の生産が終わり、工場で次に造る ID.3 には電車での部品の輸送は要らないとされたので、最後の運行は12月23日の予定でしたが、その前の12月10日、赤信号を無視したワゴン車が工場へ曲がる電車にぶつかりました。もともと年内で終わることが決まっていた運行は、予定より2週間早く、そのまま打ち切られました。",
		en = "On 16 November 2000 the city of Dresden in eastern Germany unveiled a freight tram built to carry car parts: the CarGoTram. Its destination was the factory the German carmaker Volkswagen (VW) was building in a corner of the Großer Garten, the great park in the city centre. With walls almost entirely of glass, the Transparent Factory was to build the Phaeton luxury car from 2002. But plans to truck parts into the city centre met massive protests, so the city council made delivery by tram a condition for using the site. VW paid for two trains, and the city's transport company, the Dresdner Verkehrsbetriebe, drove and maintained them. Each was about 59 m long with 214 m³ of space, three lorry-loads per train, and ran about 4 km from a logistics centre in the Friedrichstadt district, west of the centre, among the ordinary trams. But the Phaeton sold far below expectations, and the factory, built for 20,000 cars a year, made only about 6,000; the planners' 30 runs a day never came either: at most ten in 2003, three on average in 2015. When Phaeton production ended in March 2016 the trams stopped, but in March 2017 they were back, carrying parts for the electric e-Golf under the slogan \"Hier kommt elektrische Ladung\" (here comes an electric charge, a pun: Ladung means both load and charge). In 2020 e-Golf production ended, and the ID.3 to be built next at the factory was said to need no parts by tram, so the last run was set for 23 December; but on 10 December a van jumped a red light and hit a tram turning into the factory. The service, already due to end that Christmas, was simply brought to a close two weeks early.",
	},
	button = { ja = "電気の荷物がやって来る", en = "Here comes an electric charge!" },
	buttonTooltip = { ja = "2017年、e-Golf の部品を運ぶカーゴトラムの車体に書かれた文字「Hier kommt elektrische Ladung」（Ladung は『荷物』と『電荷』の掛け言葉）", en = "Lettering on the CarGoTram carrying e-Golf parts, 2017 (a pun: Ladung means both cargo and charge)" },
	image = "hummer_age_of_mobility::/features/era_and_region/art/europe_2000.tga",
	imageCredit = { ja = "2005年、ドレスデンのカーゴトラム。写真：kaffeeeinstein、CC BY-SA 2.0（16:9 に切り抜き・縮小）", en = "The CarGoTram in Dresden, 2005. Photo: kaffeeeinstein, CC BY-SA 2.0 (cropped to 16:9 and resized)" },
	sources = {
		{ title = "CarGoTram (Dresden) (Wikipedia DE: protests, council condition, DVB, 214 m³, trips, e-Golf, lettering „Hier kommt elektrische Ladung“ added for the e-Golf parts from March 2017, end of e-Golf production 2020, ID.3 without tram supply, accident)", url = "https://de.wikipedia.org/wiki/CarGoTram_(Dresden)" },
		{ title = "CarGoTram (Wikipedia: 16 Nov 2000, 4 km, 59.4 m, three trucks)", url = "https://en.wikipedia.org/wiki/CarGoTram" },
		{ title = "Transparent Factory (Wikipedia: Großer Garten, glass walls, Phaeton 2002-2016)", url = "https://en.wikipedia.org/wiki/Transparent_Factory" },
		{ title = "Volkswagen Phaeton (Wikipedia: sales far below expectations, capacity 20,000 a year, about 6,000 built)", url = "https://en.wikipedia.org/wiki/Volkswagen_Phaeton" },
		{ title = "Gläserne Manufaktur (Volkswagen), archived 20 Sep 2018: Hier kommt elektrische Ladung (the CarGoTram back on Dresden's tram network, carrying parts for the e-Golf)", url = "https://web.archive.org/web/20180920045429/https://www.glaesernemanufaktur.de/de/manufaktur/news/cargotram.html" },
	},
}

E[2010] = {
	title = { ja = "ディーゼルゲート", en = "Dieselgate" },
	impacts = {
		vehicles = {
			ja = {
				"2010年: 長春3000形（トラム、電気、70 km/h、旅客 60）",
				"2010年: 販売終了 — 北京BK670、カプ アルコナ、EMD SD40-2、いすゞ・BU10P、MAN 19.304、メルセデス・ベンツ O303、メトロライナー、NoHAB AA16",
				"2011年: スホーイ・スーパージェット 100（飛行機、870 km/h、旅客 40）",
				"2011年: 販売終了 — メリディアン・フェリー",
				"2012年: 販売終了 — TGV PSE",
				"2013年: エアバス・カナダ A220（飛行機、830 km/h、旅客 45）",
				"2013年: エアバス H225 スーパーピューマ（ヘリコプター、288 km/h、旅客 12）",
				"2013年: ES1 ラストチカ（電車、電気、160 km/h）",
				"2013年: ルイーズ・デイマン（船、30 km/h、貨物 400）",
				"2013年: MS ディアマント（船、45 km/h、旅客 70）",
				"2014年: FAW Jiefang J6P（トラック、内燃、120 km/h、貨物 40）",
				"2014年: Moscow Vityaz M（トラム、電気、70 km/h、旅客 37）",
				"2014年: RABe 502 Twindexx（電車、電気、200 km/h）",
				"2015年: ヴァーゴ曳航船（船、40 km/h、商品 400）",
				"2015年: 販売終了 — 中国国鉄 DF5形、DUEWAG Typ N8C、EMD AEM-7、インターシティ 125、イタリア国鉄 ETR 450形、トロント CRLV",
				"2016年: 復興号（電車、電気、350 km/h）",
				"2017年: 珠海 GTQ（バス、電気、60 km/h、旅客 30） — バニラで最初の電気のバス",
				"2017年: 販売終了 — シコルスキーS-64スカイクレーン",
				"2018年: CAF ウルボス 3（トラム、電気、70 km/h、旅客 43）",
				"2018年: シュタッドラー ユーロデュアル（機関車、電気、160 km/h）",
				"2019年: メルセデス・ベンツ eシターロ（バス、電気、70 km/h、旅客 20）",
			},
			en = {
				"2010: Changchun 3000 (tram, electric, 70 km/h, 60 passengers)",
				"2010: off sale — Beijing BK670, Cap Arkona, EMD SD40-2, Isuzu BU10P, MAN 19.304, Mercedes-Benz O303, Metroliner, NoHAB AA16",
				"2011: Sukhoi Superjet 100 (aircraft, 870 km/h, 40 passengers)",
				"2011: off sale — Meridian Ferry",
				"2012: off sale — TGV PSE",
				"2013: Airbus Canada A220 (aircraft, 830 km/h, 45 passengers)",
				"2013: Airbus H225 Super Puma (helicopter, 288 km/h, 12 passengers)",
				"2013: ES1 Lastochka (electric train set, electric, 160 km/h)",
				"2013: Luise Deymann (ship, 30 km/h, 400 cargo)",
				"2013: MS Diamant (ship, 45 km/h, 70 passengers)",
				"2014: FAW Jiefang J6P (truck, combustion, 120 km/h, 40 cargo)",
				"2014: Moscow Vityaz M (tram, electric, 70 km/h, 37 passengers)",
				"2014: RABe 502 Twindexx (electric train set, electric, 200 km/h)",
				"2015: Virgo Towboat (ship, 40 km/h, 400 goods)",
				"2015: off sale — Chinese Class DF5, DUEWAG Typ N8C, EMD AEM-7, Inter-City 125, Italian Class ETR 450, Toronto CRLV",
				"2016: Fuxing Hao (electric train set, electric, 350 km/h)",
				"2017: Zuhai GTQ (bus, electric, 60 km/h, 30 passengers) — vanilla's first electric bus",
				"2017: off sale — Sikorsky S-64 Skycrane",
				"2018: CAF Urbos 3 (tram, electric, 70 km/h, 43 passengers)",
				"2018: Stadler Eurodual (locomotive, electric, 160 km/h)",
				"2019: Mercedes-Benz eCitaro (bus, electric, 70 km/h, 20 passengers)",
			},
		},
		systems = {
			ja = {},
			en = {},
		},
	},
	background = {
		ja = "始まりは、交通の排ガスを調べる研究団体（国際クリーン交通委員会、ICCT）が、ウェストバージニア大学に頼んだ路上の試験でした。米国は欧州より排ガスの規制が厳しく、ICCT は米国向けのディーゼル車がきれいに走ることを示して、欧州の人々に見せるつもりでした。ところが研究者たちが実際の道路で車を走らせると、ドイツの自動車会社フォルクスワーゲン（VW）の乗用車ジェッタとパサートは、基準を大きく超える窒素酸化物を出していました。この結果をまとめた報告書は、2014年5月に公表されました。VW はそれから1年あまり、食い違いは技術的な不具合にすぎないと説明し、2014年12月には自主的なリコールもしましたが、当局は納得せず、2016年型のディーゼル車を認可しないと迫りました。2015年9月3日、VW はついに規制当局に不正を認めました。9月18日、米国環境保護庁は、約49.9万台のディーゼル車に、試験の時だけ浄化装置を働かせる“無効化装置”が積まれていたと発表しました。この装置のために、通常の走行では浄化装置の効き目が大きく落ち、基準の最大40倍の窒素酸化物を出していました。こうした装置に頼ったのは、VW が自前で開発した浄化装置では、燃費を保ったまま規制を守ることができなかったからでした。かといって、規制を守れる別の方式は高価で、小型車には場所を取りすぎるとして採られませんでした。そこで VW は、試験の時だけ規制を守るように車を作り、そのうえでディーゼル車を“クリーン・ディーゼル”として売り込み続けていたのでした。発表から3日後の9月21日、VW の米国法人の社長マイケル・ホーンは、ニューヨークでの新型パサートの発表会で「我々は完全にしくじった」と不正を認めました。9月22日、VW は対象が世界で約1,100万台に及ぶと公表し、翌日、マルティン・ヴィンターコルン社長が辞任しました。この事件は、ウォーターゲート事件になぞらえて“ディーゼルゲート”と呼ばれました。VW によれば、不正の代償は2025年1月までに約330億ユーロ（約5.8兆円）に達しました。ディーゼル車が路上では試験よりはるかに汚れた排ガスを出すことが知れ渡ると、ドイツの多くの都市で二酸化窒素が EU の基準を超えていることにも目が向きました。なかでも環境団体ドイツ環境援助協会は、デュッセルドルフとシュトゥットガルトの大気をきれいにする計画では二酸化窒素の基準を守れないとして、計画の見直しを求めて州を訴えていました。訴えはドイツの連邦行政裁判所まで争われ、2018年2月27日、裁判所は、ほかに基準を守る手立てが無ければ、都市がディーゼル車の走行を禁じることもできるという判断を示しました。この判断から3か月後の5月31日、ハンブルクが、2本の大通りの約580mと約1.6kmの区間で古いディーゼル車（長いほうの区間はトラックだけ）を締め出す、ドイツで最初の禁止に踏み切りました。ごく短い区間とはいえ、排ガスの不正は、町の道路をどの車が走れるかまで変えることになったのでした。",
		en = "It began with road tests that the International Council on Clean Transportation (ICCT), a research group on vehicle emissions, commissioned from West Virginia University. American limits were stricter than Europe's, and the ICCT hoped to show Europeans that diesels sold in the US could run clean. But on real roads, the German carmaker Volkswagen's Jetta and Passat cars emitted far more nitrogen oxides than allowed. The report of these findings came out in May 2014. For more than a year VW insisted that the discrepancies were mere technical glitches, and in December 2014 it even ordered a voluntary recall, but the regulators were not satisfied and threatened to withhold approval of its 2016 diesel models. On 3 September 2015 VW finally admitted cheating to the regulators. On 18 September the US Environmental Protection Agency announced that about 499,000 diesel cars carried a \"defeat device\" that switched on the emission controls only under test. Because of it, the emission controls worked far less well in normal driving, and the cars emitted up to forty times the permitted nitrogen oxides. VW turned to such a device because its own exhaust treatment could not meet the limits without hurting fuel economy, while the system that could was rejected as costly and too bulky for small cars. So VW built its cars to pass only under test, and all the while kept selling its diesels as \"clean diesel\". Three days after the announcement, on 21 September, at the launch of the new Passat in New York, Michael Horn, head of Volkswagen of America, admitted: \"We have totally screwed up.\" On 22 September VW said some 11 million cars worldwide were affected, and the next day chief executive Martin Winterkorn resigned. After Watergate, the affair became known as \"Dieselgate\". By VW's own account the scandal had cost it about 33 billion euros by January 2025. Once it was widely known that diesels ran far dirtier on the road than in tests, attention turned to nitrogen dioxide above the EU limits in many German cities. The environmental group Deutsche Umwelthilfe, for one, had sued the states over the clean-air plans of Düsseldorf and Stuttgart, arguing they would not bring nitrogen dioxide within the limits, and the case went up to Germany's Federal Administrative Court, which ruled on 27 February 2018 that cities could ban diesel cars where no other measure would meet the limits. Three months later, on 31 May, Hamburg imposed the first in Germany, shutting older diesels out of stretches of two main roads, about 580 m and 1.6 km long (the longer one to lorries only). Short as the stretches were, the cheating had ended up changing which cars could use a city's streets.",
	},
	button = { ja = "我々は完全にしくじった", en = "We have totally screwed up." },
	buttonTooltip = { ja = "2015年9月21日、新型車の発表会で、VW 米国法人の社長マイケル・ホーンが不正を認めた言葉", en = "VW of America CEO Michael Horn at a Passat launch in Brooklyn, 21 September 2015" },
	image = "hummer_age_of_mobility::/features/era_and_region/art/europe_2010.tga",
	imageCredit = { ja = "2010年のオートショーで「clean diesel」と掲げた VW ゴルフ TDI。写真：Mario Roberto Durán Ortiz、CC BY-SA 3.0（16:9 に切り抜き・縮小）", en = "A VW Golf TDI badged \"clean diesel\" at a 2010 auto show. Photo: Mario Roberto Durán Ortiz, CC BY-SA 3.0 (cropped to 16:9 and resized)" },
	sources = {
		{ title = "EPA: Notice of violation to Volkswagen (18 Sep 2015)", url = "https://www.epa.gov/archive/epa/newsreleases/epa-california-notify-volkswagen-clean-air-act-violations-carmaker-allegedly-used.html" },
		{ title = "WV Public: WVU researchers help bust Volkswagen", url = "https://wvpublic.org/wvu-researchers-help-bust-volkswagen-for-pollution-violations" },
		{ title = "dpa via Yahoo: Dieselgate cost ~€33bn (Jan 2025)", url = "https://www.yahoo.com/news/dieselgate-volkswagens-emissions-scandal-troubles-135125406.html" },
		{ title = "BVerwG press release 9/2018 (27 Feb 2018: Deutsche Umwelthilfe, Luftreinhaltepläne Düsseldorf and Stuttgart, NO2 limits exceeded)", url = "https://www.bverwg.de/de/pm/2018/9" },
		{ title = "ZfK / dpa, 30 May 2018: Hamburg macht ernst – Diesel-Fahrverbote treten in Kraft (Max-Brauer-Allee 580 m cars and lorries, Stresemannstraße about 1.6 km lorries)", url = "https://www.zfk.de/politik/deutschland/hamburg-macht-ernst-diesel-fahrverbote-treten-in-kraft" },
		{ title = "Volkswagen emissions scandal (Wikipedia: ICCT's aim, why VW cheated; discrepancies called technical glitches for a year, voluntary recall Dec 2014 not satisfying CARB and EPA, EPA threat not to certify 2016 diesels)", url = "https://en.wikipedia.org/wiki/Volkswagen_emissions_scandal" },
		{ title = "The Truth About Cars: VW US chief: \"We have totally screwed up\" (Michael Horn, launch of the 2016 Passat in Brooklyn on Monday night)", url = "https://www.thetruthaboutcars.com/2015/09/vw-us-chief-we-have-totally-screwed-up/" },
	},
}

E[2020] = {
	title = { ja = "9ユーロの夏", en = "The nine-euro summer" },
	impacts = {
		vehicles = {
			ja = {
				"2020年: メルセデス・ベンツ・アーバン・イートラック（トラック、電気、80 km/h、貨物 18） — バニラで最初の電気のトラック",
				"2020年: 販売終了 — 韶山4G、コンベア CV-990 コロナド、ICE 1、いすゞ・エルフ TLD20、Kenworth K100E、MAN SL 192、メルセデス・ベンツ O405 G、サンクトペテルブルク市電 LVS-86形、トラ・コースター・シップ",
				"2022年: スタッドラー シティリンク（トラム、電気、90 km/h、旅客 50）",
				"2023年: GHL 大分ホーバークラフト（船、100 km/h、旅客 80）",
				"2024年: Rivian EDV（トラック、電気、70 km/h、貨物 8）",
				"2024年: スタッドラー TINA（トラム、電気、80 km/h、旅客 60）",
				"2025年: アヴェリア・リバティ（電車、電気、260 km/h）",
				"2025年: ランピーニ エルトロン（バス、電気、80 km/h、旅客 12）",
				"2025年: 販売終了 — ベル 206 ロングレンジャー、Chevrolet C60、中国国鉄 DF4B形、日本国鉄 EF66形",
				"2029年: 金龍客車 メリーコンボ（バス、電気、120 km/h、旅客 22）",
			},
			en = {
				"2020: Mercedes-Benz Urban eTruck (truck, electric, 80 km/h, 18 cargo) — vanilla's first electric truck",
				"2020: off sale — Chinese Class SS4G, Convair CV 990 Coronado, ICE 1, Isuzu Elf TLD20, Kenworth K100E, MAN SL 192, Mercedes-Benz O405 G, St.Petersburg LVS-86, Tora Coaster Ship",
				"2022: Stadler Citylink (tram, electric, 90 km/h, 50 passengers)",
				"2023: GHL Oita Hovercraft (ship, 100 km/h, 80 passengers)",
				"2024: Rivian EDV (truck, electric, 70 km/h, 8 cargo)",
				"2024: Stadler TINA (tram, electric, 80 km/h, 60 passengers)",
				"2025: Avelia Liberty (electric train set, electric, 260 km/h)",
				"2025: Rampini Eltron (bus, electric, 80 km/h, 12 passengers)",
				"2025: off sale — Bell 206 Long Ranger, Chevrolet C60, Chinese Class DF4B, Japanese Class EF66",
				"2029: King Long Merry Combo (bus, electric, 120 km/h, 22 passengers)",
			},
		},
		systems = {
			ja = {},
			en = {},
		},
	},
	background = {
		ja = "2022年の夏、ドイツは大胆な実験をしました。ロシアのウクライナ侵攻のあとエネルギーの値段が跳ね上がり、物価高が続くさなかで、エネルギーの使用を減らし、暮らしの負担を軽くする策の一つとして、6月から8月の3か月間、全国の近距離の電車・バス・路面電車に月9ユーロで乗り放題になる“9ユーロチケット”を発売しました。法案は5月19日に連邦議会、20日に連邦参議院で可決され、運輸大臣フォルカー・ヴィッシングは、気候に優しい移動への「大きな好機」だと語りました。売れたのは3か月で約5,200万枚、1か月あたりでは国民（約8,400万人）のおよそ5人に1人にあたり、定期券を持つ1,000万人以上にも自動で適用され、連邦の負担は25億ユーロ（約4,400億円）でした。連邦統計局が携帯電話のデータで調べると、30km以上の鉄道の移動は2019年より平均44%増え、100〜300kmでは57%増えていました。ところが同じ距離の道路の移動は、2019年並みのままでした。車を置いて電車に乗り換えた人は多くなく、交通の研究者は、道路から移った分はせいぜい2〜3%だと語りました。実験は、2023年5月1日に発売された月49ユーロの全国乗り放題の定期券（ドイチュラントチケット）に引き継がれました。その値段は、国と州の補助がそれぞれ年15億ユーロに据え置かれたまま費用が上がったため、2025年に58ユーロ、2026年に63ユーロへと上がりました。",
		en = "In the summer of 2022 Germany tried a bold experiment. With energy prices soaring after Russia's invasion of Ukraine and living costs climbing, and as a way to save energy and ease household budgets, it sold the \"9-Euro-Ticket\": unlimited local trains, buses and trams anywhere in the country for nine euros a month, June to August. The Bundestag passed it on 19 May and the Bundesrat on the 20th, and transport minister Volker Wissing called it a huge chance for climate-friendly travel. About 52 million tickets were sold over the three months, each month roughly one for every five of Germany's 84 million people; more than 10 million season-ticket holders got it automatically, and it cost the federal government 2.5 billion euros. Mobile-phone data analysed by the federal statistics office showed rail trips over 30 km up by an average of 44% on 2019, and by 57% for 100-300 km. Road trips over the same distances, however, stayed at 2019 levels: few people had left their cars for the train, and a transport researcher put the shift from road at two or three per cent at best. The experiment was succeeded on 1 May 2023 by the Deutschlandticket, a nationwide monthly pass at 49 euros; with the federal and state subsidies held at 1.5 billion euros a year each while costs rose, it went up to 58 euros in 2025 and 63 in 2026.",
	},
	button = { ja = "走れるものは全部出す！", en = "We'll put everything that can run on the roads and rails!" },
	buttonTooltip = { ja = "9ユーロチケットの開始前日、2022年5月31日のドイツ交通事業者連盟（VDV）会長インゴ・ヴォルトマンの言葉", en = "VDV president Ingo Wortmann on the eve of the 9-Euro-Ticket, 31 May 2022" },
	image = "hummer_age_of_mobility::/features/era_and_region/art/europe_2020.tga",
	imageCredit = { ja = "2022年8月10日、ハンブルク中央駅を出る満員の快速列車。写真：Jiří Janíček、CC BY-SA 4.0（16:9 に切り抜き・縮小）", en = "A packed regional train leaving Hamburg Hbf, 10 August 2022. Photo: Jiří Janíček, CC BY-SA 4.0 (cropped to 16:9 and resized)" },
	sources = {
		{ title = "HORIZONT: 52 Millionen verkaufte Tickets – VDV-Bilanz", url = "https://www.horizont.net/marketing/nachrichten/52-millionen-verkaufte-tickets-vdv-bahn-und-bvg-ziehen-bilanz-zum-9-euro-ticket---und-fordern-anschlussloesung-202280" },
		{ title = "Destatis press release 8 Sep 2022 (rail +44%, road flat)", url = "https://www.destatis.de/EN/Press/2022/09/PE22_377_12.html" },
		{ title = "Euronews: Punks auf Sylt", url = "https://de.euronews.com/2022/06/06/punks-auf-sylt" },
		{ title = "StMB Bayern: Deutschlandticket 63 Euro ab 2026 (Bund und Länder je 1,5 Mrd. Euro, gestiegene Kosten)", url = "https://stmb.bayern.de/med/pressemitteilungen/pressearchiv/2025/81b/index.php" },
		{ title = "ZDFheute, 18 Sep 2025: Deutschlandticket wird teurer (Zuschüsse je 1,5 Mrd. Euro festgeschrieben, Finanzierungslücke)", url = "https://www.zdfheute.de/politik/deutschlandticket-dticket-verkehr-nahverkehr-preis-erhoehung-100.html" },
		{ title = "dpa via Schwäbische Zeitung, 8 Aug 2022: Trotz 9-Euro-Ticket – Auto bleibt selten stehen (Böttger: Verlagerung bestenfalls 2-3 %)", url = "https://www.schwaebische.de/wirtschaft/trotz-9-euro-ticket-auto-bleibt-selten-stehen-29689" },
		{ title = "epd via evangelisch.de, 19 Jan 2023: Bevölkerung in Deutschland 2022 auf 84,3 Millionen gewachsen", url = "https://www.evangelisch.de/inhalte/210980/19-01-2023/bevoelkerung-deutschland-2022-auf-843-millionen-gewachsen" },
		{ title = "9-Euro-Ticket (Wikipedia: energy crisis, cost of living)", url = "https://en.wikipedia.org/wiki/9-Euro-Ticket" },
		{ title = "VDV press release, 31 May 2022: Rund 7 Millionen 9-Euro-Tickets wurden bereits verkauft (Wortmann: „alles auf die Straßen und Schienen bringen was fahren kann“; VMK chair Maike Schaefer: „eine tolle Chance“)", url = "https://www.vdv.de/220531-pm-zum-start-des-9-euro-tickets.pdfx" },
		{ title = "dpa via t-online, 19 May 2022: Bundestag gibt Geld für 9-Euro-Tickets frei (Wissing in the final plenary debate: a „Riesenchance“ for climate-friendly mobility)", url = "https://www.t-online.de/nachrichten/deutschland/id_92221900/nah-und-regionalverkehr-bundestag-gibt-geld-fuer-9-euro-tickets-frei.html" },
	},
}

E[2030] = {
	title = { ja = "見通し：戦火の鉄道、欧州の軌間へ", en = "Outlook: a railway at war, onto Europe's gauge" },
	impacts = {
		vehicles = {
			ja = {
				"2030年: 連結式貨物トラム（トラム、電気、100 km/h、貨物 80）",
				"2030年: 次世代 VTOL（ヘリコプター、610 km/h、旅客 14）",
				"2030年: テスラ セミ（トラック、電気、120 km/h、貨物 40）",
				"2030年: ヤラ・ビルケランド（船、42 km/h、商品 640）",
				"2030年: 販売終了 — シュコダ 10 T",
				"2035年: ソーラーシャトル（船、30 km/h、旅客 20）",
				"2035年: 販売終了 — タトラ T4（有蓋・ばら積み・ステーク付き・タンク）",
			},
			en = {
				"2030: Articulated Cargo Tram (tram, electric, 100 km/h, 80 cargo)",
				"2030: NextGen VTOL (helicopter, 610 km/h, 14 passengers)",
				"2030: Tesla Semi (truck, electric, 120 km/h, 40 cargo)",
				"2030: Yara Birkeland (ship, 42 km/h, 640 goods)",
				"2030: off sale — Skoda 10 T",
				"2035: Solar Shuttle (ship, 30 km/h, 20 passengers)",
				"2035: off sale — Tatra T4 (Box, Bulk, Stakes, Tank)",
			},
		},
		systems = {
			ja = {},
			en = {},
		},
	},
	background = {
		ja = "ウクライナの鉄道は、旧ソ連と同じ1,520mmの広い軌間で造られていました。EU の国々を結ぶ鉄道は1,435mmの標準軌で、国境の駅では、乗客は列車を乗り換え、貨物は積み替えなければなりませんでした。2022年2月24日、ロシアがウクライナへの全面的な侵攻を始めると、空の便はすべて運休し、鉄道が国を支える動脈になりました。国営のウクライナ鉄道は避難列車を次々に運行し、3月11日までの15日間に200万人を超える人を輸送しました。そのうち約22万6,000人は国外へ逃れました。各国の首脳も、空路の代わりに列車でキーウを訪れました。2023年2月、米国のジョー・バイデン大統領は、ポーランドの国境の町プシェミシルから夜行の列車に約10時間揺られて、キーウに着きました。当時のウクライナ鉄道の社長オレクサンドル・カムイシンは、その列車を通すために定時運行を乱したことを詫び、「大変でした。でも、やり遂げました」と語りました。しかし、攻撃はやみませんでした。2025年の1年間に、鉄道の施設は前の2年を合わせたより多い約1,200回の攻撃を受け、2022年からの間に40人の鉄道員が仕事中に命を落としました。それでも列車は走り続けました。そしてその戦争のさなかに、欧州とつながる線路づくりが始まりました。2022年6月に EU の加盟候補国となったウクライナにとって、国境で途切れる線路をつなぐことは、欧州の一員になる道のりの一歩でもありました。2025年9月5日、ハンガリーとスロバキアとの国境に近い駅チョップから、西部の州都ウージュホロドまで、22kmの標準軌線が開業しました。9月12日には、ウージュホロドから、スロバキア、ハンガリー、オーストリアの首都ブラチスラバ、ブダペスト、ウィーンへの直通列車が走り始め、初日の乗客数は280人でした。11月6日には、ポーランドとの国境から西部の大都市リヴィウの近くまで、約80kmの標準軌線の建設が始まりました。EU の欧州委員会が7,350万ユーロ（約130億円）を出し、2027年末の完成を目指していました。欧州委員会が2023年にまとめた調査は、首都キーウや東部のハルキウ、ドニプロまで、標準軌の路線で EU とつなぐ姿を描いていました。2026年の時点で、ウクライナの2030年代は、戦火の中を走り続けてきた鉄道が、欧州の軌間の線路を国の奥へ延ばしていく時代になると期待されていました。",
		en = "Ukraine's railways had been built to the broad 1,520 mm gauge of the former Soviet Union. The railways linking the EU countries were 1,435 mm standard gauge, so at the border stations passengers had to change trains and freight had to be transshipped. When Russia began its full-scale invasion of Ukraine on 24 February 2022, every flight was cancelled and the railway became the artery that held the country together. The state railway, Ukrzaliznytsia, ran one evacuation train after another, carrying more than two million people in the fifteen days to 11 March; about 226,000 of them left the country. Foreign leaders, too, came to Kyiv by train instead of by air. In February 2023 US President Joe Biden rode an overnight train for about ten hours from the Polish border town of Przemyśl to Kyiv. Oleksandr Kamyshin, then head of Ukrzaliznytsia, apologised for breaking the railway's on-time running to let it through: \"It was complicated. But we did it.\" But the attacks did not stop. In 2025 the railways were struck around 1,200 times, more than in the previous two years together, and 40 railway workers had been killed on duty since 2022. Still the trains kept running. And in the middle of that war, building began on standard-gauge track to join Europe. For Ukraine, an EU candidate country since June 2022, joining up the track that stopped at the border was also a step on the way to becoming part of Europe. On 5 September 2025 a 22 km standard-gauge line opened from Chop, a station near the Hungarian and Slovak borders, to the regional capital Uzhhorod. On 12 September through trains began running from Uzhhorod to the Slovak, Hungarian and Austrian capitals, Bratislava, Budapest and Vienna, with 280 passengers on the first day. On 6 November building began on about 80 km of standard-gauge line from the Polish border to near the western city of Lviv, with 73.5 million euros from the European Commission and completion planned for the end of 2027. A study the Commission had published in 2023 pictured standard-gauge lines linking the EU with the capital Kyiv and with Kharkiv and Dnipro in the east. As of 2026, it was hoped that Ukraine's 2030s would be the decade when a railway that had kept running through a war would push track of Europe's gauge deep into the country.",
	},
	button = { ja = "欧州の軌間の鉄道を、一から造った", en = "A European-gauge railway, built from scratch." },
	buttonTooltip = { ja = "2025年9月、チョップ〜ウージュホロドの標準軌線の開業のときの、ウクライナ鉄道の社長オレクサンドル・ペルツォウスキーの言葉\n「近代のウクライナの歴史で初めて、欧州の軌間の鉄道を一から造った」から（欧州投資銀行の発表）", en = "From the words of Oleksandr Pertsovskyi, head of Ukrzaliznytsia, at the opening of the Chop–Uzhhorod standard-gauge line, September 2025:\n\"For the first time in Ukraine's modern history, a European-gauge railway has been built from scratch\" (EIB press release)" },
	image = "hummer_age_of_mobility::/features/era_and_region/art/europe_2030.tga",
	imageCredit = { ja = "AI 生成のイメージ（実際の写真ではありません）", en = "AI-generated image (not a real photograph)" },
	sources = {
		{ title = "EIB 2025-322: Ukraine opens its first railway line with European track width (5 Sep 2025, 22 km Chop-Uzhhorod, 1,435 vs 1,520 mm, Pertsovskyi and Koopman quotes)", url = "https://www.eib.org/press/all/2025-322-ukraine-opens-its-first-railway-line-with-european-track-width-standard-boosting-the-country-s-integration-with-the-european-union" },
		{ title = "Ukrinform: First trains depart from Uzhhorod to EU (12 Sep 2025, Bratislava, Budapest, Vienna, 280 passengers)", url = "https://www.ukrinform.net/rubric-society/4035685-first-trains-depart-from-uzhhorod-to-eu-via-new-standardgauge-line.html" },
		{ title = "CFTS: construction of the standard-gauge line from the border to Lviv (6 Nov 2025, about 80 km to Sknyliv, EUR 73.5 million, end of 2027)", url = "https://en.cfts.org.ua/news/start_of_construction_of_european_standard_gauge_railway_from_border_to_lviv_announced" },
		{ title = "Interfax: Ukrzaliznytsia evacuated over two million people in 15 days (11 Mar 2022, about 226,000 abroad)", url = "https://interfax.com/newsroom/top-stories/76382/" },
		{ title = "NPR: Biden visits Kyiv (20 Feb 2023)", url = "https://www.npr.org/2023/02/20/1158254815/ukraine-russia-biden-surprise-trip" },
		{ title = "Gulf News (AFP): Darkened plane, silent overnight train (Przemyśl, about ten hours by train)", url = "https://gulfnews.com/amp/story/world%2Famericas%2Fdarkened-plane-silent-overnight-train-how-bidens-surprise-trip-to-kyiv-was-kept-secret-1.1676951027209" },
		{ title = "European Council: Ukraine granted EU candidate status (23 June 2022)", url = "https://www.consilium.europa.eu/en/policies/enlargement/ukraine/" },
		{ title = "Fakty: Kamyshin on Biden's train to Kyiv and the apology for the delays (21 Feb 2023, \"it was difficult, but we did it\")", url = "https://fakty.com.ua/en/ukraine/20230221-tak-zyavyvsya-rail-force-one-kamyshin-rozpoviv-yak-bajden-yihav-do-kyyeva-ta-vybachyvsya-za-zatrymku-potyagiv" },
		{ title = "Progressive Railroading: Ukrainian Railways CEO describes Biden's rail mission to Kyiv (his own post: \"it was complicated. But we did it.\")", url = "https://progressiverailroading.com/passenger_rail/news/Ukrainian-Railways-CEO-describes-Bidens-rail-mission-to-Kyiv--68638" },
		{ title = "Euromaidan Press: Ukraine's railways struck 1,200 times in 2025 (more than the previous two years together; 40 railway workers killed on duty since 2022)", url = "https://euromaidanpress.com/2026/04/24/ukraines-railways-struck-1200-times-in-2025/" },
		{ title = "PAP: European Commission pre-feasibility study on standard gauge in Ukraine (2023: Kyiv, Lviv, Chernivtsi, Kharkiv, Dnipro)", url = "https://europapnews.pap.pl/en/node/28320" },
	},
}


-- North America: the same vanilla vehicle lists (the game has no regional
-- vehicles), made by the same generator with this region's own story notes;
-- title, background and button tell the region's own history.
M.decades.north_america = {}
local N = M.decades.north_america


N[1900] = {
	title = { ja = "5セントの地下鉄", en = "The nickel subway" },
	impacts = {
		vehicles = {
			ja = {
				"1900年: 販売終了 — ロシア鉄道 Class V Type 1",
				"1901年: Ce 2/2 SchSt（トラム、電気、40 km/h、旅客 21）",
				"1902年: Dux（バス、内燃、30 km/h、旅客 5）",
				"1903年: 販売終了 — D 1/3",
				"1905年: ロベサント（バス、蒸気、25 km/h、旅客 6） — バニラで最初の蒸気のバス",
				"1905年: 蒸気トラック（トラック、蒸気、25 km/h、貨物 10） — バニラで最初の蒸気のトラック",
				"1905年: 販売終了 — アメリカ製四輪馬車、路面馬車、四輪馬車、トロイカ",
				"1906年: 4-4-2 アトランティック（機関車、蒸気、100 km/h）",
				"1906年: ロシア鉄道 Class SCH（機関車、蒸気、75 km/h）",
				"1907年: 樽付き馬車（トラック、馬、20 km/h、貨物 10）",
				"1907年: 販売終了 — ヨーロッパの四輪馬車、ロシア鉄道 Class T Type 1、Stagecoach",
				"1908年: 販売終了 — 4-4-0 The General",
				"1909年: Gaggenau C40（バス、内燃、40 km/h、旅客 8）",
			},
			en = {
				"1900: off sale — Russian Class V Type 1",
				"1901: Ce 2/2 SchSt (tram, electric, 40 km/h, 21 passengers)",
				"1902: Dux (bus, combustion, 30 km/h, 5 passengers)",
				"1903: off sale — D 1/3",
				"1905: L'Obéissante (bus, steam, 25 km/h, 6 passengers) — vanilla's first steam bus",
				"1905: Steam Truck (truck, steam, 25 km/h, 10 cargo) — vanilla's first steam truck",
				"1905: off sale — American Horse-Drawn Carriage, Horse-Drawn Streetcar, Horse-drawn Carriage, Troika",
				"1906: 4-4-2 Atlantic (locomotive, steam, 100 km/h)",
				"1906: Russian Class SCH (locomotive, steam, 75 km/h)",
				"1907: Horse Carriage with Barrels (truck, horse, 20 km/h, 10 cargo)",
				"1907: off sale — European Horse-Drawn Carriage, Russian Class T Type 1, Stagecoach",
				"1908: off sale — 4-4-0 The General",
				"1909: Gaggenau C40 (bus, combustion, 40 km/h, 8 passengers)",
			},
		},
		systems = {
			ja = {},
			en = {},
		},
	},
	background = {
		ja = "1904年10月27日の午後2時35分、ニューヨーク市長ジョージ・B・マクレラン・ジュニアが自ら運転台に立ち、市で最初の地下鉄の列車を発車させました。市長はそのまま103丁目まで運転を続けました。路線は南の市庁舎前（シティホール）から、マンハッタンを北へブロードウェイの145丁目までの9.1マイル（約15km）で、28の駅がありました。それまでの通りや高架鉄道は混み合い、増え続ける乗客を運びきれなくなっていました。しかし、市に出せたのは1路線分のお金だけでした。工事は請負業者ジョン・B・マクドナルドが3,500万ドルの契約で引き受け、資金は資本家オーガスト・ベルモント・ジュニアが出しました。ベルモントは1902年に運営会社インターボロー高速交通会社（IRT）を設立していました。運賃は5セント硬貨1枚で、初日に運賃を払って乗った乗客数は10万人を超えました。開業して初めての日曜日には、町の外からも見物の人々が押し寄せ、『ニューヨーク・タイムズ』は「町の外の人々はピクニック気分で、弁当まで持ってきた」と伝えました。開業から1週間もたたないうちに、地下鉄は乗客であふれるようになりました。その後の路線を広げる契約（1913年の二重契約）は、運賃を49年にわたって5セントとすることを定めました。ところが物価が上がっても運賃を上げられない地下鉄の会社は、しだいに苦しくなりました。一方で、5セントを守ることは、市民の人気を集めたい政治家の看板になり、ジョン・F・ハイラン市長は「私の方針は、民主主義を守り、5セントの運賃を守ることだ」と語りました。IRT は7セントへの値上げを求めて裁判で争いましたが、1929年に連邦最高裁判所で退けられ、市の側も5セントを譲りませんでした。値上げのできないまま赤字はふくらみ、IRT は1932年、ついに管財人の手に移りました。そして1940年、市は IRT と、もう一つの地下鉄の会社ブルックリン・マンハッタン交通（BMT）の路線を買い取りました。5セントの運賃がようやく10セントに上がったのは、開業から44年後の1948年7月1日のことでした。",
		en = "At 2:35 in the afternoon on 27 October 1904, the Mayor of New York, George B. McClellan Jr., took the controls himself and drove the city's first subway train, carrying on all the way to 103rd Street. The line ran 9.1 miles (about 15 km) from City Hall in the south up Manhattan to 145th Street at Broadway, with 28 stations. The streets and the elevated railways were crowded and could no longer carry the growing city, but the city only had money for one line. The contractor John B. McDonald built it under a 35-million-dollar contract, and the financier August Belmont Jr. put up the money; in 1902 Belmont had founded the operating company, the Interborough Rapid Transit Company (IRT). The fare was a single nickel, and more than 100,000 paying passengers rode on the first day. On the first Sunday sightseers poured in from out of town too, and the New York Times reported: \"Out-of-town folks made picnic of it, brought their lunches.\" Within a week of opening, its trains were overflowing. The later contracts that extended the network (the Dual Contracts of 1913) fixed the fare at five cents for a term of forty-nine years. But with prices rising and fares frozen, the subway companies sank into trouble, while keeping the nickel became a banner for politicians courting the voters; Mayor John F. Hylan declared, \"My policy has been the preservation of democracy and the retention of the nickel fare.\" The IRT went to court for a seven-cent fare, but lost in the US Supreme Court in 1929, and the city would not give up the nickel. Unable to raise fares, the IRT ran ever deeper into the red until it went into receivership in 1932, and in 1940 the city bought out both the IRT and the other subway company, the Brooklyn–Manhattan Transit (BMT). Only on 1 July 1948, forty-four years after opening, did the nickel fare finally rise to a dime.",
	},
	button = { ja = "ニューヨークを、いつまでも驚かせておくのは難しい", en = "It is hard to surprise New York permanently." },
	buttonTooltip = { ja = "『ニューヨーク・タイムズ』1904年10月28日、開業を伝えた記事「我らの地下鉄、開業 15万人が試す」より。乗客はたちまち地下鉄を当たり前のものとして使いこなした", en = "From the New York Times, 28 October 1904, \"Our Subway Open: 150,000 Try It\": the riders took to the subway as a matter of course almost at once." },
	image = "hummer_age_of_mobility::/features/era_and_region/art/north_america_1900.tga",
	imageCredit = { ja = "1900〜1904年ごろ、開業を前に仕上げ工事中のシティホール駅。写真：Detroit Publishing Company（米国議会図書館）、パブリックドメイン", en = "City Hall station being finished before opening, between 1900 and 1904. Photo: Detroit Publishing Company (Library of Congress), public domain" },
	sources = {
		{ title = "History.com: New York City subway opens (McClellan at the controls, 2:35 pm, 9.1 miles, 28 stations)", url = "https://www.history.com/this-day-in-history/october-27/new-york-city-subway-opens" },
		{ title = "nycsubway.org: Day One on the IRT (press coverage of the opening)", url = "https://www.nycsubway.org/wiki/Day_One_on_the_IRT:_Press_Coverage_of_the_Opening_of_the_Subway" },
		{ title = "Early history of the IRT subway (Wikipedia: Contract 1, McDonald, Belmont, crowding)", url = "https://en.wikipedia.org/wiki/Early_history_of_the_IRT_subway" },
		{ title = "Interborough Rapid Transit Company (Wikipedia: Belmont 1902, Dual Contracts and the 5-cent fare)", url = "https://en.wikipedia.org/wiki/Interborough_Rapid_Transit_Company" },
	},
}

N[1910] = {
	title = { ja = "流れてくるT型", en = "The Model T on the moving line" },
	impacts = {
		vehicles = {
			ja = {
				"1910年: AEG動力車（トラム、電気、25 km/h、旅客 11）",
				"1910年: PS トリリウム（船、20 km/h、旅客 50）",
				"1910年: ロシア鉄道 Class S（機関車、蒸気、115 km/h）",
				"1910年: シドニー市電 24形（トラム、電気、35 km/h、貨物 10）",
				"1910年: 販売終了 — Borsig、小型馬車、Wilhelm I",
				"1912年: Benz 3-Ton（トラック、内燃、30 km/h、貨物 12）",
				"1913年: 郵便バス ET 13（バス、内燃、30 km/h、旅客 8）",
				"1913年: シャフハウゼン（船、32 km/h、旅客 66）",
				"1913年: 販売終了 — ロシア鉄道 Class GV",
				"1914年: バーデン クラス VI c（機関車、蒸気、90 km/h）",
				"1915年: ロシア鉄道 Class YE（機関車、蒸気、70 km/h）",
				"1915年: スターンウィーラー（船、20 km/h、旅客 30、貨物 56）",
				"1915年: 販売終了 — ドロシュキー、鉄道馬車",
				"1916年: Mack AC（トラック、内燃、30 km/h、貨物 12）",
				"1918年: 中国国鉄 JF1形（機関車、蒸気、80 km/h）",
				"1919年: ダイムラー デッキ席車（バス、内燃、35 km/h、旅客 12）",
			},
			en = {
				"1910: AEG Motor Car (tram, electric, 25 km/h, 11 passengers)",
				"1910: PS Trillium (ship, 20 km/h, 50 passengers)",
				"1910: Russian Class S (locomotive, steam, 115 km/h)",
				"1910: Sydney 24s Motor Car (tram, electric, 35 km/h, 10 cargo)",
				"1910: off sale — Borsig, Small Horse Carriage, Wilhelm I",
				"1912: Benz 3-Ton (truck, combustion, 30 km/h, 12 cargo)",
				"1913: Postbus ET 13 (bus, combustion, 30 km/h, 8 passengers)",
				"1913: Schaffhausen (ship, 32 km/h, 66 passengers)",
				"1913: off sale — Russian Class GV",
				"1914: Baden Class VI c (locomotive, steam, 90 km/h)",
				"1915: Russian Class YE (locomotive, steam, 70 km/h)",
				"1915: Sternwheeler (ship, 20 km/h, 30 passengers, 56 cargo)",
				"1915: off sale — Droshky, Horse Tram",
				"1916: Mack AC (truck, combustion, 30 km/h, 12 cargo)",
				"1918: Chinese Class JF1 (locomotive, steam, 80 km/h)",
				"1919: Daimler Deck Seat Car (bus, combustion, 35 km/h, 12 passengers)",
			},
		},
		systems = {
			ja = {},
			en = {},
		},
	},
	background = {
		ja = "1913年10月7日、自動車会社フォード・モーターを率いるヘンリー・フォードは、デトロイトの北のハイランドパーク工場で、組み立て中の車が作業員の前を動いていく移動式の組立ラインを稼働させました。T型フォード1台の組み立てにかかる時間は、それまでの12時間半から、1914年には93分に短縮されました。値段は1909年の825ドル（2人乗りのランナバウト）から下がり続け、1925年には260ドルになりました。ところが同じ作業を繰り返すだけの仕事に耐えられず、辞める人が後を絶ちませんでした。1913年には、1万4,000人の働き手を保つために、1年に5万2,000人を雇わなければなりませんでした。そこで1914年1月5日、フォードは9時間で2.34ドルだった日給を、8時間で5ドルへ倍にすると発表しました。酒を断つ、家を清潔に保つ、決まって貯金するなど、会社が定めた暮らしの条件を満たす人に、差額を利益の分け前として払う仕組みでした。その年のT型（ランナバウト）は440ドルで、日給5ドルの88日分でした。この発表を聞いて、中西部じゅうから何千人もの人がデトロイトの工場に押し寄せました。5万2,000人を雇った1913年と比べ、1915年にフォードが雇ったのは、主に新しい持ち場を埋めるための6,508人だけでした。1918年には、米国を走る車の半分がT型でした。米国の自動車の登録台数は、1910年の約46万台から1918年には約555万台へ、12倍に増えました。車が国じゅうに広がったころ、米国で造られたトラックは海を越え、第一次世界大戦の欧州の戦場でも欠かせないものになっていました。マックの名で売られたAC型はイギリス軍に約2,000台、米軍に約4,500台が送られ、その丈夫さと短い鼻先から、英国の兵士に“ブルドッグ”とあだ名されました。造っていたインターナショナル・モーター・トラック社は1922年、社名をマック・トラックスに改め、ブルドッグをトレードマークにしました。",
		en = "On 7 October 1913 Henry Ford, head of the Ford Motor Company, started a moving assembly line at his Highland Park plant north of Detroit: the cars now travelled past the workers as they were built. Assembling one Model T, which had taken twelve and a half hours, took 93 minutes by 1914. The price kept falling, from 825 dollars in 1909 (the two-seat Runabout) to 260 dollars in 1925. But many workers could not bear doing the same task over and over, and quit: in 1913, to keep a workforce of 14,000, Ford had to hire 52,000 people in a year. So on 5 January 1914 Ford announced that he would double pay from 2.34 dollars for nine hours to five dollars for eight (the difference was paid as a share of the profits to those who met the company's conditions for their home life, such as giving up drink, keeping a clean home and saving regularly). That year a Model T Runabout cost 440 dollars, 88 days' pay at five dollars a day. On hearing the news, thousands of people from all over the Midwest flocked to the Detroit plant. Against the 52,000 of 1913, in 1915 Ford hired only 6,508 workers, mainly to fill new positions. By 1918 half the cars in the United States were Model Ts. Registered automobiles in the country grew twelvefold, from about 460,000 in 1910 to about 5.55 million in 1918. As cars spread across the country, American-built trucks crossed the ocean and became indispensable on the battlefields of the First World War in Europe. About 2,000 ACs, sold under the Mack name, went to the British army and about 4,500 to the American; for their toughness and stubby noses British soldiers nicknamed them \"Bulldogs\", and in 1922 their maker, the International Motor Truck Company, renamed itself Mack Trucks and made the bulldog its trademark.",
	},
	button = { ja = "仕事のほうを、人へ運べ！", en = "Take the work to the men!" },
	buttonTooltip = { ja = "ヘンリー・フォードが自伝『わが一生と事業』（1922年）で、組立の改良の第一歩をこう語った", en = "Henry Ford on the first step forward in assembly, in My Life and Work (1922)" },
	image = "hummer_age_of_mobility::/features/era_and_region/art/north_america_1910.tga",
	imageCredit = { ja = "1913年ごろ、ハイランドパーク工場の T 型の組立ライン。写真：Ford Motor Company（米国議会図書館）、パブリックドメイン", en = "The Model T chassis line at Highland Park, around 1913. Photo: Ford Motor Company (Library of Congress), public domain" },
	sources = {
		{ title = "Ford Model T (Wikipedia: 7 Oct 1913, 12.5 h to 93 min, prices incl. 440 dollars for the 1914 Runabout, half of US cars in 1918)", url = "https://en.wikipedia.org/wiki/Ford_Model_T" },
		{ title = "The Henry Ford: Ford's five-dollar day (5 Jan 1914, 2.34 dollars for 9 hours, turnover 370 percent, thousands from all over the Midwest)", url = "https://www.thehenryford.org/collections/explore/articles/fords-five-dollar-day" },
		{ title = "WSWS: 100 years since Ford's five dollar day (1913 turnover 370 percent, 52,000 hired to keep 14,000, only 6,508 hired in 1915 mainly for new positions)", url = "https://www.wsws.org/en/articles/2014/03/05/ford-m05.html" },
		{ title = "FHWA Highway Statistics Summary to 1995, table MV-200 (registrations)", url = "https://www.fhwa.dot.gov/ohim/Summary95/mv200.pdf" },
		{ title = "Mack AC (Wikipedia: Bulldog, 2,000 to Britain, 4,500 to the US)", url = "https://en.wikipedia.org/wiki/Mack_AC" },
		{ title = "Henry Ford, My Life and Work, 1922 (Project Gutenberg: \"The first step forward in assembly came when we began taking the work to the men instead of the men to the work\")", url = "https://www.gutenberg.org/cache/epub/7213/pg7213.txt" },
	},
}

N[1920] = {
	title = { ja = "マザー・ロード", en = "The Mother Road" },
	impacts = {
		vehicles = {
			ja = {
				"1920年: ユンカース F.13 ヘルタ（飛行機、135 km/h、旅客 4） — バニラで最初の飛行機",
				"1920年: ニュルンベルクF形電動車（トラム、電気、35 km/h、旅客 12）",
				"1920年: レーティッシュ鉄道 Ge 2/2形（トラム、電気、40 km/h）",
				"1920年: 販売終了 — 馬車、プロイセン クラス T 3",
				"1921年: Ce 6/8 II クロコダイル（機関車、電気、90 km/h） — バニラで最初の電気の鉄道車両",
				"1921年: Schneider PB2（バス、内燃、35 km/h、旅客 9）",
				"1921年: 販売終了 — ロシア鉄道 Class B",
				"1922年: ヴィッカーズ J6860 ヴィクトリア（飛行機、150 km/h、貨物 8）",
				"1922年: 販売終了 — Ivan",
				"1924年: ACF M-300（気動車、ディーゼル、100 km/h） — バニラで最初のディーゼルの鉄道車両",
				"1924年: AMO F-15（トラック、内燃、40 km/h、貨物 12）",
				"1925年: フォッカー F VII A（飛行機、175 km/h、旅客 8）",
				"1925年: ソビエト路面電車 Xシリーズ（トラム、電気、40 km/h、貨物 13）",
				"1925年: テラノヴァ（船、30 km/h、貨物 200）",
				"1925年: イエロー コーチ モデル W（バス、内燃、40 km/h、旅客 10）",
				"1925年: 販売終了 — Stagecoach",
				"1926年: 販売終了 — 米国の路面馬車",
				"1927年: Ae 4/7（機関車、電気、100 km/h）",
				"1927年: Russian Class SU（機関車、蒸気、115 km/h）",
				"1927年: 販売終了 — BR 53 preuss. G 3、ロシア鉄道 Class PV",
				"1928年: フォード モデル 77（トラック、内燃、40 km/h、貨物 10）",
				"1928年: ゴータ車両製造 T1動力車（トラム、電気、60 km/h、旅客 14）",
			},
			en = {
				"1920: Junkers F 13 Herta (aircraft, 135 km/h, 4 passengers) — vanilla's first aircraft",
				"1920: Nuremberg F Motor Car (tram, electric, 35 km/h, 12 passengers)",
				"1920: Swiss Ge 2/2 (tram, electric, 40 km/h)",
				"1920: off sale — Horse Carriage, Prussian Class T 3",
				"1921: Ce 6/8 II Crocodile (locomotive, electric, 90 km/h) — vanilla's first electric rail vehicle",
				"1921: Schneider PB2 (bus, combustion, 35 km/h, 9 passengers)",
				"1921: off sale — Russian Class B",
				"1922: Vickers J6860 Victoria (aircraft, 150 km/h, 8 cargo)",
				"1922: off sale — Ivan ",
				"1924: ACF M-300 (diesel train set, diesel, 100 km/h) — vanilla's first diesel rail vehicle",
				"1924: AMO F-15 (truck, combustion, 40 km/h, 12 cargo)",
				"1925: Fokker F VII A (aircraft, 175 km/h, 8 passengers)",
				"1925: Russian X-Series (tram, electric, 40 km/h, 13 cargo)",
				"1925: Terra Nova (ship, 30 km/h, 200 cargo)",
				"1925: Yellow Coach Model W (bus, combustion, 40 km/h, 10 passengers)",
				"1925: off sale — Stagecoach",
				"1926: off sale — Horse-Drawn Streetcar USA",
				"1927: Ae 4/7 (locomotive, electric, 100 km/h)",
				"1927: Russian Class SU (locomotive, steam, 115 km/h)",
				"1927: off sale — BR 53 preuss. G 3, Russian Class PV",
				"1928: Ford Model 77 (truck, combustion, 40 km/h, 10 cargo)",
				"1928: Gotha T1 Motor Car (tram, electric, 60 km/h, 14 passengers)",
			},
		},
		systems = {
			ja = {},
			en = {},
		},
	},
	background = {
		ja = "1920年代の米国では、車があっという間に暮らしの中に入っていきました。トラックも含めた自動車の登録台数は、1920年の約924万台から1929年には約2,670万台と、2.9倍に増えました。車で遠くまで出かける人が増えると、道の分かりにくさが問題になりました。それまでの長い道は、民間の団体がそれぞれ名前を付け、電柱などにペンキで印を描いたもので、1本の道にいくつもの名前が重なっていました。そこで道を国全体で同じ番号で示すため、1926年11月11日、合衆国の番号付き国道網が定められました。その一本が、シカゴから太平洋岸のロサンゼルスまで2,448マイル（約3,940km）を結ぶ国道66号線でした。のちの1936年には、海辺の町サンタモニカまで延びました。この道を推し進めたのは、オクラホマ州の道路行政に携わっていたサイラス・エイヴリーで、彼はシカゴとロサンゼルスを結ぶ道を「最も短く、最も良く、最も景色のよい道」と売り込みました。ところが、番号をめぐってはもめごとが起きました。0で終わる番号は、大陸を横断する道や主な東西の道に充てられていました。エイヴリーは初め60番を望みましたが、ケンタッキー州の知事は、60番は自分の州を通る東西の道に付けるべきで、0で終わる大きな国道がケンタッキーを通らないのは不公平だと反対しました。そこでオクラホマの技師ジョン・M・ペイジがまだ使われていない66番を見つけ、エイヴリーはそれを受け入れました。標識が設置されたのは翌1927年でした。1930年代、砂嵐（ダストボウル）で畑を失った南部の大平原の人々は、この道を通ってカリフォルニアへ移っていきました。1938年、66号線は米国の国道で最初に全線が舗装された道になり、翌1939年、作家ジョン・スタインベックは小説『怒りの葡萄』で、この道を「マザー・ロード（母なる道）、逃れていく人々の道」と呼びました。戦後の1946年、作曲家ボビー・トゥループは、ペンシルベニアからカリフォルニアへ車で旅する途中で、この道の歌『ルート66』を作りました。歌は、ナット・キング・コール・トリオが録音してヒットしました。",
		en = "In the 1920s the car moved into American life at astonishing speed. Registered motor vehicles, trucks included, grew 2.9 times, from about 9.24 million in 1920 to about 26.7 million in 1929. As more people drove long distances, it became a problem that the roads were hard to follow. Until then the long roads had been named trails, each marked by a private association that painted its own signs on telephone poles and the like, and one road often carried several names. So to give the roads one numbering for the whole country, the United States Numbered Highway System was approved on 11 November 1926. One of its roads was US Route 66, running 2,448 miles (about 3,940 km) from Chicago to Los Angeles on the Pacific coast; in 1936 it was extended to the seaside town of Santa Monica. Its champion was Cyrus Avery, an Oklahoma highway official, who promoted a road between Chicago and Los Angeles as the \"shortest, best and most scenic route\". But the number caused a dispute. Numbers ending in 0 went to the transcontinental and principal east-west routes. Avery wanted the number 60 at first, but the Governor of Kentucky objected that 60 belonged on an east-west road through his own state, and that it was unfair for no major zero-ending highway to pass through it. Then the Oklahoma engineer John M. Page noticed that 66 was still unused, and Avery took it. The signs went up the following year. In the 1930s people of the southern Great Plains, who had lost their farms to the dust storms of the Dust Bowl, travelled it west to California. In 1938 Route 66 became the first US highway to be paved from end to end, and the next year, in his novel The Grapes of Wrath, the writer John Steinbeck called it \"the mother road, the road of flight\". In 1946, after the Second World War, the songwriter Bobby Troup wrote a song about the road, \"Route 66\", on a drive from Pennsylvania to California, and the Nat King Cole Trio's recording of it became a hit.",
	},
	button = { ja = "66号線で、楽しくいこう！", en = "Get your kicks on Route 66!" },
	buttonTooltip = { ja = "ボビー・トゥループの歌『ルート66』（1946年、ナット・キング・コール・トリオ）の一節", en = "From Bobby Troup's song (Get Your Kicks on) Route 66 (1946), first recorded by the Nat King Cole Trio" },
	image = "hummer_age_of_mobility::/features/era_and_region/art/north_america_1920.tga",
	imageCredit = { ja = "AI 生成のイメージ（実際の写真ではありません）", en = "AI-generated image (not a real photograph)" },
	sources = {
		{ title = "U.S. Route 66 (Wikipedia: 11 Nov 1926, 2,448 miles for the 1926 alignment to downtown Los Angeles, extended to Santa Monica in 1936, Avery, 60 vs 66, paved 1938, Steinbeck)", url = "https://en.wikipedia.org/wiki/U.S._Route_66" },
		{ title = "FHWA Highway Statistics Summary to 1995, table MV-200 (registrations 1920 and 1929)", url = "https://www.fhwa.dot.gov/ohim/Summary95/mv200.pdf" },
		{ title = "FHWA: From names to numbers, the origins of the U.S. numbered highway system (trail associations, overlapping trails, multiples of 10, Governor Fields)", url = "https://www.fhwa.dot.gov/infrastructure/numbers.cfm" },
		{ title = "U.S. Route 60 in Kentucky (Wikipedia: Governor Fields, no zero-ending route through Kentucky)", url = "https://en.wikipedia.org/wiki/U.S._Route_60_in_Kentucky" },
		{ title = "John Steinbeck, The Grapes of Wrath, chapter 12 (\"66 is the mother road, the road of flight\")", url = "https://faculty.georgetown.edu/bassr/511/projects/fran/final/NEW.HTM" },
		{ title = "(Get Your Kicks on) Route 66 (Wikipedia: Bobby Troup, 1946, the King Cole Trio, title suggested by Cynthia Troup)", url = "https://en.wikipedia.org/wiki/(Get_Your_Kicks_on)_Route_66" },
	},
}

N[1930] = {
	title = { ja = "大恐慌の電気機関車", en = "The locomotive of the Depression" },
	impacts = {
		vehicles = {
			ja = {
				"1930年: アルコ HH 600（機関車、ディーゼル、70 km/h）",
				"1930年: DL 3000 Witt（トラム、電気、30 km/h、旅客 19）",
				"1930年: フォード モデル AA（トラック、内燃、40 km/h、貨物 10）",
				"1930年: 快速艇（船、50 km/h、旅客 16）",
				"1930年: 販売終了 — 2-6-0 モーガル、ドゥナラ・キャッスル、樽付き馬車、蒸気トラム",
				"1931年: ロシア鉄道 Class FD（機関車、蒸気、85 km/h）",
				"1932年: 三菱ふそう B46（バス、内燃、50 km/h、旅客 8）",
				"1932年: 販売終了 — Dux",
				"1933年: ユンカース Ju 52 アイアン・アニー（飛行機、200 km/h、旅客 12、貨物 12）",
				"1934年: ペンシルベニア鉄道 GG1形（機関車、電気、160 km/h） — 時代背景の、大恐慌のさなかに生まれた電気機関車",
				"1934年: 販売終了 — ロシア鉄道 Class F Fairlie",
				"1935年: イギリス国鉄 A4形（機関車、蒸気、145 km/h）",
				"1935年: CLe 2/4形 ローター・プファイル（電車、電気、125 km/h）",
				"1935年: ダグラス DC-3（飛行機、300 km/h、旅客 14）",
				"1935年: ミラノ市電 4000形（トラム、電気、40 km/h、旅客 25）",
				"1935年: ヴォトランス・トウボート・カーゴ（船、33 km/h、ばら積み 260）",
				"1935年: ヴォトランス・トウボート・タンカー（船、33 km/h、貨物 260）",
				"1935年: 販売終了 — ロベサント、Zoroaster",
				"1938年: GAZ MM（トラック、内燃、50 km/h、貨物 15）",
				"1938年: Gaz MM平台トラック（トラック、内燃、60 km/h、貨物 15）",
				"1939年: ザウアー・トゥッシャー（バス、内燃、50 km/h、旅客 10）",
				"1939年: 販売終了 — NW First Truck",
			},
			en = {
				"1930: ALCO HH 600 (locomotive, diesel, 70 km/h)",
				"1930: DL 3000 Witt (tram, electric, 30 km/h, 19 passengers)",
				"1930: Ford Model AA (truck, combustion, 40 km/h, 10 cargo)",
				"1930: Motor Launch (ship, 50 km/h, 16 passengers)",
				"1930: off sale — 2-6-0 Mogul, Dunara Castle, Horse Carriage with Barrels, Steam Tram",
				"1931: Russian Class FD (locomotive, steam, 85 km/h)",
				"1932: Mitsubishi Fuso B46 (bus, combustion, 50 km/h, 8 passengers)",
				"1932: off sale — Dux",
				"1933: Junkers JU-52 Iron Annie (aircraft, 200 km/h, 12 passengers, 12 cargo)",
				"1934: Pennsylvanian Class GG1 (locomotive, electric, 160 km/h) — the electric locomotive of the background, born in the Depression",
				"1934: off sale — Russian Class F Fairlie",
				"1935: British Class A4 (locomotive, steam, 145 km/h)",
				"1935: CLe 2/4 Roter Pfeil (electric train set, electric, 125 km/h)",
				"1935: Douglas DC-3 (aircraft, 300 km/h, 14 passengers)",
				"1935: Milano Series 4000 (tram, electric, 40 km/h, 25 passengers)",
				"1935: Votrans Towboat Cargo (ship, 33 km/h, 260 bulk)",
				"1935: Votrans Towboat Tanker (ship, 33 km/h, 260 cargo)",
				"1935: off sale — L'Obéissante, Zoroaster",
				"1938: GAZ MM (truck, combustion, 50 km/h, 15 cargo)",
				"1938: Gaz MM Flatbed Truck (truck, combustion, 60 km/h, 15 cargo)",
				"1939: Saurer Tüscher (bus, combustion, 50 km/h, 10 passengers)",
				"1939: off sale — NW First Truck",
			},
		},
		systems = {
			ja = {},
			en = {},
		},
	},
	background = {
		ja = "1929年10月の株価の大暴落から、米国は大恐慌に沈みました。そのさなかにも、東部の大手鉄道会社ペンシルベニア鉄道は、ニューヨーク〜ワシントンの幹線を電化する大工事を続けました。それを支えたのは、フランクリン・ローズヴェルト大統領のニューディール政策で生まれた公共事業局（PWA）の融資で、1939年の公共事業局の報告によれば、ペンシルベニア鉄道への融資は総額7,016万5,000ドル（2024年の価値で約16億ドル）にのぼりました。不況の中で仕事を生むための公共事業でした。1934年8月、この電化区間を走る新しい電気機関車GG1の試作機が納入されました。最初の形を描いたのは工業デザイナーのドナルド・ドーナーで、同じく工業デザイナーのレイモンド・ローウィが金色の5本の細い線を加えました。ローウィは、リベットで組んだ車体をなめらかな溶接の車体にするよう勧めたのも自分だと語りました。量産機は溶接の車体になりましたが、試作の4800号だけはリベットの車体のまま残り、のちに“オールド・リベッツ”と呼ばれました。4800号は公共事業局の融資で造られ、続く少なくとも56両も同じ融資で造られました。1935年1月28日、4800号の引く特別列車が電化の完成を祝ってワシントンからフィラデルフィアまで往復し、帰りのフィラデルフィアからワシントンまでの約134マイル（約216km）を1時間50分、平均時速約73マイル（約118km）で走り、記録を作りました。2月10日には電気機関車による営業運転が始まりました。GG1は1943年までに139両が造られ、旅客列車を最高で時速100マイル（約160km）で引くことができました。GG1はその後も長く北東部を走り続け、ニュージャージー・トランジットで最後の車両が営業運転から引退したのは、試作機の納入から49年後の1983年10月29日でした。",
		en = "After the crash of October 1929 the United States sank into the Great Depression. Even so, the Pennsylvania Railroad, one of the great railways of the East, kept at the huge job of electrifying its main line between New York and Washington. It was carried by loans from the Public Works Administration (PWA), born of President Franklin Roosevelt's New Deal: by the PWA's 1939 report its loans to the Pennsylvania came to 70,165,000 dollars (about 1.6 billion in 2024 dollars). It was public works to make jobs in the slump. In August 1934 the prototype of a new electric locomotive for the line, the GG1, arrived. Its first shape was drawn by the industrial designer Donald Dohner; another industrial designer, Raymond Loewy, added five thin gold stripes, and said that it was he, too, who had recommended a smooth welded body in place of the riveted one. The production engines were given welded bodies, but the prototype, No. 4800, alone kept its riveted body and was later called \"Old Rivets\". After this one engine, built on a PWA loan, at least 56 more were financed the same way. On 28 January 1935 a special train hauled by 4800 marked the completion of the electrification with a round trip from Washington to Philadelphia, running the roughly 134 miles (about 216 km) back from Philadelphia to Washington in a record 1 hour 50 minutes, an average of about 73 mph (about 118 km/h). On 10 February electric trains entered revenue service. By 1943, 139 GG1s had been built, able to haul passenger trains at up to 100 mph (about 160 km/h). The GG1s went on running in the Northeast for many years; the last of them left New Jersey Transit service on 29 October 1983, 49 years after the prototype arrived.",
	},
	button = { ja = "架線の下を、全速で！", en = "Full speed under the wires!" },
	image = "hummer_age_of_mobility::/features/era_and_region/art/north_america_1930.tga",
	imageCredit = { ja = "1940年ごろ、ニュージャージーを走る GG1。写真：公共事業促進局（WPA）連邦作家計画（ニュージャージー州公文書館）、パブリックドメイン", en = "A GG1 in New Jersey, around 1940. Photo: WPA Federal Writers' Project (New Jersey State Archives), public domain" },
	sources = {
		{ title = "PRR GG1 (Wikipedia: 1934 prototype, Dohner and Loewy, 28 Jan 1935 special, 10 Feb service, 139 built, last NJ Transit run 29 Oct 1983 after 49 years)", url = "https://en.wikipedia.org/wiki/PRR_GG1" },
		{ title = "Northeast Corridor (Wikipedia: station table, Philadelphia 30th Street 90.5 mi and Washington Union Station 224.7 mi from New York, so about 134 mi between them)", url = "https://en.wikipedia.org/wiki/Northeast_Corridor" },
		{ title = "Living New Deal: Pennsylvania Railroad 4800 (\"Old Rivets\"), PWA loan and at least 56 more", url = "https://livingnewdeal.org/projects/pennsylvania-railroad-4800-locomotive-old-rivets-strasburg-pa/" },
		{ title = "PWA assistance to our nation's railroads (1939 PWA report: 70,165,000 dollars to the PRR)", url = "https://nddaily.blogspot.com/2022/03/pwa-assistance-to-our-nations-railroads.html" },
		{ title = "換算: MeasuringWorth (1939 $70,165,000 → 2024, CPI)", url = "https://www.measuringworth.com/calculators/uscompare/relativevalue.php?use%5B%5D=CPI&year_early=1939&amount=70165000&year_source=1939&year_result=2024" },
	},
}

N[1940] = {
	title = { ja = "ビッグボーイ", en = "Big Boy" },
	impacts = {
		vehicles = {
			ja = {
				"1940年: ドイツ鉄道 E 94形（機関車、電気、90 km/h）",
				"1940年: 販売終了 — PLM 220、ロシアOB形蒸気機関車、ワイマリー",
				"1941年: ALCO 4-8-8-4 ビッグボーイ（機関車、蒸気、130 km/h） — 時代背景のビッグボーイ",
				"1942年: カーチス C-46 コマンドー（飛行機、280 km/h、貨物 20）",
				"1942年: ザウラー Cタイプ（トラック、内燃、60 km/h、貨物 15）",
				"1942年: Saurer C Typeダンプカー（トラック、内燃、60 km/h、貨物 13）",
				"1942年: Saurer C Typeトラック（トラック、内燃、60 km/h、貨物 13）",
				"1942年: Twin Coach 44-S（バス、内燃、50 km/h、旅客 14）",
				"1942年: 販売終了 — Landauer",
				"1943年: MS シュタット・キール（船、30 km/h、旅客 20）",
				"1944年: ダグラス DC-4（飛行機、365 km/h、旅客 25）",
				"1945年: GE 25トン スイッチャー（トラム、ディーゼル、45 km/h） — バニラで最初のディーゼルのトラム",
				"1945年: ピッツバーグ鉄道 1643形（トラム、電気、45 km/h、旅客 21）",
				"1945年: スカニア・ヴァビス H15（バス、内燃、50 km/h、旅客 13）",
				"1945年: 販売終了 — 郵便バス ET 13、San Diego Electric Trolley、蒸気トラック",
				"1946年: スイス連邦鉄道 Re 4/4 I形（機関車、電気、125 km/h）",
				"1946年: 販売終了 — DMG Cannstatt、Ten Wheeler",
				"1947年: KTM 1（トラム、電気、40 km/h、旅客 25）",
				"1947年: ZIS-150（トラック、内燃、60 km/h、貨物 15）",
				"1947年: ZIS-150タンクトラック（トラック、内燃、60 km/h、貨物 15）",
				"1948年: ボレアリス（船、38 km/h、魚 60）",
				"1948年: 販売終了 — カナディアン・トローラー",
				"1949年: ブリストル タイプ 170 フレイター（飛行機、350 km/h、旅客 20、貨物 20）",
				"1949年: EMD F A-ユニット（気動車、ディーゼル、130 km/h）",
				"1949年: ZIS-155（バス、内燃、60 km/h、旅客 12）",
			},
			en = {
				"1940: German Class E 94 (locomotive, electric, 90 km/h)",
				"1940: off sale — PLM 220, Russian Class OB, Waimarie",
				"1941: ALCO 4-8-8-4 Big Boy (locomotive, steam, 130 km/h) — the Big Boy of the background",
				"1942: Curtiss C-46 Commando (aircraft, 280 km/h, 20 cargo)",
				"1942: Saurer C Type (truck, combustion, 60 km/h, 15 cargo)",
				"1942: Saurer C Type Tipper Truck (truck, combustion, 60 km/h, 13 cargo)",
				"1942: Saurer C Type Truck with Side (truck, combustion, 60 km/h, 13 cargo)",
				"1942: Twin Coach 44-S (bus, combustion, 50 km/h, 14 passengers)",
				"1942: off sale — Landauer",
				"1943: MS Stadt Kiel (ship, 30 km/h, 20 passengers)",
				"1944: Douglas DC-4 (aircraft, 365 km/h, 25 passengers)",
				"1945: GE 25-ton Switcher (tram, diesel, 45 km/h) — vanilla's first diesel tram",
				"1945: Pittsburgh PCC 1643 (tram, electric, 45 km/h, 21 passengers)",
				"1945: Scania-Vabis H15 (bus, combustion, 50 km/h, 13 passengers)",
				"1945: off sale — Postbus ET 13, San Diego Electric Trolley, Steam Truck",
				"1946: Swiss Re 4/4 I (locomotive, electric, 125 km/h)",
				"1946: off sale — DMG Cannstatt, Ten Wheeler",
				"1947: KTM 1 (tram, electric, 40 km/h, 25 passengers)",
				"1947: ZIS-150 (truck, combustion, 60 km/h, 15 cargo)",
				"1947: ZIS-150 Tank Truck (truck, combustion, 60 km/h, 15 cargo)",
				"1948: Borealis (ship, 38 km/h, 60 fish)",
				"1948: off sale — Canadian Trawler",
				"1949: Bristol Type 170 Freighter (aircraft, 350 km/h, 20 passengers, 20 cargo)",
				"1949: EMD F A-Unit (diesel train set, diesel, 130 km/h)",
				"1949: Zis-155 (bus, combustion, 60 km/h, 12 passengers)",
			},
		},
		systems = {
			ja = {},
			en = {},
		},
	},
	background = {
		ja = "1941年12月7日、日本軍がハワイの真珠湾を攻撃し、米国は第二次世界大戦に加わりました。日本軍が東南アジアのゴムの産地を押さえたため、米国は天然ゴムの9割以上を手に入れられなくなりました。燃料とタイヤのゴムを節約するため、国防輸送局は1942年5月、全国の最高速度を時速35マイル（約56km）とする“勝利の速度”を定め、1942年12月1日には車を走らせる量そのものを減らすガソリンの配給制が全国に広がりました。車に代わって戦争の輸送を背負ったのは鉄道で、米国鉄道協会によれば、軍需の貨物の9割以上を鉄道が運びました。米国が参戦したその1941年、ユニオン・パシフィック鉄道には、ニューヨーク州スケネクタディの機関車会社アルコ（ALCO）から、とてつもなく大きな蒸気機関車の納入が始まっていました。ユタ州オグデンから東へ、11.4‰の上りが続くワサッチ山脈を越えてワイオミング州グリーンリバーまで、重い貨物列車を引くための機関車でした。それまではこの山で機関車を2両連ねる重連にしたり、後ろから押す補機を付けたりしなければならず、列車の足は遅くなっていました。新しい機関車は、3,600ショートトン（約3,270トン）の列車を、補助なしでこの上りに引き上げるよう設計されていました。車輪の並びは“4-8-8-4”で、これは先頭から、進む向きを導く小さな車輪が4つ、蒸気で回る大きな動輪が8つずつ2組、後ろで火室の重さを支える車輪が4つという意味でした。2組の動輪にはそれぞれ蒸気で動くシリンダーが付き、長い車体がカーブを曲がれるよう、前の組は関節のように首を振りました。この並びを持つ機関車はほかにありませんでした。機関車だけで重さ約350トンあり、炭水車と合わせると約550トンで、ジャンボ機のボーイング747より重いものでした。製造中、アルコの名も残っていない作業員が、1号機4000号の機関車の前面にチョークで「ビッグボーイ」と書き、それがこの機関車の名前になりました。1941年に20両、1944年に5両が増備されて計25両となり、兵器や軍需品を積んだ列車を引いて山を越えました。",
		en = "On 7 December 1941 Japanese forces attacked Pearl Harbor in Hawaii, and the United States entered the Second World War. When Japan seized the rubber-growing lands of South-East Asia, the United States lost more than 90% of its natural rubber. To save fuel and tyre rubber, in May 1942 the Office of Defense Transportation set a national maximum of 35 mph (about 56 km/h), the \"Victory Speed\", and on 1 December 1942 petrol rationing, which cut how much people could drive at all, was extended to the whole country. The railways took over the burden of the war in place of the car; by the Association of American Railroads' count they carried over 90% of military freight. In that same year of 1941 the Union Pacific had begun to receive an enormous steam locomotive from the American Locomotive Company (ALCO) at Schenectady, New York, built to haul heavy freight trains from Ogden, Utah, east over the Wasatch range, up a grade of 11.4‰, to Green River, Wyoming. Until then trains on this mountain had needed two engines coupled together or a helper pushing at the back, which slowed them down. The new engine was designed to haul a train of 3,600 short tons (about 3,270 tonnes) up this grade without help. Its wheel arrangement, 4-8-8-4, counts the wheels from the front: four small wheels guiding it into curves, two groups of eight large driving wheels turned by steam, and four wheels carrying the firebox at the back. Each group of driving wheels had its own cylinders, and the front group swung on a hinge so that the long engine could take curves. No other locomotive had this arrangement, and the engine alone weighed about 350 tonnes; with its tender it came to about 550 tonnes, more than a Boeing 747 jumbo jet. While it was being built, an ALCO worker whose name has not come down to us chalked \"Big Boy\" on the front of the first, No. 4000, and the name stuck. Twenty came in 1941 and five more in 1944, twenty-five in all, and they hauled trains of weapons and war supplies over the mountains.",
	},
	button = { ja = "その旅は、本当に必要か？", en = "Is your trip necessary?" },
	buttonTooltip = { ja = "列車やバスを戦争の輸送に回すため、国防輸送局が1943年のポスターで国民に問いかけた言葉（「無用な旅は戦争の妨げ」と続く）", en = "Office of Defense Transportation poster, 1943 (\"Needless travel interferes with the War Effort\")" },
	image = "hummer_age_of_mobility::/features/era_and_region/art/north_america_1940.tga",
	imageCredit = { ja = "ユタ州エコー・キャニオンで貨物列車を引くビッグボーイ4019号（撮影年不明）。写真：ユニオン・パシフィック鉄道、パブリックドメイン", en = "Big Boy 4019 with a freight train in Echo Canyon, Utah (date unknown). Photo: Union Pacific Railroad, public domain" },
	sources = {
		{ title = "Union Pacific Big Boy (Wikipedia: ALCO, 1941 and 1944, 4-8-8-4, Wasatch 1.14%, double heading and helpers, 3,600 short tons unassisted, chalked name)", url = "https://en.wikipedia.org/wiki/Union_Pacific_Big_Boy" },
		{ title = "National WWII Museum: Making automobiles last during World War II (90 to 95 percent of natural rubber cut off, rationing rooted in saving rubber)", url = "https://www.nationalww2museum.org/war/articles/automobile-rationing-world-war-ii" },
		{ title = "AAR: Freight rail and the military (about 90% of military freight in the Second World War)", url = "https://www.aar.org/article/freight-rail-military/" },
		{ title = "National Maximum Speed Law (Wikipedia: the 35 mph Victory Speed of the ODT)", url = "https://en.wikipedia.org/wiki/National_Maximum_Speed_Law" },
		{ title = "National WWII Museum: rationing (gasoline rationing nationwide 1 Dec 1942)", url = "https://www.nationalww2museum.org/node/50125" },
		{ title = "FDR Library: Is Your Trip Necessary? (poster, 1943, Office of Defense Transportation and Office of War Information, OWI Poster No. 73: \"Needless travel interferes with the War Effort\")", url = "https://fdr.artifacts.archives.gov/objects/16334/is-your-trip-necessary" },
	},
}

N[1950] = {
	title = { ja = "州間高速道路", en = "The Interstates" },
	impacts = {
		vehicles = {
			ja = {
				"1950年: ベル 47（ヘリコプター、150 km/h、旅客 2、貨物 2） — バニラで最初のヘリコプター",
				"1950年: ユルディンゲン・レールバス（気動車、ディーゼル、90 km/h）",
				"1950年: ヴォッパー（船、30 km/h、貨物 120）",
				"1950年: 販売終了 — 4-4-2 アトランティック、AEG動力車、ユンカース F.13 ヘルタ、シドファート、シドニー市電 24形",
				"1952年: ロッキード L-1049 スーパー・コニー（飛行機、486 km/h、旅客 30）",
				"1952年: ピアセッキ H-21 ワークホース（ヘリコプター、210 km/h、旅客 20、貨物 12）",
				"1952年: 販売終了 — Mack",
				"1954年: Mercedes-Benz O 6600（バス、内燃、70 km/h、旅客 14）",
				"1954年: NoHAB AA16（機関車、ディーゼル、120 km/h）",
				"1954年: ロシア鉄道 Class P36（機関車、蒸気、125 km/h）",
				"1954年: Toronto PCC A-7（トラム、電気、50 km/h、旅客 18）",
				"1955年: DUEWAG動力車（トラム、電気、50 km/h、旅客 16）",
				"1955年: 販売終了 — Ce 2/2 SchSt、Gaggenau C40、PS トリリウム",
				"1956年: シトロエン U55 シティラマ（バス、内燃、50 km/h、旅客 15）",
				"1956年: GMC 660 DFM（トラック、内燃、70 km/h、貨物 22）",
				"1956年: メリディアン・フェリー（船、30 km/h、旅客 60）",
				"1956年: ロシア鉄道 Class TE3（機関車、ディーゼル、100 km/h）",
				"1956年: 販売終了 — ロシア鉄道 Class SCH",
				"1958年: 中国国鉄 RM形（機関車、蒸気、110 km/h） — バニラで最後に登場する蒸気機関車",
				"1958年: ドイツ連邦鉄道 V 100形（機関車、ディーゼル、90 km/h）",
				"1959年: GM ニュー・ルック フィッシュボウル（バス、内燃、70 km/h、旅客 10）",
				"1959年: ロッキード L-1049D/H スーパー・コニー（飛行機、486 km/h、貨物 30）",
			},
			en = {
				"1950: Bell 47 (helicopter, 150 km/h, 2 passengers, 2 cargo) — vanilla's first helicopter",
				"1950: Uerdingen Railbus (diesel train set, diesel, 90 km/h)",
				"1950: Wopper (ship, 30 km/h, 120 cargo)",
				"1950: off sale — 4-4-2 Atlantic, AEG Motor Car, Junkers F 13 Herta, Sydfart, Sydney 24s Motor Car",
				"1952: Lockheed L-1049 Super Connie (aircraft, 486 km/h, 30 passengers)",
				"1952: Piasecki H-21 Workhorse (helicopter, 210 km/h, 20 passengers, 12 cargo)",
				"1952: off sale — Mack",
				"1954: Mercedes-Benz O 6600 (bus, combustion, 70 km/h, 14 passengers)",
				"1954: NoHAB AA16 (locomotive, diesel, 120 km/h)",
				"1954: Russian Class P36 (locomotive, steam, 125 km/h)",
				"1954: Toronto PCC A-7 (tram, electric, 50 km/h, 18 passengers)",
				"1955: DUEWAG Motor Car (tram, electric, 50 km/h, 16 passengers)",
				"1955: off sale — Ce 2/2 SchSt, Gaggenau C40, PS Trillium",
				"1956: Citroën U55 Cityrama (bus, combustion, 50 km/h, 15 passengers)",
				"1956: GMC 660 DFM (truck, combustion, 70 km/h, 22 cargo)",
				"1956: Meridian Ferry (ship, 30 km/h, 60 passengers)",
				"1956: Russian Class TE3 (locomotive, diesel, 100 km/h)",
				"1956: off sale — Russian Class SCH",
				"1958: Chinese Class RM (locomotive, steam, 110 km/h) — vanilla's last new steam locomotive",
				"1958: German Class V 100 (locomotive, diesel, 90 km/h)",
				"1959: GM New Look Fishbowl (bus, combustion, 70 km/h, 10 passengers)",
				"1959: Lockheed L-1049D/H Super Connie (aircraft, 486 km/h, 30 cargo)",
			},
		},
		systems = {
			ja = {},
			en = {},
		},
	},
	background = {
		ja = "1919年の夏、陸軍の若い中佐ドワイト・D・アイゼンハワーは、陸軍の車列に加わって米国を横断しました。陸軍はこの車列で、よい幹線道路が要ることを国じゅうに示そうともしていました。7月7日にワシントンを発った車列は、ぬかるみにはまり、割れた橋を架け直しながら進み、9月6日にサンフランシスコに着きました。およそ2か月の旅でした。彼はそれを「困難で、疲れて、楽しい」旅だったと振り返りました。第二次世界大戦で欧州の連合軍を率いたアイゼンハワーは、ドイツの高速道路アウトバーンを目にし、のちに「国土に広い帯を通すことの賢さを悟った」と書きました。1956年6月29日、大統領となったアイゼンハワーは連邦補助道路法に署名しました。全国に41,000マイル（約66,000km）の州間高速道路を造る計画で、費用の9割を連邦が、1割を州が出しました。連邦の分は、燃料や車、トラック、タイヤにかける新しい税を積み立てる道路信託基金でまかなわれました。初めに認められた250億ドルは、2025年のドルで約2,260億ドルにあたり、当時の米国史上最大の公共事業でした。しかし、高速道路は町の中まで延びていきました。道筋にあたる家や店は取り壊され、残った町も高速道路に断ち切られて二つに分かれました。ミネソタ州セントポールでは、黒人の暮らしの中心だった地区ロンドを州間高速道路94号線が貫き、少なくとも650の家族が家を追われました。サンフランシスコでは、自分たちの家の裏庭にまで高速道路が来ると知った住民が反対の声を上げ、1959年、3万人の署名を受けた市の議会は、計画されていた10本の高速道路のうち7本の建設を中止しました。こうした反対は各地に広がり、“高速道路の反乱”と呼ばれました。",
		en = "In the summer of 1919 a young Army lieutenant colonel, Dwight D. Eisenhower, joined an Army convoy across the United States. The Army also meant the convoy to show the country the need for better main highways. Leaving Washington on 7 July, it got stuck in mud and rebuilt bridges that cracked on its way, and reached San Francisco on 6 September, a journey of about two months, which he remembered as \"difficult, tiring and fun\". Commanding the Allied armies in Europe in the Second World War, Eisenhower saw the German Autobahn, and later wrote that Germany \"had made me see the wisdom of broader ribbons across the land\". On 29 June 1956, as President, he signed the Federal-Aid Highway Act. It planned 41,000 miles (about 66,000 km) of Interstate highways across the country, with the federal government paying 90% of the cost and the states 10%. The federal share came from the Highway Trust Fund, filled by new taxes on fuel, vehicles, trucks and tyres. The 25 billion dollars first authorised, about 226 billion in 2025 dollars, made it the largest public works programme in American history up to then. But the highways reached into the cities too. Homes and shops in their path were torn down, and what remained was cut in two by the road. In Saint Paul, Minnesota, Interstate 94 was driven through Rondo, the heart of the city's Black community, and at least 650 families lost their homes. In San Francisco, residents rose up when they learned that freeways were coming into their own backyards; in 1959, presented with a petition of 30,000 signatures, the Board of Supervisors cancelled seven of the ten planned freeways. Such protests spread from city to city and became known as the freeway revolts.",
	},
	button = { ja = "国土に、もっと広い帯を！", en = "Broader ribbons across the land!" },
	buttonTooltip = { ja = "1919年の陸軍の車列とドイツのアウトバーンを振り返った、アイゼンハワーの回想録『アット・イーズ』（1967年）の言葉", en = "Dwight D. Eisenhower, At Ease: Stories I Tell to Friends (1967)" },
	image = "hummer_age_of_mobility::/features/era_and_region/art/north_america_1950.tga",
	imageCredit = { ja = "1963年2月7日、シアトルの市街地を切り開く州間高速道路5号線の工事。写真：Seattle Municipal Archives（Dale A. Brenden）、CC BY 2.0（16:9 に切り抜き・縮小）", en = "Construction of Interstate 5 cutting through Seattle, 7 February 1963. Photo: Seattle Municipal Archives (Dale A. Brenden), CC BY 2.0 (cropped to 16:9 and resized)" },
	sources = {
		{ title = "Federal-Aid Highway Act of 1956 (Wikipedia: 29 June 1956, 41,000 miles, 90/10, Trust Fund, 25 billion, 1919 convoy and its aims, mud and cracked bridges, Autobahn)", url = "https://en.wikipedia.org/wiki/Federal-Aid_Highway_Act_of_1956" },
		{ title = "Rondo, Saint Paul (Wikipedia: historically black neighborhood, I-94 1956-1968, at least 650 families displaced)", url = "https://en.wikipedia.org/wiki/Rondo,_Saint_Paul" },
		{ title = "Highway revolts in the United States (Wikipedia: homes destroyed, neighborhoods divided, San Francisco 1959 seven of ten cancelled)", url = "https://en.wikipedia.org/wiki/Highway_revolts_in_the_United_States" },
		{ title = "KQED: San Francisco's freeway revolt (1959 petition of 30,000, seven of ten freeways, into their backyards)", url = "https://www.kqed.org/news/105321/what-would-san-francisco-have-looked-like-without-the-freeway-revolt" },
		{ title = "FHWA: History of the Eisenhower Interstate System (the 1919 convoy, the autobahn and \"the wisdom of broader ribbons across the land\")", url = "https://www.fhwa.dot.gov/interstate-70th/history_eisenhower_interstate_system.cfm" },
	},
}

N[1960] = {
	title = { ja = "メトロライナー", en = "The Metroliner" },
	impacts = {
		vehicles = {
			ja = {
				"1960年: オーストリア連邦鉄道 1042形（機関車、電気、140 km/h）",
				"1960年: デ・ハビランド DH.106 コメット（飛行機、724 km/h、旅客 40）",
				"1960年: 販売終了 — A 3/5、バーデン クラス VI c、Benz 3-Ton、Ce 6/8 II クロコダイル、フォッカー F VII A、ニュルンベルクF形電動車、ロシア鉄道 Class S、小型連絡船、スターンウィーラー、ヴィッカーズ J6860 ヴィクトリア",
				"1962年: カナダエア CL-44 フレイター（飛行機、645 km/h、貨物 36）",
				"1962年: コンベア CV-990 コロナド（飛行機、917 km/h、旅客 50）",
				"1962年: シコルスキーS-64スカイクレーン（ヘリコプター、213 km/h、貨物 10）",
				"1963年: いすゞ・BU10P（バス、内燃、60 km/h、旅客 15）",
				"1964年: 新幹線0系（電車、電気、220 km/h）",
				"1964年: 販売終了 — AMO F-15",
				"1965年: ベル 206 ロングレンジャー（ヘリコプター、241 km/h、旅客 8）",
				"1965年: カプ アルコナ（船、40 km/h、旅客 50）",
				"1965年: MAN 19.304（トラック、内燃、80 km/h、貨物 18）",
				"1965年: 販売終了 — ACF M-300、中国国鉄 JF1形、ダイムラー デッキ席車、フォード モデル 77、Mack AC、ロシア鉄道 Class YE",
				"1966年: ロシア鉄道 Class CHS4（機関車、電気、160 km/h）",
				"1966年: トラ・コースター・シップ（船、40 km/h、商品 320）",
				"1966年: チューリッヒ市交通局 Be 4/6形（トラム、電気、60 km/h、旅客 27）",
				"1967年: いすゞ・エルフ TLD20（トラック、内燃、80 km/h、貨物 10）",
				"1968年: LM 68（トラム、電気、60 km/h、旅客 35）",
				"1968年: タトラ T4（トラム、電気、55 km/h、旅客 18、貨物 20）",
				"1969年: メトロライナー（電車、電気、193 km/h） — 時代背景のメトロライナー",
			},
			en = {
				"1960: Austrian Class 1042 (locomotive, electric, 140 km/h)",
				"1960: De Havilland DH.106 Comet (aircraft, 724 km/h, 40 passengers)",
				"1960: off sale — A 3/5, Baden Class VI c, Benz 3-Ton, Ce 6/8 II Crocodile, Fokker F VII A, Nuremberg F Motor Car, Russian Class S, Small Ferry, Sternwheeler, Vickers J6860 Victoria",
				"1962: Canadair CL-44 Freighter (aircraft, 645 km/h, 36 cargo)",
				"1962: Convair CV 990 Coronado (aircraft, 917 km/h, 50 passengers)",
				"1962: Sikorsky S-64 Skycrane (helicopter, 213 km/h, 10 cargo)",
				"1963: Isuzu BU10P (bus, combustion, 60 km/h, 15 passengers)",
				"1964: Shinkansen 0 Series (electric train set, electric, 220 km/h)",
				"1964: off sale — AMO F-15",
				"1965: Bell 206 Long Ranger (helicopter, 241 km/h, 8 passengers)",
				"1965: Cap Arkona (ship, 40 km/h, 50 passengers)",
				"1965: MAN 19.304 (truck, combustion, 80 km/h, 18 cargo)",
				"1965: off sale — ACF M-300, Chinese Class JF1, Daimler Deck Seat Car, Ford Model 77, Mack AC, Russian Class YE",
				"1966: Russian Class CHS4 (locomotive, electric, 160 km/h)",
				"1966: Tora Coaster Ship (ship, 40 km/h, 320 goods)",
				"1966: Zurich Be 4/6 Mirage (tram, electric, 60 km/h, 27 passengers)",
				"1967: Isuzu Elf TLD20 (truck, combustion, 80 km/h, 10 cargo)",
				"1968: LM 68 (tram, electric, 60 km/h, 35 passengers)",
				"1968: Tatra T4 (tram, electric, 55 km/h, 18 passengers, 20 cargo)",
				"1969: Metroliner (electric train set, electric, 193 km/h) — the Metroliner of the background",
			},
		},
		systems = {
			ja = {},
			en = {},
		},
	},
	background = {
		ja = "高速道路への反対は、1960年代にはさらに大きな都市へ広がりました。ニューヨークでは、長く市の道路や公園の計画を握っていたロバート・モーゼスが、マンハッタン南部のソーホーやリトル・イタリーの古い街並みを貫く10車線の高架の高速道路を進めようとしました。道筋では約2,000の家族と800を超える店や会社が立ち退くことになっていました。作家ジェイン・ジェイコブズが率いた反対運動がこれを阻み、計画は1969年に市が取りやめ、1971年には州も正式に取り下げました。一方で国は、鉄道にもう一度目を向けました。ロードアイランド州の上院議員クレイボーン・ペルが繰り返し大統領に働きかけ、1965年、高速地上交通法が成立しました。署名の席でジョンソン大統領は、都市のあいだの行き来はこの15年で倍以上に増えたのに、町と町を結ぶ公共の交通は30年前と変わらず、古びて足りないままだと語りました。この法律で、ボストン〜ニューヨーク〜ワシントンを結ぶ北東回廊の高速列車を、政府が開発することになりました。こうして生まれたのが、バッド社の電車“メトロライナー”でした。車両の電気系の不具合が相次いで開業は1年あまり遅れ、1969年1月16日、前の年にペンシルベニア鉄道が合併して生まれたペン・セントラル鉄道が、ニューヨーク〜ワシントンで、まずは1日1往復で営業運転を始めました。4月には、2時間半で結ぶノンストップ便が加わりました。5月1日までに定時率は9割に達し、メトロライナーはたちまち人気の列車になりました。",
		en = "In the 1960s the opposition to the freeways spread to even bigger cities. In New York, Robert Moses, who had long controlled the city's road and park planning, pushed for a ten-lane elevated expressway through the old streets of SoHo and Little Italy; along its path about 2,000 families and more than 800 shops and businesses were to be moved out. A campaign led by the writer Jane Jacobs blocked it: the city dropped the plan in 1969, and in 1971 the state formally struck it off too. The federal government, meanwhile, turned back to the railways. Senator Claiborne Pell of Rhode Island pressed the president again and again, and in 1965 the High Speed Ground Transportation Act was passed. Signing it, President Lyndon Johnson said that travel between American cities had more than doubled in fifteen years, yet the public transport linking them was the same tired and inadequate service as thirty years before. The Act set the government to develop fast trains for the Northeast Corridor between Boston, New York and Washington. Out of this came the Budd Company's electric train, the Metroliner. Repeated electrical faults in the cars put the opening back by more than a year; then on 16 January 1969 the Penn Central, formed the year before through the Pennsylvania Railroad's merger with the New York Central, began service between New York and Washington, at first with one round trip a day; in April a non-stop service on a two-and-a-half-hour schedule was added. By 1 May nine trains in ten were on time, and the Metroliner quickly became a favourite.",
	},
	button = { ja = "宇宙飛行士のほうが、まだ速い", en = "An astronaut is still faster!" },
	buttonTooltip = { ja = "高速地上交通法の署名式でのジョンソン大統領の言葉（1965年9月30日）：\n『宇宙飛行士が地球を回るほうが、地上の人がニューヨークからワシントンへ行くより速い』", en = "Lyndon B. Johnson signing the High-Speed Ground Transportation Act, 30 September 1965:\n\"an astronaut can orbit the earth faster than a man on the ground can get from New York to Washington\"" },
	image = "hummer_age_of_mobility::/features/era_and_region/art/north_america_1960.tga",
	imageCredit = { ja = "1969年1月16日、メトロライナーの営業初列車。写真：Roger Puta、パブリックドメイン", en = "The first Metroliner in service, 16 January 1969. Photo: Roger Puta, public domain" },
	sources = {
		{ title = "Metroliner (train) (Wikipedia: 1965 Act, electrical problems and delays, 16 Jan 1969, one round trip, 2.5 h, on time by 1 May)", url = "https://en.wikipedia.org/wiki/Metroliner_(train)" },
		{ title = "CultureNOW: Lower Manhattan Expressway (Moses, Jacobs, 2,000 families, 804 businesses, decommissioned 1971)", url = "https://culturenow.org/site/lower-manhattan-expressway" },
		{ title = "Lower Manhattan Expressway (Wikipedia: 10-lane elevated plan, cancelled by the city 1969, deleted by the state 1971)", url = "https://en.wikipedia.org/wiki/Lower_Manhattan_Expressway" },
		{ title = "The American Presidency Project: Johnson's remarks at the signing of the High-Speed Ground Transportation Act (30 Sep 1965, Senator Pell; \"an astronaut can orbit the earth faster than a man on the ground can get from New York to Washington\")", url = "https://www.presidency.ucsb.edu/documents/remarks-the-signing-the-high-speed-ground-transportation-act" },
	},
}

N[1970] = {
	title = { ja = "大気浄化法", en = "The Clean Air Act" },
	impacts = {
		vehicles = {
			ja = {
				"1970年: BR 103.1（機関車、電気、200 km/h）",
				"1970年: MAN SL 192（バス、内燃、80 km/h、旅客 16）",
				"1970年: シェーマ Tm 2/2（トラム、ディーゼル、70 km/h）",
				"1970年: 新進マイクロバス（バス、内燃、65 km/h、旅客 15）",
				"1970年: 販売終了 — DL 3000 Witt、フォード モデル AA、ゴータ車両製造 T1動力車、Russian Class SU、レーティッシュ鉄道 Ge 2/2形、イエロー コーチ モデル W",
				"1971年: BR 218（機関車、ディーゼル、140 km/h）",
				"1972年: EMD SD40-2（機関車、ディーゼル、105 km/h）",
				"1974年: メルセデス・ベンツ O303（バス、内燃、90 km/h、旅客 15）",
				"1975年: インターシティ 125（気動車、ディーゼル、200 km/h）",
				"1975年: 販売終了 — アルコ HH 600、イギリス国鉄 A4形、CLe 2/4形 ローター・プファイル、三菱ふそう B46、ザウアー・トゥッシャー、Schneider PB2",
				"1976年: 北京BK670（バス、内燃、70 km/h、旅客 20）",
				"1976年: Chevrolet C60（バス、内燃、80 km/h、旅客 13）",
				"1976年: 中国国鉄 DF5形（機関車、ディーゼル、80 km/h）",
				"1976年: ロッキード L-100 ハーキュリーズ（飛行機、400 km/h、貨物 33）",
				"1978年: DUEWAG Typ N8C（トラム、電気、70 km/h、旅客 32）",
				"1978年: EMD AEM-7（機関車、電気、200 km/h）",
				"1978年: マクドネル・ダグラス DC-10-30（飛行機、960 km/h、旅客 100）",
				"1978年: McDonnell Douglas DC-10-30CF（飛行機、960 km/h、貨物 99）",
				"1978年: 販売終了 — GAZ MM、Gaz MM平台トラック",
				"1979年: トロント CRLV（トラム、電気、60 km/h、旅客 20）",
			},
			en = {
				"1970: BR 103.1 (locomotive, electric, 200 km/h)",
				"1970: MAN SL 192 (bus, combustion, 80 km/h, 16 passengers)",
				"1970: Schöma Tm 2/2 (tram, diesel, 70 km/h)",
				"1970: Shinjin Microbus (bus, combustion, 65 km/h, 15 passengers)",
				"1970: off sale — DL 3000 Witt, Ford Model AA, Gotha T1 Motor Car, Russian Class SU, Swiss Ge 2/2, Yellow Coach Model W",
				"1971: BR 218 (locomotive, diesel, 140 km/h)",
				"1972: EMD SD40-2 (locomotive, diesel, 105 km/h)",
				"1974: Mercedes-Benz O303 (bus, combustion, 90 km/h, 15 passengers)",
				"1975: Inter-City 125 (diesel train set, diesel, 200 km/h)",
				"1975: off sale — ALCO HH 600, British Class A4, CLe 2/4 Roter Pfeil, Mitsubishi Fuso B46, Saurer Tüscher, Schneider PB2",
				"1976: Beijing BK670 (bus, combustion, 70 km/h, 20 passengers)",
				"1976: Chevrolet C60 (bus, combustion, 80 km/h, 13 passengers)",
				"1976: Chinese Class DF5 (locomotive, diesel, 80 km/h)",
				"1976: Lockheed L-100 Hercules (aircraft, 400 km/h, 33 cargo)",
				"1978: DUEWAG Typ N8C (tram, electric, 70 km/h, 32 passengers)",
				"1978: EMD AEM-7 (locomotive, electric, 200 km/h)",
				"1978: McDonnell Douglas DC-10-30 (aircraft, 960 km/h, 100 passengers)",
				"1978: McDonnell Douglas DC-10-30CF (aircraft, 960 km/h, 99 cargo)",
				"1978: off sale — GAZ MM, Gaz MM Flatbed Truck",
				"1979: Toronto CRLV (tram, electric, 60 km/h, 20 passengers)",
			},
		},
		systems = {
			ja = {},
			en = {},
		},
	},
	background = {
		ja = "1960年代の米国では、大気の汚れがひどくなる一方でした。1970年4月22日、最初のアースデイに、全米で約2,000万人（国民の約1割）が環境を守れと声を上げました。それまでの緩い法律のもとで、自動車会社が排ガスを減らせずにいることに、議員たちはいら立っていました。1970年12月、環境を守る新しい役所、環境保護庁（EPA）が発足しました。その月の31日、リチャード・ニクソン大統領はホワイトハウスで大気浄化法の大きな改正（1970年大気浄化法）に署名しました。法案を主導したのはメイン州の上院議員エドマンド・マスキーで、法は自動車会社に、1975年型の車の炭化水素と一酸化炭素の排出を、1970年型の1割に減らすよう求めました。期限は後に延ばされましたが、1975年型の車には排ガスをきれいにする触媒コンバーターが付きはじめ、マスキーはその年、最終の目標の約83%まで来たと上院で述べました。触媒は鉛で傷むので、鉛を含まないガソリンも必要になりました。排ガスの鉛は体に取り込まれると健康を損なうため、EPAは1971年からガソリンの鉛を減らす取り組みも始めました。触媒とエンジンの改良はその後も続き、車の一酸化炭素の排出は、のちに1970年の2割を切るまでに減っていきました。空をきれいにする取り組みのさなかの1973年、今度は燃料そのものが足りなくなりました。第四次中東戦争でイスラエルを支えた米国に対して、アラブの産油国が石油の禁輸に踏み切りました。石油の値段は1バレル約3ドルから12ドル近くへ、4倍近くになり、給油所には車の長い列ができました。燃料を節約するため、1974年1月2日、ニクソンは、州が制限速度を時速55マイル（約89km）にすることを連邦の道路の補助の条件にする法律に署名しました。",
		en = "Through the 1960s the air over the United States grew ever dirtier. On 22 April 1970, the first Earth Day, about 20 million Americans, about one in ten, called out for the environment to be protected. Under the earlier, weaker laws the carmakers had failed to cut their exhaust, to the frustration of lawmakers. In December 1970 a new agency to protect the environment, the Environmental Protection Agency (EPA), began its work. On the 31st of that month President Richard Nixon signed, at the White House, the great amendment of the Clean Air Act known as the Clean Air Act of 1970. Its driving force was Senator Edmund Muskie of Maine, and it required carmakers to cut the hydrocarbons and carbon monoxide of their 1975 models to a tenth of the 1970 models'. The deadline was later put back, but 1975 models began to carry catalytic converters to clean their exhaust, and that year Muskie told the Senate the cars had come about 83% of the way to the final goal. Lead spoils a catalyst, so unleaded petrol was needed too. Lead in exhaust harms health once it is taken into the body, so in 1971 the EPA also began to take the lead out of petrol. Catalysts and engines kept improving, and carbon monoxide from cars eventually fell to less than a fifth of its 1970 level. In 1973, in the middle of this effort to clean the air, it was fuel itself that ran short. The Arab oil producers imposed an embargo on the United States for backing Israel in the Yom Kippur War. The price of oil went from about 3 dollars a barrel to nearly 12, almost four times as much, and long queues of cars formed at petrol stations. To save fuel, on 2 January 1974 Nixon signed a law that made federal highway aid depend on each state adopting a 55 mph (about 89 km/h) speed limit.",
	},
	button = { ja = "敵に会った。それは我々自身だった", en = "We have met the enemy and he is us." },
	buttonTooltip = { ja = "最初のアースデイ（1970年）のためにウォルト・ケリーが描いたポスターで、ポゴが言う言葉", en = "Pogo, in Walt Kelly's poster for the first Earth Day, 1970" },
	image = "hummer_age_of_mobility::/features/era_and_region/art/north_america_1970.tga",
	imageCredit = { ja = "1973年12月、ポートランドの給油待ちの列。最後の車に「SORRY!（売り切れ）」の札。写真：David Falconer（米国環境保護庁 DOCUMERICA、米国国立公文書館）、パブリックドメイン", en = "A gas line in Portland, December 1973; the last car carries a \"SORRY!\" sign. Photo: David Falconer (EPA DOCUMERICA, National Archives), public domain" },
	sources = {
		{ title = "Earth Day (Wikipedia: 22 April 1970, an estimated 20 million Americans)", url = "https://en.wikipedia.org/wiki/Earth_Day" },
		{ title = "Clean Air Act (United States) (Wikipedia: worsening air pollution in the 1960s, industry's failure under weaker laws, 1970 Act, 90% cut, EPA and lead, CO down 80%)", url = "https://en.wikipedia.org/wiki/Clean_Air_Act_(United_States)" },
		{ title = "1973 oil crisis (Wikipedia: OAPEC embargo over support for Israel, about 3 to nearly 12 dollars a barrel, queues)", url = "https://en.wikipedia.org/wiki/1973_oil_crisis" },
		{ title = "Muskie Archives: Auto emissions, 1975 (about 83% of the goal)", url = "https://abacus.bates.edu/muskie-archives/ajcr/1975/Auto%20Emissions.html" },
		{ title = "National Maximum Speed Law (Wikipedia: signed 2 Jan 1974, 55 mph, to conserve energy)", url = "https://en.wikipedia.org/wiki/National_Maximum_Speed_Law" },
		{ title = "Ohio State University, Billy Ireland Cartoon Library: \"We have met the enemy and he is us\" (Walt Kelly coined it for an anti-pollution Earth Day poster in 1970, parodying Perry's \"they are ours\")", url = "https://library.osu.edu/site/40stories/2020/01/05/we-have-met-the-enemy/" },
	},
}

N[1980] = {
	title = { ja = "トロリーが帰ってきた", en = "The trolley comes back" },
	impacts = {
		vehicles = {
			ja = {
				"1980年: AP1-88 ホーバークラフト（船、90 km/h、旅客 60）",
				"1980年: ボーイング バートル 234 チヌーク（ヘリコプター、269 km/h、旅客 20、貨物 20）",
				"1980年: 韶山4G（電車、電気、100 km/h）",
				"1980年: Kenworth K100E（トラック、内燃、120 km/h、貨物 30）",
				"1980年: 販売終了 — ALCO 4-8-8-4 ビッグボーイ、Ae 4/7、シトロエン U55 シティラマ、カーチス C-46 コマンドー、ミラノ市電 4000形、ペンシルベニア鉄道 GG1形、ザウラー Cタイプ、ZIS-150",
				"1981年: TGV PSE（電車、電気、300 km/h）",
				"1981年: 販売終了 — ロシア鉄道 Class FD",
				"1982年: エアバス A310-300F フレイター（飛行機、850 km/h、貨物 40）",
				"1982年: ロシア鉄道 Class VL80S（機関車、電気、110 km/h）",
				"1982年: 販売終了 — ユンカース Ju 52 アイアン・アニー",
				"1984年: 中国国鉄 DF4B形（機関車、ディーゼル、120 km/h）",
				"1984年: ショート 330 シェルパ（飛行機、455 km/h、旅客 20、貨物 20）",
				"1985年: エアバス A320（飛行機、753 km/h、旅客 45）",
				"1985年: Br. エアロスペース 146（飛行機、753 km/h、旅客 28）",
				"1985年: ブリティッシュ・エアロスペース 146 フレイター（飛行機、753 km/h、貨物 24）",
				"1985年: イタリア国鉄 ETR 450形（電車、電気、250 km/h）",
				"1985年: メルセデス・ベンツ O405 G（バス、内燃、80 km/h、旅客 24）",
				"1985年: 販売終了 — 中国国鉄 RM形、ドイツ鉄道 E 94形、ピアセッキ H-21 ワークホース、ソビエト路面電車 Xシリーズ、シャフハウゼン",
				"1986年: Berkhof Duvedec（バス、内燃、90 km/h、旅客 23）",
				"1986年: サンクトペテルブルク市電 LVS-86形（トラム、電気、70 km/h、旅客 28）",
				"1986年: 販売終了 — ロッキード L-1049 スーパー・コニー",
				"1987年: 販売終了 — KTM 1、ZIS-150タンクトラック",
				"1988年: フォッカー 100（飛行機、845 km/h、旅客 40）",
				"1988年: TGV Atlantique（電車、電気、300 km/h）",
				"1989年: GAZ 3307（トラック、内燃、90 km/h、貨物 16）",
				"1989年: 日本国鉄 EF66形（機関車、電気、120 km/h）",
				"1989年: 販売終了 — Twin Coach 44-S",
			},
			en = {
				"1980: AP1-88 Hovercraft (ship, 90 km/h, 60 passengers)",
				"1980: Boeing Vertol 234 Chinook (helicopter, 269 km/h, 20 passengers, 20 cargo)",
				"1980: Chinese Class SS4G (electric train set, electric, 100 km/h)",
				"1980: Kenworth K100E (truck, combustion, 120 km/h, 30 cargo)",
				"1980: off sale — ALCO 4-8-8-4 Big Boy, Ae 4/7, Citroën U55 Cityrama, Curtiss C-46 Commando, Milano Series 4000, Pennsylvanian Class GG1, Saurer C Type, ZIS-150",
				"1981: TGV PSE (electric train set, electric, 300 km/h)",
				"1981: off sale — Russian Class FD",
				"1982: Airbus A310 300F Freighter (aircraft, 850 km/h, 40 cargo)",
				"1982: Russian Class VL80S (locomotive, electric, 110 km/h)",
				"1982: off sale — Junkers JU-52 Iron Annie",
				"1984: Chinese Class DF4B (locomotive, diesel, 120 km/h)",
				"1984: Short 330 Sherpa (aircraft, 455 km/h, 20 passengers, 20 cargo)",
				"1985: Airbus A320 (aircraft, 753 km/h, 45 passengers)",
				"1985: Br. Aerospace 146 (aircraft, 753 km/h, 28 passengers)",
				"1985: Br. Aerospace 146 Freighter (aircraft, 753 km/h, 24 cargo)",
				"1985: Italian Class ETR 450 (electric train set, electric, 250 km/h)",
				"1985: Mercedes-Benz O405 G (bus, combustion, 80 km/h, 24 passengers)",
				"1985: off sale — Chinese Class RM, German Class E 94, Piasecki H-21 Workhorse, Russian X-Series, Schaffhausen",
				"1986: Berkhof Duvedec (bus, combustion, 90 km/h, 23 passengers)",
				"1986: St.Petersburg LVS-86 (tram, electric, 70 km/h, 28 passengers)",
				"1986: off sale — Lockheed L-1049 Super Connie",
				"1987: off sale — KTM 1, ZIS-150 Tank Truck",
				"1988: Fokker 100 (aircraft, 845 km/h, 40 passengers)",
				"1988: TGV Atlantique (electric train set, electric, 300 km/h)",
				"1989: GAZ 3307 (truck, combustion, 90 km/h, 16 cargo)",
				"1989: Japanese Class EF66 (locomotive, electric, 120 km/h)",
				"1989: off sale — Twin Coach 44-S",
			},
		},
		systems = {
			ja = {},
			en = {},
		},
	},
	background = {
		ja = "1970年代、米国の鉄道は行き詰まっていました。州間高速道路を走るトラックに荷を奪われても、鉄道は国の細かな規制のため運賃を自由に変えることも、赤字の路線を思うように廃止することもできませんでした。1970年には、“メトロライナー”を走らせていた東部の大鉄道ペン・セントラルが破産を申請し、当時の米国史上最大の企業倒産となりました。これを受けて、1980年10月14日、ジミー・カーター大統領は、1887年から続いた鉄道の規制を大きく緩めるスタガーズ鉄道法に署名しました。米国鉄道協会によれば、物価の上がりを除いた平均の運賃は1981年から2025年までに46%下がり、鉄道会社は1980年から2025年までに、自前のお金で約8,650億ドルを線路や車両に投じました。貨物が生まれ変わり始めたころ、町の中では、一度消えた鉄道が帰ってこようとしていました。米国では300を超える町で路面電車がバスに置き換えられ、メキシコとの国境に近い西海岸の町サンディエゴでも、1949年に路面電車が廃止されていました。1981年7月26日、そのサンディエゴで、新しい路面電車サンディエゴ・トロリーが開業しました。最初の路線は15.9マイル（約26km）で、市のバス網と一体に運営される、米国で最初の近代的な路面電車（ライトレール）でした。人がまばらに住み、道路も混んでいないサンディエゴは、連邦の補助を受けられないだろうと地元では考えられていました。そこで建設には連邦の資金を使わず、州の売上税（交通開発法による分）と地元のガソリン税だけでまかないました。第2期が完成した1983年2月までの総額は1億1,660万ドルでした。開業のころには1日に約1万人が乗りました。この成功を見て、1980年代の後半にはバッファロー、ポートランド、サクラメント、サンノゼと、各地で路面電車が造られていきました。",
		en = "In the 1970s America's railways were stuck. Even as trucks on the Interstates took their freight, the railways, bound by detailed federal regulation, could neither set their own rates freely nor easily give up money-losing lines. In 1970 the Penn Central, the great railway of the East that ran the Metroliner, went bankrupt, the largest corporate failure in American history up to then. In answer, on 14 October 1980 President Jimmy Carter signed the Staggers Rail Act, which lifted much of the rail regulation in place since 1887. By the Association of American Railroads' count, average rates adjusted for inflation fell by 46% between 1981 and 2025, and from 1980 through 2025 the railways put about 865 billion dollars of their own money into their track and trains. As freight began its rebirth, a kind of railway that had vanished from the streets was on its way back. More than 300 American cities had swapped their streetcars for buses, and San Diego's last streetcar had gone in 1949. On 26 July 1981, in San Diego, a West Coast city close to the Mexican border, a new streetcar line began to run: the San Diego Trolley. Its first line was 15.9 miles (about 26 km) long, and it was the first modern light rail line in the United States run as one system with the city's buses. Locally it was thought that San Diego, thinly settled and with uncongested roads, would never qualify for federal aid, so no federal money went into it: it was paid for entirely from state sales tax under the Transportation Development Act and local petrol tax revenue, 116.6 million dollars in all by the time the second stage was finished in February 1983. About 10,000 people a day rode it in its early years. Its success led to light rail lines in Buffalo, Portland, Sacramento, San Jose and other cities in the late 1980s.",
	},
	button = { ja = "トロリーに乗ろう！", en = "All aboard the trolley!" },
	image = "hummer_age_of_mobility::/features/era_and_region/art/north_america_1980.tga",
	imageCredit = { ja = "1982年1月、サンディエゴ・トロリー。写真：Roger Puta、パブリックドメイン", en = "The San Diego Trolley, January 1982. Photo: Roger Puta, public domain" },
	sources = {
		{ title = "San Diego Trolley (Wikipedia: streetcars replaced by buses 1949, 26 July 1981, 15.9 miles, no federal money and why, 116.6 million dollars, 10,000 a day)", url = "https://en.wikipedia.org/wiki/San_Diego_Trolley" },
		{ title = "Streetcars in North America (Wikipedia: more than 300 cities converted to buses, most lines closed by the 1960s)", url = "https://en.wikipedia.org/wiki/Streetcars_in_North_America" },
		{ title = "The Geography of Transport Systems: Rail deregulation in the United States (ICC rates, hard to close unprofitable lines, trucking competition)", url = "https://transportgeography.org/contents/applications/rail-deregulation-united-states/" },
		{ title = "Staggers Rail Act (Wikipedia: interstate highway competition, 14 Oct 1980)", url = "https://en.wikipedia.org/wiki/Staggers_Rail_Act" },
		{ title = "AAR: The Staggers Act of 1980 fact sheet (inflation-adjusted rates 46% lower in 2025 than in 1981, about 865 billion dollars of own funds reinvested 1980-2025)", url = "https://www.aar.org/wp-content/uploads/2025/06/AAR-Staggers-Act-Fact-Sheet.pdf" },
		{ title = "Bankruptcy of Penn Central (Wikipedia: 21 June 1970, largest until Enron)", url = "https://en.wikipedia.org/wiki/Bankruptcy_of_Penn_Central" },
	},
}

N[1990] = {
	title = { ja = "誰が電気自動車を殺したか", en = "Who killed the electric car?" },
	impacts = {
		vehicles = {
			ja = {
				"1990年: アグスタウェストランド AW101 マーリン（ヘリコプター、278 km/h、旅客 15）",
				"1990年: ヘラクレス XI 曳航船（船、32 km/h、貨物 280）",
				"1990年: ニューフライヤー D40（バス、内燃、90 km/h、旅客 17）",
				"1990年: スイス連邦鉄道 Re 450形（電車、電気、140 km/h）",
				"1990年: Vienna Type LH（トラム、電気、70 km/h）",
				"1990年: 販売終了 — ベル 47、EMD F A-ユニット、GMC 660 DFM、MS シュタット・キール、ピッツバーグ鉄道 1643形、スカニア・ヴァビス H15、スイス連邦鉄道 Re 4/4 I形、テラノヴァ、ユルディンゲン・レールバス、ヴォトランス・トウボート・カーゴ、ZIS-155",
				"1991年: ICE 1（電車、電気、280 km/h）",
				"1993年: ミル Mi-26TC（ヘリコプター、295 km/h、貨物 30）",
				"1993年: 富山地方鉄道8000形（トラム、電気、60 km/h、旅客 20）",
				"1994年: バルティカ（船、40 km/h、魚 80）",
				"1994年: 販売終了 — ボレアリス",
				"1995年: ボンバルディア K4000形（トラム、電気、80 km/h、旅客 35）",
				"1995年: GE P42DC形（機関車、ディーゼル、160 km/h）",
				"1995年: HADAG タイプ 2000（船、35 km/h、旅客 25）",
				"1995年: TGV Duplex（電車、電気、320 km/h）",
				"1995年: ツポレフ Tu-204（飛行機、850 km/h、旅客 70）",
				"1995年: ツポレフ Tu-204C フレイター（飛行機、850 km/h、貨物 51）",
				"1995年: 販売終了 — DUEWAG動力車、ダグラス DC-3、GE 25トン スイッチャー、Saurer C Typeダンプカー、Saurer C Typeトラック",
				"1996年: デイメン・タンカー 800（船、28 km/h、貨物 180）",
				"1996年: Maz 103（バス、内燃、100 km/h、旅客 19）",
				"1996年: ノルウェー国鉄 El 18形（機関車、電気、200 km/h）",
				"1996年: タルボット タレント 1（気動車、ディーゼル、140 km/h）",
				"1996年: 販売終了 — ヴォトランス・トウボート・タンカー",
				"1997年: メルセデス・ベンツ シターロG1（バス、内燃、80 km/h、旅客 28）",
				"1997年: Volvo 5000（バス、内燃、100 km/h、旅客 17）",
				"1998年: ボーイング 737-700（飛行機、974 km/h、旅客 50）",
				"1998年: ボーイング 737-700C フレイター（飛行機、974 km/h、貨物 40）",
				"1998年: 中国鉄道 SS9G（機関車、電気、170 km/h）",
				"1998年: Eurocopter 120B Colibri（ヘリコプター、210 km/h、旅客 12）",
				"1998年: 販売終了 — ダグラス DC-4",
				"1999年: Freightliner FLD 112（トラック、内燃、100 km/h、貨物 38）",
				"1999年: Volvo FH12（トラック、内燃、100 km/h、貨物 34）",
			},
			en = {
				"1990: AgustaWestland AW101 Merlin (helicopter, 278 km/h, 15 passengers)",
				"1990: Hercules XI Towboat (ship, 32 km/h, 280 cargo)",
				"1990: New Flyer D40 (bus, combustion, 90 km/h, 17 passengers)",
				"1990: Swiss Re 450 DPZ (electric train set, electric, 140 km/h)",
				"1990: Vienna Type LH (tram, electric, 70 km/h)",
				"1990: off sale — Bell 47, EMD F A-Unit, GMC 660 DFM, MS Stadt Kiel, Pittsburgh PCC 1643, Scania-Vabis H15, Swiss Re 4/4 I, Terra Nova, Uerdingen Railbus, Votrans Towboat Cargo, Zis-155",
				"1991: ICE 1 (electric train set, electric, 280 km/h)",
				"1993: Mil Mi-26TC (helicopter, 295 km/h, 30 cargo)",
				"1993: Toyama 8000 (tram, electric, 60 km/h, 20 passengers)",
				"1994: Baltica (ship, 40 km/h, 80 fish)",
				"1994: off sale — Borealis",
				"1995: Bombardier K4000 (tram, electric, 80 km/h, 35 passengers)",
				"1995: GE P42DC (locomotive, diesel, 160 km/h)",
				"1995: HADAG Type 2000 (ship, 35 km/h, 25 passengers)",
				"1995: TGV Duplex (electric train set, electric, 320 km/h)",
				"1995: Tupolev Tu-204 (aircraft, 850 km/h, 70 passengers)",
				"1995: Tupolev Tu-204C Freighter (aircraft, 850 km/h, 51 cargo)",
				"1995: off sale — DUEWAG Motor Car, Douglas DC-3, GE 25-ton Switcher, Saurer C Type Tipper Truck, Saurer C Type Truck with Side",
				"1996: Damen Tanker 800 (ship, 28 km/h, 180 cargo)",
				"1996: Maz 103 (bus, combustion, 100 km/h, 19 passengers)",
				"1996: Norwegian Class El 18 (locomotive, electric, 200 km/h)",
				"1996: Talbot Talent 1 (diesel train set, diesel, 140 km/h)",
				"1996: off sale — Votrans Towboat Tanker",
				"1997: Mercedes-Benz Citaro G1 (bus, combustion, 80 km/h, 28 passengers)",
				"1997: Volvo 5000 (bus, combustion, 100 km/h, 17 passengers)",
				"1998: Boeing 737-700 (aircraft, 974 km/h, 50 passengers)",
				"1998: Boeing 737-700-C Freighter (aircraft, 974 km/h, 40 cargo)",
				"1998: China Railways SS9G (locomotive, electric, 170 km/h)",
				"1998: Eurocopter 120B Colibri (helicopter, 210 km/h, 12 passengers)",
				"1998: off sale — Douglas DC-4",
				"1999: Freightliner FLD 112 (truck, combustion, 100 km/h, 38 cargo)",
				"1999: Volvo FH12 (truck, combustion, 100 km/h, 34 cargo)",
			},
		},
		systems = {
			ja = {},
			en = {},
		},
	},
	background = {
		ja = "ひどい大気の汚れに悩むカリフォルニア州で、大気資源局（CARB）は1990年、排ガスを出さない車（ZEV）を売ることを大手の自動車会社7社に義務づけました。1998年に販売の2%、2001年に5%、2003年に10%という段階を踏んだ目標でした。ところが、期限を延ばすか取りやめるよう求める自動車会社の働きかけが続き、CARBは1996年に途中の段階の目標を廃止し（2003年の10%は残しました）、大手7社と覚書を結んで1998〜2002年の割合の義務をなくしました。そうしたなかで、その年の12月5日、ゼネラル・モーターズ（GM）は南カリフォルニアとアリゾナで電気自動車EV1のリースを始めました。料金は月399〜549ドルで、1999年までに1,117台が造られました。2002年2月、GMは、電気自動車はもうからない隙間の市場だとして、リースしていたEV1をすべて回収すると発表しました。乗り続けたいという人たちの申し出も、GMは断りました。2002年6月には、GMなどが1月に起こした訴えを受けて、連邦地方裁判所が、CARBが2001年に改めた規則を2003・2004年型の車に当てはめることを差し止めました。GMは2003年11月から回収を始めて、2004年8月の末までに1台残らず回収しました。約40台は動かないようにして博物館や学校へ贈られましたが、残りの大半はスクラップにされました。2006年、記録映画『誰が電気自動車を殺したか』がこの顛末を描きました。",
		en = "In 1990 the California Air Resources Board (CARB), long troubled by the state's severe air pollution, required the seven largest carmakers to sell vehicles that gave off no exhaust at all, zero-emission vehicles (ZEVs): 2% of sales in 1998, 5% in 2001 and 10% in 2003. But the carmakers kept pressing for the deadline to be put off or scrapped, and in 1996 CARB dropped the intermediate steps (keeping the 10% of 2003) and signed agreements with the seven carmakers that ended the percentage requirements for 1998-2002. Amid this, on 5 December that year General Motors (GM) began leasing an electric car, the EV1, in Southern California and Arizona, for 399 to 549 dollars a month; by 1999, 1,117 had been built. In February 2002 GM, calling electric cars an unprofitable niche, announced it would take back every leased EV1, and it turned down drivers who offered to keep theirs. In June 2002, on a suit brought in January by GM and others, a federal district court barred CARB from applying the rules it had amended in 2001 to cars of the 2003 and 2004 model years. GM began collecting the cars in November 2003 and had all of them back by the end of August 2004. About forty were disabled and given to museums and schools, but most of the rest were scrapped. In 2006 the documentary Who Killed the Electric Car? told the story.",
	},
	button = { ja = "電気自動車がやって来た", en = "The electric car is here." },
	buttonTooltip = { ja = "1996年12月、EV1 の発売とともに流れた GM のテレビ広告の言葉", en = "GM's launch advertising for the EV1, December 1996" },
	image = "hummer_age_of_mobility::/features/era_and_region/art/north_america_1990.tga",
	imageCredit = { ja = "2005年、GM に回収されてスクラップを待つ EV1。写真：Plug In America（編集 Mariordo）、CC BY-SA 2.0（16:9 に切り抜き・縮小）", en = "EV1s reclaimed by GM awaiting scrapping, 2005. Photo: Plug In America (edited by Mariordo), CC BY-SA 2.0 (cropped to 16:9 and resized)" },
	sources = {
		{ title = "CARB: Zero-Emission Vehicle Program, about (1990 rule, 1996 changes, January 2002 lawsuit and injunction against the 2001 amendments for model years 2003 and 2004)", url = "https://ww2.arb.ca.gov/our-work/programs/zero-emission-vehicle-program/about" },
		{ title = "General Motors EV1 (Wikipedia: severe air pollution, GM hoped to postpone or scrap the deadline, pressure and lawsuits from automakers, 5 Dec 1996, 399-549 dollars, 1,117 built, February 2002 recall, unprofitable niche, lessees' offer rejected, crushing)", url = "https://en.wikipedia.org/wiki/General_Motors_EV1" },
		{ title = "Automotive Fleet: Injunction holds up ZEV program (June 2002, Judge Coyle, GM and DaimlerChrysler)", url = "https://www.automotive-fleet.com/news/injunction-holds-up-zev-program" },
		{ title = "Digital Museums Canada, Community Stories: EV1 ad, 1996 (transcript: \"The electric car is... here.\", on screen \"EV1 / From General Motors\")", url = "https://www.communitystories.ca/v2/electric-vehicles-canada_vehicules-electriques/gallery/ev1-ad-1996/" },
	},
}

N[2000] = {
	title = { ja = "ポンコツを新車に", en = "Cash for Clunkers" },
	impacts = {
		vehicles = {
			ja = {
				"2000年: ボンバルディア DHC-8（飛行機、648 km/h、旅客 30）",
				"2000年: ドレスデン市電 カーゴトラム（トラム、電気、60 km/h、貨物 60）",
				"2000年: ドイツ鉄道 185形（機関車、電気、160 km/h）",
				"2000年: シュコダ 10 T（トラム、電気、70 km/h、旅客 25）",
				"2000年: 販売終了 — オーストリア連邦鉄道 1042形、デ・ハビランド DH.106 コメット、ドイツ連邦鉄道 V 100形、ロッキード L-100 ハーキュリーズ、ロッキード L-1049D/H スーパー・コニー、Mercedes-Benz O 6600、チューリッヒ市交通局 Be 4/6形",
				"2001年: Be 5/6 Cobra（トラム、電気、60 km/h、旅客 45）",
				"2003年: ダメン・ファスト・フェリー（船、75 km/h、旅客 55）",
				"2004年: 販売終了 — ロシア鉄道 Class P36、Toronto PCC A-7",
				"2005年: カマン K-MAX（ヘリコプター、190 km/h、貨物 15）",
				"2005年: 販売終了 — ブリストル タイプ 170 フレイター、カナダエア CL-44 フレイター、GM ニュー・ルック フィッシュボウル、新幹線0系、タトラ T4（旅客）",
				"2006年: 販売終了 — ロシア鉄道 Class TE3",
				"2007年: アイリスバス クロスウェイ LE（バス、内燃、120 km/h、旅客 20）",
				"2008年: ボンバルディア DHC-8 フレイター（飛行機、648 km/h、貨物 30）",
				"2008年: ドイツ鉄道 246形（機関車、ディーゼル、160 km/h）",
				"2008年: ライト ストリートカー（バス、内燃、70 km/h、旅客 28）",
				"2008年: 販売終了 — LM 68",
				"2009年: 中国国鉄 HXD3B形（機関車、電気、120 km/h）",
			},
			en = {
				"2000: Bombardier DHC-8 (aircraft, 648 km/h, 30 passengers)",
				"2000: Dresden CarGoTram (tram, electric, 60 km/h, 60 cargo)",
				"2000: German Class 185 (locomotive, electric, 160 km/h)",
				"2000: Skoda 10 T (tram, electric, 70 km/h, 25 passengers)",
				"2000: off sale — Austrian Class 1042, De Havilland DH.106 Comet, German Class V 100, Lockheed L-100 Hercules, Lockheed L-1049D/H Super Connie, Mercedes-Benz O 6600, Zurich Be 4/6 Mirage",
				"2001: Be 5/6 Cobra (tram, electric, 60 km/h, 45 passengers)",
				"2003: Damen Fast Ferry (ship, 75 km/h, 55 passengers)",
				"2004: off sale — Russian Class P36, Toronto PCC A-7",
				"2005: Kaman K-MAX (helicopter, 190 km/h, 15 cargo)",
				"2005: off sale — Bristol Type 170 Freighter, Canadair CL-44 Freighter, GM New Look Fishbowl, Shinkansen 0 Series, Tatra T4 (passenger)",
				"2006: off sale — Russian Class TE3",
				"2007: Irisbus Crossway LE (bus, combustion, 120 km/h, 20 passengers)",
				"2008: Bombardier DHC-8 Freighter (aircraft, 648 km/h, 30 cargo)",
				"2008: German Class 246 (locomotive, diesel, 160 km/h)",
				"2008: Wright StreetCar (bus, combustion, 70 km/h, 28 passengers)",
				"2008: off sale — LM 68",
				"2009: Chinese Class HXD3B (locomotive, electric, 120 km/h)",
			},
		},
		systems = {
			ja = {},
			en = {},
		},
	},
	background = {
		ja = "2008年7月、ガソリンの全国平均の値段は1ガロン4.114ドルの最高値に達し、燃費の悪いトラックやSUVのような大きな車は急に売れなくなりました。その年の9月、大手投資銀行リーマン・ブラザーズの破綻をきっかけに世界的な金融危機（日本ではリーマン・ショックと呼ばれました）が起こりました。銀行がお金を貸し渋るようになって、ローンを組んで車を買うことが難しくなり、車の売れ行きは一気に落ち込みました。2009年6月には、かつて世界最大の自動車会社だったゼネラル・モーターズが破産を申し立てました。車の売れ行きを支え、燃費のよい車を増やすため、連邦政府は2009年7月、燃費の悪い古い車を手放して燃費のよい新車を買う人に、3,500ドルか4,500ドルを出す制度（CARS、通称“ポンコツを現金に”）を始めました。7月24日に申し込みの受付が始まると人々が押し寄せ、11月1日まで持つはずだった10億ドルは7月30日までに尽きました。議会は急いで20億ドルの追加を決め、オバマ大統領が8月7日に署名しましたが、制度は予算を使い切って8月24日に打ち切られました。廃車になったのは677,081台で、最初の1週間の集計では、下取りの車の燃費は平均1ガロン15.8マイル、買われた新車は25.4マイルでした。ただし経済学者の研究によれば、制度が7・8月に増やした販売は約37万台で、そのぶんは続く10か月の売れ行きの落ち込みでほぼ打ち消されました。別の研究者たちの試算でも、減ったCO2は約440万トンで、乗用車と小型トラックが1年に出す量の約0.4%にとどまりました。",
		en = "In July 2008 the national average price of petrol reached a record 4.114 dollars a gallon, and big thirsty trucks and SUVs suddenly stopped selling. That September the bankruptcy of the investment bank Lehman Brothers set off a worldwide financial crisis. With banks afraid to lend, buyers found it hard to get car loans, and car sales collapsed; in June 2009 General Motors, once the world's largest carmaker, filed for bankruptcy. To boost car sales and put more fuel-efficient cars on the road, in July 2009 the federal government began paying 3,500 or 4,500 dollars to anyone who gave up an old gas-guzzler for a new car that used less fuel: the CARS programme, known as \"Cash for Clunkers\". When applications opened on 24 July people flocked in, and the billion dollars meant to last until 1 November was gone by 30 July. Congress hurried through two billion more, which President Obama signed on 7 August, but the money ran out and the programme ended on 24 August. 677,081 cars were scrapped; in the first week's figures the trade-ins averaged 15.8 miles to the gallon, the new cars 25.4. Economists found, though, that it added only about 370,000 sales in July and August, which were almost cancelled out by the slump in sales over the following ten months, and another study found that the CO2 it saved, about 4.4 million tonnes, was only about 0.4% of a year's emissions from light vehicles.",
	},
	button = { ja = "ポンコツを現金に！", en = "Cash for Clunkers!" },
	buttonTooltip = { ja = "2009年の買い替え補助制度（CARS）の通称", en = "Popular name of the 2009 CARS program" },
	image = "hummer_age_of_mobility::/features/era_and_region/art/north_america_2000.tga",
	imageCredit = { ja = "2009年8月24日、制度の最後の日に廃車を待つ下取りの車。写真：293.xx.xxx.xx（Wikimedia Commons）、CC BY-SA 3.0（16:9 に切り抜き・縮小）", en = "Traded-in cars awaiting scrapping on the programme's last day, 24 August 2009. Photo: 293.xx.xxx.xx (Wikimedia Commons), CC BY-SA 3.0 (cropped to 16:9 and resized)" },
	sources = {
		{ title = "Car Allowance Rebate System (Wikipedia: dates, 1 + 2 billion dollars, 677,081 cars, mpg, studies)", url = "https://en.wikipedia.org/wiki/Car_Allowance_Rebate_System" },
		{ title = "CNN Money: Gas, diesel keep up record run (AAA, 4.114 dollars, 17 July 2008)", url = "https://money.cnn.com/2008/07/17/news/economy/gasoline/index.htm" },
		{ title = "CBS News (AP): For auto sector, brakes gave out in 2008 (drivers dumping trucks and SUVs, banks afraid to lend, 31 Dec 2008)", url = "https://www.cbsnews.com/news/for-auto-sector-brakes-gave-out-in-2008" },
		{ title = "Bankruptcy of Lehman Brothers (Wikipedia: 15 Sep 2008, the global financial crisis)", url = "https://en.wikipedia.org/wiki/Bankruptcy_of_Lehman_Brothers" },
		{ title = "US DOT press release DOT 126-09, 20 Aug 2009: Secretary LaHood announces wind down to hugely popular CARS program (\"the cash for clunkers program\"; NHTSA CARS archive via UNT Web Archive)", url = "https://webarchive.library.unt.edu/web/20120916060354/http://www.nhtsa.gov/CARS-archive/official-information/August20PR.pdf" },
	},
}

N[2010] = {
	title = { ja = "292%の関税", en = "A 292% tariff" },
	impacts = {
		vehicles = {
			ja = {
				"2010年: 長春3000形（トラム、電気、70 km/h、旅客 60）",
				"2010年: 販売終了 — 北京BK670、カプ アルコナ、EMD SD40-2、いすゞ・BU10P、MAN 19.304、メルセデス・ベンツ O303、メトロライナー、NoHAB AA16",
				"2011年: スホーイ・スーパージェット 100（飛行機、870 km/h、旅客 40）",
				"2011年: 販売終了 — メリディアン・フェリー",
				"2012年: 販売終了 — TGV PSE",
				"2013年: エアバス・カナダ A220（飛行機、830 km/h、旅客 45） — 時代背景の C シリーズは、のちにこの名に改められた",
				"2013年: エアバス H225 スーパーピューマ（ヘリコプター、288 km/h、旅客 12）",
				"2013年: ES1 ラストチカ（電車、電気、160 km/h）",
				"2013年: ルイーズ・デイマン（船、30 km/h、貨物 400）",
				"2013年: MS ディアマント（船、45 km/h、旅客 70）",
				"2014年: FAW Jiefang J6P（トラック、内燃、120 km/h、貨物 40）",
				"2014年: Moscow Vityaz M（トラム、電気、70 km/h、旅客 37）",
				"2014年: RABe 502 Twindexx（電車、電気、200 km/h）",
				"2015年: ヴァーゴ曳航船（船、40 km/h、商品 400）",
				"2015年: 販売終了 — 中国国鉄 DF5形、DUEWAG Typ N8C、EMD AEM-7、インターシティ 125、イタリア国鉄 ETR 450形、トロント CRLV",
				"2016年: 復興号（電車、電気、350 km/h）",
				"2017年: 珠海 GTQ（バス、電気、60 km/h、旅客 30） — バニラで最初の電気のバス",
				"2017年: 販売終了 — シコルスキーS-64スカイクレーン",
				"2018年: CAF ウルボス 3（トラム、電気、70 km/h、旅客 43）",
				"2018年: シュタッドラー ユーロデュアル（機関車、電気、160 km/h）",
				"2019年: メルセデス・ベンツ eシターロ（バス、電気、70 km/h、旅客 20）",
			},
			en = {
				"2010: Changchun 3000 (tram, electric, 70 km/h, 60 passengers)",
				"2010: off sale — Beijing BK670, Cap Arkona, EMD SD40-2, Isuzu BU10P, MAN 19.304, Mercedes-Benz O303, Metroliner, NoHAB AA16",
				"2011: Sukhoi Superjet 100 (aircraft, 870 km/h, 40 passengers)",
				"2011: off sale — Meridian Ferry",
				"2012: off sale — TGV PSE",
				"2013: Airbus Canada A220 (aircraft, 830 km/h, 45 passengers) — the C Series of the background, later renamed",
				"2013: Airbus H225 Super Puma (helicopter, 288 km/h, 12 passengers)",
				"2013: ES1 Lastochka (electric train set, electric, 160 km/h)",
				"2013: Luise Deymann (ship, 30 km/h, 400 cargo)",
				"2013: MS Diamant (ship, 45 km/h, 70 passengers)",
				"2014: FAW Jiefang J6P (truck, combustion, 120 km/h, 40 cargo)",
				"2014: Moscow Vityaz M (tram, electric, 70 km/h, 37 passengers)",
				"2014: RABe 502 Twindexx (electric train set, electric, 200 km/h)",
				"2015: Virgo Towboat (ship, 40 km/h, 400 goods)",
				"2015: off sale — Chinese Class DF5, DUEWAG Typ N8C, EMD AEM-7, Inter-City 125, Italian Class ETR 450, Toronto CRLV",
				"2016: Fuxing Hao (electric train set, electric, 350 km/h)",
				"2017: Zuhai GTQ (bus, electric, 60 km/h, 30 passengers) — vanilla's first electric bus",
				"2017: off sale — Sikorsky S-64 Skycrane",
				"2018: CAF Urbos 3 (tram, electric, 70 km/h, 43 passengers)",
				"2018: Stadler Eurodual (locomotive, electric, 160 km/h)",
				"2019: Mercedes-Benz eCitaro (bus, electric, 70 km/h, 20 passengers)",
			},
		},
		systems = {
			ja = {},
			en = {},
		},
	},
	background = {
		ja = "カナダの航空機メーカー、ボンバルディアの新しい小型旅客機Cシリーズは、開発の遅れと費用のふくらみに苦しんでいました。2015年10月にはケベック州の政府が10億カナダドルを出して事業を支え、2016年1月にはユナイテッド航空が、Cシリーズではなく、米国の航空機メーカー、ボーイングの737-700を選んでいました。ボーイングはこの取引で大幅な値引きをしたと報じられました。2016年4月28日、米国のデルタ航空がそのCシリーズ（CS100）を75機注文しました。2017年4月27日、ボーイングは、1機の製造に3,320万ドルかかる機体を1,960万ドルで売るのはダンピングだとして、米国政府に訴えました。安いCシリーズが、737のいちばん小さい型の市場を奪うという主張でした。9月26日、米国商務省は仮の判断で、高い関税をかける構えを示しました。追い詰められたボンバルディアは10月16日、欧州のエアバスと手を組み、エアバスがお金を払わずにCシリーズの事業の50.01%を引き受けると発表しました。米国のエアバスの工場で組み立てれば、関税を避けられる見込みもありましたが、両社の社長はそれが狙いではないと語りました。12月20日、商務省は合わせて292%の関税をかけるという最終の判断を下しました。ところが2018年1月26日、米国国際貿易委員会（ITC）の委員4人は全会一致で米国の産業に損害はないと判断し、関税はかけられませんでした。のちに公表された理由では、デルタの注文でボーイングは売り上げを何も失っていないとされました。機体は2018年7月10日にエアバスA220と名前を変え、2019年8月5日からは米国アラバマ州モビールの工場でも造られるようになりました。ボーイングの訴えに追い詰められた末に、Cシリーズは、ボーイングと世界の市場を二分するライバル、エアバスの機体になったのでした。",
		en = "The C Series, a new small airliner by the Canadian maker Bombardier, was struggling with delays and rising costs. In October 2015 the government of Quebec put in a billion Canadian dollars to keep the programme going, and in January 2016 United Airlines had chosen, instead of the C Series, the 737-700 of the American aircraft maker Boeing, which was reported to have given a steep discount on the deal. On 28 April 2016 Delta Air Lines of the United States ordered 75 of the C Series (CS100). On 27 April 2017 Boeing complained to the US government that Bombardier was dumping: selling at 19.6 million dollars an aircraft that cost 33.2 million to build. Its argument was that the cheap C Series would take the market for the smallest version of the 737. On 26 September the Department of Commerce, in a preliminary ruling, signalled that it would impose heavy duties. Under pressure, Bombardier turned on 16 October to Europe's Airbus, announcing that Airbus would take 50.01% of the C Series business without paying any money. Assembling the aircraft at Airbus's plant in the United States might also get round the duties, but the heads of both companies said that this was not the aim. On 20 December the Department of Commerce made its final ruling, duties of 292% in all. Then on 26 January 2018 the four members of the US International Trade Commission (ITC) found unanimously that American industry had not been harmed, and no duties were imposed; the reasons, published later, said Boeing had lost no sales over the Delta order. On 10 July 2018 the aircraft was renamed the Airbus A220, and from 5 August 2019 it was also built at a plant in Mobile, Alabama. In the end, the C Series that Boeing's complaint had driven into a corner became an aircraft of Airbus, the rival with which Boeing shares the world market.",
	},
	button = { ja = "関税は払わない", en = "We will not pay those tariffs." },
	buttonTooltip = { ja = "Cシリーズへの関税について、デルタ航空のエド・バスティアン CEO の言葉（2017年10月11日）", en = "Delta CEO Ed Bastian on the C Series duties, 11 October 2017" },
	image = "hummer_age_of_mobility::/features/era_and_region/art/north_america_2010.tga",
	imageCredit = { ja = "2016年4月29日、デルタ航空の発注の翌日、アトランタで公開された CS100。写真：Edward Russell、CC BY 2.0（16:9 に切り抜き・縮小）", en = "The CS100 shown in Atlanta the day after Delta's order, 29 April 2016. Photo: Edward Russell, CC BY 2.0 (cropped to 16:9 and resized)" },
	sources = {
		{ title = "Airbus A220 (Wikipedia: delays and cost overruns, Quebec's 1 billion Canadian dollars in Oct 2015, United's 737-700 in Jan 2016, Delta order, Boeing petition, preliminary ruling 26 Sep 2017, 292%, Airbus 50.01% for no money, tariffs and the CEOs' denial, ITC 26 Jan 2018, renamed, Mobile)", url = "https://en.wikipedia.org/wiki/Airbus_A220" },
		{ title = "Canadian Manufacturing (Canadian Press): Boeing claims Bombardier dumped CSeries jet (28 Apr 2017, competes with the 737-700 and 737 MAX 7)", url = "https://canadianmanufacturing.com/technology/boeing-claims-bombardier-dumped-cseries-jet-market-blasts-predatory-pricing-191732" },
		{ title = "Law360: ITC says Delta's Bombardier order didn't harm Boeing (15 Feb 2018, \"Boeing lost no sales or revenues\", 4-0 vote)", url = "https://www.cov.com/-/media/files/corporate/publications/2018/02/itc_says_deltas_bombardier_order_didnt_harm_boeing.pdf" },
		{ title = "CNBC, 11 Oct 2017: Delta CEO: 'We will not pay those tariffs' on Bombardier jets (duties of close to 300 percent, at least 75 C Series)", url = "https://www.cnbc.com/2017/10/11/delta-will-take-delivery-of-the-bombardier-jets-wont-pay-tariff.html" },
	},
}

N[2020] = {
	title = { ja = "次世代アセラ", en = "The NextGen Acela" },
	impacts = {
		vehicles = {
			ja = {
				"2020年: メルセデス・ベンツ・アーバン・イートラック（トラック、電気、80 km/h、貨物 18） — バニラで最初の電気のトラック",
				"2020年: 販売終了 — 韶山4G、コンベア CV-990 コロナド、ICE 1、いすゞ・エルフ TLD20、Kenworth K100E、MAN SL 192、メルセデス・ベンツ O405 G、サンクトペテルブルク市電 LVS-86形、トラ・コースター・シップ",
				"2022年: スタッドラー シティリンク（トラム、電気、90 km/h、旅客 50）",
				"2023年: GHL 大分ホーバークラフト（船、100 km/h、旅客 80）",
				"2024年: Rivian EDV（トラック、電気、70 km/h、貨物 8）",
				"2024年: スタッドラー TINA（トラム、電気、80 km/h、旅客 60）",
				"2025年: アヴェリア・リバティ（電車、電気、260 km/h） — 時代背景の新しいアセラ",
				"2025年: ランピーニ エルトロン（バス、電気、80 km/h、旅客 12）",
				"2025年: 販売終了 — ベル 206 ロングレンジャー、Chevrolet C60、中国国鉄 DF4B形、日本国鉄 EF66形",
				"2029年: 金龍客車 メリーコンボ（バス、電気、120 km/h、旅客 22）",
			},
			en = {
				"2020: Mercedes-Benz Urban eTruck (truck, electric, 80 km/h, 18 cargo) — vanilla's first electric truck",
				"2020: off sale — Chinese Class SS4G, Convair CV 990 Coronado, ICE 1, Isuzu Elf TLD20, Kenworth K100E, MAN SL 192, Mercedes-Benz O405 G, St.Petersburg LVS-86, Tora Coaster Ship",
				"2022: Stadler Citylink (tram, electric, 90 km/h, 50 passengers)",
				"2023: GHL Oita Hovercraft (ship, 100 km/h, 80 passengers)",
				"2024: Rivian EDV (truck, electric, 70 km/h, 8 cargo)",
				"2024: Stadler TINA (tram, electric, 80 km/h, 60 passengers)",
				"2025: Avelia Liberty (electric train set, electric, 260 km/h) — the new Acela of the background",
				"2025: Rampini Eltron (bus, electric, 80 km/h, 12 passengers)",
				"2025: off sale — Bell 206 Long Ranger, Chevrolet C60, Chinese Class DF4B, Japanese Class EF66",
				"2029: King Long Merry Combo (bus, electric, 120 km/h, 22 passengers)",
			},
		},
		systems = {
			ja = {},
			en = {},
		},
	},
	background = {
		ja = "2021年11月15日、ジョー・バイデン大統領は総額約1.2兆ドルのインフラ投資雇用法に署名しました。鉄道には5年で660億ドルが充てられ、1971年に全米の旅客列車を運ぶ公社アムトラックが生まれてから最大の旅客鉄道への投資になりました。北東回廊では、そのころ新しい高速列車の試験が続いていました。アムトラックは、フランスの車両メーカー、アルストムに新しい“アセラ”（アヴェリア・リバティ）を28編成注文し、その代金に運輸省から24億ドルの融資を受けていました。当初は2022年に営業運転に入るはずでしたが、高速運転を前提にしていない古い線路との相性の問題に加え、2023年には監察官の報告で窓ガラスがひとりでに割れる不具合が明らかになり、コンピューターの模擬試験には13回失敗して、合格は2024年1月でした。2025年8月28日、最初の5編成がようやく営業運転を始め、それまで時速150マイル（約240km）だった区間を時速約160マイル（約257km）で走りました。1編成の定員も25%増えて、386人になりました。鉄道にお金を注ぐだけでなく、車の使い方そのものを変える試みも始まりました。2025年1月5日、ニューヨークでは、マンハッタンの中心部に入る車から料金を取る渋滞料金が始まりました。渋滞を減らし、その収入で地下鉄やバスを直すための仕組みでした。乗用車は昼間9ドルでした。州の発表によれば、1年目に中心部に入った車は平均で11%、合わせて2,700万台減り、料金の純収入は5億5,000万ドルを超える見込みでした。",
		en = "On 15 November 2021 President Joe Biden signed the Infrastructure Investment and Jobs Act, about 1.2 trillion dollars in all, with 66 billion for rail over five years, the largest investment in passenger rail since Amtrak, the national passenger railway, was created in 1971. On the Northeast Corridor, new high-speed trains were then in testing. Amtrak had ordered 28 new Acela trains (the Avelia Liberty) from the French maker Alstom, paying for them with a 2.4-billion-dollar loan from the Department of Transportation. They were meant to enter service in 2022, but besides problems with old track never built for high speed, a 2023 inspector general's report found windows cracking by themselves, and the trains failed computer simulations thirteen times before passing in January 2024. On 28 August 2025 the first five finally entered service, running at about 160 mph (about 257 km/h) on stretches where the limit had been 150 mph (about 240 km/h), and each train could carry 25% more passengers, 386 in all. Besides pouring money into the railways, attempts began to change how cars themselves were used. On 5 January 2025 New York began charging cars that drove into the centre of Manhattan, congestion pricing, meant to cut the traffic and pay for repairs to the subway and buses; a car paid 9 dollars by day. By the state's account, in the first year the vehicles entering the zone fell by 11% on average, a drop of 27 million in all, and the toll was expected to bring in more than 550 million dollars net.",
	},
	button = { ja = "アメリカが、また動き出す", en = "America is moving again." },
	buttonTooltip = { ja = "インフラ投資雇用法の署名式でのバイデン大統領の言葉（2021年11月15日）", en = "Joe Biden signing the Infrastructure Investment and Jobs Act, 15 November 2021" },
	image = "hummer_age_of_mobility::/features/era_and_region/art/north_america_2020.tga",
	imageCredit = { ja = "2025年8月28日、営業初日にボストンを発車する次世代アセラ。写真：4300streetcar、CC BY 4.0（16:9 に切り抜き・縮小）", en = "The new Acela leaving Boston on its first day in service, 28 August 2025. Photo: 4300streetcar, CC BY 4.0 (cropped to 16:9 and resized)" },
	sources = {
		{ title = "Infrastructure Investment and Jobs Act (Wikipedia: 15 Nov 2021, 1.2 trillion, 66 billion for rail, largest since Amtrak's creation in 1971)", url = "https://en.wikipedia.org/wiki/Infrastructure_Investment_and_Jobs_Act" },
		{ title = "Avelia Liberty (Wikipedia: 28 trains, 2.4 billion loan, 2022 plan, windows, 13 failed simulations, 28 Aug 2025, 160 mph where 150 before, 25% more seats, 386 passengers)", url = "https://en.wikipedia.org/wiki/Avelia_Liberty" },
		{ title = "Congestion pricing in New York City (Wikipedia: 5 Jan 2025, 9 dollars, less congestion and money for subway, bus and rail repairs)", url = "https://en.wikipedia.org/wiki/Congestion_pricing_in_New_York_City" },
		{ title = "New York State: first anniversary of congestion pricing (27 million fewer vehicles, 11%, 550 million dollars)", url = "https://www.governor.ny.gov/news/less-traffic-better-transit-its-first-anniversary-governor-hochul-celebrates-transformational" },
		{ title = "The White House (archived): Remarks by President Biden at signing of H.R. 3684, the Infrastructure Investment and Jobs Act (15 Nov 2021: \"America is moving again, and your life is going to change for the better\")", url = "https://bidenwhitehouse.archives.gov/briefing-room/speeches-remarks/2021/11/15/remarks-by-president-biden-at-signing-of-h-r-3684-the-infrastructure-investment-and-jobs-act/" },
	},
}

N[2030] = {
	title = { ja = "見通し：電気のトラック、運転手のいないトラック", en = "Outlook: electric trucks, driverless trucks" },
	impacts = {
		vehicles = {
			ja = {
				"2030年: 連結式貨物トラム（トラム、電気、100 km/h、貨物 80）",
				"2030年: 次世代 VTOL（ヘリコプター、610 km/h、旅客 14）",
				"2030年: テスラ セミ（トラック、電気、120 km/h、貨物 40）",
				"2030年: ヤラ・ビルケランド（船、42 km/h、商品 640）",
				"2030年: 販売終了 — シュコダ 10 T",
				"2035年: ソーラーシャトル（船、30 km/h、旅客 20）",
				"2035年: 販売終了 — タトラ T4（有蓋・ばら積み・ステーク付き・タンク）",
			},
			en = {
				"2030: Articulated Cargo Tram (tram, electric, 100 km/h, 80 cargo)",
				"2030: NextGen VTOL (helicopter, 610 km/h, 14 passengers)",
				"2030: Tesla Semi (truck, electric, 120 km/h, 40 cargo)",
				"2030: Yara Birkeland (ship, 42 km/h, 640 goods)",
				"2030: off sale — Skoda 10 T",
				"2035: Solar Shuttle (ship, 30 km/h, 20 passengers)",
				"2035: off sale — Tatra T4 (Box, Bulk, Stakes, Tank)",
			},
		},
		systems = {
			ja = {},
			en = {},
		},
	},
	background = {
		ja = "1950年代に造られ始めた州間高速道路は、米国のトラック輸送を大きく伸ばしました。それから70年、そのトラックが、また大きく変わろうとしていました。2017年11月、電気自動車の会社テスラは、電気で走る大型トラック、セミを発表し、2019年に生産を始めると約束しました。予告された値段は18万ドルでした。けれども生産は何度も延び、手作りの初期の車両が飲料会社ペプシコに届いたのは2022年の末でした。2026年4月、ネバダ州スパークスに建てたセミ専用の工場で、量産ラインから1台目の車両が完成し、9月24日に量産が正式に始まりました。テスラは、この工場で1年に5万台を造れると発表していました。セミは総重量8万2,000ポンド（約37トン）で、標準型は325マイル（約520km）、長距離型は500マイル（約800km）を走ることができ、専用の充電器メガチャージャーを使えば、30分で航続距離の60%分まで充電できました。長距離型の値段は29万ドルと報じられ、予告より6割ほど高くなっていました。一方テキサス州では、それより前から、運転手のいないトラックが営業運行に乗り出していました。2025年5月1日、自動運転の会社オーロラは、州間高速道路45号線のダラス〜ヒューストンで、運転手のいない大型トラックによる営業運行を始めたと発表し、米国で初めてだとしました。顧客は貨物仲介の Uber Freight と運送会社ハーシュバックでした。共同創業者で CEO のクリス・アームソンは初便の後部座席に乗り、「一生に一度の名誉でした」と語りました。ところが数週間後、トラックを造る PACCAR の求めで、運転には関わらない観察役の社員が運転席に戻りました。それでもオーロラは2026年2月までに路線を広げ、7月22日には、運転席に誰も乗らなくてよい第2世代のトラックを走らせ始めました。人間の運転手は1日に運転できる時間が規則で限られていましたが、無人のトラックにはその上限がなく、約1,000マイル（約1,600km）のフォートワース〜フェニックスでは輸送時間がほぼ半分に縮まると、オーロラは説明していました。2026年の時点で、北米の2030年代は、排ガスを出さないトラックと、休まずに夜通し走れる無人のトラックが、州間高速道路を行き交う時代になると見込まれていました。",
		en = "The Interstate Highways, begun in the 1950s, had given American trucking a huge boost. Seventy years on, the trucks were about to change again. In November 2017 the electric car maker Tesla unveiled the Semi, an electric heavy truck, promising production in 2019 at an advertised price of 180,000 dollars. Production slipped again and again, and the first hand-built trucks reached the drinks company PepsiCo only at the end of 2022. In April 2026 the first truck rolled off the high-volume line at a factory built for the Semi in Sparks, Nevada, and on 24 September volume production officially began. Tesla said the factory could build 50,000 trucks a year. At a gross weight of 82,000 pounds (about 37 tonnes) the Semi could go 325 miles (about 520 km) in standard form and 500 miles (about 800 km) in long-range form, and at one of its Megachargers it could get 60% of its range back in 30 minutes. The long-range truck was reported to cost 290,000 dollars, about 60% more than the advertised price. Meanwhile in Texas, trucks without drivers had already been setting out to haul freight for pay. On 1 May 2025 the self-driving company Aurora announced that it had begun commercial service with driverless heavy trucks on Interstate 45 between Dallas and Houston, what it called the first in the United States, for the freight broker Uber Freight and the carrier Hirschbach. Co-founder and CEO Chris Urmson rode in the back seat on the first trip: \"an honor of a lifetime\". A few weeks later, though, at the request of the truck maker PACCAR, an observer who took no part in the driving went back into the cab. Aurora kept adding routes all the same through February 2026, and on 22 July it began running a second generation of trucks that needed no one in the cab. Human drivers were limited by law in how many hours a day they could drive; a driverless truck had no such limit, and on the roughly 1,000-mile (about 1,600 km) run from Fort Worth to Phoenix, Aurora said, it could cut transit times nearly in half. As of 2026, North America's 2030s were expected to be a decade when trucks with no exhaust and driverless trucks that could run through the night without a break shared the Interstates.",
	},
	button = { ja = "人の限界を超える物流の時代が、やってきた", en = "The era of superhuman logistics has arrived." },
	buttonTooltip = { ja = "2026年2月、運転手のいないトラックの路線を広げたときの、オーロラの共同創業者で CEO のクリス・アームソンの言葉", en = "Chris Urmson, Aurora's co-founder and CEO, on expanding its driverless network, February 2026" },
	image = "hummer_age_of_mobility::/features/era_and_region/art/north_america_2030.tga",
	imageCredit = { ja = "AI 生成のイメージ（実際の写真ではありません）", en = "AI-generated image (not a real photograph)" },
	sources = {
		{ title = "Electrek: Tesla Semi volume production launch (25 Sep 2026: Sparks, Nevada, 50,000 a year, 325/500 miles at 82,000 lbs, 60% in 30 min, $260,000-$290,000 vs $180,000 in 2017, production promised for 2019, PepsiCo late 2022, first truck off the line in April)", url = "https://electrek.co/2026/09/25/tesla-semi-volume-production-launch-nevada-factory/" },
		{ title = "Dallas Innovates: Aurora launches fully driverless trucking deliveries between Dallas and Houston (1 May 2025: I-45, Uber Freight, Hirschbach, Urmson \"an honor of a lifetime\")", url = "https://dallasinnovates.com/in-u-s-first-aurora-launches-fully-driverless-trucking-deliveries-between-dallas-and-houston/" },
		{ title = "TTNews: Aurora launches second-gen truck (22 Jul 2026: International LT, no human in the cab; PACCAR asked for an observer back in the cab a couple of weeks after the May 2025 debut)", url = "https://www.ttnews.com/articles/aurora-second-gen-truck" },
		{ title = "Aurora via Phoenix Chamber: driverless network to Phoenix (26 Feb 2026: about 1,000-mile Fort Worth-Phoenix lane beyond hours-of-service limits, nearly half the transit time, over 200 driverless trucks by year end, Urmson \"the era of superhuman logistics has arrived\")", url = "https://phoenixchamber.com/2026/02/26/aurora-triples-driverless-network-to-10-routes-and-prepares-to-expand-across-u-s-sun-belt/" },
	},
}


-- Japan: as North America.
M.decades.japan = {}
local J = M.decades.japan


J[1900] = {
	title = { ja = "鉄道を国のものに", en = "The railways for the nation" },
	impacts = {
		vehicles = {
			ja = {
				"1900年: 販売終了 — ロシア鉄道 Class V Type 1",
				"1901年: Ce 2/2 SchSt（トラム、電気、40 km/h、旅客 21）",
				"1902年: Dux（バス、内燃、30 km/h、旅客 5）",
				"1903年: 販売終了 — D 1/3",
				"1905年: ロベサント（バス、蒸気、25 km/h、旅客 6） — バニラで最初の蒸気のバス",
				"1905年: 蒸気トラック（トラック、蒸気、25 km/h、貨物 10） — バニラで最初の蒸気のトラック",
				"1905年: 販売終了 — アメリカ製四輪馬車、路面馬車、四輪馬車、トロイカ",
				"1906年: 4-4-2 アトランティック（機関車、蒸気、100 km/h）",
				"1906年: ロシア鉄道 Class SCH（機関車、蒸気、75 km/h）",
				"1907年: 樽付き馬車（トラック、馬、20 km/h、貨物 10）",
				"1907年: 販売終了 — ヨーロッパの四輪馬車、ロシア鉄道 Class T Type 1、Stagecoach",
				"1908年: 販売終了 — 4-4-0 The General",
				"1909年: Gaggenau C40（バス、内燃、40 km/h、旅客 8）",
			},
			en = {
				"1900: off sale — Russian Class V Type 1",
				"1901: Ce 2/2 SchSt (tram, electric, 40 km/h, 21 passengers)",
				"1902: Dux (bus, combustion, 30 km/h, 5 passengers)",
				"1903: off sale — D 1/3",
				"1905: L'Obéissante (bus, steam, 25 km/h, 6 passengers) — vanilla's first steam bus",
				"1905: Steam Truck (truck, steam, 25 km/h, 10 cargo) — vanilla's first steam truck",
				"1905: off sale — American Horse-Drawn Carriage, Horse-Drawn Streetcar, Horse-drawn Carriage, Troika",
				"1906: 4-4-2 Atlantic (locomotive, steam, 100 km/h)",
				"1906: Russian Class SCH (locomotive, steam, 75 km/h)",
				"1907: Horse Carriage with Barrels (truck, horse, 20 km/h, 10 cargo)",
				"1907: off sale — European Horse-Drawn Carriage, Russian Class T Type 1, Stagecoach",
				"1908: off sale — 4-4-0 The General",
				"1909: Gaggenau C40 (bus, combustion, 40 km/h, 8 passengers)",
			},
		},
		systems = {
			ja = {},
			en = {},
		},
	},
	background = {
		ja = "1900年代の初め、日本の鉄道は、国の官設鉄道と、日本鉄道や山陽鉄道、九州鉄道などの大きな私鉄が入り混じって走っていました。1905年まで続いた日露戦争の経験から、政府には、私鉄を買い取って国の手にまとめ、軍の輸送を一つの手で動かしたいという考えがありました。私鉄の株主への報告から軍の機密が漏れることや、外国の資本が主な私鉄の株を握り、いざというとき軍の輸送を拒むことも心配されました。日露戦争の外国からの借金を、低い利子のものに借り換えるための担保にするという狙いもありました。しかし、反対の声も上がりました。鉄道は民間に任せるべきだと考える実業家の渋沢栄一や、のちの首相の高橋是清らが異を唱え、閣内でただ一人国有化に反対した外務大臣の加藤高明は、1906年3月3日に外務大臣を辞任しました。それでも同じ月の31日、鉄道国有法が公布されました。法律にもとづいて、1906年から翌年にかけて17の私鉄が国に買収されました。その線路は合わせて約4,500kmに及び、買い取りの額は合わせて約4億8千万円でした。官設鉄道の線路は約2,600kmから約7,100kmへと3倍近くに伸び、日本の幹線の鉄道のほとんどが国有となりました。",
		en = "In the early 1900s Japan's railways were run partly by the state and partly by large private companies such as the Nippon Railway, the Sanyo Railway and the Kyushu Railway. The Russo-Japanese War, which lasted until 1905, had taught the government to want the private lines bought up and military transport run by one authority. It also feared that army secrets might leak through the companies' reports to their shareholders, and that foreign capital might buy up the main lines and refuse to carry troops in a crisis. The railways were also to serve as security for refinancing the foreign war loans at lower interest. There was opposition: the businessman Shibusawa Eiichi, who held that railways should be left to private enterprise, and Takahashi Korekiyo, later prime minister, were against it, and the Foreign Minister Kato Takaaki, the only member of the cabinet to oppose nationalisation, resigned on 3 March 1906. Even so, on the 31st of that month the Railway Nationalisation Act was promulgated. Under the act seventeen private railways were bought in 1906 and 1907, about 4,500 km of line in all, for about 480 million yen. The state lines grew nearly threefold, from about 2,600 km to about 7,100 km, and almost all of Japan's trunk railways became the nation's.",
	},
	button = { ja = "加藤外相、独り国有に反対", en = "Foreign Minister Kato alone says no" },
	buttonTooltip = { ja = "1906年3月2日の『東京朝日新聞』の見出し「加藤外相独り国有に反対」より。加藤高明は翌日、外務大臣を辞めた", en = "From a Tokyo Asahi Shimbun headline, 2 March 1906. Kato Takaaki resigned as foreign minister the next day." },
	image = "hummer_age_of_mobility::/features/era_and_region/art/japan_1900.tga",
	imageCredit = { ja = "日本鉄道の起点だった上野停車場（1912年発行『日本写真帖』より）。写真：撮影者不明（国立国会図書館）、パブリックドメイン", en = "Ueno station, the Nippon Railway's terminus (from Nihon Shashincho, 1912). Photographer unknown (National Diet Library), public domain" },
	sources = {
		{ title = "鉄道国有法 (Wikipedia: 公布・理由・買収17社と延長と価格（表の合計 479,323千円）・反対者（渋沢の民営論、「加藤外相独り国有に反対」）・2,600km→7,100km)", url = "https://ja.wikipedia.org/wiki/%E9%89%84%E9%81%93%E5%9B%BD%E6%9C%89%E6%B3%95" },
		{ title = "新聞集成明治編年史 第13巻（林泉社、1940年）: 「加藤外相独り国有に反対」〔3月2日 東京朝日〕、「加藤外相去る」〔3月3日 東京朝日: 「昨夕愈々辞表を提出したり」〕、官報 明治39年3月3日 外務大臣 加藤高明 依願免本官（国立国会図書館デジタルコレクション）", url = "https://dl.ndl.go.jp/pid/1920436/1/51" },
	},
}

J[1910] = {
	title = { ja = "赤れんがの東京駅", en = "Tokyo Station in red brick" },
	impacts = {
		vehicles = {
			ja = {
				"1910年: AEG動力車（トラム、電気、25 km/h、旅客 11）",
				"1910年: PS トリリウム（船、20 km/h、旅客 50）",
				"1910年: ロシア鉄道 Class S（機関車、蒸気、115 km/h）",
				"1910年: シドニー市電 24形（トラム、電気、35 km/h、貨物 10）",
				"1910年: 販売終了 — Borsig、小型馬車、Wilhelm I",
				"1912年: Benz 3-Ton（トラック、内燃、30 km/h、貨物 12）",
				"1913年: 郵便バス ET 13（バス、内燃、30 km/h、旅客 8）",
				"1913年: シャフハウゼン（船、32 km/h、旅客 66）",
				"1913年: 販売終了 — ロシア鉄道 Class GV",
				"1914年: バーデン クラス VI c（機関車、蒸気、90 km/h）",
				"1915年: ロシア鉄道 Class YE（機関車、蒸気、70 km/h）",
				"1915年: スターンウィーラー（船、20 km/h、旅客 30、貨物 56）",
				"1915年: 販売終了 — ドロシュキー、鉄道馬車",
				"1916年: Mack AC（トラック、内燃、30 km/h、貨物 12）",
				"1918年: 中国国鉄 JF1形（機関車、蒸気、80 km/h）",
				"1919年: ダイムラー デッキ席車（バス、内燃、35 km/h、旅客 12）",
			},
			en = {
				"1910: AEG Motor Car (tram, electric, 25 km/h, 11 passengers)",
				"1910: PS Trillium (ship, 20 km/h, 50 passengers)",
				"1910: Russian Class S (locomotive, steam, 115 km/h)",
				"1910: Sydney 24s Motor Car (tram, electric, 35 km/h, 10 cargo)",
				"1910: off sale — Borsig, Small Horse Carriage, Wilhelm I",
				"1912: Benz 3-Ton (truck, combustion, 30 km/h, 12 cargo)",
				"1913: Postbus ET 13 (bus, combustion, 30 km/h, 8 passengers)",
				"1913: Schaffhausen (ship, 32 km/h, 66 passengers)",
				"1913: off sale — Russian Class GV",
				"1914: Baden Class VI c (locomotive, steam, 90 km/h)",
				"1915: Russian Class YE (locomotive, steam, 70 km/h)",
				"1915: Sternwheeler (ship, 20 km/h, 30 passengers, 56 cargo)",
				"1915: off sale — Droshky, Horse Tram",
				"1916: Mack AC (truck, combustion, 30 km/h, 12 cargo)",
				"1918: Chinese Class JF1 (locomotive, steam, 80 km/h)",
				"1919: Daimler Deck Seat Car (bus, combustion, 35 km/h, 12 passengers)",
			},
		},
		systems = {
			ja = {},
			en = {},
		},
	},
	background = {
		ja = "1914年7月、欧州で第一次世界大戦が始まると、日本は日英同盟を理由にドイツに宣戦し、ドイツが中国に持っていた港町青島を攻めて、11月に攻略しました。青島の攻略から間もない12月18日、東京の丸の内で、新しい中央駅、東京駅の開業の式が開かれました。設計は、日本の近代建築を切り開いた建築家の辰野金吾と葛西萬司で、赤れんがの駅舎は長さ約330メートルありました。式は、青島の戦いを指揮した陸軍の神尾光臣中将が凱旋し、皇居に向かう催しに合わせて開かれ、大隈重信首相が演説しました。12月20日に駅は開業し、東海道本線の起点は新橋から東京に移りました。ところが、開業の日に来賓を乗せて東京と横浜のあいだを走った京浜線の新しい電車は、車両の重さで線路の土台が沈み、パンタグラフが架線から外れて立ち往生してしまいました。翌日、鉄道院の総裁の仙石貢は、新聞に謝罪の広告を出しました。準備が足りないまま開業を急いだ京浜線の電車は、その後も故障が続き、12月26日から、いったん運転を見合わせることになりました。試運転を重ねて、ようやく運転を再開したのは、翌1915年5月10日のことでした。",
		en = "When the First World War broke out in Europe in July 1914, Japan declared war on Germany under its alliance with Britain, attacked Germany's port of Tsingtao (Qingdao) in China and took it in November. On 18 December, soon after the fall of Tsingtao, a ceremony opened Tokyo's new central station at Marunouchi. It was designed by Tatsuno Kingo, the architect who had pioneered modern building in Japan, with Kasai Manji, and its red-brick building was about 330 metres long. The ceremony was timed for the triumphal return of Lieutenant General Kamio Mitsuomi, who had commanded the army at Tsingtao, on his way to the Imperial Palace, and Prime Minister Okuma Shigenobu gave a speech. The station opened on 20 December, and the starting point of the Tokaido Main Line moved from Shimbashi to Tokyo. On opening day, though, the new Keihin Line electric train carrying guests between Tokyo and Yokohama sank the track bed under its weight, its pantograph slipped off the wire, and it was stranded. The next day Sengoku Mitsugu, president of the Railway Agency, placed an apology in the newspapers. Rushed into service before they were ready, the Keihin Line trains kept breaking down and were taken out of service for the time being on 26 December. Only after repeated trial runs did they run again, on 10 May 1915.",
	},
	button = { ja = "東京から、全国へ！", en = "From Tokyo to the whole country!" },
	image = "hummer_age_of_mobility::/features/era_and_region/art/japan_1910.tga",
	imageCredit = { ja = "1914年、完成した東京駅丸の内駅舎。写真：鉄道院（国立国会図書館）、パブリックドメイン", en = "Tokyo Station's Marunouchi building on completion, 1914. Photo: Railway Agency (National Diet Library), public domain" },
	sources = {
		{ title = "東京駅 (Wikipedia: 辰野金吾・葛西萬司、約330m、神尾光臣の凱旋、大隈重信)", url = "https://ja.wikipedia.org/wiki/%E6%9D%B1%E4%BA%AC%E9%A7%85" },
		{ title = "現代ビジネス: 東京駅開業の日（開業一番乗りの電車の立ち往生）", url = "https://gendai.media/articles/-/68918" },
		{ title = "京浜東北線 (Wikipedia: 1914年12月20日の開業日に来賓を乗せた電車が立ち往生、仙石貢総裁が翌21日に謝罪広告、準備不足、その後もトラブルが続き12月26日に運行休止、試運転を経て1915年5月10日に運行再開)", url = "https://ja.wikipedia.org/wiki/%E4%BA%AC%E6%B5%9C%E6%9D%B1%E5%8C%97%E7%B7%9A" },
		{ title = "JAF Mate: 12月18日 東京駅の開業記念日", url = "https://jafmate.jp/car/car_anniversary_20251218.html" },
		{ title = "しながわデジタルアーカイブ: 品川区の鉄道年表（『日本国有鉄道百年史』による。大正3.12.26 事故頻出のため品川・高島町間一時運転休止、大正4.5.10 品川・高島町間復旧）", url = "https://adeac.jp/shinagawa-city/texthtml/d000020/mp000020/ht001860" },
	},
}

J[1920] = {
	title = { ja = "震災と円太郎バス", en = "The earthquake and the Entaro buses" },
	impacts = {
		vehicles = {
			ja = {
				"1920年: ユンカース F.13 ヘルタ（飛行機、135 km/h、旅客 4） — バニラで最初の飛行機",
				"1920年: ニュルンベルクF形電動車（トラム、電気、35 km/h、旅客 12）",
				"1920年: レーティッシュ鉄道 Ge 2/2形（トラム、電気、40 km/h）",
				"1920年: 販売終了 — 馬車、プロイセン クラス T 3",
				"1921年: Ce 6/8 II クロコダイル（機関車、電気、90 km/h） — バニラで最初の電気の鉄道車両",
				"1921年: Schneider PB2（バス、内燃、35 km/h、旅客 9）",
				"1921年: 販売終了 — ロシア鉄道 Class B",
				"1922年: ヴィッカーズ J6860 ヴィクトリア（飛行機、150 km/h、貨物 8）",
				"1922年: 販売終了 — Ivan",
				"1924年: ACF M-300（気動車、ディーゼル、100 km/h） — バニラで最初のディーゼルの鉄道車両",
				"1924年: AMO F-15（トラック、内燃、40 km/h、貨物 12）",
				"1925年: フォッカー F VII A（飛行機、175 km/h、旅客 8）",
				"1925年: ソビエト路面電車 Xシリーズ（トラム、電気、40 km/h、貨物 13）",
				"1925年: テラノヴァ（船、30 km/h、貨物 200）",
				"1925年: イエロー コーチ モデル W（バス、内燃、40 km/h、旅客 10）",
				"1925年: 販売終了 — Stagecoach",
				"1926年: 販売終了 — 米国の路面馬車",
				"1927年: Ae 4/7（機関車、電気、100 km/h）",
				"1927年: Russian Class SU（機関車、蒸気、115 km/h）",
				"1927年: 販売終了 — BR 53 preuss. G 3、ロシア鉄道 Class PV",
				"1928年: フォード モデル 77（トラック、内燃、40 km/h、貨物 10）",
				"1928年: ゴータ車両製造 T1動力車（トラム、電気、60 km/h、旅客 14）",
			},
			en = {
				"1920: Junkers F 13 Herta (aircraft, 135 km/h, 4 passengers) — vanilla's first aircraft",
				"1920: Nuremberg F Motor Car (tram, electric, 35 km/h, 12 passengers)",
				"1920: Swiss Ge 2/2 (tram, electric, 40 km/h)",
				"1920: off sale — Horse Carriage, Prussian Class T 3",
				"1921: Ce 6/8 II Crocodile (locomotive, electric, 90 km/h) — vanilla's first electric rail vehicle",
				"1921: Schneider PB2 (bus, combustion, 35 km/h, 9 passengers)",
				"1921: off sale — Russian Class B",
				"1922: Vickers J6860 Victoria (aircraft, 150 km/h, 8 cargo)",
				"1922: off sale — Ivan ",
				"1924: ACF M-300 (diesel train set, diesel, 100 km/h) — vanilla's first diesel rail vehicle",
				"1924: AMO F-15 (truck, combustion, 40 km/h, 12 cargo)",
				"1925: Fokker F VII A (aircraft, 175 km/h, 8 passengers)",
				"1925: Russian X-Series (tram, electric, 40 km/h, 13 cargo)",
				"1925: Terra Nova (ship, 30 km/h, 200 cargo)",
				"1925: Yellow Coach Model W (bus, combustion, 40 km/h, 10 passengers)",
				"1925: off sale — Stagecoach",
				"1926: off sale — Horse-Drawn Streetcar USA",
				"1927: Ae 4/7 (locomotive, electric, 100 km/h)",
				"1927: Russian Class SU (locomotive, steam, 115 km/h)",
				"1927: off sale — BR 53 preuss. G 3, Russian Class PV",
				"1928: Ford Model 77 (truck, combustion, 40 km/h, 10 cargo)",
				"1928: Gotha T1 Motor Car (tram, electric, 60 km/h, 14 passengers)",
			},
		},
		systems = {
			ja = {},
			en = {},
		},
	},
	background = {
		ja = "1923年9月1日、正午の2分前、関東大震災が東京と横浜を襲いました。死者は約10万5千人、つぶれたり焼けたりした家は29万あまりにのぼりました。東京の足だった市電も壊滅的な被害を受け、1,800両近くあった車両のうち約780両が焼けて、復旧の見通しは立ちませんでした。そこで市電を走らせていた東京市電気局は、米国のフォード社からT型の貨物用の車台（TT型）を買い、それにバスの車体を載せることにしました。初めに1,000台を発注し、最終的に800台になりました。1924年1月18日、11人乗りのバスが巣鴨〜東京駅と中渋谷〜東京駅の2つの系統で運行を始めました。3月16日には、20の系統がすべて出そろいました。明治の乗合馬車は、落語家の4代目橘家圓太郎が高座で御者のラッパを吹いて人気を集めたことから“円太郎馬車”と呼ばれていました。小さなバスの乗り心地はその馬車並みにひどく、人々はからかって、このバスを“円太郎バス”と呼びました。それでも、市電が少しずつ復旧したあとも、満員の市電に困っていた市民はバスが残ることを望み、バスの運行は続けられ、のちの都営バスの始まりになりました。",
		en = "At two minutes to noon on 1 September 1923, the Great Kanto Earthquake struck Tokyo and Yokohama. About 105,000 people died, and more than 290,000 houses collapsed or burned. Tokyo's city trams, the city's main transport, were devastated: of nearly 1,800 cars, about 780 burned, and there was no telling when they would run again. So the city's Electric Bureau, which ran the trams, bought Ford's Model T truck chassis, the TT, from America and put bus bodies on them; 1,000 were ordered at first, and 800 in the end. On 18 January 1924 the eleven-seat buses began running on two routes, Sugamo-Tokyo Station and Naka-Shibuya-Tokyo Station, and all twenty routes were open by 16 March. The horse omnibuses of the Meiji era had been called \"Entaro carriages\" because the rakugo storyteller the fourth Tachibanaya Entaro had won fame by blowing a coachman's horn on stage. The little buses rode as roughly as those carriages, and people mocked them as \"Entaro buses\". Yet even as the tram service was restored, citizens tired of the packed trams wanted the buses kept, and they ran on, the beginning of what would become the Toei buses.",
	},
	button = { ja = "バスで、東京を立て直せ！", en = "Rebuild Tokyo, by bus!" },
	image = "hummer_age_of_mobility::/features/era_and_region/art/japan_1920.tga",
	imageCredit = { ja = "1923年、関東大震災で焼けた東京市電（神田橋交差点）。写真：台東区立図書館デジタルアーカイブ、CC BY 4.0（16:9 に切り抜き・縮小）", en = "A Tokyo tram burnt out in the Great Kanto Earthquake, Kandabashi, 1923. Photo: Taito City Library Digital Archive, CC BY 4.0 (cropped to 16:9 and resized)" },
	sources = {
		{ title = "内閣府 防災情報: 1923 関東大震災（正午2分前、死者105,385、全潰全焼流出家屋293,387）", url = "https://www.bousai.go.jp/kyoiku/kyokun/kyoukunnokeishou/rep/1923_kanto_daishinsai/index.html" },
		{ title = "内閣府 防災情報: 1923 関東大震災 報告書 第2編「鉄道と電力の復旧」（東京市電 保有1,795輌、車庫の類焼を含め779輌が失われた）", url = "https://www.bousai.go.jp/kyoiku/kyokun/kyoukunnokeishou/rep/1923_kanto_daishinsai_2/pdf/6_chap1-3.pdf" },
		{ title = "円太郎バス (Wikipedia: TT型シャーシ、1,000台→800台、11人乗り、名前の由来（ラッパの圓太郎）、乗り心地、市民が存続を希望、都営バスの源流)", url = "https://ja.wikipedia.org/wiki/%E5%86%86%E5%A4%AA%E9%83%8E%E3%83%90%E3%82%B9" },
		{ title = "たびこふれ: 円太郎バス（1924年1月18日、2系統）", url = "https://tabi-mag.jp/entarou-bus/" },
		{ title = "文化遺産オンライン: 円太郎バス（円太郎馬車をもじって「円太郎」「円太郎自動車」と揶揄された、乗り心地の悪さが不評）", url = "https://online.bunka.go.jp/heritages/detail/542658" },
	},
}

J[1930] = {
	title = { ja = "ふそうと木炭バス", en = "Fuso and the charcoal buses" },
	impacts = {
		vehicles = {
			ja = {
				"1930年: アルコ HH 600（機関車、ディーゼル、70 km/h）",
				"1930年: DL 3000 Witt（トラム、電気、30 km/h、旅客 19）",
				"1930年: フォード モデル AA（トラック、内燃、40 km/h、貨物 10）",
				"1930年: 快速艇（船、50 km/h、旅客 16）",
				"1930年: 販売終了 — 2-6-0 モーガル、ドゥナラ・キャッスル、樽付き馬車、蒸気トラム",
				"1931年: ロシア鉄道 Class FD（機関車、蒸気、85 km/h）",
				"1932年: 三菱ふそう B46（バス、内燃、50 km/h、旅客 8） — 時代背景の「ふそう」",
				"1932年: 販売終了 — Dux",
				"1933年: ユンカース Ju 52 アイアン・アニー（飛行機、200 km/h、旅客 12、貨物 12）",
				"1934年: ペンシルベニア鉄道 GG1形（機関車、電気、160 km/h）",
				"1934年: 販売終了 — ロシア鉄道 Class F Fairlie",
				"1935年: イギリス国鉄 A4形（機関車、蒸気、145 km/h）",
				"1935年: CLe 2/4形 ローター・プファイル（電車、電気、125 km/h）",
				"1935年: ダグラス DC-3（飛行機、300 km/h、旅客 14）",
				"1935年: ミラノ市電 4000形（トラム、電気、40 km/h、旅客 25）",
				"1935年: ヴォトランス・トウボート・カーゴ（船、33 km/h、ばら積み 260）",
				"1935年: ヴォトランス・トウボート・タンカー（船、33 km/h、貨物 260）",
				"1935年: 販売終了 — ロベサント、Zoroaster",
				"1938年: GAZ MM（トラック、内燃、50 km/h、貨物 15）",
				"1938年: Gaz MM平台トラック（トラック、内燃、60 km/h、貨物 15）",
				"1939年: ザウアー・トゥッシャー（バス、内燃、50 km/h、旅客 10）",
				"1939年: 販売終了 — NW First Truck",
			},
			en = {
				"1930: ALCO HH 600 (locomotive, diesel, 70 km/h)",
				"1930: DL 3000 Witt (tram, electric, 30 km/h, 19 passengers)",
				"1930: Ford Model AA (truck, combustion, 40 km/h, 10 cargo)",
				"1930: Motor Launch (ship, 50 km/h, 16 passengers)",
				"1930: off sale — 2-6-0 Mogul, Dunara Castle, Horse Carriage with Barrels, Steam Tram",
				"1931: Russian Class FD (locomotive, steam, 85 km/h)",
				"1932: Mitsubishi Fuso B46 (bus, combustion, 50 km/h, 8 passengers) — the Fuso of the background",
				"1932: off sale — Dux",
				"1933: Junkers JU-52 Iron Annie (aircraft, 200 km/h, 12 passengers, 12 cargo)",
				"1934: Pennsylvanian Class GG1 (locomotive, electric, 160 km/h)",
				"1934: off sale — Russian Class F Fairlie",
				"1935: British Class A4 (locomotive, steam, 145 km/h)",
				"1935: CLe 2/4 Roter Pfeil (electric train set, electric, 125 km/h)",
				"1935: Douglas DC-3 (aircraft, 300 km/h, 14 passengers)",
				"1935: Milano Series 4000 (tram, electric, 40 km/h, 25 passengers)",
				"1935: Votrans Towboat Cargo (ship, 33 km/h, 260 bulk)",
				"1935: Votrans Towboat Tanker (ship, 33 km/h, 260 cargo)",
				"1935: off sale — L'Obéissante, Zoroaster",
				"1938: GAZ MM (truck, combustion, 50 km/h, 15 cargo)",
				"1938: Gaz MM Flatbed Truck (truck, combustion, 60 km/h, 15 cargo)",
				"1939: Saurer Tüscher (bus, combustion, 50 km/h, 10 passengers)",
				"1939: off sale — NW First Truck",
			},
		},
		systems = {
			ja = {},
			en = {},
		},
	},
	background = {
		ja = "1920年代の終わりには、日本で売れる車のほとんどが、米国のフォードとゼネラル・モーターズ（GM）の車でした。そうしたなか、1932年5月、神戸の三菱造船神戸造船所で、日本の会社の手で、1台のガソリンエンジンのバス、B46型が造られました。全長約7m、38人乗りで、7リットルの6気筒、100馬力のエンジンを積んでいました。この車には、社内から募った名前の中から“ふそう”という愛称が選ばれ、鉄道省に納入されました。“扶桑”とは、古い中国の言い伝えで、東の海の果ての太陽が昇るところに立つという神木のことで、日本の古い呼び名でもありました。三菱のトラックやバスの名前として受け継がれ、のちの三菱ふそうトラック・バス社にまで続く名前の始まりでした。けれども時代は戦争へ向かっていました。1937年7月に日中戦争が始まると、燃料は国の統制の下に置かれ、1938年3月からは、バスやタクシー、トラックの会社が使えるガソリンが制限されるようになりました。ガソリンが足りなくなったバス会社は、代わりの燃料に頼るほかなく、同じ1938年、東京のバスで初めて、木炭を燃やして出るガスでエンジンを回す木炭車が導入されました。1940年9月、商工省は営業用のバスの7割を木炭などの代用燃料の車に替えるよう通達し、1941年9月からは、バスとタクシーは代用燃料の車でなければ営業の許可が下りなくなりました。こうしてバスは木炭車に替えられていきました。ところが木炭車は力が弱く、上り坂では乗客が降りて後ろから押すこともあり、エンジンをかける支度には慣れた人でも1時間ほどかかりました。日本の会社が100馬力のふそうを造ってから10年足らずで、戦争のために、バスは乗客に押してもらわなければ坂も上れないほど力を失っていたのでした。",
		en = "At the end of the 1920s almost every car sold in Japan came from the American firms Ford and General Motors (GM). Against that background, in May 1932 a petrol-engined bus, the B46, was built by a Japanese company, at Mitsubishi Shipbuilding's Kobe shipyard. It was about 7 m long, seated 38 and had a 7-litre six-cylinder engine of 100 horsepower. From names put forward within the company it was given the nickname \"Fuso\", and it was delivered to the Ministry of Railways. The name came from fuso, the sacred tree said in ancient China to stand where the sun rises beyond the eastern sea, and an old name for Japan; it was the start of the name later handed down to Mitsubishi Fuso's trucks and buses. But the times were turning toward war. After the war with China broke out in July 1937, fuel came under state control, and from March 1938 the petrol that bus, taxi and lorry operators could use was restricted. Short of petrol, the bus companies had no choice but to turn to substitute fuels, and in the same year Tokyo's buses first took on charcoal vehicles, whose engines ran on the gas given off by burning charcoal. In September 1940 the Ministry of Commerce and Industry directed that 70% of commercial buses be switched to charcoal and other substitute fuels, and from September 1941 buses and taxis were licensed only if they ran on substitute fuel. So the buses were turned into charcoal vehicles. But charcoal buses were weak: on uphill stretches the passengers sometimes got out and pushed, and even a practised hand needed about an hour to get the engine ready to start. Less than ten years after a Japanese company built the 100-horsepower Fuso, the war had left buses so weak that they could not climb a hill unless their passengers pushed.",
	},
	button = { ja = "木炭をくべて、走れ！", en = "Stoke the charcoal and drive on!" },
	image = "hummer_age_of_mobility::/features/era_and_region/art/japan_1930.tga",
	imageCredit = { ja = "ガス発生炉を積んだ東京の木炭バス（民営の“青バス”の車両）。写真：東京都交通局、パブリックドメイン", en = "A Tokyo charcoal-gas bus with its gas generator (a bus of the private Ao-bus company). Photo: Tokyo Metropolitan Bureau of Transportation, public domain" },
	sources = {
		{ title = "トヨタ75年史: 自動車事業への挑戦（1920年代末、国内の自動車の大半はフォード（横浜）と GM（大阪）の組立車）", url = "https://www.toyota-global.com/company/history_of_toyota/75years/text/taking_on_the_automotive_business/chapter2/section1/item2.html" },
		{ title = "ベストカーWeb: ふそう B46（1932年5月、神戸造船所、38人乗り、100馬力）", url = "https://bestcarweb.jp/?p=423949" },
		{ title = "Japanese Nostalgic Car: Mitsubishi Fuso 90th anniversary (B46, the Fuso name)", url = "https://japanesenostalgiccar.com/mitsubishi-fuso-90th-anniversary/" },
		{ title = "アジア経済研究所: ガソリン消費の制限（1938年3月）", url = "https://d-arch.ide.go.jp/je_archive/society/book_jes6_d06_03.html" },
		{ title = "木炭自動車 (Wikipedia: 1938年東京のバス、1940年9月の7割の通達、1941年9月、上り坂で乗客が押す、熟達者でも始動準備に1時間程度)", url = "https://ja.wikipedia.org/wiki/%E6%9C%A8%E7%82%AD%E8%87%AA%E5%8B%95%E8%BB%8A" },
	},
}

J[1940] = {
	title = { ja = "敗戦、そして国鉄の誕生", en = "Defeat, and the birth of JNR" },
	impacts = {
		vehicles = {
			ja = {
				"1940年: ドイツ鉄道 E 94形（機関車、電気、90 km/h）",
				"1940年: 販売終了 — PLM 220、ロシアOB形蒸気機関車、ワイマリー",
				"1941年: ALCO 4-8-8-4 ビッグボーイ（機関車、蒸気、130 km/h）",
				"1942年: カーチス C-46 コマンドー（飛行機、280 km/h、貨物 20）",
				"1942年: ザウラー Cタイプ（トラック、内燃、60 km/h、貨物 15）",
				"1942年: Saurer C Typeダンプカー（トラック、内燃、60 km/h、貨物 13）",
				"1942年: Saurer C Typeトラック（トラック、内燃、60 km/h、貨物 13）",
				"1942年: Twin Coach 44-S（バス、内燃、50 km/h、旅客 14）",
				"1942年: 販売終了 — Landauer",
				"1943年: MS シュタット・キール（船、30 km/h、旅客 20）",
				"1944年: ダグラス DC-4（飛行機、365 km/h、旅客 25）",
				"1945年: GE 25トン スイッチャー（トラム、ディーゼル、45 km/h） — バニラで最初のディーゼルのトラム",
				"1945年: ピッツバーグ鉄道 1643形（トラム、電気、45 km/h、旅客 21）",
				"1945年: スカニア・ヴァビス H15（バス、内燃、50 km/h、旅客 13）",
				"1945年: 販売終了 — 郵便バス ET 13、San Diego Electric Trolley、蒸気トラック",
				"1946年: スイス連邦鉄道 Re 4/4 I形（機関車、電気、125 km/h）",
				"1946年: 販売終了 — DMG Cannstatt、Ten Wheeler",
				"1947年: KTM 1（トラム、電気、40 km/h、旅客 25）",
				"1947年: ZIS-150（トラック、内燃、60 km/h、貨物 15）",
				"1947年: ZIS-150タンクトラック（トラック、内燃、60 km/h、貨物 15）",
				"1948年: ボレアリス（船、38 km/h、魚 60）",
				"1948年: 販売終了 — カナディアン・トローラー",
				"1949年: ブリストル タイプ 170 フレイター（飛行機、350 km/h、旅客 20、貨物 20）",
				"1949年: EMD F A-ユニット（気動車、ディーゼル、130 km/h）",
				"1949年: ZIS-155（バス、内燃、60 km/h、旅客 12）",
			},
			en = {
				"1940: German Class E 94 (locomotive, electric, 90 km/h)",
				"1940: off sale — PLM 220, Russian Class OB, Waimarie",
				"1941: ALCO 4-8-8-4 Big Boy (locomotive, steam, 130 km/h)",
				"1942: Curtiss C-46 Commando (aircraft, 280 km/h, 20 cargo)",
				"1942: Saurer C Type (truck, combustion, 60 km/h, 15 cargo)",
				"1942: Saurer C Type Tipper Truck (truck, combustion, 60 km/h, 13 cargo)",
				"1942: Saurer C Type Truck with Side (truck, combustion, 60 km/h, 13 cargo)",
				"1942: Twin Coach 44-S (bus, combustion, 50 km/h, 14 passengers)",
				"1942: off sale — Landauer",
				"1943: MS Stadt Kiel (ship, 30 km/h, 20 passengers)",
				"1944: Douglas DC-4 (aircraft, 365 km/h, 25 passengers)",
				"1945: GE 25-ton Switcher (tram, diesel, 45 km/h) — vanilla's first diesel tram",
				"1945: Pittsburgh PCC 1643 (tram, electric, 45 km/h, 21 passengers)",
				"1945: Scania-Vabis H15 (bus, combustion, 50 km/h, 13 passengers)",
				"1945: off sale — Postbus ET 13, San Diego Electric Trolley, Steam Truck",
				"1946: Swiss Re 4/4 I (locomotive, electric, 125 km/h)",
				"1946: off sale — DMG Cannstatt, Ten Wheeler",
				"1947: KTM 1 (tram, electric, 40 km/h, 25 passengers)",
				"1947: ZIS-150 (truck, combustion, 60 km/h, 15 cargo)",
				"1947: ZIS-150 Tank Truck (truck, combustion, 60 km/h, 15 cargo)",
				"1948: Borealis (ship, 38 km/h, 60 fish)",
				"1948: off sale — Canadian Trawler",
				"1949: Bristol Type 170 Freighter (aircraft, 350 km/h, 20 passengers, 20 cargo)",
				"1949: EMD F A-Unit (diesel train set, diesel, 130 km/h)",
				"1949: Zis-155 (bus, combustion, 60 km/h, 12 passengers)",
			},
		},
		systems = {
			ja = {},
			en = {},
		},
	},
	background = {
		ja = "1941年8月、米国が日本への石油の輸出を止めると、日本は南方の資源を求めて、米国や英国との戦争へ傾いていきました。米国の国民総生産（GNP）は日本の約12倍、石油の生産は約700倍で、軍の中にも、長い戦争には耐えられないと見る声がありました。それでも12月8日、日本は真珠湾を攻撃し、太平洋戦争に突き進みました。開戦からしばらくは戦局を優勢に進めたものの、1942年6月のミッドウェー海戦で主力の空母4隻を失うと、日本は米国の圧倒的な物量に押されて、後退を重ねていきました。1944年7月にマリアナ諸島のサイパン島が陥落すると、当時としては驚異的な航続距離を誇った米国ボーイング社の爆撃機B-29の行動範囲に、日本の本土のほとんどが入りました。11月からは、マリアナを飛び立ったB-29の空襲で、町と鉄道が焼かれていきました。東京では1945年4月13日に池袋駅や大塚駅が焼け、5月25日の空襲では国鉄や私鉄の多くの駅や車両が焼けました。8月6日には、出力15キロトンの原子爆弾が広島に落とされ、市内を走る路面電車も、線路や架線、車両の多くを失いました。しかしながら、人類史上初の核攻撃からわずか3日後、広島電鉄は己斐〜西天満町で電車の運行を再開しました。人手が足りない中で車掌や運転を受け持ったのは、出征した男たちに代わって働いていた、10代の家政女学校の生徒たちでした。動き始めた電車の姿は、打ちひしがれた市民の気持ちを大いに力づけました。1945年8月15日の正午、ラジオから流れる天皇の声で、国民は戦争が終わったことを知りました。山形県の米坂線の今泉駅前でその放送を聞いた18歳の宮脇俊三は、のちに、放送のあとも汽車はいつもどおりにやって来たと書き残しました。国が敗れたその日も、日本の汽車は時刻表どおりに走っていました。戦後、国の鉄道は戦地から戻った人や引き揚げてきた人を受け入れて、職員が約60万人にふくらんでいました。復員兵や引き揚げの人々で列車があふれる中、1949年6月1日、国の鉄道は運輸省の手を離れ、公共企業体の日本国有鉄道（国鉄）として発足しました。政府は財政を引き締めるため役所の人員を減らす法律を定め、国鉄も発足の直後に約9万5千人、6人に1人を減らすことになりました。それでも、立て直しは進みました。9月15日、東京〜大阪に戦後初めての特急“へいわ”が運転を始めました。その名前には、恒久の平和への願いが込められていました。翌1950年1月、へいわは戦前の超特急の名を受け継いで“つばめ”と改められました。敗戦からわずか4年、日本の鉄道に、特急が帰ってきたのでした。",
		en = "In August 1941 the United States stopped selling oil to Japan, and Japan, seeking the resources of South-East Asia, drifted toward war with the United States and Britain. America's gross national product was about twelve times Japan's and its oil output about 700 times, and even within the military there were voices warning that Japan could not bear a long war. Even so, on 8 December Japan attacked Pearl Harbor and plunged into the Pacific War. At first the war went Japan's way, but after losing four of its main aircraft carriers at Midway in June 1942, it was pushed back again and again by America's overwhelming material strength. When Saipan in the Mariana Islands fell in July 1944, most of the home islands came within reach of the American Boeing B-29 bomber, whose range was astonishing for its day. From November, B-29s flying from the Marianas burned towns and railways. In Tokyo Ikebukuro and Otsuka stations burned on 13 April 1945, and the raid of 25 May destroyed many stations and cars of the national and private railways. On 6 August a 15-kiloton atomic bomb was dropped on Hiroshima, and the city's trams lost much of their track, overhead wire and cars. Yet only three days after the first nuclear attack in human history, Hiroshima Electric Railway had trams running again between Koi and Nishi-Temmacho; with men away at the war, many of the conductors and drivers were teenage girls of the company's own girls' school. The sight of the trams moving again gave great heart to the stricken people of the city. At noon on 15 August 1945 the nation heard the Emperor's voice on the radio announcing the end of the war. Miyawaki Shunzo, then eighteen, heard the broadcast in front of Imaizumi station on the Yonesaka Line in Yamagata, and later wrote that afterwards the train came just as usual. On the very day the nation was defeated, Japan's trains were running to the timetable. After the war the state railways took in men back from the front and repatriates from abroad, and their staff swelled to about 600,000. With trains packed with returning soldiers and repatriates, on 1 June 1949 they left the hands of the Ministry of Transport and became a public corporation, Japanese National Railways (JNR). The government, tightening its finances, passed a law to cut the public payroll, and right after its start JNR too was to lose about 95,000, one in six. Even so, the rebuilding went on. On 15 September the first limited express since the war, the \"Heiwa\" (Peace), began running between Tokyo and Osaka, its name carrying the wish for lasting peace. In January 1950 it took the name of the pre-war super-express, the \"Tsubame\" (Swallow). Just four years after defeat, the limited express had come back to Japan's railways.",
	},
	button = { ja = "汽車は、時刻表通りに走っていた", en = "The trains were running to the timetable." },
	buttonTooltip = { ja = "宮脇俊三『時刻表昭和史』より。1945年8月15日、玉音放送のあとも、米坂線の汽車は時刻表通りにやって来た", en = "From Miyawaki Shunzo's memoir A Showa History in Timetables: on 15 August 1945, right after the Emperor's broadcast, the Yonesaka Line train still came on schedule." },
	image = "hummer_age_of_mobility::/features/era_and_region/art/japan_1940.tga",
	imageCredit = { ja = "1945年9月、広島の駅で列車に乗り込む復員兵たち。写真：Wayne F. Miller（米海軍、米国国立公文書館）、パブリックドメイン", en = "Demobilised soldiers boarding a train at a Hiroshima station, September 1945. Photo: Wayne F. Miller (US Navy, National Archives), public domain" },
	sources = {
		{ title = "日本国有鉄道 (Wikipedia: 1949年6月1日発足、7月4日の第1次通告30,700人、9万5千人)", url = "https://ja.wikipedia.org/wiki/%E6%97%A5%E6%9C%AC%E5%9B%BD%E6%9C%89%E9%89%84%E9%81%93" },
		{ title = "下山事件 (Wikipedia: 下山定則、7月5日三越、7月6日北千住〜綾瀬、60万人に膨れた国鉄職員と行政機関職員定員法、引揚者の受け皿、国労の共産党系の失速)", url = "https://ja.wikipedia.org/wiki/%E4%B8%8B%E5%B1%B1%E4%BA%8B%E4%BB%B6" },
		{ title = "文春オンライン: 日本をアメリカとの無謀な戦争に走らせたものはなにか？（1941年の米国の GNP は日本の約12倍、石油生産は約712倍、陸軍省整備局「2年以上の対英米戦は不可能」）", url = "https://bunshun.jp/articles/-/15302" },
		{ title = "ミッドウェー海戦 (Wikipedia: 1942年6月、空母4隻を喪失)", url = "https://ja.wikipedia.org/wiki/%E3%83%9F%E3%83%83%E3%83%89%E3%82%A6%E3%82%A7%E3%83%BC%E6%B5%B7%E6%88%A6" },
		{ title = "B-29 (Wikipedia: ボーイング社、1944年7月のサイパン陥落、11月24日からマリアナを基地に東京を空襲)", url = "https://ja.wikipedia.org/wiki/B-29_(%E8%88%AA%E7%A9%BA%E6%A9%9F)" },
		{ title = "広島平和記念資料館 学習ハンドブック: 原子爆弾の開発（広島の原爆）", url = "https://www.city.hiroshima.lg.jp/atomicbomb-peace/1036658/1021119/1026964/1026965/1020956.html" },
		{ title = "広島市: 被爆からの復興（3日後に西天満町〜己斐の電車が再開、「動き始めた電車の姿は、うちひしがれた市民の気持を大いに力づけました」）", url = "https://www.city.hiroshima.lg.jp/atomicbomb-peace/fukko/1021101/1026919/1020924.html" },
		{ title = "文春オンライン: 被爆3日後に走った広島の路面電車（8月9日、己斐〜西天満町、家政女学校。電気課長 松浦明孝の手記、広島電鉄の社史による）", url = "https://bunshun.jp/articles/-/81146" },
		{ title = "広島県立文書館 図録（被爆から3日で一部区間の運転を再開）", url = "https://www.pref.hiroshima.lg.jp/soshiki_file/monjokan/zuroku/r7uroku1.pdf" },
		{ title = "乗りものニュース: 日本の高速鉄道 その誕生と歴史 第4回（1949年9月の特急“へいわ”、加賀山副総裁の恒久的な平和への願い、“つばめ”への改称）", url = "https://trafficnews.jp/post/35926/2" },
		{ title = "乗りものニュース: 「電気消せ！」空襲下でも運行した鉄道（4月13日池袋、5月25日の空襲）", url = "https://trafficnews.jp/post/525145" },
		{ title = "乗りものニュース: 「戦争が終わった日」日本の鉄道はどう動いていた？（宮脇俊三『時刻表昭和史』、米坂線今泉駅前で玉音放送、「日本の汽車は時刻表通りに走っていたのである」）", url = "https://trafficnews.jp/post/127475" },
		{ title = "CiNii Books: 宮脇俊三『時刻表昭和史』（角川書店、1997年 増補版）", url = "https://ci.nii.ac.jp/ncid/BA3287470X" },
	},
}

J[1950] = {
	title = { ja = "信じがたいほど悪い道", en = "Incredibly bad roads" },
	impacts = {
		vehicles = {
			ja = {
				"1950年: ベル 47（ヘリコプター、150 km/h、旅客 2、貨物 2） — バニラで最初のヘリコプター",
				"1950年: ユルディンゲン・レールバス（気動車、ディーゼル、90 km/h）",
				"1950年: ヴォッパー（船、30 km/h、貨物 120）",
				"1950年: 販売終了 — 4-4-2 アトランティック、AEG動力車、ユンカース F.13 ヘルタ、シドファート、シドニー市電 24形",
				"1952年: ロッキード L-1049 スーパー・コニー（飛行機、486 km/h、旅客 30）",
				"1952年: ピアセッキ H-21 ワークホース（ヘリコプター、210 km/h、旅客 20、貨物 12）",
				"1952年: 販売終了 — Mack",
				"1954年: Mercedes-Benz O 6600（バス、内燃、70 km/h、旅客 14）",
				"1954年: NoHAB AA16（機関車、ディーゼル、120 km/h）",
				"1954年: ロシア鉄道 Class P36（機関車、蒸気、125 km/h）",
				"1954年: Toronto PCC A-7（トラム、電気、50 km/h、旅客 18）",
				"1955年: DUEWAG動力車（トラム、電気、50 km/h、旅客 16）",
				"1955年: 販売終了 — Ce 2/2 SchSt、Gaggenau C40、PS トリリウム",
				"1956年: シトロエン U55 シティラマ（バス、内燃、50 km/h、旅客 15）",
				"1956年: GMC 660 DFM（トラック、内燃、70 km/h、貨物 22）",
				"1956年: メリディアン・フェリー（船、30 km/h、旅客 60）",
				"1956年: ロシア鉄道 Class TE3（機関車、ディーゼル、100 km/h）",
				"1956年: 販売終了 — ロシア鉄道 Class SCH",
				"1958年: 中国国鉄 RM形（機関車、蒸気、110 km/h） — バニラで最後に登場する蒸気機関車",
				"1958年: ドイツ連邦鉄道 V 100形（機関車、ディーゼル、90 km/h）",
				"1959年: GM ニュー・ルック フィッシュボウル（バス、内燃、70 km/h、旅客 10）",
				"1959年: ロッキード L-1049D/H スーパー・コニー（飛行機、486 km/h、貨物 30）",
			},
			en = {
				"1950: Bell 47 (helicopter, 150 km/h, 2 passengers, 2 cargo) — vanilla's first helicopter",
				"1950: Uerdingen Railbus (diesel train set, diesel, 90 km/h)",
				"1950: Wopper (ship, 30 km/h, 120 cargo)",
				"1950: off sale — 4-4-2 Atlantic, AEG Motor Car, Junkers F 13 Herta, Sydfart, Sydney 24s Motor Car",
				"1952: Lockheed L-1049 Super Connie (aircraft, 486 km/h, 30 passengers)",
				"1952: Piasecki H-21 Workhorse (helicopter, 210 km/h, 20 passengers, 12 cargo)",
				"1952: off sale — Mack",
				"1954: Mercedes-Benz O 6600 (bus, combustion, 70 km/h, 14 passengers)",
				"1954: NoHAB AA16 (locomotive, diesel, 120 km/h)",
				"1954: Russian Class P36 (locomotive, steam, 125 km/h)",
				"1954: Toronto PCC A-7 (tram, electric, 50 km/h, 18 passengers)",
				"1955: DUEWAG Motor Car (tram, electric, 50 km/h, 16 passengers)",
				"1955: off sale — Ce 2/2 SchSt, Gaggenau C40, PS Trillium",
				"1956: Citroën U55 Cityrama (bus, combustion, 50 km/h, 15 passengers)",
				"1956: GMC 660 DFM (truck, combustion, 70 km/h, 22 cargo)",
				"1956: Meridian Ferry (ship, 30 km/h, 60 passengers)",
				"1956: Russian Class TE3 (locomotive, diesel, 100 km/h)",
				"1956: off sale — Russian Class SCH",
				"1958: Chinese Class RM (locomotive, steam, 110 km/h) — vanilla's last new steam locomotive",
				"1958: German Class V 100 (locomotive, diesel, 90 km/h)",
				"1959: GM New Look Fishbowl (bus, combustion, 70 km/h, 10 passengers)",
				"1959: Lockheed L-1049D/H Super Connie (aircraft, 486 km/h, 30 cargo)",
			},
		},
		systems = {
			ja = {},
			en = {},
		},
	},
	background = {
		ja = "1956年、日本は、名古屋と神戸を結ぶ高速道路（名神高速道路）を造るお金を、世界銀行から借りようとしていました。そのため、日本政府の招きで、世界銀行から6人の調査団が派遣されてきました。団長は米国の経済学者ラルフ・J・ワトキンスでした。調査団は5月から80日間、各地の道路を調査し、8月8日、建設省に報告書を提出しました。その書き出しは「日本の道路は信じがたいほど悪い。工業国にして、これほど完全にその道路網を無視してきた国は、日本のほかにない」というものでした。これほど遅れていたのには、理由がありました。明治の政府は、国の交通の背骨として鉄道を造ることに力を注ぎ、道路は後回しにしてきました。欧米のように馬車が町と町を行き交う時代を経ないまま鉄道の時代に入ったため、道幅の広い道路は整備されませんでした。大正時代の1919年に初めて道路法ができ、改良の計画も始まりましたが、国の予算は厳しく、手が付いたのは東京と横浜を結ぶ道など一部にとどまりました。日本の道路整備への支出は、国民総生産（GNP）の0.7%にすぎませんでした。時期は少し後になりますが、1960年代の初めに英国の議会で挙げられた数字では、西ドイツは2.2%、フランスは1.2%を道路にかけていました。報告書は、道路の悪さが物を運ぶ費用を押し上げ、日本の経済の足かせになっていると説き、道路にGNPの約2%を充てるよう勧めました。同じ1956年、有料の高速道路を造って営む日本道路公団が設立されました。世界銀行は1960年に名神高速道路の建設に融資し、工事は進みました。そして1963年7月16日、名神高速道路の最初の区間、滋賀県の栗東から兵庫県の尼崎までの71.1kmが開通しました。日本で最初の、都市と都市を結ぶ本格的な高速道路でした。日本政府は報告を受けて道路への投資を大きく増やし、10年足らずで、GNPの0.7%から2%を超えるまでになりました。1969年、東名高速道路の開通式に招かれて再び日本を訪れたワトキンスは、その変わりように驚いたと伝えられました。",
		en = "In 1956 Japan was seeking to borrow from the World Bank to build an expressway between Nagoya and Kobe (the Meishin Expressway), and at the government's invitation the Bank sent a six-man mission to Japan. It was led by the American economist Ralph J. Watkins. For eighty days from May the mission travelled Japan's roads, and on 8 August it handed its report to the Ministry of Construction. It opened: \"The roads of Japan are incredibly bad. No other industrial nation has so completely neglected its highway system.\" There were reasons for being so far behind. The Meiji government had poured its effort into railways as the backbone of the nation's transport and left the roads for later. Unlike Europe and America, Japan had gone straight into the railway age without an era of carriages travelling from town to town, so wide roads had never grown. The first Road Act came only in 1919, in the Taisho era, and an improvement programme began, but money was tight and work reached only a few roads, such as the one between Tokyo and Yokohama. Japan was spending just 0.7% of its gross national product (GNP) on roads; by figures quoted in the British Parliament in the early 1960s, West Germany spent 2.2% and France 1.2%. The report argued that the bad roads drove up the cost of moving goods and held back the economy, and recommended spending about 2% of GNP on them. In the same year the Japan Highway Public Corporation was set up to build and run toll expressways. The World Bank lent money for the Meishin in 1960, and the work went ahead. On 16 July 1963 its first section opened: 71.1 km from Ritto in Shiga to Amagasaki in Hyogo, Japan's first true intercity expressway. Acting on the report, the government greatly increased its road spending, which within ten years rose from 0.7% of GNP to more than 2%. In 1969, invited back to Japan for the opening of the Tomei Expressway, Watkins was said to have been astonished at how much had changed.",
	},
	button = { ja = "工業国で、これほど道を無視した国はない", en = "No other industrial nation has so neglected its highways." },
	buttonTooltip = { ja = "1956年、世界銀行の調査団長ラルフ・J・ワトキンスが、\n建設省への報告書の冒頭に書いた言葉より", en = "From the opening of the 1956 report to Japan's Ministry of Construction by Ralph J. Watkins, head of the World Bank survey team:\n\"No other industrial nation has so completely neglected its highway system.\"" },
	image = "hummer_age_of_mobility::/features/era_and_region/art/japan_1950.tga",
	imageCredit = { ja = "AI 生成のイメージ（実際の写真ではありません）", en = "AI-generated image (not a real photograph)" },
	sources = {
		{ title = "ワトキンス・レポート (Wikipedia: 道路網を無視、経済に重いコスト、GNPの約2%を勧告、10年足らずで2%超え、1969年に東名の開通式で再来日し驚いた)", url = "https://ja.wikipedia.org/wiki/%E3%83%AF%E3%83%88%E3%82%AD%E3%83%B3%E3%82%B9%E3%83%BB%E3%83%AC%E3%83%9D%E3%83%BC%E3%83%88" },
		{ title = "HC Deb 06 March 1963 (road expenditure as % of GNP: Germany 2.2, France 1.2, Great Britain 0.8)", url = "https://api.parliament.uk/historic-hansard/written-answers/1963/mar/06/expenditure" },
		{ title = "国土交通省: 道路行政の経緯（欧米と異なり馬車交通を経ず道路整備が著しく遅れた）", url = "https://www.mlit.go.jp/road/michi-re/0-2.htm" },
		{ title = "千葉県: 明治150年 街道（明治政府は鉄道に主眼、大正8年の道路法と第一次道路改良計画は京浜国道など一部、大蔵省の査定）", url = "https://www.pref.chiba.lg.jp/kendosei/meiji150/documents/01kaidou1.pdf" },
		{ title = "ワトキンス・レポート (Wikipedia: 世界銀行の調査団6名、80日間、8月8日、原文と訳、GNP 0.7%)", url = "https://ja.wikipedia.org/wiki/%E3%83%AF%E3%83%88%E3%82%AD%E3%83%B3%E3%82%B9%E3%83%BB%E3%83%AC%E3%83%9D%E3%83%BC%E3%83%88" },
		{ title = "NEXCO西日本: 名神高速道路の整備（1963年7月16日 栗東〜尼崎 71.1km）", url = "https://www.w-nexco.co.jp/_pdf/anniversary/meishin60/seibi.pdf" },
		{ title = "京都府: 日本道路公団（1956年設立）", url = "https://www.pref.kyoto.jp/doro/hw-fuikishurui1.html" },
		{ title = "名神高速道路 (Wikipedia: 1960年3月17日 世界銀行と第1次借款の調印、尼崎〜栗東、4,000万ドル)", url = "https://ja.wikipedia.org/wiki/%E5%90%8D%E7%A5%9E%E9%AB%98%E9%80%9F%E9%81%93%E8%B7%AF" },
		{ title = "国土交通省 Roads in Japan 2021, chapter 4 (Watkins, 1956 report: \"The roads of Japan are incredibly bad. No other industrial nation has so completely neglected its highway system.\")", url = "https://www.mlit.go.jp/road/road_e/pdf/ROAD2021cap4_1.pdf" },
	},
}

J[1960] = {
	title = { ja = "夢の超特急", en = "The dream super-express" },
	impacts = {
		vehicles = {
			ja = {
				"1960年: オーストリア連邦鉄道 1042形（機関車、電気、140 km/h）",
				"1960年: デ・ハビランド DH.106 コメット（飛行機、724 km/h、旅客 40）",
				"1960年: 販売終了 — A 3/5、バーデン クラス VI c、Benz 3-Ton、Ce 6/8 II クロコダイル、フォッカー F VII A、ニュルンベルクF形電動車、ロシア鉄道 Class S、小型連絡船、スターンウィーラー、ヴィッカーズ J6860 ヴィクトリア",
				"1962年: カナダエア CL-44 フレイター（飛行機、645 km/h、貨物 36）",
				"1962年: コンベア CV-990 コロナド（飛行機、917 km/h、旅客 50）",
				"1962年: シコルスキーS-64スカイクレーン（ヘリコプター、213 km/h、貨物 10）",
				"1963年: いすゞ・BU10P（バス、内燃、60 km/h、旅客 15）",
				"1964年: 新幹線0系（電車、電気、220 km/h） — 時代背景の「ひかり」の車両",
				"1964年: 販売終了 — AMO F-15",
				"1965年: ベル 206 ロングレンジャー（ヘリコプター、241 km/h、旅客 8）",
				"1965年: カプ アルコナ（船、40 km/h、旅客 50）",
				"1965年: MAN 19.304（トラック、内燃、80 km/h、貨物 18）",
				"1965年: 販売終了 — ACF M-300、中国国鉄 JF1形、ダイムラー デッキ席車、フォード モデル 77、Mack AC、ロシア鉄道 Class YE",
				"1966年: ロシア鉄道 Class CHS4（機関車、電気、160 km/h）",
				"1966年: トラ・コースター・シップ（船、40 km/h、商品 320）",
				"1966年: チューリッヒ市交通局 Be 4/6形（トラム、電気、60 km/h、旅客 27）",
				"1967年: いすゞ・エルフ TLD20（トラック、内燃、80 km/h、貨物 10）",
				"1968年: LM 68（トラム、電気、60 km/h、旅客 35）",
				"1968年: タトラ T4（トラム、電気、55 km/h、旅客 18、貨物 20）",
				"1969年: メトロライナー（電車、電気、193 km/h）",
			},
			en = {
				"1960: Austrian Class 1042 (locomotive, electric, 140 km/h)",
				"1960: De Havilland DH.106 Comet (aircraft, 724 km/h, 40 passengers)",
				"1960: off sale — A 3/5, Baden Class VI c, Benz 3-Ton, Ce 6/8 II Crocodile, Fokker F VII A, Nuremberg F Motor Car, Russian Class S, Small Ferry, Sternwheeler, Vickers J6860 Victoria",
				"1962: Canadair CL-44 Freighter (aircraft, 645 km/h, 36 cargo)",
				"1962: Convair CV 990 Coronado (aircraft, 917 km/h, 50 passengers)",
				"1962: Sikorsky S-64 Skycrane (helicopter, 213 km/h, 10 cargo)",
				"1963: Isuzu BU10P (bus, combustion, 60 km/h, 15 passengers)",
				"1964: Shinkansen 0 Series (electric train set, electric, 220 km/h) — the Hikari train of the background",
				"1964: off sale — AMO F-15",
				"1965: Bell 206 Long Ranger (helicopter, 241 km/h, 8 passengers)",
				"1965: Cap Arkona (ship, 40 km/h, 50 passengers)",
				"1965: MAN 19.304 (truck, combustion, 80 km/h, 18 cargo)",
				"1965: off sale — ACF M-300, Chinese Class JF1, Daimler Deck Seat Car, Ford Model 77, Mack AC, Russian Class YE",
				"1966: Russian Class CHS4 (locomotive, electric, 160 km/h)",
				"1966: Tora Coaster Ship (ship, 40 km/h, 320 goods)",
				"1966: Zurich Be 4/6 Mirage (tram, electric, 60 km/h, 27 passengers)",
				"1967: Isuzu Elf TLD20 (truck, combustion, 80 km/h, 10 cargo)",
				"1968: LM 68 (tram, electric, 60 km/h, 35 passengers)",
				"1968: Tatra T4 (tram, electric, 55 km/h, 18 passengers, 20 cargo)",
				"1969: Metroliner (electric train set, electric, 193 km/h)",
			},
		},
		systems = {
			ja = {},
			en = {},
		},
	},
	background = {
		ja = "1950年代の日本では、米国が飛行機と高速道路の国へ移っていくのを見て、鉄道はやがて時代遅れになると考える人が少なくありませんでした。高い経済成長のなかで東海道本線の線路容量は限界に達していましたが、まったく新しい線を造る計画には批判も強く、鉄道好きで知られた作家の阿川弘之は、建設費を取り戻せない新幹線は、ピラミッド、万里の長城、戦艦大和に並ぶ「世界の四バカ」になると新聞で語りました。それでも国鉄総裁の十河信二は、速い鉄道にはまだ未来があると説き、技師長の島秀雄とともに、東京と大阪を結ぶ“東海道新線”の計画を推し進めました。5年で約3,000億円かかるとみられた建設費を、約1,972億円として国会の承認を取りつけ、足りない分はあとから政治の駆け引きで補う考えでした。さらに大蔵大臣の佐藤栄作の助言を受けて、世界銀行から8,000万ドルを借り入れました。国際的な約束にしておけば、内閣の方針が変わっても計画は続けられるという狙いでした。工事費は最終的に約3,800億円にふくらみ、十河は予算を超えた責任を負うかたちで1963年5月に総裁に再任されず、島も慰留を振り切って辞職しました。1964年10月1日の朝6時、東京オリンピックの開幕の9日前、東京駅の19番ホームから、満員の乗客を乗せた新幹線0系の“ひかり1号”が新大阪へ向けて発車しました。出発式には国鉄の新しい総裁や東京都知事が並びましたが、国鉄は十河と島を招きませんでした。その日、新大阪から東京へ向かう“ひかり2号”では、乗客がビュフェの速度計のまわりに集まり、時速200kmを出すのはいつかと車掌に尋ねる人が相次ぎました。その期待に応えようと、運転士は直線で時速210kmを出し続けましたが、新横浜を5分も早く通過してしまい、品川のあたりからは速度を落として、並んで走る山手線の電車に追い抜かれながら東京に定刻で着いたと伝えられました。「四バカ」と語った阿川弘之も、その日の“ひかり5号”に乗っていました。在来線の営業運転の最高速度が時速110kmだった時代に、一気に210kmまで引き上げたことに、海外の鉄道関係者は驚きました。時速200kmを超えて客を乗せて走る列車は、世界でこれが初めてでした。ひかりは、開業から1年あまりは、新しい線路の土台が固まるまで速度を落とす区間があったため4時間かかっていましたが、1965年11月1日からは、それまで特急で6時間半かかった東京〜大阪を、わずか3時間10分で結ぶようになりました。外国から来る人に向けた案内には「日本の弾丸列車（Japan's Bullet Train）」と書かれ、新幹線は英語で“弾丸列車”と呼ばれるようになりました。乗客数は、開業から3年足らずの1967年7月13日に、延べ1億人を超えました。鉄道はやがて時代遅れになると言われたなかで、日本は世界でいちばん速い鉄道を走らせたのでした。敗戦からわずか19年、追いつくことに必死だった国が、鉄道で初めて世界の先頭に立った瞬間でした。世界を追いかけてきた日本が、こんどは世界に追われる側に回る時代が、ここから始まろうとしていました。",
		en = "In 1950s Japan, watching America turn into a country of airliners and highways, many believed that railways would soon be obsolete. Amid fast economic growth the Tokaido main line had reached the limit of its line capacity, yet a plan for an entirely new line met strong criticism: the writer Agawa Hiroyuki, a well-known railway lover, told a newspaper that a Shinkansen that could never earn back its cost would join the pyramids, the Great Wall and the battleship Yamato as one of the \"four great follies of the world\". Even so, the JNR president Sogo Shinji argued that fast railways still had a future, and with his chief engineer Shima Hideo he pushed through the plan for a \"New Tokaido Line\" between Tokyo and Osaka. He won the Diet's approval by putting the cost, expected to be about 300 billion yen over five years, at about 197.2 billion yen, meaning to make up the rest later through political bargaining; and, on the advice of Finance Minister Sato Eisaku, borrowed 80 million dollars from the World Bank: with an international commitment behind it, the plan could go on even if the cabinet changed course. The cost finally swelled to about 380 billion yen; in May 1963 Sogo, made to bear the blame for the overrun, was not reappointed, and Shima resigned despite being asked to stay. At six in the morning on 1 October 1964, nine days before the Tokyo Olympics opened, the Shinkansen 0 Series train Hikari 1 left platform 19 at Tokyo Station for Shin-Osaka, full of passengers. The new JNR president and the governor of Tokyo lined up for the ceremony, but JNR did not invite Sogo and Shima. That day, on Hikari 2 from Shin-Osaka to Tokyo, passengers crowded round the speedometer in the buffet car and kept asking the conductors when the train would reach 200 km/h. Answering their hopes, the driver held 210 km/h on the straights, passed Shin-Yokohama five minutes early, and from around Shinagawa had to slow down, overtaken by a Yamanote Line train running alongside, and is said to have reached Tokyo on time. Agawa Hiroyuki, the writer of the \"four great follies\", was aboard Hikari 5 that day. Foreign railwaymen were astonished that, at a time when the fastest conventional trains ran at 110 km/h, Japan had jumped straight to 210 km/h. It was the first train in the world to carry passengers at over 200 km/h. For the first year or so some sections were run slower while the new roadbed settled, and the Hikari took four hours; but from 1 November 1965 it linked Tokyo and Osaka, six and a half hours by the fastest train before, in just 3 hours 10 minutes. A leaflet for foreign visitors called it \"Japan's Bullet Train\", and in English the Shinkansen came to be known as the bullet train. On 13 July 1967, less than three years after opening, it carried its 100 millionth passenger. Where railways had been written off as a thing of the past, Japan had put the fastest railway in the world on the rails. Just nineteen years after defeat in the war, a nation that had been straining to catch up stood, in railways, at the front of the world for the first time. The Japan that had chased the world was about to become the one the world would chase.",
	},
	button = { ja = "これで新幹線はできたも同然！", en = "The Shinkansen is as good as built!" },
	buttonTooltip = { ja = "国鉄総裁・十河信二が、世界銀行からの借款が決まったあとに言ったとされる言葉", en = "Words attributed to JNR President Sogo Shinji after the World Bank loan was secured." },
	image = "hummer_age_of_mobility::/features/era_and_region/art/japan_1960.tga",
	imageCredit = { ja = "1967年5月5日、有楽町付近を走る0系新幹線。写真：Roger Wollstadt、CC BY-SA 2.0（16:9 に切り抜き・縮小）", en = "A Series 0 Shinkansen near Yurakucho, 5 May 1967. Photo: Roger Wollstadt, CC BY-SA 2.0 (cropped to 16:9 and resized)" },
	sources = {
		{ title = "新幹線開業60年（nippon.com: 在来線110km/hから210km/hへ、海外の鉄道関係者が驚愕）", url = "https://www.nippon.com/ja/in-depth/d01046/" },
		{ title = "乗りものニュース: 新幹線は「世界四バカ」（阿川弘之、建設費を回収できない、世界初の200km/h以上の営業運転）", url = "https://trafficnews.jp/post/36146/" },
		{ title = "乗りものニュース: 新幹線開業（東京駅19番線のひかり1号、石田総裁・東京都知事の出発式、満員の乗客）", url = "https://trafficnews.jp/post/36093" },
		{ title = "Shinkansen (Wikipedia: many in 1950s Japan believed rail obsolete, Sogo, World Bank 80 million dollars, 100 million passengers on 13 July 1967)", url = "https://en.wikipedia.org/wiki/Shinkansen" },
		{ title = "東海道新幹線 (Wikipedia: 開業までは「東海道新線」として計画、開業日のひかり2号の速度計と山手線に抜かれた話、阿川弘之はひかり5号、外国人向けの案内 Japan's Bullet Train - 125 mph)", url = "https://ja.wikipedia.org/wiki/%E6%9D%B1%E6%B5%B7%E9%81%93%E6%96%B0%E5%B9%B9%E7%B7%9A" },
		{ title = "東海道新幹線 (Wikipedia: 1964年10月1日開業、高度経済成長下で東海道本線の線路容量が逼迫)", url = "https://ja.wikipedia.org/wiki/%E6%9D%B1%E6%B5%B7%E9%81%93%E6%96%B0%E5%B9%B9%E7%B7%9A" },
		{ title = "乗りものニュース: ひかり1号 6時発、19番線、4時間（それまで6時間半）", url = "https://trafficnews.jp/post/36093" },
		{ title = "とれたび: 1965年11月の210km/h、ひかり3時間10分", url = "https://www.toretabi.jp/train/vol01/01.html" },
		{ title = "十河信二 (Wikipedia: 3千億円の予算問題、1,972億円で国会承認・残りは政治的駆け引き、退任、国鉄は出発式に十河も島も招待せず、世界銀行の8千万ドルの借款に「これで新幹線はできたも同然！」と喜んだ)", url = "https://ja.wikipedia.org/wiki/%E5%8D%81%E6%B2%B3%E4%BF%A1%E4%BA%8C" },
		{ title = "乗りものニュース: 新幹線の建設費 約3,800億円", url = "https://trafficnews.jp/post/36162/3" },
		{ title = "世界銀行: 東海道新幹線（1961年5月1日、8,000万ドル）", url = "https://www.worldbank.org/ja/country/japan/brief/31-projects-shinkansen" },
	},
}

J[1970] = {
	title = { ja = "公害国会", en = "The Pollution Diet" },
	impacts = {
		vehicles = {
			ja = {
				"1970年: BR 103.1（機関車、電気、200 km/h）",
				"1970年: MAN SL 192（バス、内燃、80 km/h、旅客 16）",
				"1970年: シェーマ Tm 2/2（トラム、ディーゼル、70 km/h）",
				"1970年: 新進マイクロバス（バス、内燃、65 km/h、旅客 15）",
				"1970年: 販売終了 — DL 3000 Witt、フォード モデル AA、ゴータ車両製造 T1動力車、Russian Class SU、レーティッシュ鉄道 Ge 2/2形、イエロー コーチ モデル W",
				"1971年: BR 218（機関車、ディーゼル、140 km/h）",
				"1972年: EMD SD40-2（機関車、ディーゼル、105 km/h）",
				"1974年: メルセデス・ベンツ O303（バス、内燃、90 km/h、旅客 15）",
				"1975年: インターシティ 125（気動車、ディーゼル、200 km/h）",
				"1975年: 販売終了 — アルコ HH 600、イギリス国鉄 A4形、CLe 2/4形 ローター・プファイル、三菱ふそう B46、ザウアー・トゥッシャー、Schneider PB2",
				"1976年: 北京BK670（バス、内燃、70 km/h、旅客 20）",
				"1976年: Chevrolet C60（バス、内燃、80 km/h、旅客 13）",
				"1976年: 中国国鉄 DF5形（機関車、ディーゼル、80 km/h）",
				"1976年: ロッキード L-100 ハーキュリーズ（飛行機、400 km/h、貨物 33）",
				"1978年: DUEWAG Typ N8C（トラム、電気、70 km/h、旅客 32）",
				"1978年: EMD AEM-7（機関車、電気、200 km/h）",
				"1978年: マクドネル・ダグラス DC-10-30（飛行機、960 km/h、旅客 100）",
				"1978年: McDonnell Douglas DC-10-30CF（飛行機、960 km/h、貨物 99）",
				"1978年: 販売終了 — GAZ MM、Gaz MM平台トラック",
				"1979年: トロント CRLV（トラム、電気、60 km/h、旅客 20）",
			},
			en = {
				"1970: BR 103.1 (locomotive, electric, 200 km/h)",
				"1970: MAN SL 192 (bus, combustion, 80 km/h, 16 passengers)",
				"1970: Schöma Tm 2/2 (tram, diesel, 70 km/h)",
				"1970: Shinjin Microbus (bus, combustion, 65 km/h, 15 passengers)",
				"1970: off sale — DL 3000 Witt, Ford Model AA, Gotha T1 Motor Car, Russian Class SU, Swiss Ge 2/2, Yellow Coach Model W",
				"1971: BR 218 (locomotive, diesel, 140 km/h)",
				"1972: EMD SD40-2 (locomotive, diesel, 105 km/h)",
				"1974: Mercedes-Benz O303 (bus, combustion, 90 km/h, 15 passengers)",
				"1975: Inter-City 125 (diesel train set, diesel, 200 km/h)",
				"1975: off sale — ALCO HH 600, British Class A4, CLe 2/4 Roter Pfeil, Mitsubishi Fuso B46, Saurer Tüscher, Schneider PB2",
				"1976: Beijing BK670 (bus, combustion, 70 km/h, 20 passengers)",
				"1976: Chevrolet C60 (bus, combustion, 80 km/h, 13 passengers)",
				"1976: Chinese Class DF5 (locomotive, diesel, 80 km/h)",
				"1976: Lockheed L-100 Hercules (aircraft, 400 km/h, 33 cargo)",
				"1978: DUEWAG Typ N8C (tram, electric, 70 km/h, 32 passengers)",
				"1978: EMD AEM-7 (locomotive, electric, 200 km/h)",
				"1978: McDonnell Douglas DC-10-30 (aircraft, 960 km/h, 100 passengers)",
				"1978: McDonnell Douglas DC-10-30CF (aircraft, 960 km/h, 99 cargo)",
				"1978: off sale — GAZ MM, Gaz MM Flatbed Truck",
				"1979: Toronto CRLV (tram, electric, 60 km/h, 20 passengers)",
			},
		},
		systems = {
			ja = {},
			en = {},
		},
	},
	background = {
		ja = "1960年代の日本は、高い経済成長の裏で、ひどい公害に苦しんでいました。熊本と新潟の水俣病、富山のイタイイタイ病、三重の四日市ぜんそくは、四大公害病と呼ばれました。車の排ガスも人の体をむしばみ始めました。1970年5月、東京・新宿の牛込柳町の交差点のまわりに住む62人を医師団が調べたところ、13人の血液から、職業病の目安を超える鉛が見つかりました。医師団は、交差点に詰まる車の排ガスに含まれる鉛が原因だと発表し、大きな騒ぎになりました。東京都のその後の調べでは、鉛中毒と言えるほどの住民はいないとされましたが、ガソリンに混ぜた鉛への不安は広がりました。これを受けて、ガソリンから鉛を抜く取り組みが進み、1975年にはレギュラーガソリンが無鉛になりました。同じ1970年の7月18日には、東京の環状七号線沿いの立正高校で、校庭で体育の授業を受けていた生徒43人が目やのどの痛みを訴え、これをきっかけに光化学スモッグが社会の問題になりました。その年の11月24日から12月18日まで開かれた臨時国会（第64回国会）は、のちに“公害国会”と呼ばれました。公害に関する14の法案がすべて成立し、公害対策基本法からは、生活環境を守ることを経済の発展と調和させるという“経済調和条項”が削られ、経済よりも環境を守ることを重んじる考え方がはっきり示されました。翌1971年7月1日には環境庁が発足しました。一方、米国では1970年に、車の排ガスを数年のうちに10分の1に減らすよう求めるマスキー法が定められましたが、米国の大手の自動車メーカーは強く反発し、実施は延期されました。1972年12月、米国環境保護庁の立ち会いの試験で、ホンダのCVCCエンジンは1975年から求められるマスキー法の基準を満たし、ホンダはこれを世界で初めてのことだと発表しました。触媒に頼らず、エンジンの中での燃やし方を工夫するだけで、排ガスをきれいにしたものでした。日本も、大気汚染防止法にもとづく環境庁の告示“自動車排出ガスの量の許容限度”で、同じ厳しさを求めました。米国が実施を延ばしたその厳しさを、日本はわずか5年でやり遂げました。1973年の規制から1978年の昭和53年度規制までに、新しい乗用車の1kmあたりの平均で、一酸化炭素は18.4gから2.1gへ、炭化水素は2.94gから0.25gへ、窒素酸化物は2.18gから0.25gへと、どれも10分の1前後になりました。規制が始まる前の車と比べると、一酸化炭素は5%、炭化水素と窒素酸化物は8%と、どれも1割に満たず、当時の環境白書は世界で最も厳しい規制だとしていました。トヨタなどは延期を求め、窒素酸化物の目標は2年延期されましたが、各社はCVCCや、三つの有害な成分をまとめて減らす三元触媒などで基準を達成しました。CVCCを積んだホンダのシビックは、米国環境保護庁の燃費の試験でも、1975年度から3年続けて最も燃費のよい車とされました。石油危機のあと、燃費のよい日本の小型車は海外で好まれ、1980年には米国で売れた乗用車の約5台に1台が日本車となり、日本の自動車の生産は米国を抜いて世界一になりました。",
		en = "Behind the rapid economic growth of the 1960s, Japan suffered terrible pollution. Minamata disease in Kumamoto and Niigata, itai-itai disease in Toyama and Yokkaichi asthma in Mie were called the four great pollution diseases. Car exhaust began to eat into people's health too. In May 1970 doctors examined 62 people living around the Ushigome-Yanagicho crossing in Shinjuku, Tokyo, and found lead in the blood of 13 above one of the thresholds for occupational poisoning. They blamed the lead in the exhaust of the cars crowding the crossing, and the announcement caused an uproar. The Tokyo government's later checks found no resident who could be called lead-poisoned, but fear of the lead added to petrol spread; in response, work began on taking the lead out of petrol, and regular petrol became unleaded in 1975. On 18 July 1970, at Rissho High School on the Kan-nana ring road in Tokyo, 43 pupils at a PE lesson in the school grounds complained of stinging eyes and sore throats, and photochemical smog became a national issue. The extraordinary session of the Diet held from 24 November to 18 December that year, the 64th, came to be called the \"Pollution Diet\". All fourteen pollution bills passed, and the so-called economic harmony clause of the Basic Law for Environmental Pollution Control, which said that the protection of the living environment should be in harmony with economic development, was struck out, making it plain that protecting the environment came before the economy. On 1 July 1971 the Environment Agency was founded. In America the Muskie Act of 1970 demanded that car exhaust be cut to a tenth within a few years, but the big American carmakers fought it hard and it was put off. In December 1972, in tests witnessed by the US Environmental Protection Agency, Honda's CVCC engine met the Muskie Act standards due from 1975, and Honda announced it as a world first. It cleaned the exhaust with no catalytic converter, simply by changing how the fuel burned inside the engine. Japan demanded the same strictness through the Environment Agency's notice on permissible limits for vehicle exhaust, under the Air Pollution Control Law. The strictness America had put off, Japan achieved in just five years. From the 1973 rules to the 1978 rules, the average for new cars per kilometre came down from 18.4 g to 2.1 g of carbon monoxide, from 2.94 g to 0.25 g of hydrocarbons and from 2.18 g to 0.25 g of nitrogen oxides, each to around a tenth. Against cars before any regulation, carbon monoxide was down to 5% and hydrocarbons and nitrogen oxides to 8%, each less than a tenth; the government's environmental white paper of the day called them the strictest rules in the world. Toyota and others asked for delay, and the nitrogen oxide target was put back two years, but the makers met it with the CVCC, the three-way catalyst that cuts all three harmful gases at once, and other means. Honda's Civic with the CVCC was also rated the most fuel-efficient car in the US Environmental Protection Agency's fuel economy tests for three years running from the 1975 model year. After the oil crises Japan's small, fuel-efficient cars found favour abroad; in 1980 about one in five cars sold in the United States was Japanese, and Japan overtook America to become the world's largest car producer.",
	},
	button = { ja = "企業本位ではなく、社会的責任", en = "Not for the company, but for society." },
	buttonTooltip = { ja = "ホンダ社史より。CVCC の開発陣は、マスキー法への対応を「企業本位の問題ではなく、自動車産業の社会的責任上なすべき義務」と考えた", en = "From Honda's company history: the CVCC team saw meeting the Muskie Act as a social duty of the car industry, not a matter of company interest." },
	image = "hummer_age_of_mobility::/features/era_and_region/art/japan_1970.tga",
	imageCredit = { ja = "AI 生成のイメージ（実際の写真ではありません）", en = "AI-generated image (not a real photograph)" },
	sources = {
		{ title = "医学書院: 牛込柳町の鉛害（文京医療生協の医師団が住民62人を検診、13人が血中鉛60μg/dl以上、排ガスの鉛が原因と発表）", url = "https://webview.isho.jp/journal/detail/abs/10.11477/mf.1401204142" },
		{ title = "The News Lens: 牛込柳町事件（東京都の調査では住民は鉛中毒ではないとされた、有鉛ガソリンへの関心）", url = "https://www.thenewslens.com/article/20524" },
		{ title = "SlashGear: Honda's 1972 CVCC (December 1972, first engine to pass the 1975 EPA standards, no catalytic converter)", url = "https://www.slashgear.com/1523733/what-made-honda-1972-cvcc-engine-technology-unique" },
		{ title = "Honda: Trajectory of Challenges 1970 (first car to comply with the US Clean Air Act solely through engine performance)", url = "https://global.honda/en/about/history-digest/1970/" },
		{ title = "環境省: 自動車排出ガス規制の経緯（ガソリン・LPG車、10モード平均値 1973年 CO 18.4・HC 2.94・NOx 2.18、1975年 2.10・0.25・1.20、1978年 NOx 0.25 g/km）", url = "https://www.env.go.jp/air/mat01_001.pdf" },
		{ title = "環境庁 告示第104号の通知（昭和53年度以降の乗用車の NOx、平均値0.25・許容限度0.48 g/km）", url = "https://www.env.go.jp/hourei/04/000024.html" },
		{ title = "昭和51年版 環境白書（未規制時を100として CO 5%・HC 8%、世界で最も厳しい規制）", url = "https://www.env.go.jp/policy/hakusyo/s51/2090.html" },
		{ title = "愛知県: 自動車排出ガス規制に関する法令（大気汚染防止法第19条、環境庁告示、保安基準、NOx 未規制比8%）", url = "https://kankyojoho.pref.aichi.jp/DownLoad/DownLoad/aozora2903.pdf" },
		{ title = "トヨタ75年史: 排出ガス規制への対応（延期の要請、三元触媒・酸素センサー）", url = "https://www.toyota-global.com/company/history_of_toyota/75years/text/entering_the_automotive_business/chapter2/section3/item6.html" },
		{ title = "トヨタ75年史: 1980年に生産世界一、米国の乗用車販売の21.3%が日本車", url = "https://www.toyota-global.com/company/history_of_toyota/75years/text/leaping_forward_as_a_global_corporation/chapter1/section1/item1.html" },
		{ title = "公害国会 (Wikipedia: 第64回臨時国会、11月24日〜12月18日、14法案、環境庁)", url = "https://ja.wikipedia.org/wiki/%E5%85%AC%E5%AE%B3%E5%9B%BD%E4%BC%9A" },
		{ title = "大和総研: 公害国会（環境保護を重視する考え方が明確になり、経済調和条項はすべて削除）", url = "https://www.dir.co.jp/report/research/capital-mkt/esg/keyword/128_pollution_session_of_the_diet.html" },
		{ title = "国立環境研究所: 光化学スモッグと鉛汚染（1970年7月18日 立正高校、5月 牛込柳町）", url = "https://www.nies.go.jp/kanko/kenkyu/pdf/972087-1.pdf" },
		{ title = "GAZOO: 53年度規制（1978年、CO 2.1g/km、HC・NOx 0.25g/km）", url = "https://gazoo.com/feature/gazoo-museum/nostalgic/18/12/28/" },
		{ title = "Honda: CVCC（1970年 マスキー法成立、1972年、マスキー法適合の第1号）", url = "https://global.honda/jp/guide/history-digest/1970/" },
		{ title = "Honda ファクトブック: シビック（'74年度 EPA 燃費テスト第1位は1200輸出仕様車、'75・'76年度は CVCC 輸出仕様車、'77年度 CVCC1500 で4年連続第1位）", url = "https://www.honda.co.jp/factbook/auto/CIVIC/19830922/cv83-002.html" },
		{ title = "大気浄化法 (Wikipedia: 1970年改正のマスキー法、CO・HC・NOx を1970-71年型の1/10以下に、ビッグスリーの激しい反発)", url = "https://ja.wikipedia.org/wiki/%E5%A4%A7%E6%B0%97%E6%B5%84%E5%8C%96%E6%B3%95" },
		{ title = "有鉛ガソリン (Wikipedia: 牛込柳町の事件を契機に無鉛化、1975年にレギュラーガソリンを無鉛化)", url = "https://ja.wikipedia.org/wiki/%E6%9C%89%E9%89%9B%E3%82%AC%E3%82%BD%E3%83%AA%E3%83%B3" },
		{ title = "四大公害病 (Wikipedia)", url = "https://ja.wikipedia.org/wiki/%E5%9B%9B%E5%A4%A7%E5%85%AC%E5%AE%B3%E7%97%85" },
		{ title = "光化学スモッグ (Wikipedia: 立正高校の生徒43名、体育の授業中、目とのどの痛み)", url = "https://ja.wikipedia.org/wiki/%E5%85%89%E5%8C%96%E5%AD%A6%E3%82%B9%E3%83%A2%E3%83%83%E3%82%B0" },
		{ title = "本田技研工業 75年史 第Ⅲ章第2節第3項 CVCCエンジン（「マスキー法への対応は企業本位の問題ではなく、自動車産業の社会的責任上なすべき義務である」）", url = "https://global.honda/jp/guide/history-digest/75years-history/chapter3/section2_3/" },
	},
}

J[1980] = {
	title = { ja = "さよなら国鉄", en = "Farewell to JNR" },
	impacts = {
		vehicles = {
			ja = {
				"1980年: AP1-88 ホーバークラフト（船、90 km/h、旅客 60）",
				"1980年: ボーイング バートル 234 チヌーク（ヘリコプター、269 km/h、旅客 20、貨物 20）",
				"1980年: 韶山4G（電車、電気、100 km/h）",
				"1980年: Kenworth K100E（トラック、内燃、120 km/h、貨物 30）",
				"1980年: 販売終了 — ALCO 4-8-8-4 ビッグボーイ、Ae 4/7、シトロエン U55 シティラマ、カーチス C-46 コマンドー、ミラノ市電 4000形、ペンシルベニア鉄道 GG1形、ザウラー Cタイプ、ZIS-150",
				"1981年: TGV PSE（電車、電気、300 km/h）",
				"1981年: 販売終了 — ロシア鉄道 Class FD",
				"1982年: エアバス A310-300F フレイター（飛行機、850 km/h、貨物 40）",
				"1982年: ロシア鉄道 Class VL80S（機関車、電気、110 km/h）",
				"1982年: 販売終了 — ユンカース Ju 52 アイアン・アニー",
				"1984年: 中国国鉄 DF4B形（機関車、ディーゼル、120 km/h）",
				"1984年: ショート 330 シェルパ（飛行機、455 km/h、旅客 20、貨物 20）",
				"1985年: エアバス A320（飛行機、753 km/h、旅客 45）",
				"1985年: Br. エアロスペース 146（飛行機、753 km/h、旅客 28）",
				"1985年: ブリティッシュ・エアロスペース 146 フレイター（飛行機、753 km/h、貨物 24）",
				"1985年: イタリア国鉄 ETR 450形（電車、電気、250 km/h）",
				"1985年: メルセデス・ベンツ O405 G（バス、内燃、80 km/h、旅客 24）",
				"1985年: 販売終了 — 中国国鉄 RM形、ドイツ鉄道 E 94形、ピアセッキ H-21 ワークホース、ソビエト路面電車 Xシリーズ、シャフハウゼン",
				"1986年: Berkhof Duvedec（バス、内燃、90 km/h、旅客 23）",
				"1986年: サンクトペテルブルク市電 LVS-86形（トラム、電気、70 km/h、旅客 28）",
				"1986年: 販売終了 — ロッキード L-1049 スーパー・コニー",
				"1987年: 販売終了 — KTM 1、ZIS-150タンクトラック",
				"1988年: フォッカー 100（飛行機、845 km/h、旅客 40）",
				"1988年: TGV Atlantique（電車、電気、300 km/h）",
				"1989年: GAZ 3307（トラック、内燃、90 km/h、貨物 16）",
				"1989年: 日本国鉄 EF66形（機関車、電気、120 km/h） — 時代背景の、JR貨物が新しく造った機関車",
				"1989年: 販売終了 — Twin Coach 44-S",
			},
			en = {
				"1980: AP1-88 Hovercraft (ship, 90 km/h, 60 passengers)",
				"1980: Boeing Vertol 234 Chinook (helicopter, 269 km/h, 20 passengers, 20 cargo)",
				"1980: Chinese Class SS4G (electric train set, electric, 100 km/h)",
				"1980: Kenworth K100E (truck, combustion, 120 km/h, 30 cargo)",
				"1980: off sale — ALCO 4-8-8-4 Big Boy, Ae 4/7, Citroën U55 Cityrama, Curtiss C-46 Commando, Milano Series 4000, Pennsylvanian Class GG1, Saurer C Type, ZIS-150",
				"1981: TGV PSE (electric train set, electric, 300 km/h)",
				"1981: off sale — Russian Class FD",
				"1982: Airbus A310 300F Freighter (aircraft, 850 km/h, 40 cargo)",
				"1982: Russian Class VL80S (locomotive, electric, 110 km/h)",
				"1982: off sale — Junkers JU-52 Iron Annie",
				"1984: Chinese Class DF4B (locomotive, diesel, 120 km/h)",
				"1984: Short 330 Sherpa (aircraft, 455 km/h, 20 passengers, 20 cargo)",
				"1985: Airbus A320 (aircraft, 753 km/h, 45 passengers)",
				"1985: Br. Aerospace 146 (aircraft, 753 km/h, 28 passengers)",
				"1985: Br. Aerospace 146 Freighter (aircraft, 753 km/h, 24 cargo)",
				"1985: Italian Class ETR 450 (electric train set, electric, 250 km/h)",
				"1985: Mercedes-Benz O405 G (bus, combustion, 80 km/h, 24 passengers)",
				"1985: off sale — Chinese Class RM, German Class E 94, Piasecki H-21 Workhorse, Russian X-Series, Schaffhausen",
				"1986: Berkhof Duvedec (bus, combustion, 90 km/h, 23 passengers)",
				"1986: St.Petersburg LVS-86 (tram, electric, 70 km/h, 28 passengers)",
				"1986: off sale — Lockheed L-1049 Super Connie",
				"1987: off sale — KTM 1, ZIS-150 Tank Truck",
				"1988: Fokker 100 (aircraft, 845 km/h, 40 passengers)",
				"1988: TGV Atlantique (electric train set, electric, 300 km/h)",
				"1989: GAZ 3307 (truck, combustion, 90 km/h, 16 cargo)",
				"1989: Japanese Class EF66 (locomotive, electric, 120 km/h) — the locomotive JR Freight built anew in the background",
				"1989: off sale — Twin Coach 44-S",
			},
		},
		systems = {
			ja = {},
			en = {},
		},
	},
	background = {
		ja = "東海道新幹線が開業した1964年度、日本国有鉄道（国鉄）は赤字に転じました。原因は一つではありませんでした。車や飛行機に客と荷物を奪われ、政治の求めに応じて赤字の地方の線を造り続け、運賃を上げるにも国会の承認が要りました。1980年度には1年の赤字が1兆円を超えていました。長期債務は、設備への投資と赤字のためにふくらみ続け、1983年度の末には約20兆円にのぼり、その利息だけで年に約1兆4,000億円を払うようになっていました。全国を一つの巨大な組織で動かすため、地域に合った工夫がしにくく、労使の対立やストライキも続いていました。経団連の会長だった土光敏夫が率いた臨時行政調査会は1982年に、5年以内の分割民営化を求め、中曽根康弘内閣がそれを進めました。そして1987年4月1日、国鉄は分割されて民営化され、北海道・東日本・東海・西日本・四国・九州の6つの旅客鉄道会社と、日本貨物鉄道（JR貨物）の、7つのJRが発足しました。国鉄が残した長期債務は、合わせて37.1兆円にのぼりました。1986年に約27万7千人いた職員のうち、JRに必要とされたのは約20万1千人でした。約5万3千人が自ら辞め、約2万3千人は国鉄清算事業団に移って3年の間、再就職の支援を受けました。3年のあいだに仕事が決まらなかった1,047人は1990年に解雇され、長い裁判が続きました。借金のうち約25.5兆円は清算事業団に移されましたが、土地や株の売却が進まず、1998年には約28兆円にふくらみ、約24兆円は国の一般会計、つまり国民の負担となりました。重い借金を国に残して身軽になったJRには、新しい動きも生まれました。民営化のあと、コンテナの荷物が好調だったJR貨物は、貨物列車を増やすための機関車を急いで必要としていました。新しい型の機関車の開発も始めていましたが、それを待つ余裕はなく、国鉄が1968年から1974年にかけて高速の貨物列車のために造った強力な電気機関車EF66形を、つなぎとして改良して造ることにしました。1989年から1991年にかけて、川崎重工業の手で、前面の形を改め、運転室に冷房を付けたEF66形の100番台33両が製造されました。1989年2月にできた最初の1両は、国鉄の時代から数えて6年4か月ぶりの、新しい機関車でした。",
		en = "In fiscal 1964, the year the Tokaido Shinkansen opened, Japanese National Railways (JNR) fell into deficit. There was more than one cause: it lost passengers and freight to cars and aircraft, it went on building loss-making rural lines at the politicians' behest, and it could not raise fares without the Diet's approval. By fiscal 1980 its yearly loss was over a trillion yen. Swollen by investment and by the deficits, its long-term debt reached about 20 trillion yen by the end of fiscal 1983, and the interest alone came to about 1.4 trillion yen a year. Run as one giant organisation for the whole country, it found it hard to do what suited each region, and labour disputes and strikes went on. The administrative reform council led by Doko Toshio, former head of the Keidanren business federation, called in 1982 for break-up and privatisation within five years, and the cabinet of Nakasone Yasuhiro carried it through. On 1 April 1987 JNR was broken up and privatised, and seven JR companies were born: six passenger railways for Hokkaido, East Japan, Central Japan, West Japan, Shikoku and Kyushu, and the Japan Freight Railway (JR Freight). The long-term debt JNR left behind came to 37.1 trillion yen. Of the roughly 277,000 staff of 1986, about 201,000 were needed by the JRs. About 53,000 left of their own accord, and about 23,000 went to the JNR Settlement Corporation, which helped them find new jobs over three years. The 1,047 still without work at the end of the three years were dismissed in 1990, and long court battles followed. About 25.5 trillion yen of the debt went to the Settlement Corporation, but sales of land and shares lagged, the debt grew to about 28 trillion yen by 1998, and about 24 trillion was taken over by the state's general account, that is, by the taxpayer. Freed of the old debts, the JRs found new life. After privatisation, with container traffic booming, JR Freight urgently needed locomotives to run more freight trains. It had begun developing a new type, but could not wait for it, so as a stopgap it chose to build an improved version of the EF66, the powerful electric locomotive JNR had built from 1968 to 1974 for fast freight trains. From 1989 to 1991 Kawasaki Heavy Industries built 33 locomotives of the EF66 100 subclass, with a reshaped front and air-conditioned cabs. The first, finished in February 1989, was the first new locomotive in six years and four months, counting from the JNR days.",
	},
	button = { ja = "JRの汽笛を、鳴らせ！", en = "Sound the JR whistle!" },
	buttonTooltip = { ja = "1987年4月1日午前0時、汐留駅で国鉄総裁の杉浦喬也と運輸大臣の橋本龍太郎が蒸気機関車の汽笛を鳴らし、国鉄の終わりと JR の始まりを告げた", en = "At midnight on 1 April 1987, at Shiodome, JNR's president Sugiura Takaya and transport minister Hashimoto Ryutaro sounded a steam locomotive's whistle to close JNR and open JR." },
	image = "hummer_age_of_mobility::/features/era_and_region/art/japan_1980.tga",
	imageCredit = { ja = "1987年3月、新宿駅に掲げられた国鉄のさよならの看板。写真：Shellparakeet、CC0", en = "JNR's farewell sign at Shinjuku station, March 1987. Photo: Shellparakeet, CC0" },
	sources = {
		{ title = "国鉄分割民営化 (Wikipedia: 1964年度の赤字、モータリゼーションと航空、我田引鉄の赤字ローカル線、運賃は国会の承認、1980年度1兆円、土光臨調1982年、中曽根内閣、JR7社)", url = "https://ja.wikipedia.org/wiki/%E5%9B%BD%E9%89%84%E5%88%86%E5%89%B2%E6%B0%91%E5%96%B6%E5%8C%96" },
		{ title = "昭和59年版 運輸白書（58年度末の長期債務は約20兆円、58年度の利子負担1兆4,000億円）", url = "https://www.mlit.go.jp/hakusyo/transport/shouwa59/ind000504/001.html" },
		{ title = "国土交通省 運輸白書: 国鉄長期債務 37.1兆円と清算事業団", url = "https://www.mlit.go.jp/hakusyo/transport/heisei10/index2014/1020141.html" },
		{ title = "日本財団図書館: 国鉄改革と職員（27万7千人、20万1千人、5万3千人、2万3千人）", url = "https://nippon.zaidan.info/seikabutsu/1996/00502/contents/011.htm" },
		{ title = "乗りものニュース: 国鉄債務の国民負担 24.2兆円", url = "https://trafficnews.jp/post/127391" },
		{ title = "国土交通省 運輸白書 平成8年度: 日本国有鉄道清算事業団（3年間の再就職対策期間の終了に伴う解雇 1,047人）", url = "https://www.mlit.go.jp/hakusyo/transport/heisei08/pt1/810206.html" },
		{ title = "JNR Class EF66 (Wikipedia: 100 subclass, 1989, Kawasaki, 33 built)", url = "https://en.wikipedia.org/wiki/JNR_Class_EF66" },
		{ title = "国鉄EF66形電気機関車 (Wikipedia: 0番台は1968〜1974年の高速貨物列車専用機、100番台はコンテナ貨物輸送の好調を受けた列車増発に対応し新型機までの過渡的な措置、前面の形と冷房、1989〜1991年に33両、101号機は国鉄・JRで6年4か月ぶりの新製機関車)", url = "https://ja.wikipedia.org/wiki/%E5%9B%BD%E9%89%84EF66%E5%BD%A2%E9%9B%BB%E6%B0%97%E6%A9%9F%E9%96%A2%E8%BB%8A" },
		{ title = "文春オンライン: ご存知ですか？ 3月31日は国鉄最後の日です（4月1日午前0時、汐留駅構内の吹鳴式、杉浦総裁と橋本運輸大臣がC56の汽笛を鳴らす）", url = "https://bunshun.jp/articles/-/1916" },
	},
}

J[1990] = {
	title = { ja = "時速300kmの“のぞみ”", en = "The 300 km/h Nozomi" },
	impacts = {
		vehicles = {
			ja = {
				"1990年: アグスタウェストランド AW101 マーリン（ヘリコプター、278 km/h、旅客 15）",
				"1990年: ヘラクレス XI 曳航船（船、32 km/h、貨物 280）",
				"1990年: ニューフライヤー D40（バス、内燃、90 km/h、旅客 17）",
				"1990年: スイス連邦鉄道 Re 450形（電車、電気、140 km/h）",
				"1990年: Vienna Type LH（トラム、電気、70 km/h）",
				"1990年: 販売終了 — ベル 47、EMD F A-ユニット、GMC 660 DFM、MS シュタット・キール、ピッツバーグ鉄道 1643形、スカニア・ヴァビス H15、スイス連邦鉄道 Re 4/4 I形、テラノヴァ、ユルディンゲン・レールバス、ヴォトランス・トウボート・カーゴ、ZIS-155",
				"1991年: ICE 1（電車、電気、280 km/h）",
				"1993年: ミル Mi-26TC（ヘリコプター、295 km/h、貨物 30）",
				"1993年: 富山地方鉄道8000形（トラム、電気、60 km/h、旅客 20）",
				"1994年: バルティカ（船、40 km/h、魚 80）",
				"1994年: 販売終了 — ボレアリス",
				"1995年: ボンバルディア K4000形（トラム、電気、80 km/h、旅客 35）",
				"1995年: GE P42DC形（機関車、ディーゼル、160 km/h）",
				"1995年: HADAG タイプ 2000（船、35 km/h、旅客 25）",
				"1995年: TGV Duplex（電車、電気、320 km/h）",
				"1995年: ツポレフ Tu-204（飛行機、850 km/h、旅客 70）",
				"1995年: ツポレフ Tu-204C フレイター（飛行機、850 km/h、貨物 51）",
				"1995年: 販売終了 — DUEWAG動力車、ダグラス DC-3、GE 25トン スイッチャー、Saurer C Typeダンプカー、Saurer C Typeトラック",
				"1996年: デイメン・タンカー 800（船、28 km/h、貨物 180）",
				"1996年: Maz 103（バス、内燃、100 km/h、旅客 19）",
				"1996年: ノルウェー国鉄 El 18形（機関車、電気、200 km/h）",
				"1996年: タルボット タレント 1（気動車、ディーゼル、140 km/h）",
				"1996年: 販売終了 — ヴォトランス・トウボート・タンカー",
				"1997年: メルセデス・ベンツ シターロG1（バス、内燃、80 km/h、旅客 28）",
				"1997年: Volvo 5000（バス、内燃、100 km/h、旅客 17）",
				"1998年: ボーイング 737-700（飛行機、974 km/h、旅客 50）",
				"1998年: ボーイング 737-700C フレイター（飛行機、974 km/h、貨物 40）",
				"1998年: 中国鉄道 SS9G（機関車、電気、170 km/h）",
				"1998年: Eurocopter 120B Colibri（ヘリコプター、210 km/h、旅客 12）",
				"1998年: 販売終了 — ダグラス DC-4",
				"1999年: Freightliner FLD 112（トラック、内燃、100 km/h、貨物 38）",
				"1999年: Volvo FH12（トラック、内燃、100 km/h、貨物 34）",
			},
			en = {
				"1990: AgustaWestland AW101 Merlin (helicopter, 278 km/h, 15 passengers)",
				"1990: Hercules XI Towboat (ship, 32 km/h, 280 cargo)",
				"1990: New Flyer D40 (bus, combustion, 90 km/h, 17 passengers)",
				"1990: Swiss Re 450 DPZ (electric train set, electric, 140 km/h)",
				"1990: Vienna Type LH (tram, electric, 70 km/h)",
				"1990: off sale — Bell 47, EMD F A-Unit, GMC 660 DFM, MS Stadt Kiel, Pittsburgh PCC 1643, Scania-Vabis H15, Swiss Re 4/4 I, Terra Nova, Uerdingen Railbus, Votrans Towboat Cargo, Zis-155",
				"1991: ICE 1 (electric train set, electric, 280 km/h)",
				"1993: Mil Mi-26TC (helicopter, 295 km/h, 30 cargo)",
				"1993: Toyama 8000 (tram, electric, 60 km/h, 20 passengers)",
				"1994: Baltica (ship, 40 km/h, 80 fish)",
				"1994: off sale — Borealis",
				"1995: Bombardier K4000 (tram, electric, 80 km/h, 35 passengers)",
				"1995: GE P42DC (locomotive, diesel, 160 km/h)",
				"1995: HADAG Type 2000 (ship, 35 km/h, 25 passengers)",
				"1995: TGV Duplex (electric train set, electric, 320 km/h)",
				"1995: Tupolev Tu-204 (aircraft, 850 km/h, 70 passengers)",
				"1995: Tupolev Tu-204C Freighter (aircraft, 850 km/h, 51 cargo)",
				"1995: off sale — DUEWAG Motor Car, Douglas DC-3, GE 25-ton Switcher, Saurer C Type Tipper Truck, Saurer C Type Truck with Side",
				"1996: Damen Tanker 800 (ship, 28 km/h, 180 cargo)",
				"1996: Maz 103 (bus, combustion, 100 km/h, 19 passengers)",
				"1996: Norwegian Class El 18 (locomotive, electric, 200 km/h)",
				"1996: Talbot Talent 1 (diesel train set, diesel, 140 km/h)",
				"1996: off sale — Votrans Towboat Tanker",
				"1997: Mercedes-Benz Citaro G1 (bus, combustion, 80 km/h, 28 passengers)",
				"1997: Volvo 5000 (bus, combustion, 100 km/h, 17 passengers)",
				"1998: Boeing 737-700 (aircraft, 974 km/h, 50 passengers)",
				"1998: Boeing 737-700-C Freighter (aircraft, 974 km/h, 40 cargo)",
				"1998: China Railways SS9G (locomotive, electric, 170 km/h)",
				"1998: Eurocopter 120B Colibri (helicopter, 210 km/h, 12 passengers)",
				"1998: off sale — Douglas DC-4",
				"1999: Freightliner FLD 112 (truck, combustion, 100 km/h, 38 cargo)",
				"1999: Volvo FH12 (truck, combustion, 100 km/h, 34 cargo)",
			},
		},
		systems = {
			ja = {},
			en = {},
		},
	},
	background = {
		ja = "1990年代、大阪と福岡のあいだでは、新幹線と飛行機が旅客を激しく奪い合っていました。JR西日本は空の便に勝とうと、最高時速350km、新大阪〜博多を2時間以内で結ぶことを目標に、新しい車両の開発に乗り出しました。こうして生まれたのが、とがった長い鼻先を持つ500系でした。1997年3月22日、500系の“のぞみ”は山陽新幹線の新大阪〜博多で営業運転を始め、日本の営業列車として初めて時速300kmを出しました。新大阪〜博多は、それまでののぞみの2時間32分から2時間17分に縮まりました。時速300kmの営業運転では、1989年にフランスのTGVが先を越していましたが、500系は広島〜小倉を平均時速261.8kmで走り、世界でいちばん速い定期列車としてギネスブックに載りました。11月には東海道新幹線にも乗り入れ、東京〜博多を4時間49分で結びました。新幹線が速さと並んで世界を驚かせたのが、その本数と正確さでした。のちに東海道新幹線はのぞみだけで1時間に最大13本、朝の東京駅を最短3分おきに出ていくほどの過密なダイヤを組むようになりました。それでも2024年度、自然災害による遅れも含めて、1列車あたりの平均遅延時分は1.4分でした。同じ年、ドイツ鉄道の長距離列車の定時運行率は62.5%、フランスのTGV（国内）は約76%でした。ドイツ鉄道は途中の駅も含めて6分未満の遅れを、フランスの運輸規制機関 ART は終点で5分を境に定時と数えていましたが、新幹線の数字はそうした線を引かず、すべての遅れを数に入れたものでした。高速鉄道は、1981年に開業したフランスのTGVに続いて、1990年代には欧州の各国へ、2000年代にはアジアへと広がっていきました。かつて「世界の四バカ」と言われた新幹線は、世界が追いかける手本になっていました。",
		en = "In the 1990s the Shinkansen and the airlines fought hard for passengers between Osaka and Fukuoka. To beat the flights, JR West set out to build a new train aiming at 350 km/h and Shin-Osaka to Hakata in under two hours. The result was the 500 Series, with its long, pointed nose. On 22 March 1997 the 500 Series Nozomi began running on the Sanyo Shinkansen between Shin-Osaka and Hakata, the first train in Japanese service to reach 300 km/h. Shin-Osaka to Hakata came down from 2 hours 32 minutes on the earlier Nozomi to 2 hours 17 minutes. In 300 km/h service France's TGV had got there first, in 1989, but the 500 Series ran Hiroshima to Kokura at an average of 261.8 km/h and entered the Guinness Book as the world's fastest scheduled train. In November it began running onto the Tokaido Shinkansen too, linking Tokyo and Hakata in 4 hours 49 minutes. As much as its speed, the world was struck by the Shinkansen's frequency and punctuality. The Tokaido Shinkansen later came to run up to 13 Nozomi trains an hour, leaving Tokyo Station in the morning as little as three minutes apart. Even so, in fiscal 2024 its average delay per train was 1.4 minutes, natural disasters included. That same year 62.5% of Deutsche Bahn's long-distance trains counted as on time, and about 76% of France's domestic TGVs. Deutsche Bahn counted a train as on time if it was less than six minutes late at every stop, and France's transport regulator, the ART, drew the line at five minutes at the terminus; the Shinkansen figure drew no such line and counted every delay. High-speed rail, after France's TGV of 1981, spread across Europe in the 1990s and to Asia in the 2000s. The Shinkansen, once called one of the world's four great follies, had become the model the world was chasing.",
	},
	button = { ja = "日本を代表する列車は、大和言葉であるべき", en = "Japan's flagship train should bear a native Japanese name." },
	buttonTooltip = { ja = "作家の阿川弘之の言葉。1991年、娘の阿川佐和子が伝えたこの言葉がきっかけで、新しい最速の列車の愛称は“のぞみ”に決まったとされる", en = "The writer Agawa Hiroyuki's words. Passed on by his daughter Agawa Sawako in 1991, they are said to have led to the name Nozomi (hope) for the new fastest train." },
	image = "hummer_age_of_mobility::/features/era_and_region/art/japan_1990.tga",
	imageCredit = { ja = "2008年、山陽新幹線を走る500系“のぞみ”。写真：Mitsuki-2368、CC BY-SA 3.0（16:9 に切り抜き・縮小）", en = "A Series 500 Nozomi on the Sanyo Shinkansen, 2008. Photo: Mitsuki-2368, CC BY-SA 3.0 (cropped to 16:9 and resized)" },
	sources = {
		{ title = "JR東海 統合報告書2025（2024年度の平均遅延時分1.4分／運行1列車、自然災害等を含む。のぞみ最大12本の経緯）", url = "https://company.jr-central.co.jp/ir/annualreport/_pdf/annualreport2025-13.pdf" },
		{ title = "JR東海 2026年3月ダイヤ改正（のぞみ1時間最大13本、東京駅7時台は最短3分間隔）", url = "https://jr-central.co.jp/news/release/_pdf/000044803.pdf" },
		{ title = "DB24 Quality Report (Fernverkehr punctuality 62.5% in 2024, under six minutes at every stop)", url = "https://ir.deutschebahn.com/fileadmin/Englisch/2025e/DB24_Quality_Report.pdf" },
		{ title = "ART: bilan ferroviaire 2024 (TGV domestique, 24% de retards au seuil de 5 minutes)", url = "https://www.lechotouristique.com/wp-content/uploads/2025/06/bilan-ferroviaire-france-2024-plaquette-a-mi-annee.pdf" },
		{ title = "IRG-Rail 14th Market Monitoring Report (punctuality thresholds differ by country, from 3 to 20 minutes)", url = "https://www.amt-autoridade.pt/media/5839/2026_irg-rail_14th_mm_report_-_main_report.pdf" },
		{ title = "鉄道コム: 「ペガサス」になっていたかも? 愛称は「のぞみ」に（航空機との競争、最高350km/h・新大阪〜博多2時間以内の目標、1997年3月22日デビュー）", url = "https://www.tetsudo.com/report/364/2.html" },
		{ title = "トレたび: 500系（日本初の300km/h営業運転、2時間32分→2時間17分、広島〜小倉の平均261.8km/hでギネス、11月に東京乗り入れ4時間49分）", url = "https://www.toretabi.jp/railway_info/entry-8260.html" },
		{ title = "SNCF TGV Atlantique (Wikipedia: 300 km/h revenue service from 20 September 1989)", url = "https://en.wikipedia.org/wiki/SNCF_TGV_Atlantique" },
		{ title = "nippon.com: 新幹線開業60年（高速鉄道は1990年代に欧米、2000年代にアジアへ）", url = "https://www.nippon.com/ja/in-depth/d01046/" },
	},
}

J[2000] = {
	title = { ja = "富山の路面電車", en = "The trams of Toyama" },
	impacts = {
		vehicles = {
			ja = {
				"1993年: 富山地方鉄道8000形（トラム、電気、60 km/h、旅客 20） — 時代背景の、富山の市内電車（1993年から登場）",
				"2000年: ボンバルディア DHC-8（飛行機、648 km/h、旅客 30）",
				"2000年: ドレスデン市電 カーゴトラム（トラム、電気、60 km/h、貨物 60）",
				"2000年: ドイツ鉄道 185形（機関車、電気、160 km/h）",
				"2000年: シュコダ 10 T（トラム、電気、70 km/h、旅客 25）",
				"2000年: 販売終了 — オーストリア連邦鉄道 1042形、デ・ハビランド DH.106 コメット、ドイツ連邦鉄道 V 100形、ロッキード L-100 ハーキュリーズ、ロッキード L-1049D/H スーパー・コニー、Mercedes-Benz O 6600、チューリッヒ市交通局 Be 4/6形",
				"2001年: Be 5/6 Cobra（トラム、電気、60 km/h、旅客 45）",
				"2003年: ダメン・ファスト・フェリー（船、75 km/h、旅客 55）",
				"2004年: 販売終了 — ロシア鉄道 Class P36、Toronto PCC A-7",
				"2005年: カマン K-MAX（ヘリコプター、190 km/h、貨物 15）",
				"2005年: 販売終了 — ブリストル タイプ 170 フレイター、カナダエア CL-44 フレイター、GM ニュー・ルック フィッシュボウル、新幹線0系、タトラ T4（旅客）",
				"2006年: 販売終了 — ロシア鉄道 Class TE3",
				"2007年: アイリスバス クロスウェイ LE（バス、内燃、120 km/h、旅客 20）",
				"2008年: ボンバルディア DHC-8 フレイター（飛行機、648 km/h、貨物 30）",
				"2008年: ドイツ鉄道 246形（機関車、ディーゼル、160 km/h）",
				"2008年: ライト ストリートカー（バス、内燃、70 km/h、旅客 28）",
				"2008年: 販売終了 — LM 68",
				"2009年: 中国国鉄 HXD3B形（機関車、電気、120 km/h）",
			},
			en = {
				"1993: Toyama 8000 (tram, electric, 60 km/h, 20 passengers) — the Toyama city tram of the background (in service since 1993)",
				"2000: Bombardier DHC-8 (aircraft, 648 km/h, 30 passengers)",
				"2000: Dresden CarGoTram (tram, electric, 60 km/h, 60 cargo)",
				"2000: German Class 185 (locomotive, electric, 160 km/h)",
				"2000: Skoda 10 T (tram, electric, 70 km/h, 25 passengers)",
				"2000: off sale — Austrian Class 1042, De Havilland DH.106 Comet, German Class V 100, Lockheed L-100 Hercules, Lockheed L-1049D/H Super Connie, Mercedes-Benz O 6600, Zurich Be 4/6 Mirage",
				"2001: Be 5/6 Cobra (tram, electric, 60 km/h, 45 passengers)",
				"2003: Damen Fast Ferry (ship, 75 km/h, 55 passengers)",
				"2004: off sale — Russian Class P36, Toronto PCC A-7",
				"2005: Kaman K-MAX (helicopter, 190 km/h, 15 cargo)",
				"2005: off sale — Bristol Type 170 Freighter, Canadair CL-44 Freighter, GM New Look Fishbowl, Shinkansen 0 Series, Tatra T4 (passenger)",
				"2006: off sale — Russian Class TE3",
				"2007: Irisbus Crossway LE (bus, combustion, 120 km/h, 20 passengers)",
				"2008: Bombardier DHC-8 Freighter (aircraft, 648 km/h, 30 cargo)",
				"2008: German Class 246 (locomotive, diesel, 160 km/h)",
				"2008: Wright StreetCar (bus, combustion, 70 km/h, 28 passengers)",
				"2008: off sale — LM 68",
				"2009: Chinese Class HXD3B (locomotive, electric, 120 km/h)",
			},
		},
		systems = {
			ja = {},
			en = {},
		},
	},
	background = {
		ja = "富山県の県庁所在地、富山市では、町が郊外へ広がり、暮らしが車に大きく頼るようになっていました。JRの富山港線は、乗客が減り続けて廃止も心配されていました。そのうえ、北陸新幹線のために富山駅を高架にする工事で、この線も一緒に高架にすべきかが問われていました。公共交通を軸に町を中心へまとめる“コンパクトなまちづくり”を掲げた富山市は、線を残して路面電車に造り替えることにしました。税金を使う計画には市民の理解が要り、市長の森雅志は自ら120回も説明会に出て、激しい意見のやり取りを重ねました。市民の代表とともにフランスのストラスブールなど路面電車の進んだ町を視察し、その様子をニュースの映像で伝えると、説明会の空気は一変し、「路面電車はいつできるの？」という声も出始めたと、森はのちに振り返りました。運営は、富山市が線路と施設を整え、市などが出資する富山ライトレール社が運行する“公設民営”の方式でした。富山駅北から奥田中学校前までは新しく道路の上に線路を敷き、そこから海辺の岩瀬浜までは元の線路を走りました。車両は、2つの車体をつないだ、床が低く乗り降りしやすい新しい低床車（TLR0600形）でした。2006年4月29日、富山ライトレール社の富山港線が、“ポートラム”の愛称で開業しました。運賃は大人200円の均一で、運行本数は約3.5倍に増え、昼間は10〜15分おきに来るようになりました。1日の乗客数はJRの時代の2005年度の約3,200人から、2006年度には約4,900人に増えました。2009年には中心街を回る環状線が開業し、新しい低床車“セントラム”が運行を始めました。一方、富山駅の南には、1993年から新しい8000形の電車が走る、富山地方鉄道の市内電車がありました。2020年3月21日、富山駅の下をくぐって北のポートラムと南の市内電車がつながり、直通運転が始まりました。廃止もささやかれた線は、町の南北を結ぶ路面電車の軸になったのでした。",
		en = "In Toyama, the prefectural capital, the town had spread out into the suburbs and daily life had come to depend heavily on the car. Riders on JR's Toyama Port Line had kept falling and it was feared it might close; on top of that, the elevation of Toyama Station for the Hokuriku Shinkansen raised the question of whether to lift this line onto the viaduct too. The city of Toyama, which had set out to build a \"compact city\" gathered round public transport, chose to keep the line and rebuild it as a tramway. Spending public money needed the citizens' support, and Mayor Mori Masashi went to 120 briefings himself, through heated exchanges. When he visited Strasbourg and other tram cities with citizens' representatives and the trip was shown on the TV news, the mood at the briefings changed, Mori later recalled, and people began asking, \"When will the tram be ready?\" It was run on the \"public build, private operate\" model: the city built the track and facilities, and Toyama Light Rail, a company part-owned by the city, ran the trains. From Toyama Station North to Okuda Chugakko-mae new track was laid in the street, and from there to Iwasehama by the sea the trams used the old line. The cars were new low-floor two-section trams (the TLR0600). On 29 April 2006 Toyama Light Rail's Toyama Port Line opened as a tramway, nicknamed the Portram. The flat adult fare was 200 yen, the service ran about 3.5 times as often, every 10 to 15 minutes by day, and riders per day rose from about 3,200 in fiscal 2005, under JR, to about 4,900 in fiscal 2006. In 2009 a loop line opened round the city centre, served by new low-floor trams called \"Centram\". South of Toyama Station ran the Toyama Chiho Railway's city trams, where the new 8000 cars had run since 1993. On 21 March 2020 the Portram in the north and the city trams in the south were joined beneath Toyama Station and began running through. The line once feared for closure had become the north–south tram axis of the city.",
	},
	button = { ja = "路面電車は、いつできるの？", en = "When will the tram be ready?" },
	buttonTooltip = { ja = "富山市長・森雅志の回想より。LRT の映像が流れると、説明会で「路面電車はいつできるの？」という声が出始めた", en = "Recalled by Toyama mayor Mori Masashi: after LRT footage was broadcast, residents at briefings began asking when the tram would come." },
	image = "hummer_age_of_mobility::/features/era_and_region/art/japan_2000.tga",
	imageCredit = { ja = "2015年、旧 JR 富山港線の線路を走るポートラム。写真：Toshinori baba、CC BY-SA 4.0（16:9 に切り抜き・縮小）", en = "Portram on the former JR Toyamako Line track, 2015. Photo: Toshinori baba, CC BY-SA 4.0 (cropped to 16:9 and resized)" },
	sources = {
		{ title = "国土交通白書 平成20年度: 富山ライトレール（本数約3.5倍、10〜15分間隔、約3,200人→約4,900人）", url = "https://www.mlit.go.jp/hakusyo/mlit/h20/hakusho/h21/html/k113c000.html" },
		{ title = "国土交通省: 富山ライトレールの開業（2006年4月29日）", url = "https://www.mlit.go.jp/common/000056382.pdf" },
		{ title = "富山北部高校: 富山港線の資料（均一運賃 200円）", url = "https://www.tomihoku-h.tym.ed.jp/wp-content/uploads/2020/03/toyama_portline.pdf" },
		{ title = "鉄道コム: 富山都心線とセントラム（2009年）", url = "https://www.tetsudo.com/report/226/" },
		{ title = "鉄道コム: 富山港線のLRT化（利用者が減る富山港線を富山駅の高架化に合わせて高架化すべきか、公共交通を軸にしたコンパクトなまちづくり）", url = "https://www.tetsudo.com/report/225/2.html" },
		{ title = "国土交通省 ESTデータベース: 富山市（市街地の拡散が進み自動車交通に高く依存、コンパクトなまちづくり、廃線の危機にあったJR富山港線の再生）", url = "https://www.mlit.go.jp/sogoseisaku/environment/est_database/toyama/01.html" },
		{ title = "東洋経済オンライン: 富山の南北直通（2020年3月21日）", url = "https://toyokeizai.net/articles/-/340425" },
		{ title = "富山ライトレール (Wikipedia: 公設民営、富山駅北〜奥田中学校前の併用軌道、TLR0600形)", url = "https://ja.wikipedia.org/wiki/%E5%AF%8C%E5%B1%B1%E3%83%A9%E3%82%A4%E3%83%88%E3%83%AC%E3%83%BC%E3%83%AB" },
		{ title = "富山地方鉄道8000形電車 (Wikipedia: 1993年、5両、市内電車)", url = "https://ja.wikipedia.org/wiki/%E5%AF%8C%E5%B1%B1%E5%9C%B0%E6%96%B9%E9%89%84%E9%81%938000%E5%BD%A2%E9%9B%BB%E8%BB%8A" },
		{ title = "土木学会 行動する技術者たち web版 Vol.16: 森雅志氏（富山市長）（ストラスブールなどの視察をニュース映像で PR、「この放送が流れて、説明会の雰囲気が一変したね。路面電車はいつできるの？…という声も出始めた」）", url = "https://committees.jsce.or.jp/engineers/system/files/w16.pdf" },
	},
}

J[2010] = {
	title = { ja = "5日後の三陸鉄道", en = "The Sanriku Railway, five days later" },
	impacts = {
		vehicles = {
			ja = {
				"2010年: 長春3000形（トラム、電気、70 km/h、旅客 60）",
				"2010年: 販売終了 — 北京BK670、カプ アルコナ、EMD SD40-2、いすゞ・BU10P、MAN 19.304、メルセデス・ベンツ O303、メトロライナー、NoHAB AA16",
				"2011年: スホーイ・スーパージェット 100（飛行機、870 km/h、旅客 40）",
				"2011年: 販売終了 — メリディアン・フェリー",
				"2012年: 販売終了 — TGV PSE",
				"2013年: エアバス・カナダ A220（飛行機、830 km/h、旅客 45）",
				"2013年: エアバス H225 スーパーピューマ（ヘリコプター、288 km/h、旅客 12）",
				"2013年: ES1 ラストチカ（電車、電気、160 km/h）",
				"2013年: ルイーズ・デイマン（船、30 km/h、貨物 400）",
				"2013年: MS ディアマント（船、45 km/h、旅客 70）",
				"2014年: FAW Jiefang J6P（トラック、内燃、120 km/h、貨物 40）",
				"2014年: Moscow Vityaz M（トラム、電気、70 km/h、旅客 37）",
				"2014年: RABe 502 Twindexx（電車、電気、200 km/h）",
				"2015年: ヴァーゴ曳航船（船、40 km/h、商品 400）",
				"2015年: 販売終了 — 中国国鉄 DF5形、DUEWAG Typ N8C、EMD AEM-7、インターシティ 125、イタリア国鉄 ETR 450形、トロント CRLV",
				"2016年: 復興号（電車、電気、350 km/h）",
				"2017年: 珠海 GTQ（バス、電気、60 km/h、旅客 30） — バニラで最初の電気のバス",
				"2017年: 販売終了 — シコルスキーS-64スカイクレーン",
				"2018年: CAF ウルボス 3（トラム、電気、70 km/h、旅客 43）",
				"2018年: シュタッドラー ユーロデュアル（機関車、電気、160 km/h）",
				"2019年: メルセデス・ベンツ eシターロ（バス、電気、70 km/h、旅客 20）",
			},
			en = {
				"2010: Changchun 3000 (tram, electric, 70 km/h, 60 passengers)",
				"2010: off sale — Beijing BK670, Cap Arkona, EMD SD40-2, Isuzu BU10P, MAN 19.304, Mercedes-Benz O303, Metroliner, NoHAB AA16",
				"2011: Sukhoi Superjet 100 (aircraft, 870 km/h, 40 passengers)",
				"2011: off sale — Meridian Ferry",
				"2012: off sale — TGV PSE",
				"2013: Airbus Canada A220 (aircraft, 830 km/h, 45 passengers)",
				"2013: Airbus H225 Super Puma (helicopter, 288 km/h, 12 passengers)",
				"2013: ES1 Lastochka (electric train set, electric, 160 km/h)",
				"2013: Luise Deymann (ship, 30 km/h, 400 cargo)",
				"2013: MS Diamant (ship, 45 km/h, 70 passengers)",
				"2014: FAW Jiefang J6P (truck, combustion, 120 km/h, 40 cargo)",
				"2014: Moscow Vityaz M (tram, electric, 70 km/h, 37 passengers)",
				"2014: RABe 502 Twindexx (electric train set, electric, 200 km/h)",
				"2015: Virgo Towboat (ship, 40 km/h, 400 goods)",
				"2015: off sale — Chinese Class DF5, DUEWAG Typ N8C, EMD AEM-7, Inter-City 125, Italian Class ETR 450, Toronto CRLV",
				"2016: Fuxing Hao (electric train set, electric, 350 km/h)",
				"2017: Zuhai GTQ (bus, electric, 60 km/h, 30 passengers) — vanilla's first electric bus",
				"2017: off sale — Sikorsky S-64 Skycrane",
				"2018: CAF Urbos 3 (tram, electric, 70 km/h, 43 passengers)",
				"2018: Stadler Eurodual (locomotive, electric, 160 km/h)",
				"2019: Mercedes-Benz eCitaro (bus, electric, 70 km/h, 20 passengers)",
			},
		},
		systems = {
			ja = {},
			en = {},
		},
	},
	background = {
		ja = "2011年3月11日、東日本大震災の大きな揺れと津波が、東北の太平洋の沿岸を襲いました。岩手県の海沿いを走る三陸鉄道は、県や沿線の市町村が出資して造った第三セクター（自治体と民間がともに出資する会社）の鉄道で、線路や駅が津波で押し流されました。社長の望月正彦は「動かせるところから動かす」と決め、震災からわずか5日後の3月16日、被害の小さかった久慈〜陸中野田で運転を再開しました。だれでも無料で乗れる“震災復興支援列車”でした。三陸鉄道の線は、宮古から北へ延びる北リアス線と、釜石から南へ延びる南リアス線に分かれていました。北リアス線は3月29日までに3つの区間で運転を再開しましたが、流された橋や線路を造り直す工事には時間がかかり、北と南の全線が復旧したのは、3年あまりたった2014年4月6日でした。二つの線のあいだのJR山田線の宮古〜釜石も、津波で不通になっていました。JR東日本はこの区間を、専用の道を走らせるバス高速輸送システム（BRT）で復旧することを提案しましたが、沿線の宮古市は、路線バスがすでに1日11往復走っていて、BRTを入れる意義は乏しいと考えました。地元は鉄道を生かした復興のまちづくりを掲げて、鉄道での復旧にこだわりました。そして、JRが線路を復旧させたうえで三陸鉄道に移管することで話がまとまりました。2019年3月23日、三陸鉄道は久慈から盛までの163.0kmを一本の路線として運行するようになりました。その日の記念列車は、途中のすべての駅で、大漁旗や郷土芸能に迎えられました。一本になった線は、第三セクターの鉄道として日本で最も長い路線でした。震災の5日後に動かせるところから走り出した鉄道は、8年をかけて、沿岸の町を一本で結ぶ鉄道になったのでした。",
		en = "On 11 March 2011 the great shaking and tsunami of the Great East Japan Earthquake struck the Pacific coast of Tohoku. The Sanriku Railway, a \"third-sector\" railway (one run by a company that local governments and private investors fund together) built along the coast of Iwate with money from the prefecture and the towns on its line, had track and stations swept away. Its president, Mochizuki Masahiko, decided to \"run wherever we can\", and on 16 March, only five days after the disaster, trains ran between Kuji and Rikuchu-Noda, where the damage was slight: \"earthquake recovery support trains\" that anyone could ride free. The railway had two lines, the North Rias Line running north from Miyako and the South Rias Line running south from Kamaishi. By 29 March the North Rias Line was running on three sections, but rebuilding the bridges and track that had been swept away took time, and only on 6 April 2014, a little over three years on, were both lines whole again. Between them JR's Yamada Line from Miyako to Kamaishi had also been cut by the tsunami. JR East proposed to restore it as a BRT, a bus rapid transit system running on its own dedicated road, but the city of Miyako, on the line, held that with route buses already running eleven round trips a day there was little point in bringing in a BRT. The local communities, setting out plans to rebuild their towns around the railway, held out for the trains, and in the end it was agreed that JR would repair the line and hand it over to the Sanriku Railway. On 23 March 2019 the Sanriku Railway began running the 163.0 km from Kuji to Sakari as one line. That day the celebration train was greeted at every station along the way with fishermen's banners and local folk performances. The joined-up line was the longest of any third-sector railway in Japan. The railway that had run wherever it could five days after the disaster had, eight years on, become one line binding the coast together.",
	},
	button = { ja = "動かせるところから、動かせ！", en = "Run wherever we can!" },
	buttonTooltip = { ja = "三陸鉄道の社長・望月正彦が震災の直後に決めた方針「動かせるところから動かす」より", en = "From \"run wherever we can\", the policy set by Sanriku Railway president Mochizuki Masahiko right after the disaster" },
	image = "hummer_age_of_mobility::/features/era_and_region/art/japan_2010.tga",
	imageCredit = { ja = "2011年7月、宮古駅に停まる三陸鉄道の列車。写真：Kaz Ish、CC BY-SA 3.0（16:9 に切り抜き・縮小）", en = "A Sanriku Railway train at Miyako, July 2011. Photo: Kaz Ish, CC BY-SA 3.0 (cropped to 16:9 and resized)" },
	sources = {
		{ title = "東洋経済オンライン: 三陸鉄道（3月16日、「動かせるところから動かす」、無料の復興支援列車、山田線でJR東がBRTを提案し「BRTを導入する意義は乏しい」（宮古市）として地元は鉄路にこだわる、三陸鉄道への移管提案、2019年3月23日の記念列車はすべての駅で大漁旗や郷土芸能の出迎え）", url = "https://toyokeizai.net/articles/-/273869" },
		{ title = "岩手県: 三陸鉄道の復旧（3月20日、3月29日、2013年4月3日）", url = "https://www.pref.iwate.jp/_res/projects/default_project/_page_/001/002/301/06koutuubunka.pdf" },
		{ title = "岩手県: 三陸鉄道のあゆみ（2014年4月5日・6日の全線復旧）", url = "https://www.pref.iwate.jp/_res/projects/default_project/_page_/001/002/301/15ayumi.pdf" },
		{ title = "乗りものニュース: リアス線 163.0km（2019年3月23日、山田線の移管）", url = "https://trafficnews.jp/post/84626" },
		{ title = "東洋経済オンライン: 山田線（宮古―釜石間は路線バスが1日11往復走っていることから、BRTを導入する意義は乏しい（宮古市）、地元は鉄路による復旧にこだわる）", url = "https://toyokeizai.net/articles/-/63203" },
		{ title = "内閣府 防災情報: 1日前プロジェクト（北リアス線の久慈〜陸中野田は被害が軽微、3月16日に運転）", url = "https://www.bousai.go.jp/kyoiku/keigen/ichinitimae/thh25006.html" },
		{ title = "NHK出版 本がひらく: 『新プロジェクトX 挑戦者たち』試し読み（望月は、動かせるところから三鉄を動かす決心をした、運行責任者の「『動かせるところから動かす』と言われても」、ほとんど被災していない久慈―陸中野田間から、3月16日）", url = "https://nhkbook-hiraku.com/n/ne860b5c788e5" },
		{ title = "ニュースイッチ: 東日本大震災8年、鉄道網はどこまで機能回復したか（山田線 JR東はBRTでの復旧を念頭、地元の鉄道活用の構想、原形復旧して三陸鉄道へ）", url = "https://newswitch.jp/p/16818" },
	},
}

J[2020] = {
	title = { ja = "ホーバーが帰ってきた", en = "The hovercraft returns" },
	impacts = {
		vehicles = {
			ja = {
				"2020年: メルセデス・ベンツ・アーバン・イートラック（トラック、電気、80 km/h、貨物 18） — バニラで最初の電気のトラック",
				"2020年: 販売終了 — 韶山4G、コンベア CV-990 コロナド、ICE 1、いすゞ・エルフ TLD20、Kenworth K100E、MAN SL 192、メルセデス・ベンツ O405 G、サンクトペテルブルク市電 LVS-86形、トラ・コースター・シップ",
				"2022年: スタッドラー シティリンク（トラム、電気、90 km/h、旅客 50）",
				"2023年: GHL 大分ホーバークラフト（船、100 km/h、旅客 80） — 時代背景の、大分のホーバークラフト",
				"2024年: Rivian EDV（トラック、電気、70 km/h、貨物 8）",
				"2024年: スタッドラー TINA（トラム、電気、80 km/h、旅客 60）",
				"2025年: アヴェリア・リバティ（電車、電気、260 km/h）",
				"2025年: ランピーニ エルトロン（バス、電気、80 km/h、旅客 12）",
				"2025年: 販売終了 — ベル 206 ロングレンジャー、Chevrolet C60、中国国鉄 DF4B形、日本国鉄 EF66形",
				"2029年: 金龍客車 メリーコンボ（バス、電気、120 km/h、旅客 22）",
			},
			en = {
				"2020: Mercedes-Benz Urban eTruck (truck, electric, 80 km/h, 18 cargo) — vanilla's first electric truck",
				"2020: off sale — Chinese Class SS4G, Convair CV 990 Coronado, ICE 1, Isuzu Elf TLD20, Kenworth K100E, MAN SL 192, Mercedes-Benz O405 G, St.Petersburg LVS-86, Tora Coaster Ship",
				"2022: Stadler Citylink (tram, electric, 90 km/h, 50 passengers)",
				"2023: GHL Oita Hovercraft (ship, 100 km/h, 80 passengers) — the Oita hovercraft of the background",
				"2024: Rivian EDV (truck, electric, 70 km/h, 8 cargo)",
				"2024: Stadler TINA (tram, electric, 80 km/h, 60 passengers)",
				"2025: Avelia Liberty (electric train set, electric, 260 km/h)",
				"2025: Rampini Eltron (bus, electric, 80 km/h, 12 passengers)",
				"2025: off sale — Bell 206 Long Ranger, Chevrolet C60, Chinese Class DF4B, Japanese Class EF66",
				"2029: King Long Merry Combo (bus, electric, 120 km/h, 22 passengers)",
			},
		},
		systems = {
			ja = {},
			en = {},
		},
	},
	background = {
		ja = "大分県では、大分市と国東半島の大分空港を海の上で結ぶホーバークラフトが運航されていました。国内でただ一つ残っていたホーバークラフトの航路でしたが、乗る人が減り、2009年に廃止されました。そのころの運賃は片道2,980円でした。空港への海の足を取り戻そうと、大分県は、英国のグリフォン・ホバーワーク（GHL）社の80人乗りのホーバークラフト3隻を、約41億6千万円で買いました。運航は第一交通産業グループの大分第一ホーバードライブが受け持ちました。ところが2023年11月、訓練の初日に1番船“Baien”が乗り場の斜路のガードレールに衝突し、船体の下に空気をためるゴムの囲いであるスカートなど3か所を損傷して、2023年度中としていた就航の予定は見直しを迫られました。2024年11月30日、まず別府湾を巡る遊覧の運航が始まり、2025年7月26日、西大分と大分空港を最高45ノットで結ぶ定期便が、ようやく就航しました。大分市からバスで約1時間かかる道のりを最短約30分で結び、運賃は大人2,500円（アプリで払えば2,000円）と、かつての2,980円より安くなりました。16年ぶりに復活したこの航路のほかに、一年を通して旅客を運ぶホーバークラフトの定期の航路は、世界でも英国のポーツマスとワイト島を結ぶものしかないとされていました。",
		en = "In Oita Prefecture a hovercraft had linked the city of Oita across the sea with Oita Airport on the Kunisaki Peninsula. It was the last hovercraft route left in Japan, but with riders falling away it was closed in 2009, when a single fare was 2,980 yen. To win back a sea link to the airport, the prefecture bought three 80-seat hovercraft from Griffon Hoverwork (GHL) of Britain for about 4.16 billion yen, to be run by Oita Daiichi Hover Drive of the Daiichi Koutsu group. In November 2023, though, on the first day of training, the first craft, Baien, hit a guard rail on the slipway and damaged its skirt (the rubber curtain that holds the air cushion beneath the craft) and two other parts, and the plan to start service within fiscal 2023 had to be reconsidered. Sightseeing trips round Beppu Bay began first, on 30 November 2024, and on 26 July 2025 a scheduled service at up to 45 knots finally began between Nishi-Oita and the airport. It covered in as little as about 30 minutes a journey that took about an hour by bus from the city of Oita, and the adult fare of 2,500 yen (2,000 by app) was cheaper than the old 2,980 yen. Apart from this route, back after sixteen years, the only year-round scheduled passenger hovercraft service in the world was said to be the one between Portsmouth and the Isle of Wight in Britain.",
	},
	button = { ja = "海の上を、空港へ！", en = "Across the sea to the airport!" },
	image = "hummer_age_of_mobility::/features/era_and_region/art/japan_2020.tga",
	imageCredit = { ja = "2025年12月、上陸する大分のホーバークラフト Baien。写真：Ysys3455、CC BY 4.0（16:9 に切り抜き・縮小）", en = "Oita's hovercraft Baien coming ashore, December 2025. Photo: Ysys3455, CC BY 4.0 (cropped to 16:9 and resized)" },
	sources = {
		{ title = "乗りものニュース: 旧ホーバー航路の廃止（2009年、2,980円、廃止時点では日本唯一）", url = "https://trafficnews.jp/post/94274" },
		{ title = "たびこふれ: 大分ホーバー（国内に残る最後のホーバークラフトだった大分ホーバーフェリーは利用者の低迷などで2009年に廃止、16年ぶりの復活、海外の定期航路はポーツマス〜ワイト島ライドのみ）", url = "https://tabi-mag.jp/oita-hover/" },
		{ title = "Hovertravel (Wikipedia: Southsea–Ryde, describes itself as the world's only year-round passenger hovercraft service; a winter-only operator in Estonia)", url = "https://en.wikipedia.org/wiki/Hovertravel" },
		{ title = "トラベル Watch: 大分のホーバークラフト（グリフォン・ホバーワーク製3隻、約41億6千万円、45ノット）", url = "https://travel.watch.impress.co.jp/docs/news/1531297.html" },
		{ title = "乗りものニュース: 1番船「Baien」の訓練中の損傷（2023年11月、2023年度中の就航予定の見直し）", url = "https://trafficnews.jp/post/129191" },
		{ title = "乗りものニュース: 周遊運航の開始（2024年11月30日）", url = "https://trafficnews.jp/post/136436" },
		{ title = "乗りものニュース: 空港定期便の開始（2025年7月26日、約30分）", url = "https://trafficnews.jp/post/560357" },
		{ title = "乗りものニュース: 運賃（2,500円、アプリ2,000円）", url = "https://trafficnews.jp/post/136498" },
		{ title = "乗りものニュース: ホーバーとバス・マイカーの比較（大分空港〜大分市内 バス約60分）", url = "https://trafficnews.jp/post/567577" },
	},
}

J[2030] = {
	title = { ja = "見通し：時速500kmのリニア、営業運転へ", en = "Outlook: the 500 km/h maglev goes into service" },
	impacts = {
		vehicles = {
			ja = {
				"2030年: 連結式貨物トラム（トラム、電気、100 km/h、貨物 80）",
				"2030年: 次世代 VTOL（ヘリコプター、610 km/h、旅客 14）",
				"2030年: テスラ セミ（トラック、電気、120 km/h、貨物 40）",
				"2030年: ヤラ・ビルケランド（船、42 km/h、商品 640）",
				"2030年: 販売終了 — シュコダ 10 T",
				"2035年: ソーラーシャトル（船、30 km/h、旅客 20）",
				"2035年: 販売終了 — タトラ T4（有蓋・ばら積み・ステーク付き・タンク）",
			},
			en = {
				"2030: Articulated Cargo Tram (tram, electric, 100 km/h, 80 cargo)",
				"2030: NextGen VTOL (helicopter, 610 km/h, 14 passengers)",
				"2030: Tesla Semi (truck, electric, 120 km/h, 40 cargo)",
				"2030: Yara Birkeland (ship, 42 km/h, 640 goods)",
				"2030: off sale — Skoda 10 T",
				"2035: Solar Shuttle (ship, 30 km/h, 20 passengers)",
				"2035: off sale — Tatra T4 (Box, Bulk, Stakes, Tank)",
			},
		},
		systems = {
			ja = {},
			en = {},
		},
	},
	background = {
		ja = "車輪とレールで走る鉄道は、鉄の車輪と鉄のレールがわずかな面で触れ合い、その接点の摩擦の力（粘着力）で車両を押し進めていました。ところが速くなるほど粘着力は弱まり、強い力をかけると車輪が空転してしまいました。空気の抵抗は速さの2乗で増え、架線から電気を取るパンタグラフも、速くなるほど波打つ架線から離れやすくなりました。速く走れば走るほど、車輪で走る鉄道は自らの仕組みの限界に近づいていきました。そこで国鉄の鉄道技術研究所は1962年、東京〜大阪を1時間で結ぶことを目指して、磁石の力で車両を浮かせて走らせる鉄道の研究を始めました。1970年からは、極低温で電気の抵抗がゼロになる超電導の磁石を車両に積み、地上のコイルとの反発で約10cm浮かせる方式に絞りました。宮崎県の約7kmの実験線では1979年12月、無人の試験車が時速517kmを記録しました。1987年に国鉄が分割民営化されると、研究はJR東海と鉄道総合技術研究所に引き継がれ、1997年4月には山梨県の大月市から都留市にかけての18.4kmの実験線で走行試験が始まりました。そのころ、日本と並んで浮いて走る鉄道を研究してきたドイツでは、その夢がしぼんでいきました。ドイツは別の方式の磁気浮上式鉄道、“トランスラピッド”を開発し、2004年に上海の空港連絡線で時速431kmの営業運転を始めましたが、本国では路線を建設できませんでした。2006年9月22日には、ドイツ北西部の実験線で、見学者らを乗せた車両が線路上の保守用の車両に時速162kmで衝突し、23人が亡くなりました。裁判では、人の誤りが重なったことが原因とされました。2008年にはミュンヘンの空港線も費用がふくらんで取りやめになり、実験線は2011年末に閉鎖されました。それでも日本は研究を続けました。2005年3月、国の評価委員会は超電導リニアの「実用化の基盤技術が確立した」と認め、2014年10月、国土交通大臣は、JR東海が申請した品川〜名古屋のリニア中央新幹線の工事実施計画を認可しました。営業での速度は時速500kmで、286kmを最速40分で結ぶ計画でした。ところが南アルプスを貫くトンネルが通る静岡県では、川勝平太知事が、工事で大井川の水が減り、流域の暮らしや産業の水が足りなくなることを心配して、県内の着工を認めませんでした。JR東海は2024年3月に2027年の開業を断念し、開業は「2034年以降」の見通しになりました。川勝知事は2024年5月に辞職し、同じ月の知事選で鈴木康友知事が選ばれました。県の専門部会は2026年3月までにJR東海の28項目の環境保全策をすべて了承し、7月7日、鈴木知事は着工を認めると表明して、約9年の停滞に区切りがつきました。それでも静岡工区の完成には10年以上かかる見通しで、2026年7月の時点で、品川〜名古屋の開業は2036年以降と見込まれていました。この間も山梨の実験線では試験が続けられ、2015年4月21日には、人を乗せた7両のL0系が時速603kmを記録して、ギネス世界記録に認定されていました。人を乗せた鉄道の速さの記録として、この記録は2026年の時点でも破られていません。いっぽう営業運転の最高速度は、中国の高速鉄道でも時速350kmで、上海のトランスラピッドも2021年からは時速300kmに抑えられていました。リニア中央新幹線が時速500kmで走り出すとき、人を乗せて陸を走る乗り物として、世界で最も速い旅が始まります。60年を超えて研究者たちが追いかけてきた夢が、営業運転の日に近づいています。ドイツが本国では実らせられなかった浮いて走る鉄道で、日本はもう一度、世界の先頭を走ろうとしています。",
		en = "A railway on wheels was driven by the friction where its steel wheels touched the steel rails over a tiny patch. The faster it went, the weaker that grip became, and under strong force the wheels would spin. Air resistance grew with the square of the speed, and the pantograph that took current from the overhead wire tended to lose contact with the wire as it waved at speed. The faster a wheeled railway ran, the closer it came to the limits of its own design. So in 1962 the Railway Technical Research Institute of JNR began work on a railway that floats its cars on magnetic force, aiming to link Tokyo and Osaka in an hour. From 1970 it settled on carrying superconducting magnets, whose electrical resistance falls to zero at extremely low temperatures, on the cars and lifting them about 10 cm by repulsion against coils on the ground. On a test track of about 7 km in Miyazaki an unmanned test car reached 517 km/h in December 1979. When JNR was broken up and privatised in 1987 the research passed to JR Central and the Railway Technical Research Institute, by then an independent foundation, and in April 1997 running tests began on an 18.4 km test line in Yamanashi, between Otsuki and Tsuru. In Germany, meanwhile, which had pursued floating railways alongside Japan, the dream was fading. Germany had developed a maglev of another kind, the Transrapid, and began 431 km/h service on Shanghai's airport link in 2004, but could not build a line at home. On 22 September 2006, on the test track in north-west Germany, a train carrying visitors hit a maintenance vehicle on the line at 162 km/h, and 23 people died; a court found a chain of human errors to blame. In 2008 the Munich airport line was dropped as its costs swelled, and the test track closed at the end of 2011. Japan kept on with the research. In March 2005 a government evaluation committee judged that the basic technology for putting superconducting maglev into practical use had been established, and in October 2014 the government approved JR Central's construction plan for the Chuo Shinkansen maglev line between Shinagawa and Nagoya. It was to run at 500 km/h and cover 286 km in as little as 40 minutes. But in Shizuoka, where the tunnel under the Southern Alps passes, Governor Kawakatsu Heita would not allow construction in the prefecture, fearing the works would drain the Oi River and leave the homes and industries along it short of water. In March 2024 JR Central gave up on opening in 2027, and the opening was expected \"in 2034 or later\". Kawakatsu stepped down in May 2024 and Suzuki Yasutomo was elected governor that month. By March 2026 the prefecture's expert panel had accepted all 28 of JR Central's environmental measures, and on 7 July Governor Suzuki announced that he would allow construction, ending a standstill of about nine years. Even so, finishing the Shizuoka section would take more than ten years, and as of July 2026 the Shinagawa–Nagoya opening was expected in 2036 or later. Testing had gone on at Yamanashi all the while, and on 21 April 2015 a seven-car L0 Series train with people on board reached 603 km/h, recognised as a Guinness world record. As of 2026 it still stood as the speed record for a train carrying people. Trains in service, meanwhile, ran at 350 km/h even on China's high-speed lines, and Shanghai's Transrapid had been held to 300 km/h since 2021. When the Chuo Shinkansen starts running at 500 km/h, the fastest passenger journey on land in the world will begin. The dream researchers have chased for more than sixty years is drawing near to its first day in service. With the floating railway Germany could not bring to life at home, Japan is setting out to run at the front of the world once more.",
	},
	button = { ja = "そして、3大都市は、ひとつに。", en = "And the three great cities become one." },
	buttonTooltip = { ja = "JR東海のリニア中央新幹線の広告の言葉（品川駅前の看板、2020年）", en = "From JR Central's Chuo Shinkansen advertising (billboard by Shinagawa Station, 2020)" },
	image = "hummer_age_of_mobility::/features/era_and_region/art/japan_2030.tga",
	imageCredit = { ja = "2017年、山梨リニア実験線の L0 系。写真：Masahiro TAKAGI、CC BY 2.0（16:9 に切り抜き・縮小）", en = "An L0 Series on the Yamanashi test line, 2017. Photo: Masahiro TAKAGI, CC BY 2.0 (cropped to 16:9 and resized)" },
	endingExceptions = {
		"人を乗せた鉄道の速さの記録として、この記録は2026年の時点でも破られていません。",
		"リニア中央新幹線が時速500kmで走り出すとき、人を乗せて陸を走る乗り物として、世界で最も速い旅が始まります。",
		"60年を超えて研究者たちが追いかけてきた夢が、営業運転の日に近づいています。",
		"ドイツが本国では実らせられなかった浮いて走る鉄道で、日本はもう一度、世界の先頭を走ろうとしています。",
	},
	sources = {
		{ title = "日本機械学会: 車輪とレールの粘着係数は転がり速度が上がるほど下がる傾向", url = "https://www.jstage.jst.go.jp/article/jsmetld/2008.17/0/2008.17_77/_article/-char/ja" },
		{ title = "東洋経済: リニアの研究は1962年に始まった（東京〜大阪1時間が目標）", url = "https://toyokeizai.net/articles/-/563212" },
		{ title = "SCMaglev (Wikipedia: 1962 research, superconducting from 1970, Miyazaki, Yamanashi)", url = "https://www.wikiwand.com/en/SCMaglev" },
		{ title = "宮崎実験線 ML-500 の時速517km（1979年12月）", url = "https://manuscript.isc.ac/Inventory/49/1719207.htm" },
		{ title = "国土交通省: 超電導リニアの仕組み（浮上量約10cm）", url = "https://www.mlit.go.jp/common/001019011.pdf" },
		{ title = "乗りものニュース: 山梨実験線の走行試験開始（1997年4月3日、18.4km）", url = "https://trafficnews.jp/post/117170" },
		{ title = "JR東海: 実用技術評価（2005年3月、実用化の基盤技術が確立）", url = "https://jr-central.co.jp/news/release/_pdf/nws004218.pdf" },
		{ title = "Shanghai maglev train (Wikipedia: 2004, 431 km/h, 300 km/h from 2021)", url = "https://en.wikipedia.org/wiki/Shanghai_maglev_train" },
		{ title = "Lathen train collision (Wikipedia: 22 September 2006, 23 dead)", url = "https://en.wikipedia.org/wiki/Lathen_train_collision" },
		{ title = "The Local: Munich maglev scrapped (March 2008, costs)", url = "https://www.thelocal.com/20080327/10925" },
		{ title = "Emsland test facility (Wikipedia: closed at the end of 2011)", url = "https://en.wikipedia.org/wiki/Emsland_test_facility" },
		{ title = "Guinness World Records: fastest maglev train (603 km/h, 21 April 2015)", url = "https://www.guinnessworldrecords.com/world-records/fastest-maglev-train/" },
		{ title = "乗りものニュース: L0系 時速603km（有人、7両）", url = "https://trafficnews.jp/post/39566" },
		{ title = "JR東海: 中央新幹線（2014年10月の工事実施計画の認可）", url = "https://company.jr-central.co.jp/chuoshinkansen/" },
		{ title = "JR東海 統合報告書2025（時速500km、品川〜名古屋最速40分、285.6km）", url = "https://company.jr-central.co.jp/ir/annualreport/_pdf/annualreport2025-12.pdf" },
		{ title = "乗りものニュース: 2027年開業断念、2034年以降に（2024年3月）", url = "https://trafficnews.jp/post/132370" },
		{ title = "選挙ドットコム: 川勝知事の辞職と知事選（2024年）", url = "https://go2senkyo.com/articles/2024/04/10/93514.html" },
		{ title = "熊本日日新聞: 静岡県知事が着工を認めると表明（2026年7月7日、停滞9年）", url = "https://kumanichi.com/articles/2010849" },
		{ title = "鉄道チャンネル: JR東海の広告「そして、3大都市は、ひとつに。」（品川駅前の看板、2020年）", url = "https://tetsudo-ch.com/10850008.html" },
	},
}


-- the region explanation shown once when a save first records its region
M.regionIntro = {
	europe = {
		ja = "この地図の文化圏は「欧州」です。鉄道網が早くに整い、自家用車が広まるのは1950〜60年代です。公害の規制は段階的に強まります。",
		en = "This map uses the Europe cultural region. Railways come early, mass car ownership arrives in the 1950s-60s and pollution rules tighten step by step.",
	},
	north_america = {
		ja = "この地図の文化圏は「北米」です。自家用車の普及が1920年代からと早いです。1970年の大気浄化法から公害の規制が強まります。",
		en = "This map uses the North America cultural region. Cars spread early, from the 1920s. Pollution rules tighten with the Clean Air Act of 1970.",
	},
	japan = {
		ja = "この地図の文化圏は「日本」です。鉄道が強く、自家用車の普及は1960〜70年代。1960年代後半に公害が大きな社会問題となり、1970年の「公害国会」で規制が一気に強まります。",
		en = "This map uses the Japan cultural region. Rail is strong; cars spread in the 1960s-70s. Pollution becomes a national issue in the late 1960s, and the \"Pollution Diet\" of 1970 tightens the rules at once.",
	},
}

-- {1} region names, {2} start year, {3} years. Only the pollution rating
-- blends (region.mix); passenger_speed_xp reads the new region at once,
-- which is accepted: a switch mid-game is not a case to care for.
M.change = {
	title = { ja = "文化圏の変更", en = "Cultural region changed" },
	body = {
		ja = "文化圏の設定が変わりました：{1}。期待速度は次の月から新しい文化圏の値になります。公害の評価は{2}年から{3}年かけて新しい文化圏へ移ります。",
		en = "The cultural region setting has changed: {1}. The expected speed takes the new cultural region's values from next month. The pollution rating moves to the new cultural region over {3} years from {2}.",
	},
}

M.titles = {
	era = { ja = "{1}年代（{2}）", en = "The {1}s ({2})" },
	region = { ja = "文化圏：{1}", en = "Cultural region: {1}" },
}

M.borrowed = {
	ja = "（{1}の文は準備中のため、{2}の文を表示しています）",
	en = "({1} texts are not written yet; showing the {2} text.)",
}

M.label = { ja = "AoM：時代と文化圏", en = "AoM: era and cultural region" }

-- F.strings keys, shared by M.strings and the notice script
function M.eraKey(region, decade) return "era_" .. tostring(region) .. "_" .. tostring(decade) end
function M.introKey(region) return "intro_" .. tostring(region) end
function M.regionKey(region) return "region_" .. tostring(region) end

-- A decade's entry is { ja, en } (one text), or the fuller layout of the
-- era texts draft: { title, impacts = { vehicles = { ja = {..}, en = {..} },
-- systems = {..} }, background, button, image, sources }. The notice
-- shows the main text (M.body); the AoM window shows every part.
function M.isRich(t)
	return type(t) == "table" and (type(t.background) == "table" or type(t.title) == "table")
end

-- the { ja, en } main text of an entry (nil when it has none)
function M.body(t)
	if M.isRich(t) then return type(t.background) == "table" and t.background or nil end
	return type(t) == "table" and t or nil
end

-- a { ja = {lines}, en = {lines} } list as { ja, en } of joined lines; nil
-- when both are empty. Another language's list there (the run-time lines
-- in that language, M.decadeText) is joined too.
function M.joinLines(l)
	if type(l) ~= "table" then return nil end
	local out, any = {}, false
	for _, lang in ipairs(l10n.LANGS) do
		if l10n.SOURCE[lang] or type(l[lang]) == "table" then
			local lines = type(l[lang]) == "table" and l[lang] or {}
			out[lang] = table.concat(lines, "\n")
			if out[lang] ~= "" then any = true end
		end
	end
	return any and out or nil
end

-- the F.strings of one entry: key = the main text, key_<part> the others
local function entryStrings(out, key, t)
	if not M.isRich(t) then
		out[key] = t
		return
	end
	local function put(k, v)
		if type(v) == "table" and type(v.ja) == "string" and v.ja ~= "" and type(v.en) == "string" and v.en ~= "" then out[k] = v end
	end
	put(key, t.background)
	put(key .. "_title", t.title)
	put(key .. "_button", t.button)
	-- whose words the button quotes, and where the picture comes from (a
	-- photo's author and licence, or that it is AI made)
	put(key .. "_button_tip", t.buttonTooltip)
	put(key .. "_image_credit", t.imageCredit)
	local imp = type(t.impacts) == "table" and t.impacts or {}
	put(key .. "_vehicles", M.joinLines(imp.vehicles))
	-- with expected speed lines the systems text is made per region at
	-- run time (M.decadeText): one region's text in strings.json would win
	-- over it through _()
	if not t.expectedSpeeds then put(key .. "_systems", M.joinLines(imp.systems)) end
end

-- every text as one flat { key = { ja, en } } table for F.strings;
-- regionNames: region.NAMES (texts.lua does not load region.lua)
function M.strings(regionNames)
	local out = {
		notice_label = M.label,
		title_era = M.titles.era, title_region = M.titles.region,
		change_title = M.change.title, change_body = M.change.body,
		borrowed = M.borrowed,
	}
	for r, list in pairs(M.decades) do
		for d, t in pairs(list) do entryStrings(out, M.eraKey(r, d), t) end
	end
	for r, t in pairs(M.regionIntro) do out[M.introKey(r)] = t end
	for r, t in pairs(regionNames or {}) do out[M.regionKey(r)] = t end
	return out
end

M.fill = text.fill

------------------------------------------------------------------------
-- the languages of the run-time lines
------------------------------------------------------------------------

-- The lines below are made at run time (numbers per region and setting),
-- so they do not go through strings.json: each piece is read with
-- core/text.lua pick under its own run-time key (M.runtimeStrings, the
-- translation files' keys), and a builder makes ja and en (as it always
-- did) plus the language asked for when it is another one, from the same
-- list of changes: every language gets the same lines in the same order.
local ID = "era_and_region"

local function rt(key, t, lang) return text.runtime(ID, key, t, lang) end

-- the languages a builder makes for lang (nil: ja and en only)
local langsOf = l10n.langsOf
M.langsOf = langsOf

local function emptyOut(langs)
	local out = {}
	for _, l in ipairs(langs) do out[l] = {} end
	return out
end

local function clampDecade(d)
	d = tonumber(d)
	if not d then return nil end
	d = math.floor(d / 10) * 10
	if d < M.FIRST_DECADE then d = M.FIRST_DECADE end
	if d > M.LAST_DECADE then d = M.LAST_DECADE end
	return d
end
M.clampDecade = clampDecade

------------------------------------------------------------------------
-- the expected speed lines of "Changes to the game"
------------------------------------------------------------------------

-- The expectation switches once a decade (D-20261115-36) and differs by
-- region (D-20261116-29), so the lines are made from passenger_speed_xp's
-- table for the region asked for: a corrected table corrects the numbers
-- here too. A class gets a line only in a decade where its value differs
-- from the decade before (the first decade: the starting value). Only the
-- expected speed between towns is stated: passenger_speed_xp rates nothing
-- within a town (D-20261126-04), so there are no in-town texts.
M.expected = {
	label = {
		intercity = { ja = "市外の期待速度", en = "Expected speed between towns" },
	},
	-- {1} the speed, or "from → to"
	value = { ja = "{1}km/h", en = "{1}km/h" },
	-- the decade from which the value no longer changes, said once: the
	-- table stops when motorways are commonplace (D-20261116-33); the
	-- reason: on a long trip public transport now disappoints.
	cap = {
		intercity = {
			ja = "高速道路が当たり前に。市外の期待速度はこれ以上上がりません。",
			en = "Motorways are now commonplace. The expected speed between towns rises no further.",
		},
	},
	-- (no line on what the expected speed is for after the first decade's:
	-- it was an explanation, and "Getting started" has an item for it, N19
	-- 2026-11-26. The loss D-20261116-29 asked to announce, no long-distance
	-- rise after the motorways, is cap.intercity's.)
}

-- Why the value of a decade is what it is, per region (between towns): short
-- forms of "why this value" in the expected speed table's draft.
-- Hand-written, so a decade the table no longer changes simply does not
-- show its reason; a changing decade without one shows the numbers only.
-- The cap's reason (M.expected.cap) is added wherever the table caps.
-- No speeds of cars or roads here: next to the expected speed (another
-- scale) they read as a contradiction. These lines do not go through
-- strings.json (made per region at run time), so they stay ja / en.
local function why(ja, en) return { ja = ja, en = en } end
local function ic(r) return { intercity = r } end
M.expected.reasons = {
	north_america = {
		[1900] = ic(why("馬車の時代。", "The age of horse carriages.")),
		[1910] = ic(why("初期の自動車が早くから広まる。", "Early cars spread early.")),
		[1920] = ic(why("1915年型の車（T型）が早くも庶民の感覚に。", "1915-model cars (the Model T) already feel ordinary.")),
		[1930] = ic(why("1925年型の車が普及。", "1925-model cars spread.")),
		[1940] = ic(why("1930年型の車が普通に。", "1930-model cars become ordinary.")),
		[1950] = ic(why("州間高速道路網が広がりはじめる。戦後の車社会。", "The Interstate network begins to spread; the post-war car society.")),
		[1960] = ic(why("州間高速道路網が広がる。1952年型の車が普及。", "The Interstate network spreads; 1952-model cars are common.")),
	},
	europe = {
		[1900] = ic(why("馬車の時代。", "The age of horse carriages.")),
		[1910] = ic(why("1905年型の馬車が普通に。車はまだ金持ちのもの。", "1905-model carriages are ordinary; cars are still for the rich.")),
		[1920] = ic(why("初期の自動車（1908年型）が知られはじめる。", "Early cars (the 1908 model) become known.")),
		[1930] = ic(why("1915年型の車（T型）が庶民の感覚に。", "1915-model cars (the Model T) feel ordinary.")),
		[1940] = ic(why("1930年型の車が普通に。", "1930-model cars become ordinary.")),
		[1950] = ic(why("戦後の道路の改良、新しい郊外の道路。", "Post-war road improvements, new country roads.")),
		[1960] = ic(why("高速道路網が広がりはじめる。1947年型の車が普及。", "Motorway networks begin to spread; 1947-model cars are common.")),
		[1970] = ic(why("高速道路網が広がる。1960年型の車が普及。", "Motorway networks spread; 1960-model cars are common.")),
	},
	japan = {
		[1900] = ic(why("馬車と徒歩の時代。", "The age of horse carriages and walking.")),
		[1910] = ic(why("車はまだほとんど見かけない。", "Cars are still hardly seen.")),
		[1920] = ic(why("1900年型の馬車が普通に。", "1900-model carriages are ordinary.")),
		[1930] = ic(why("初期の自動車（1908年型）が知られはじめる。", "Early cars (the 1908 model) become known.")),
		[1940] = ic(why("1915年型の車（T型）がようやく庶民の感覚に。", "1915-model cars (the Model T) at last feel ordinary.")),
		[1950] = ic(why("戦後の復興。1930年型の車が普通に。", "Post-war recovery; 1930-model cars are ordinary.")),
		[1960] = ic(why("道路の整備が進む。", "Roads are improved.")),
		[1970] = ic(why("高速道路網が広がりはじめる。1947年型の車が普及。", "Motorway networks begin to spread; 1947-model cars are common.")),
		[1980] = ic(why("高速道路網が広がる。1960年型の車が普及。", "Motorway networks spread; 1960-model cars are common.")),
	},
}

-- the classes whose expected speed the era introduction states: between
-- towns only, as passenger_speed_xp rates nothing else (D-20261126-04)
M.EXPECTED_CLASSES = { "intercity" }

-- the table's value in km/h of region, decade and class (one of
-- M.EXPECTED_CLASSES); region nil: Europe (never passenger_speed_xp's current
-- region, so the text does not depend on which feature ran last)
local function expectedKmh(region, decade, class)
	local e = psx.expectedFor(decade, type(region) == "string" and region or M.FALLBACK)
	return tonumber(e[class .. "Kmh"])
end

-- The switches of a decade: a list of { class, from (nil in the first
-- decade), to, cap } in M.EXPECTED_CLASSES order, one per class whose value
-- differs from the decade before. cap: no later decade differs, so the
-- value stops here (said in that decade only).
function M.expectedChanges(region, decade)
	local d = clampDecade(decade)
	if not d then return {} end
	local out = {}
	for _, class in ipairs(M.EXPECTED_CLASSES) do
		local to = expectedKmh(region, d, class)
		local from = d > M.FIRST_DECADE and expectedKmh(region, d - 10, class) or nil
		if to and (d == M.FIRST_DECADE or from ~= to) then
			-- against the rating's table (to 2050), not the written texts
			-- (to 2030): a change in the 2030s still levels off there
			local cap = d < psx.LAST_DECADE
			for later = d + 10, psx.LAST_DECADE, 10 do
				if expectedKmh(region, later, class) ~= to then cap = false break end
			end
			out[#out + 1] = { class = class, from = from, to = to, cap = cap }
		end
	end
	return out
end

local function kmh(v, lang) return number.decimal(v, 1, lang) end

-- The game wraps these lines at spaces only, and a run without one that
-- does not fit is cut anywhere: "12.8 → 15.0 km/h：高速道路が…" came out
-- as a line starting "km/h：" and the next one starting "。公共交通に…"
-- (1980s, in game 2026-11-16). So the unit sticks to its number (no space
-- to break at), a space follows the colon, and the reasons are written as
-- short sentences. No space after 。 any more: the window and the popup
-- now wrap with the game's textAutoWrap at their width (aom_window
-- window.css.lua), and a space there only showed as a gap mid-text.
local function sentences(s)
	return (s:gsub("。%s+", "。"):gsub("%s+$", ""))
end
M.sentences = sentences

-- s as lang writes it: sentences() for the languages without spaces
-- between sentences (ja, zh), as it is for the others
local function written(s, lang)
	return l10n.isCjk(lang) and sentences(s) or s
end

-- "label value: reasons" in lang: the reasons joined by a space and set
-- after lang's colon (none: the label and value alone)
local function reasonLine(lang, label, value, parts)
	local tail = ""
	if #parts > 0 then tail = text.punct(lang, "colon") .. written(table.concat(parts, " "), lang) end
	return label .. " " .. value .. tail
end

-- The lines of a decade for region: { ja = {lines}, en = {lines} } (and
-- lang's, M.langsOf), empty lists when nothing switches.
function M.expectedLines(region, decade, lang)
	local langs = langsOf(lang)
	local out = emptyOut(langs)
	local changes = M.expectedChanges(region, decade)
	if #changes == 0 then return out end
	local d = clampDecade(decade)
	local r = M.expected.reasons[region] and region or M.FALLBACK
	local own = M.expected.reasons[r] or {}
	local reasons = own[d] or {}
	for _, c in ipairs(changes) do
		for _, l in ipairs(langs) do
			local value = M.fill(rt("exp_value", M.expected.value, l), (c.from and (kmh(c.from, l) .. " → ") or "") .. kmh(c.to, l))
			local parts = {}
			if reasons[c.class] then parts[#parts + 1] = rt("exp_why_" .. r .. "_" .. d .. "_" .. c.class, reasons[c.class], l) end
			if c.cap then parts[#parts + 1] = rt("exp_cap_" .. c.class, M.expected.cap[c.class], l) end
			out[l][#out[l] + 1] = reasonLine(l, rt("exp_label_" .. c.class, M.expected.label[c.class], l), value, parts)
		end
	end
	return out
end

-- express_fare's threshold lines of a decade ({ ja, en } lists, empty when
-- the threshold does not change or the feature's model cannot be loaded):
-- made by express_fare/model.lua, which also rates the lines, so the text
-- and the fares share one table (the same in every region, D-20261201-12);
-- first = true: the save's first introduction (stated even where it does
-- not change)
function M.expressLines(region, decade, first, lang)
	local ok, ef = pcall(require, "hummer_age_of_mobility::/features/express_fare/model.lua")
	if not ok or type(ef) ~= "table" or type(ef.eraLines) ~= "function" then return emptyOut(langsOf(lang)) end
	local d = clampDecade(decade)
	if not d then return emptyOut(langsOf(lang)) end
	local okL, lines = pcall(ef.eraLines, type(region) == "string" and region or M.FALLBACK, d, first == true, lang)
	if not okL or type(lines) ~= "table" then return emptyOut(langsOf(lang)) end
	return lines
end

-- transit_subsidy's line (its rates.lua): "公共交通への補助 10% → 25%： reason"
-- in a decade where region's rate changes, at the setting's factor mult.
-- Required here, not at the top: the feature may not be in the index.
function M.subsidyLines(region, decade, mult, lang)
	local ok, ts = pcall(require, "hummer_age_of_mobility::/features/transit_subsidy/rates.lua")
	if not ok or type(ts) ~= "table" or type(ts.lines) ~= "function" then return emptyOut(langsOf(lang)) end
	local okL, lines = pcall(ts.lines, type(region) == "string" and region or M.FALLBACK, decade, mult, lang)
	if not okL or type(lines) ~= "table" then return emptyOut(langsOf(lang)) end
	return lines
end

------------------------------------------------------------------------
-- the vehicle emission lines of "Changes to the game"
------------------------------------------------------------------------

-- vehicle_emissions lowers road vehicles' exhaust, then diesel trains',
-- and electric vehicles' noise in steps (its model.lua M.STEPS,
-- D-20261116-56, -58, -64). The decade of a step says so once, so the
-- player starts replacing vehicles when the rules get stricter (a decade
-- event telling that it gets stricter is enough; the mood of the era is
-- what matters). The steps' years depend on the region (road:
-- North America and Japan ten years before Europe), so the texts are kept
-- per group and step (1st, 2nd, ...) and land in the decade of that step in
-- the region asked for. No numbers: the factors are provisional and the
-- mood is the point. A step without a text says nothing (the tests ask for
-- one per step). Made at run time like the expected speed lines (ja / en,
-- not in strings.json).
M.emission = {
	road = {
		{
			ja = "道路の車両の排ガス規制が始まります。これから規制は段階的に厳しくなり、新しいバスやトラックほど排ガスが少なくなります。",
			en = "Exhaust rules for road vehicles begin and will tighten step by step: newer buses and trucks pollute less.",
		},
		{
			ja = "道路の車両の排ガス規制がさらに厳しくなります。新しいバスやトラックは、ひと世代前よりずっときれいです。",
			en = "Exhaust rules for road vehicles tighten again: new buses and trucks are much cleaner than the last generation.",
		},
		{
			ja = "道路の車両の排ガス規制が最も厳しくなります。新しいバスやトラックの排ガスはごくわずか。古い車両を使い続けるほど町の空気が汚れます。",
			en = "Exhaust rules for road vehicles reach their strictest: new buses and trucks emit very little, and old ones kept in service foul the town's air.",
		},
	},
	rail = {
		{
			ja = "ディーゼル列車にも排ガス規制が始まりますが、新しい気動車や機関車でもわずかにきれいになるだけです。町の中を通すなら、電化がいちばんの近道です。",
			en = "Exhaust rules reach diesel trains too, but new railcars and locomotives are only slightly cleaner. Through town, electrification is the surest way.",
		},
		{
			ja = "ディーゼル列車の排ガス規制が厳しくなります。それでも道路の車両ほどはきれいになりません。",
			en = "Exhaust rules for diesel trains tighten, though they do not get as clean as road vehicles.",
		},
	},
	-- the bulk dust of open wagons and dump trucks (vehicle_emissions'
	-- model.lua M.DUST, D-20261116-78): the same decades in every region
	dust = {
		{
			ja = "バラ積みの貨車やダンプの粉じんにも目が向けられはじめます。新しい車両は荷台に覆いが付き、止まっているときの粉じんが減ります。",
			en = "Dust from open bulk wagons and dump trucks draws attention too: new vehicles come with covered loads and raise less dust when standing.",
		},
		{
			ja = "バラ積みの貨車やダンプの粉じんの対策が進みます。新しい車両の粉じんは、ひと世代前の半分ほどです。",
			en = "Dust control on bulk wagons and dump trucks goes further: new vehicles raise about half the dust of the last generation.",
		},
		{
			ja = "バラ積みの貨車やダンプは密閉が当たり前になり、新しい車両はほとんど粉じんを出しません。古い貨車を町の中で積み下ろしするほど、周りの空気が汚れます。",
			en = "Sealed bulk wagons and dump trucks become the rule and new ones raise almost no dust; old open wagons loaded in town still foul the air around them.",
		},
	},
	electric = {
		{
			ja = "モーターの制御が進み、新しい電気の車両は前より静かになります。",
			en = "Better motor control makes new electric vehicles quieter than before.",
		},
		{
			ja = "新しい制御（インバーター）で、電気の車両はさらに静かになります。",
			en = "New inverter control makes electric vehicles quieter still.",
		},
		{
			ja = "新しいモーターで、電気の車両はいっそう静かになります。静かな新型は町の中に向いています。",
			en = "New motors make electric vehicles quieter again: the quiet new models suit town streets.",
		},
	},
	-- combustion engines' noise (model.lua combustion_noise, D-20261129-17):
	-- the same years in every region
	combustion_noise = {
		{
			ja = "騒音の規制が厳しくなり、新しい内燃機関の車両は前より静かになります。",
			en = "Stricter noise rules make new combustion vehicles quieter than before.",
		},
		{
			ja = "電子制御のエンジンで、内燃機関の車両はさらに静かになります。",
			en = "Electronically controlled engines make combustion vehicles quieter still.",
		},
		{
			ja = "低騒音の新しいエンジンで、内燃機関の車両はいっそう静かになります。",
			en = "New low-noise engines make combustion vehicles quieter again.",
		},
	},
}

-- The steps in decade for region (nil: Europe's steps): a list of
-- { group, index } in M.STEPS order (then the dust), one per group.
function M.emissionSteps(region, decade)
	local d = clampDecade(decade)
	local out, seen = {}, {}
	if not d then return out end
	local reg = type(region) == "string" and region or nil
	-- the step rules, then the bulk dust (an added idle, not a step
	-- factor, but announced the same way)
	local rules = {}
	for _, rule in ipairs(vem.STEPS) do rules[#rules + 1] = rule end
	if type(vem.DUST) == "table" then rules[#rules + 1] = { group = vem.DUST.group, steps = vem.DUST.steps } end
	for _, rule in ipairs(rules) do
		for i, st in ipairs(vem.stepsOf(rule, reg)) do
			if math.floor(st.from / 10) * 10 == d and not seen[rule.group] then
				seen[rule.group] = true
				out[#out + 1] = { group = rule.group, index = i }
			end
		end
	end
	return out
end

-- the step groups of decade for region, as names (in M.STEPS order)
function M.emissionGroups(region, decade)
	local out = {}
	for _, st in ipairs(M.emissionSteps(region, decade)) do out[#out + 1] = st.group end
	return out
end

-- The lines of a decade for region: { ja = {lines}, en = {lines} } (and
-- lang's), empty lists in a decade without a step.
function M.emissionLines(region, decade, lang)
	local langs = langsOf(lang)
	local out = emptyOut(langs)
	for _, st in ipairs(M.emissionSteps(region, decade)) do
		local t = M.emission[st.group] and M.emission[st.group][st.index]
		if t then
			for _, l in ipairs(langs) do
				out[l][#out[l] + 1] = written(rt("emission_" .. st.group .. "_" .. st.index, t, l), l)
			end
		end
	end
	return out
end

------------------------------------------------------------------------
-- the pollution sensitivity and pollution control lines
------------------------------------------------------------------------

-- exposure_pollution_rating multiplies each town's sensitivity by a table
-- per region and decade (its exposure.lua REGION_ERA_FACTOR, D-20261117-03),
-- and industry_upgrades releases a pollution control per step year (its
-- pollution.lua STEPS). A decade where the region's value changes says so,
-- "before -> after" as a share of the modern level with a short reason,
-- the way the expected speed lines do; a decade where a measure comes out
-- says the industry window takes it, so the player has something to do in
-- the decade the residents get stricter. The wording is the approved
-- draft's section 4 (the pollution sensitivity table, v2).
-- Made at run time from both tables (ja / en, not in strings.json).
M.sensitivity = {
	label = { ja = "住民の公害の感度", en = "Residents' pollution sensitivity" },
	-- after the first decade's line only: what the number means
	start = {
		ja = "現代の水準を100%とした値です。",
		en = "100% is the modern level.",
	},
	-- hand-written like the expected speed reasons: a changing decade
	-- without one shows the numbers only (the tests ask for one each)
	reasons = {
		europe = {
			[1900] = why("工場の煙は暮らしの一部です。", "Factory smoke is part of daily life."),
			[1920] = why("都市で煤煙を減らす運動が広がります。", "Smoke abatement campaigns spread in the cities."),
			[1930] = why("住民が煙を少しずつ気にしはじめます。", "Residents slowly begin to mind the smoke."),
			[1950] = why("ロンドンの霧の惨事で、煙が命にかかわると知られます。", "The London smog disaster shows that smoke can kill."),
			[1960] = why("大気浄化の法律で、煙を出さない地区が広がります。", "Clean air laws spread smokeless zones."),
			[1980] = why("酸性雨で森が枯れ、工場の煙への反発が強まります。", "Acid rain kills forests and anger at factory smoke grows."),
			[2000] = why("欧州全体で大気の質の基準ができます。", "Europe-wide air quality standards arrive."),
			[2010] = why("ディーゼルゲートで、都市の空気を見る目が一段と厳しくなります。", "After Dieselgate, residents watch city air more closely than ever."),
		},
		north_america = {
			[1900] = why("煙はまだ繁栄のしるしです。", "Smoke is still a sign of prosperity."),
			[1920] = why("車と工場が増え、都市の空気が話題になります。", "More cars and factories make city air a topic."),
			[1930] = why("市の煤煙条例が増えます。", "More cities pass smoke ordinances."),
			[1940] = why("煤煙を条例で抑えた都市が現れます。", "Some cities show that smoke can be curbed by law."),
			[1950] = why("スモッグの事件で、煙の害が知られます。", "Smog disasters make the harm of smoke known."),
			[1960] = why("連邦が大気汚染の対策に乗り出します。", "The federal government takes up air pollution."),
			[1970] = why("環境保護庁ができ、大気浄化法が改正されます。", "The EPA is founded and the Clean Air Act is amended."),
			[1980] = why("排出の規制が当たり前になります。", "Emission rules become a matter of course."),
			[2000] = why("厳しい規制が定着します。", "Strict rules are now settled."),
		},
		japan = {
			[1900] = why("工場の煙は繁栄のしるしです。", "Factory smoke is a sign of prosperity."),
			[1960] = why("工業化の陰で、公害病が問題になりはじめます。", "Pollution diseases begin to surface behind the industrial boom."),
			[1970] = why("公害国会と環境庁の発足で、住民の目が一気に厳しくなります。", "The Pollution Diet and the new Environment Agency make residents far stricter at once."),
			[1980] = why("排ガス規制と被害の補償の制度が定着します。", "Exhaust rules and compensation for victims become settled."),
			[2000] = why("環境基本法ができ、環境省が発足します。", "The Basic Environment Law and the new Ministry of the Environment."),
		},
	},
}

-- the table's value of region (nil or unknown: Europe, never the current
-- region) in decade
local function sensitivityOf(region, decade)
	local r = type(region) == "string" and epx.REGION_ERA_FACTOR[region] and region or M.FALLBACK
	return epx.factorOf(r, decade)
end

local function pct(v, lang) return number.percent(math.floor(v * 100 + 0.5), lang) end

-- The change of decade for region: { from (nil in the first decade), to }
-- or nil when the value is the decade before's. The last change is not
-- said to be the last (D-20261219-06: the line shows the value only).
function M.sensitivityChange(region, decade)
	local d = clampDecade(decade)
	if not d then return nil end
	local to = sensitivityOf(region, d)
	local from = d > M.FIRST_DECADE and sensitivityOf(region, d - 10) or nil
	if from ~= nil and pct(from) == pct(to) then return nil end
	return { from = from, to = to }
end

-- The sensitivity line of a decade for region ({ ja = {lines}, en =
-- {lines} } and lang's, empty when the value does not change), the first
-- decade's with the explanation as a second line.
function M.sensitivityLines(region, decade, lang)
	local langs = langsOf(lang)
	local out = emptyOut(langs)
	local c = M.sensitivityChange(region, decade)
	if not c then return out end
	local d = clampDecade(decade)
	local r = M.sensitivity.reasons[region] and region or M.FALLBACK
	local own = M.sensitivity.reasons[r] or {}
	local reason = own[d]
	for _, l in ipairs(langs) do
		local value = (c.from and (pct(c.from, l) .. " → ") or "") .. pct(c.to, l)
		local parts = {}
		if reason then parts[#parts + 1] = rt("sens_why_" .. r .. "_" .. d, reason, l) end
		out[l][#out[l] + 1] = reasonLine(l, rt("sens_label", M.sensitivity.label, l), value, parts)
		if d == M.FIRST_DECADE then
			out[l][#out[l] + 1] = written(rt("sens_start", M.sensitivity.start, l), l)
		end
	end
	return out
end

-- The pollution control steps that come out in decade: a list of
-- { index, name = { ja, en }, year } in industry_upgrades' order. The same
-- years in every region.
function M.controlSteps(decade)
	local d = clampDecade(decade)
	local out = {}
	if not d then return out end
	for i, st in ipairs(upol.STEPS) do
		local y = tonumber(st.year)
		if y and math.floor(y / 10) * 10 == d then out[#out + 1] = { index = i, name = st.name, year = y } end
	end
	return out
end

-- The boost levels that come out in decade, as M.controlSteps (boost.lua
-- STEPS, read on their own: since D-20261120-26 their years are not
-- pollution control's but for 1910 and 2030 (D-20261215-01), and 1900,
-- 1920, 1935, 1955 and 1980 give lines of the boost alone).
function M.boostSteps(decade)
	local d = clampDecade(decade)
	local out = {}
	if not d then return out end
	for i, st in ipairs(uboost.STEPS) do
		local y = tonumber(st.year)
		if y and math.floor(y / 10) * 10 == d then out[#out + 1] = { index = i, name = st.name, aName = st.aName, rawName = st.rawName, year = y } end
	end
	return out
end

-- The boost's level is told in the pollution control line of the same year
-- (D-20261119-15): the boost's trade volume only builds up once its next
-- level is out (D-20261119-11), so the player needs to know when that is.
-- One line per year, "A and B" when both come out that year, either alone
-- otherwise (or when the other kind cannot be fitted). Since
-- D-20261120-26 the boost alone has lines of its own, since D-20261215-01
-- in 1900, 1920, 1935, 1955 and 1980 (pollution control's level 1 shares
-- 1910 with the boost's level 2), with the same pieces and tail.
-- The line leads with the year (lead, {1}), then the pieces ({1} the name;
-- each kind's first step (the boost's 1900, pollution control's 1910) is
-- the first of its kind, so it is not "new") and
-- the tail; the boost's other names follow as a sentence of their own
-- (N18, 2026-11-26: the old 「（炉を使う工場では「…」）」 inside the line
-- read as one long sentence): names.a when its group A name differs
-- (boost.lua aName, the furnace works), names.raw when its raw industries'
-- name does (boost.lua rawName, so a player at a mine or farm finds the
-- name the industry window shows, decided 2026-11-23), names.a_raw both.
-- 「原料産業」/"raw industries" is the AoM window's word (aom_window/tabs.lua
-- st_group_raw). The en pieces are in lower case: they follow the lead.
M.upgradeParts = {
	pollution = {
		first = { ja = "公害対策「{1}」", en = 'the pollution control "{1}"' },
		new = { ja = "新しい公害対策「{1}」", en = 'a new pollution control, "{1}",' },
	},
	boost = {
		first = { ja = "増産「{1}」", en = 'the boost "{1}"' },
		new = { ja = "新しい増産「{1}」", en = 'a new boost, "{1}",' },
	},
	lead = { ja = "{1}年から、", en = "From {1}, " },
	-- a "new" piece carries its own closing comma, so join and tail add
	-- none (no doubled comma)
	join = { ja = "と、", en = " and " },
	tail = { ja = "を、産業ウィンドウから入れられます。", en = " can be fitted from the industry window." },
	names = {
		a = { ja = "増産の設備は、炉を使う工場では「{1}」という名前です。", en = 'The boost is called "{1}" at furnace works.' },
		raw = { ja = "増産の設備は、原料産業では「{1}」という名前です。", en = 'The boost is called "{1}" at raw industries.' },
		a_raw = { ja = "増産の設備は、炉を使う工場では「{1}」、原料産業では「{2}」という名前です。", en = 'The boost is called "{1}" at furnace works and "{2}" at raw industries.' },
	},
}

-- the run-time key of an industry_upgrades level's name (kind "pollution"
-- or "boost", i its place in the STEPS): industry_upgrades' run-time texts
function M.stepNameKey(kind, i)
	return text.runtimeKey("industry_upgrades", "step_" .. tostring(kind) .. "_" .. tostring(i))
end

-- the run-time key of a boost level's group A name (boost.lua aName):
-- industry_upgrades' run-time texts, "step_boost_a_<i>"
function M.stepNameKeyA(i)
	return text.runtimeKey("industry_upgrades", "step_boost_a_" .. tostring(i))
end

-- the run-time key of a boost level's raw industries' name (boost.lua
-- rawName): industry_upgrades' run-time texts, "step_boost_raw_<i>"
function M.stepNameKeyRaw(i)
	return text.runtimeKey("industry_upgrades", "step_boost_raw_" .. tostring(i))
end

-- a piece of the line, and for a boost level its other names (a name the
-- same as the level's is left out: it would say nothing)
local function upgradePiece(kind, st, lang)
	local which = st.index == 1 and "first" or "new"
	local name = type(st.name) == "table" and text.pick(st.name, lang, M.stepNameKey(kind, st.index)) or tostring(st.name)
	local aName, rawName
	if kind == "boost" and type(st.aName) == "table" then
		aName = text.pick(st.aName, lang, M.stepNameKeyA(st.index))
		if aName == name then aName = nil end
	end
	if kind == "boost" and type(st.rawName) == "table" then
		rawName = text.pick(st.rawName, lang, M.stepNameKeyRaw(st.index))
		if rawName == name then rawName = nil end
	end
	local piece = M.fill(rt("upgrade_" .. kind .. "_" .. which, M.upgradeParts[kind][which], lang), name)
	return piece, aName, rawName
end

-- the sentence with a boost level's other names, nil when it has none
local function boostNames(aName, rawName, lang)
	local n = M.upgradeParts.names
	if aName and rawName then return M.fill(rt("upgrade_names_a_raw", n.a_raw, lang), aName, rawName) end
	if aName then return M.fill(rt("upgrade_names_a", n.a, lang), aName) end
	if rawName then return M.fill(rt("upgrade_names_raw", n.raw, lang), rawName) end
	return nil
end

-- The industry upgrade lines of a decade ({ ja, en } lists, empty in a
-- decade without a new step): controls / boosts = true with pollution
-- control's / the boost's steps. Pollution control's own steps alone give
-- the same lines as before the boost was added.
function M.upgradeLines(decade, controls, boosts, lang)
	local langs = langsOf(lang)
	local out = emptyOut(langs)
	local byYear, years = {}, {}
	local function put(kind, list)
		for _, st in ipairs(list) do
			local y = byYear[st.year]
			if not y then
				y = { pollution = {}, boost = {} }
				byYear[st.year] = y
				years[#years + 1] = st.year
			end
			y[kind][#y[kind] + 1] = st
		end
	end
	if controls then put("pollution", M.controlSteps(decade)) end
	if boosts then put("boost", M.boostSteps(decade)) end
	table.sort(years)
	for _, year in ipairs(years) do
		local y = byYear[year]
		for i = 1, math.max(#y.pollution, #y.boost) do
			local p, b = y.pollution[i], y.boost[i]
			for _, l in ipairs(langs) do
				local s, aName, rawName
				if p then s = upgradePiece("pollution", p, l) end
				if b then
					local piece
					piece, aName, rawName = upgradePiece("boost", b, l)
					s = s and (s .. rt("upgrade_join", M.upgradeParts.join, l) .. piece) or piece
				end
				s = M.fill(rt("upgrade_lead", M.upgradeParts.lead, l), tostring(year)) .. s .. rt("upgrade_tail", M.upgradeParts.tail, l)
				local names = boostNames(aName, rawName, l)
				if names then s = s .. (l10n.isCjk(l) and "" or " ") .. names end
				out[l][#out[l] + 1] = s
			end
		end
	end
	return out
end

-- The pollution control lines of a decade alone ({ ja, en } lists, empty in
-- a decade without a new measure)
function M.controlLines(decade, lang)
	return M.upgradeLines(decade, true, false, lang)
end

------------------------------------------------------------------------
-- the clean maintenance building and depot line
------------------------------------------------------------------------

-- clean_maintenance and clean_depot add low-pollution copies from their
-- YEAR_FROM (D-20261119-10); the introduction of that decade says so, with
-- only the names of the features that are on (D-20261119-15). The years
-- are read from the features, so the line cannot drift from the build menu.
M.cleanBuildings = {
	both = {
		ja = "低公害型のメンテナンス設備と車庫を建てられるようになります。公害と騒音が少なく、維持費は高めです。",
		en = "Clean maintenance buildings and depots can now be built: less pollution and noise, more upkeep.",
	},
	maintenance = {
		ja = "低公害型のメンテナンス設備を建てられるようになります。公害と騒音が少なく、維持費は高めです。",
		en = "Clean maintenance buildings can now be built: less pollution and noise, more upkeep.",
	},
	depot = {
		ja = "低公害型の車庫を建てられるようになります。公害と騒音が少なく、維持費は高めです。",
		en = "Clean depots can now be built: less pollution and noise, more upkeep.",
	},
}

local function decadeOfYear(y)
	y = tonumber(y)
	return y and math.floor(y / 10) * 10 or nil
end

-- The clean building line of a decade ({ ja, en } lists): maintenance /
-- depot = true while clean_maintenance / clean_depot is on. Both in the
-- same decade make one line; were their years ever to part, each says its
-- own in its decade.
function M.cleanLines(decade, maintenance, depot, lang)
	local langs = langsOf(lang)
	local out = emptyOut(langs)
	local d = clampDecade(decade)
	if not d then return out end
	local m = maintenance == true and decadeOfYear(cmaint.YEAR_FROM) == d
	local dp = depot == true and decadeOfYear(cdepot.YEAR_FROM) == d
	local which = (m and dp and "both") or (m and "maintenance") or (dp and "depot") or nil
	if which then
		for _, l in ipairs(langs) do out[l][1] = written(rt("clean_" .. which, M.cleanBuildings[which], l), l) end
	end
	return out
end

------------------------------------------------------------------------
-- the inflation line of "Changes to the game"
------------------------------------------------------------------------

-- AoM reads vanilla's setting "Inflation" as the speed of its price and
-- wage indices, and vanilla's settings screen cannot say so
-- (D-20261117-05), so the first introduction a save gets tells it once,
-- with the rates this game runs at. The first one: logic.checkDecade
-- notices the decade of the first look only in a round year, so a game
-- started (or AoM added) in 1905 gets its first introduction in the
-- 1910s. recordedYear: era_and_region's record (made at that first look).
-- nil: no record, no line.
function M.inflationDecade(recordedYear)
	local y = tonumber(recordedYear)
	if not y or y ~= y then return nil end
	y = math.floor(y)
	local d = math.floor(y / 10) * 10
	if y % 10 ~= 0 then d = d + 10 end
	if d < M.FIRST_DECADE then d = M.FIRST_DECADE end
	return d
end

-- The rates only, no explanation: what AoM does with vanilla's setting is
-- told in the AoM window (price_index EXPLAIN there; D-20261126: 「単純に
-- インフレ率の表示だけでいいのでは？」), and not the level's name either:
-- "Inflation: High." read as a riddle to a player who had not set it
-- (2026-12-25). {1} / {2} the yearly rise of prices / wages (price_index
-- rates and percent); inflationNone for a level with no rise.
M.inflationLine = { ja = "物価は年 {1}、賃金は年 {2} 上がります。", en = "Prices rise {1} a year, wages {2}." }
M.inflationNone = { ja = "物価と賃金は上がりません。", en = "Prices and wages do not rise." }

-- The line for a level of the setting (1..5; 0 or anything else: not
-- readable, taken as normal, as price_index does): { ja = {line}, en =
-- {line} } (and lang's).
function M.inflationLines(level, lang)
	local r = priceIndex.rates(tonumber(level))
	local none = r.price == 0 and r.wage == 0
	local out = {}
	for _, l in ipairs(langsOf(lang)) do
		local s
		if none then
			s = rt("inflation_none", M.inflationNone, l)
		else
			s = M.fill(rt("inflation_line", M.inflationLine, l), priceIndex.percent(r.price, l), priceIndex.percent(r.wage, l))
		end
		out[l] = { written(s, l) }
	end
	return out
end

-- the written systems lines of an entry (key: M.eraKey) in lang: ja and
-- en as written, another language's from its translation file (the lines
-- joined by "\n" under the run-time key <key>_systems; a translation that
-- does not have as many lines as the English is not used: the window
-- lists them one by one), else the English
local function writtenSystems(key, sys, lang)
	local own = type(sys[lang]) == "table" and sys[lang] or nil
	if l10n.SOURCE[lang] then return own or {} end
	local joined = M.joinLines(sys)
	local en = type(sys.en) == "table" and sys.en or {}
	if joined and key then
		local s = l10n.lookup(lang, text.runtimeKey(ID, key .. "_systems"), joined.en)
		if s then
			local ls = {}
			for x in (s .. "\n"):gmatch("(.-)\n") do ls[#ls + 1] = x end
			if #ls == #en then return ls end
		end
	end
	return own or en
end

-- a copy of a written entry whose systems lists end with the given lines
-- (the written entry stays as it is); key: the entry's M.eraKey, for the
-- written lines' translation
local function withLines(t, lines, key)
	local langs = {}
	for _, l in ipairs(l10n.LANGS) do
		if type(lines[l]) == "table" then langs[#langs + 1] = l end
	end
	local extra = #langs > 2
	if #(lines.ja or {}) == 0 and not extra then return t end
	local imp = type(t.impacts) == "table" and t.impacts or {}
	local sys = type(imp.systems) == "table" and imp.systems or {}
	local newSys = {}
	for _, lang in ipairs(langs) do
		local l = {}
		for _, x in ipairs(writtenSystems(key, sys, lang)) do l[#l + 1] = x end
		for _, x in ipairs(lines[lang]) do l[#l + 1] = x end
		newSys[lang] = l
	end
	local newImp = {}
	for k, v in pairs(imp) do newImp[k] = v end
	newImp.systems = newSys
	local copy = {}
	for k, v in pairs(t) do copy[k] = v end
	copy.impacts = newImp
	return copy
end

-- The lines a written decade gets at run time, in this order: the vehicle
-- emission lines, the pollution sensitivity line, the pollution control
-- and boost lines, the clean building line, region's expected speed lines,
-- express_fare's threshold lines, transit_subsidy's line, the inflation
-- line (the save's first introduction only). show names which ({ speeds,
-- emissions, sensitivity, controls, boosts, cleanMaintenance, cleanDepot,
-- express, subsidy, inflation }; by name, never by position, as each
-- feature added its own and a mixed-up position would show or drop a
-- feature's lines without a word):
--   speeds = false     without the expected speeds (passenger_speed_xp off:
--                      no expectation to announce); nil or true: shown
--   emissions = false  without the emission lines (vehicle_emissions off:
--                      the steps do not happen); nil or true: shown
--   sensitivity = true with the sensitivity line (exposure_pollution_rating
--                      on: it rates with the table); nil or false: none
--                      (off, or a caller or notice from before the line)
--   controls = true    with the pollution control lines (industry_upgrades
--                      and emission_factors on: a measure can be fitted);
--                      nil or false: none, as sensitivity
--   boosts = true      with the boost's levels in the same lines
--                      (industry_upgrades on: the boost needs no
--                      emission_factors); nil or false: none, as sensitivity
--   cleanMaintenance / cleanDepot = true  with the clean building line
--                      (clean_maintenance / clean_depot on), after the
--                      upgrade lines; nil or false: none, as sensitivity
--   express = true     with express_fare's lines (a number, as a notice
--                      from before D-20261201-12 carries its factor: the
--                      same); nil or false: none (the feature is off, or a
--                      caller from before it)
--   expressFirst = true  the save's first introduction: the express line
--                      even in a decade it does not change (M.inflationDecade)
--   subsidy = true     with transit_subsidy's line at the setting's factor;
--                      a number: at that factor; nil, false or 0: none (the
--                      feature off, or a notice from before the field)
--   inflation = level  with the inflation line (M.inflationLines) at that
--                      level of vanilla's setting (0: unreadable); nil or
--                      false: none (not the save's first introduction, or
--                      price_index off). Last, after the others.
-- show not a table: the defaults.
function M.runtimeLines(region, decade, show, lang)
	if type(show) ~= "table" then show = {} end
	local langs = langsOf(lang)
	local out = emptyOut(langs)
	local parts = {}
	if show.emissions ~= false then parts[#parts + 1] = M.emissionLines(region, decade, lang) end
	if show.sensitivity == true then parts[#parts + 1] = M.sensitivityLines(region, decade, lang) end
	if show.controls == true or show.boosts == true then
		parts[#parts + 1] = M.upgradeLines(decade, show.controls == true, show.boosts == true, lang)
	end
	if show.cleanMaintenance == true or show.cleanDepot == true then
		parts[#parts + 1] = M.cleanLines(decade, show.cleanMaintenance == true, show.cleanDepot == true, lang)
	end
	if show.speeds ~= false then parts[#parts + 1] = M.expectedLines(region, decade, lang) end
	local ex = show.express
	if ex == true or type(ex) == "number" then
		parts[#parts + 1] = M.expressLines(region, decade, show.expressFirst == true, lang)
	end
	-- subsidy = true or the setting's factor: transit_subsidy's line, after
	-- express and before the inflation line (nil or false, or a factor of
	-- 0: none; the feature off or a notice from before the field)
	local sub = show.subsidy
	if sub == true or (type(sub) == "number" and sub > 0) then
		parts[#parts + 1] = M.subsidyLines(region, decade, type(sub) == "number" and sub or nil, lang)
	end
	if type(show.inflation) == "number" then parts[#parts + 1] = M.inflationLines(show.inflation, lang) end
	for _, p in ipairs(parts) do
		for _, l in ipairs(langs) do
			-- a part without lang's lines (a model from before the language
			-- was asked for) gives its English, so no language loses a line
			local from = type(p[l]) == "table" and p[l] or (type(p.en) == "table" and p.en) or {}
			for _, x in ipairs(from) do out[l][#out[l] + 1] = x end
		end
	end
	return out
end

-- the { ja, en } text for region and decade, and the region it came from
-- (FALLBACK when the region has none yet); nil when decade is not a number.
-- A written decade comes back as a copy with the run-time lines at the end
-- of impacts.systems (M.runtimeLines; show as there, by name), with lang's
-- systems list too when lang is another language than ja and en.
function M.decadeText(region, decade, show, lang)
	local d = clampDecade(decade)
	if not d then return nil end
	local own = M.decades[region]
	local t, from = nil, M.FALLBACK
	if own and own[d] then
		t, from = own[d], region
	else
		local fb = M.decades[M.FALLBACK]
		t = fb and fb[d]
	end
	-- the expected speeds follow the region asked for, also in a borrowed
	-- text; only the written decades (marked below) get them, not an entry
	-- put in by hand
	if type(t) == "table" and t.expectedSpeeds then t = withLines(t, M.runtimeLines(region, d, show, lang), M.eraKey(from, d)) end
	return t, from
end

-- every written decade gets the expected speed lines (M.decadeText). An
-- entry added to M.decades after this (another file) must set the mark
-- itself; a marked entry's written systems lines, if any, are not put in
-- strings.json either (see entryStrings)
for _, list in pairs(M.decades) do
	for _, t in pairs(list) do
		if M.isRich(t) then t.expectedSpeeds = true end
	end
end


-- The run-time texts (the lines above) as { key = { ja, en } }, for
-- F.runtimeStrings: their keys in the translation files (core/text.lua
-- runtime under this feature's id). Every piece a builder reads with rt.
function M.runtimeStrings()
	local out = {}
	for class, t in pairs(M.expected.label) do out["exp_label_" .. class] = t end
	for class, t in pairs(M.expected.cap) do out["exp_cap_" .. class] = t end
	out.exp_value = M.expected.value
	for r, byDecade in pairs(M.expected.reasons) do
		for d, byClass in pairs(byDecade) do
			for class, t in pairs(byClass) do out["exp_why_" .. r .. "_" .. d .. "_" .. class] = t end
		end
	end
	for group, list in pairs(M.emission) do
		for i, t in ipairs(list) do out["emission_" .. group .. "_" .. i] = t end
	end
	out.sens_label, out.sens_start = M.sensitivity.label, M.sensitivity.start
	for r, byDecade in pairs(M.sensitivity.reasons) do
		for d, t in pairs(byDecade) do out["sens_why_" .. r .. "_" .. d] = t end
	end
	for kind, parts in pairs({ pollution = M.upgradeParts.pollution, boost = M.upgradeParts.boost }) do
		for which, t in pairs(parts) do out["upgrade_" .. kind .. "_" .. which] = t end
	end
	for which, t in pairs(M.upgradeParts.names) do out["upgrade_names_" .. which] = t end
	out.upgrade_lead, out.upgrade_join, out.upgrade_tail = M.upgradeParts.lead, M.upgradeParts.join, M.upgradeParts.tail
	for which, t in pairs(M.cleanBuildings) do out["clean_" .. which] = t end
	out.inflation_line, out.inflation_none = M.inflationLine, M.inflationNone
	-- the written systems lines of each decade, one text a decade (the
	-- marked entries' are not in strings.json: entryStrings)
	for r, list in pairs(M.decades) do
		for d, t in pairs(list) do
			if M.isRich(t) and t.expectedSpeeds and type(t.impacts) == "table" then
				local joined = M.joinLines(t.impacts.systems)
				if joined and joined.ja ~= "" and joined.en ~= "" then out[M.eraKey(r, d) .. "_systems"] = { ja = joined.ja, en = joined.en } end
			end
		end
	end
	return out
end

return M
