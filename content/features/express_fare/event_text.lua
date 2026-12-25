-- The super express event's text: the window that opens once per save
-- when express_fare's super tier opens (aom_window/events.lua; 1981, or at
-- once in a game started later; not while express_fare is off;
-- D-20261121-01). The same text in every cultural region, shaped as the
-- strawberry event's (strawberries/event_text.lua): title, background,
-- game (one line each), artCredit, button, sources.
-- aom-text's text (2026-11-21): the title, the button, the picture and the
-- background chosen with the player; the race for the fastest train that
-- the TGV's opening in 1981 began (its sources below). The whole table may
-- be replaced; a missing field is left out of the window.
-- The picture: event_art.tga beside this file (720x405, 24-bit
-- uncompressed TGA like the strawberries'; three photos side by side),
-- named in one place, aom_window/events.lua M.SUPER_ART (no art field
-- here: a text naming none takes that one). M.SUPER_ART = nil takes it and
-- its credit out.
return {
	title = { ja = "誰が一番速いのか？", en = "Who will be the fastest?" },
	background = {
		ja = "1981年、フランスの TGV は、1964年から世界一だった日本の新幹線を営業最高速度で抜き去りました。やがて西ドイツも加わり、高速鉄道は国の技術の誇りを懸けた、フランス・ドイツ・日本の三つ巴の争いになりました。1988年5月1日、西ドイツの試験車インターシティ・エクスペリメンタル（ICE/V）が時速406.9kmを出し、車輪で走る鉄道の世界記録をフランスから奪いました。フランスはその年の12月、わずか時速1.5km上回る時速408.4kmで取り返し、1990年5月18日には TGV アトランティックで時速515.3kmに達しました。この日は運輸相ミシェル・ドルバールが運転台に乗り込み、記録のあと乗務員とシャンパンで祝ったと伝えられています。日本の国会でもこの記録が取り上げられ、1996年には試験車 300X が時速443.0kmを出して、国内の記録を塗り替えました。戦いの場は、やがて輸出の受注に移りました。韓国は1993年にフランスの TGV を選び、台湾では1999年、日本の新幹線が欧州勢から逆転で受注しました。中国も2005年、ドイツのシーメンスに高速列車を発注しました。売り込みには首脳も乗り出しました。そして今、次の舞台はベトナムです。2024年に国会が建設の方針を承認した南北高速鉄道をめぐって、日本・フランス・中国・韓国・スペインの5か国が名乗りを上げています。超高速鉄道は単なる輸送の技術ではなく、国の威信を懸けて争われ、外交のカードとしても重要な役割を担っています。",
		en = "In 1981 France's TGV overtook Japan's Shinkansen, the fastest in the world since 1964, in top speed in service. Before long West Germany joined in, and high-speed rail became a three-way contest between France, Germany and Japan for national pride in technology. On 1 May 1988 West Germany's InterCityExperimental (ICE/V) test train reached 406.9 km/h, taking the world record for trains on wheels from France. France took it back that December at 408.4 km/h, just 1.5 km/h faster, and on 18 May 1990 a TGV Atlantique reached 515.3 km/h. That day, it is said, the transport minister Michel Delebarre rode in the cab and celebrated with the crew over champagne after the record. The record was raised in Japan's Diet too, and in 1996 the 300X test train set a new Japanese record of 443.0 km/h. The battlefield then moved to export orders. South Korea chose France's TGV in 1993; in Taiwan in 1999 Japan's Shinkansen won the order back from a European group; and China ordered high-speed trains from Germany's Siemens in 2005. Heads of state and government joined the selling. Today the next stage is Vietnam: for the north-south high-speed line whose investment its national assembly approved in 2024, five countries have come forward, Japan, France, China, South Korea and Spain. High-speed rail is not just a transport technology: it is fought over with national prestige at stake, and it plays a major part as a card in diplomacy.",
	},
	-- what the mod does from now (as the era popup's game changes)
	game = {
		ja = {
			"走行時の平均速度が 150 km/h 以上の鉄道の路線は「超特急」になり、運賃が +100% になります。",
		},
		en = {
			"A railway line with an average running speed of 150 km/h or more is now a super express: fares +100%.",
		},
	},
	-- the three photos' credits (shown under the picture only; the picture
	-- is events.SUPER_ART)
	artCredit = {
		ja = "Phil Richards, CC BY-SA 2.0；Landesarchiv Baden-Württemberg, Staatsarchiv Ludwigsburg PL 734 KD 3921 / Harald Knauer, CC BY 4.0；© DAJF / Wikimedia Commons, CC BY-SA 3.0。3枚とも切り抜き",
		en = "L to R: Phil Richards, CC BY-SA 2.0; Landesarchiv Baden-Württemberg, Staatsarchiv Ludwigsburg PL 734 KD 3921 / Harald Knauer, CC BY 4.0; © DAJF / Wikimedia Commons, CC BY-SA 3.0 (all cropped, resized)",
	},
	button = { ja = "最速の座をつかめ！", en = "Go for the speed crown!" },
	-- kept for reference: the window shows the picture's credit only
	sources = {
		{ title = "Deutsche Bahn, Faktenblatt ICE/V: 406.9 km/h on 1 May 1988 (the body text says 31 May, a misprint); TGV 380 km/h 26 Feb 1981 and 408.4 km/h 12 Dec 1988 in the chronology", url = "https://www.deutschebahn.com/resource/blob/7032798/f3a329d567484722f36885aace613271/Faktenblatt-ICE-V-data.pdf" },
		{ title = "TGVweb, TGV world speed records chronology (18 May 1990, 515.3 km/h: minister Michel Delebarre in the cab of set 325, champagne with the crew) [secondary, no source given]", url = "https://trainweb.us/tgvpages/rec-chrono.html" },
		{ title = "参議院 運輸委員会 1990-06-01、野沢太三（TGV の 515.3 km/h を挙げ、レール車輪システムの可能性と運輸省の検討を求める）", url = "https://kokkai.ndl.go.jp/txt/111813830X00219900601/115" },
		{ title = "JR東日本 浅野浩二「次世代新幹線の実現に向けて」(2019) p.4: 1964 210 km/h", url = "https://www.aluminum.or.jp/railway_vehicle/meeting/17/files/17_01.pdf" },
		{ title = "Shinkansen 300X (Wikipedia: 443.0 km/h on 26 July 1996, a Japanese national record) [secondary]", url = "https://en.wikipedia.org/wiki/300X" },
		{ title = "ソウル新聞 1993-08-21, 4面, 金萬五「「꿈의 고속전철」 본궤도 오르기까지」(the German-French contest ended in the TGV's victory; preferred bidder, 우선협상 대상)", url = "https://www.seoul.co.kr/news/1993/08/21/19930821004001" },
		{ title = "ソウル新聞 1993-03-03, 3面, 文浩英 (officials acknowledged that the main aim of Chancellor Kohl's visit was the high-speed rail order)", url = "https://www.seoul.co.kr/news/1993/03/03/19930303003001" },
		{ title = "Siemens press release, 14 Nov 2005, via AZoM (60 high-speed trains for China, signed in Berlin during President Hu Jintao's state visit)", url = "https://www.azom.com/news.aspx?newsID=4308" },
		{ title = "Déclaration de Jacques Chirac, Chengdu, 9 octobre 2004 (selling the TGV in China)", url = "https://www.elysee.fr/jacques-chirac/2004/10/09/declaration-de-m-jacques-chirac-president-de-la-republique-sur-le-partenariat-strategique-franco-chinois-et-limplantation-des-entreprises-francaises-en-chine-a-chengdu-le-9-octobre-2004" },
		{ title = "nippon.com, 大谷昌弘「新幹線が台湾で走るわけ」(2021-06-20: European group preferred in 1996, Japan's group won the preferred rights on 28 Dec 1999)", url = "https://www.nippon.com/ja/japan-topics/c10001/" },
		{ title = "Financial News (Korea) 2026-04-26 (Vietnam's north-south express railway: Korea, China, Japan, France, Spain)", url = "https://en.fnnews.com/news/202604261847261938" },
		{ title = "Bao Chinh Phu 2024-11-30: National Assembly approves North-South high-speed railway project (investment policy resolution)", url = "https://baochinhphu.vn/" },
		{ title = "Dan Tri 2026-09-09 (north-south high-speed railway approved by the National Assembly in Nov 2024; groundbreaking target Dec 2027)", url = "https://dtinews.dantri.com.vn/print/20260909100222885.htm" },
		{ title = "Photos: Phil Richards, 30.07.90 Guingamp TGV 314 & 335 (CC BY-SA 2.0); Harald Knauer, Ebersbach/Fils elTw 410 001 (Landesarchiv Baden-Württemberg, Staatsarchiv Ludwigsburg PL 734 KD 3921, CC BY 4.0); DAJF, 300X 955-6 Maibara 19990714 (CC BY-SA 3.0), Wikimedia Commons", url = "https://commons.wikimedia.org/wiki/File:30.07.90_Guingamp_TGV_314_%26_335.jpg" },
	},
}
