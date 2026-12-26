-- The extra editions' texts (extras.lua): per milestone the kind (the
-- heading beside the AoM tag), the paper's headline and the line under it,
-- and the story under the paper: its title, its text and the close button's
-- words. The paper's numbers, names and days come from the save; the text
-- itself has no place for them. The facts and their sources are in the
-- project's notes (aom_extra_editions_20261226/sources.md).
return {
	express = {
		kind = { ja = "初めての急行", en = "First express" },
		headline = { ja = "お急ぎの方は、急行へ！", en = "In a hurry? Take the express!" },
		subhead = { ja = "会社初の急行が誕生", en = "Company launches its first express" },
		title = { ja = "昼食は、駅で20分", en = "Twenty minutes for lunch" },
		body = {
			ja = "1862年に走り始めたロンドン〜エディンバラの急行は、朝10時に発車し、およそ630kmを10時間半かけて結びました。しかし、車内に食堂はありませんでした。そこで列車は途中のヨーク駅にしばらく停まり、乗客はその間に駅の食堂で昼食をとりました。停車時間は、1888年には20分しかなく、乗客は大急ぎで食べて席に戻りました。1900年に食堂車をつないだ新しい編成が登場すると、昼食のための停車はなくなりました。“フライング・スコッツマン”の名で知られるこの急行では、昼食も走りながらとるものになったのでした。",
			en = "The express between London and Edinburgh, first run in 1862, left at ten in the morning and took ten and a half hours to cover some 630 km. There was no dining car, so the train made a long stop at York, and passengers had lunch in the station refreshment rooms. By 1888 they had only twenty minutes, and they ate in a great hurry before returning to their seats. When new trains with dining cars arrived in 1900, the lunch stop came to an end. On the express known as the \"Flying Scotsman\", lunch too was now taken on the move.",
		},
		button = { ja = "昼食は、走りながら！", en = "Lunch on the move!" },
	},
	limited = {
		kind = { ja = "初めての特急", en = "First limited express" },
		headline = { ja = "ただの急行にあらず！", en = "No ordinary express!" },
		subhead = { ja = "会社初の特急、堂々の誕生", en = "First limited express makes a proud debut" },
		title = { ja = "名前は、みんなで決めた", en = "A name from the public" },
		body = {
			ja = "日本で最初の特急は、1912年6月に新橋と下関の間で走り始めました。客席を一等と二等に限り、展望車もつないだ特別な列車でしたが、まだ名前はありませんでした。1929年、旅客の伸び悩みに直面した鉄道省は、欧米で広まっていた列車の愛称を取り入れようと、特急の名前を一般から募りました。1位は“富士”、2位は“燕”、3位は“櫻”でした。この年、東京と下関を結ぶ2本の特急のうち、一・二等の特急は富士に、三等車の特急は櫻になりました。見送られた燕も、翌年に登場した新しい特急の名になりました。特急は、名前で呼ばれ、名前で待たれる列車になったのでした。",
			en = "Japan's first limited express began running between Shimbashi in Tokyo and Shimonoseki in June 1912. With only first- and second-class seats and an observation car, it was a train apart, but it had no name. In 1929, with passenger numbers stagnating, the Ministry of Railways decided to name its limited expresses, as railways in Europe and America did, and asked the public for ideas. \"Fuji\" came first, \"Tsubame\" (swallow) second and \"Sakura\" (cherry blossom) third. That year the first- and second-class train between Tokyo and Shimonoseki became the Fuji, and the third-class one the Sakura. Tsubame, passed over this time, went to a new limited express the following year. The limited expresses had become trains to be called, and waited for, by name.",
		},
		button = { ja = "名前は、もう決めてある！", en = "We already have a name for it!" },
	},
	super = {
		kind = { ja = "初めての超特急", en = "First super express" },
		headline = { ja = "空の旅に、挑戦状！", en = "A challenge to the airlines!" },
		subhead = { ja = "会社初の超特急が誕生", en = "Company launches its first super express" },
		title = { ja = "航空会社が、列車を選んだ日", en = "The day an airline chose the train" },
		body = {
			ja = "パリとブリュッセルの間では、高速列車“タリス”が両都市を1時間半足らずで結び、飛行機の客を奪っていきました。エールフランスは、この区間ではもう列車と競争できないと判断しました。そして2001年3月、自社便の運航をやめ、パリの空港で乗り継ぐ客をタリスに乗せることにしました。列車の車両を借り切り、ブリュッセルの駅には窓口を設けました。乗客はそこでパリから先の便の搭乗券を受け取り、列車で空港へ向かいました。空の競争相手が、鉄道のお客になったのでした。",
			en = "The high-speed \"Thalys\" linked Paris and Brussels in under an hour and a half and was drawing passengers away from the airlines. Air France decided it could no longer compete with the train on this route. In March 2001 it ended its own flights and put passengers connecting at Paris's Charles de Gaulle airport on the Thalys instead. It chartered whole carriages and opened a desk at the station in Brussels. There passengers picked up boarding passes for their flights from Paris, then took the train to the airport. The railway's rival in the air had become its customer.",
		},
		button = { ja = "搭乗口は、駅にある！", en = "Your gate is at the station!" },
	},
	speed100 = {
		kind = { ja = "初めての時速100km", en = "First 100 km/h" },
		headline = { ja = "100キロの壁、破れる！", en = "100 km/h barrier broken!" },
		subhead = { ja = "会社の列車、初の大台へ", en = "A company train reaches three figures" },
		title = { ja = "「決して満足しない」車", en = "The car that was \"never satisfied\"" },
		body = {
			ja = "1899年、パリ郊外のアシェールで、2人の男が電気自動車の速さを競っていました。自ら電気自動車を造るカミーユ・ジェナッツィと、ライバル社の車に乗るシャスルー＝ローバ伯爵でした。1月に時速70kmほどだった記録は、抜きつ抜かれつの末、3月には伯爵の時速92.78kmまで伸びました。対するジェナッツィは、速さだけを求めた葉巻形の車を用意し、その春、時速105.88kmを出しました。自動車が時速100kmを超えたのは、これが初めてでした。車の名は“ラ・ジャメ・コンタント”、フランス語で「決して満足しない」という意味でした。",
			en = "In 1899, at Achères outside Paris, two men were competing to set the speed record in electric cars: Camille Jenatzy, who built his own, and Count Chasseloup-Laubat, who drove for a rival maker. The record stood at about 70 km/h in January. They took it from each other in turn until, in March, the count reached 92.78 km/h. Jenatzy answered with a cigar-shaped car built purely for speed, and that spring he reached 105.88 km/h. It was the first time a car had gone faster than 100 km/h. Its name was \"La Jamais Contente\", French for \"never satisfied\".",
		},
		button = { ja = "まだまだ、満足しない！", en = "Still not satisfied!" },
	},
	speed200 = {
		kind = { ja = "初めての時速200km", en = "First 200 km/h" },
		headline = { ja = "200キロ、夢じゃない！", en = "200 km/h: no longer a dream!" },
		subhead = { ja = "会社の列車、未知の速さへ", en = "A company train goes faster than ever before" },
		title = { ja = "試験から営業まで、61年", en = "From test to timetable: 61 years" },
		body = {
			ja = "1903年10月、ベルリン近郊の軍用鉄道で、シーメンスとAEGの試験電車が速さを競っていました。2年前の試験では、時速160kmほどで車両の揺れと線路の弱さが問題になり、線路を敷き直してからの再挑戦でした。まずシーメンスの電車が時速200kmを超え、同じ月のうちに、AEGの電車が時速210.2kmに達しました。しかし、それは試験だけの速さでした。時速200kmを超える営業列車は、1964年10月に日本の東海道新幹線が開業するまで現れませんでした。開業の日、上りの一番列車は時速210kmを出しました。試験で出した速さで客を運ぶまでに、61年かかったのでした。",
			en = "In October 1903, on a military railway near Berlin, experimental electric railcars from Siemens and AEG were competing for speed. In tests two years earlier, violent swaying and weak track had become a problem at around 160 km/h, and the track had been relaid for this new attempt. Siemens was first past 200 km/h, and before the month was out AEG had reached 210.2 km/h. But these were only test runs. No train in regular service exceeded 200 km/h until Japan's Tokaido Shinkansen opened in October 1964. On its opening day, the first train to Tokyo reached 210 km/h. It had taken 61 years to carry passengers at the speed reached in those tests.",
		},
		button = { ja = "うちは、毎日出す！", en = "We'll do it every day!" },
	},
	speed300 = {
		kind = { ja = "初めての時速300km", en = "First 300 km/h" },
		headline = { ja = "まばたき厳禁！", en = "Don't blink!" },
		subhead = { ja = "会社の列車、時速300キロに到達", en = "A company train reaches 300 km/h" },
		title = { ja = "答えは、鳥が知っていた", en = "The birds had the answer" },
		body = {
			ja = "山陽新幹線の速度をさらに引き上げようとしたJR西日本の前に、騒音の問題が立ちはだかりました。高速の列車がトンネルに飛び込むと、押された空気が出口でドンと大きな音を立てました。屋根の上のパンタグラフも、風を切って騒音を出しました。そこで技術者は、音もなく飛ぶフクロウに目を向け、羽根のふちのぎざぎざをまねた突起を、パンタグラフの支柱に付けました。トンネルの音を抑える先頭の形を計算と実験で探ると、行き着いたのは、水に静かに飛び込むカワセミのくちばしによく似た形でした。こうして生まれた500系は、1997年、日本で初めて時速300kmの営業運転を始めました。",
			en = "When JR West set out to raise speeds on the Sanyo Shinkansen, noise stood in its way. A fast train entering a tunnel pushes the air ahead of it, and at the far end this made a loud boom. The pantographs on the roof were noisy too as they cut through the air. So the engineers looked to the owl, which flies without a sound, and fitted the pantograph supports with small projections modelled on the serrated edges of its feathers. Calculations and experiments to soften the tunnel boom led them to a nose much like the beak of a kingfisher, which dives with hardly a splash. The result was the 500 Series, which in 1997 became the first train in Japan to run at 300 km/h in regular service.",
		},
		button = { ja = "静かに、もっと速く！", en = "Quieter and faster!" },
	},
}
