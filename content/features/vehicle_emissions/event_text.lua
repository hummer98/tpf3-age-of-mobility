-- The PCC event's text: the window that opens once per save when the first
-- PCC car comes (aom_window/events.lua; vehicle_emissions' slice, 1945 or
-- at once in a game started later; not while vehicle_emissions is off;
-- D-20261130-10). The same text in every cultural region, shaped as the
-- container event's (ship_rework/event_text.lua): title, background, game
-- (one line each), artCredit, button, buttonTooltip, sources (the keys are
-- aom_window's event_pcc_<field>).
-- aom-text's text, approved by the player 2026-11-30 (the picture: B, the
-- Harris & Ewing photo), put in as it is. No
-- de here: the other events have none either (a translation goes in
-- translations/de.lua).
-- The picture is vehicle_emissions/event_art.tga (named in events.lua); the
-- credit is shown only with a picture.
local text = require "hummer_age_of_mobility::/core/text.lua"
local event = require "hummer_age_of_mobility::/features/vehicle_emissions/event.lua"

-- {1} in the game line: the PCC exception's noise factor, from the
-- vehicle table (model.lua M.EXCEPTIONS), so a playtest change of the
-- table keeps the window true; "?" when it cannot be read (as the AoM
-- window's row), not a line with the number left out
local FACTOR = event.noise() or "?"

local function filled(lines)
	local out = {}
	for i, l in ipairs(lines) do out[i] = text.fill(l, FACTOR) end
	return out
end

return {
	title = { ja = "社長たちの電車", en = "The company presidents' streetcar" },
	background = {
		ja = "1930年ごろ、北米の路面電車は苦境にありました。走っていた8万5千両を超える電車の多くは20〜30年前に造られた古い車両で、自家用車が暮らしに入るにつれて、ほとんどの会社で乗客が減っていました。会社は、電車を新しくするか、バスに切り替えるかを迫られていました。1929年、路面電車の会社の社長たちは、自家用車とバスに負けない新しい電車を共同で造るため、委員会を作りました。のちの電気鉄道社長会議委員会（Presidents' Conference Committee）です。研究を率いたのは、鉄道の外から招かれた、デトロイト・エジソン社の研究部長クラレンス・F・ハーシュフェルドでした。当時、客の不満は、ひどい騒音と振動、それに換気の悪さでした。ハーシュフェルドの最初の調べは、新しい電車には、より速く、より静かな走りと、よい乗り心地が要ると結論しました。車輪と車体の間にはゴムを挟んで音と振動が車体に伝わらないようにし、歯車には音の小さいハイポイドギアを使いました。およそ5年の研究ののち、1936年、委員会の頭文字を取った“PCCカー”が、ブルックリンとピッツバーグで走り始めました。ブルックリンに最初の車両が届いたとき、委員会のもとになった業界の計画をまとめた、電鉄会社の社長トーマス・コンウェイ・ジュニアは、この電車の何よりの長所を「驚くほど静かな走り」だと語りました。PCCカーは1952年までに北米でおよそ5,000両が造られ、定期の営業では、トロントで1995年、ピッツバーグで1999年まで走りました。戦後は欧州でも造られ、PCCカーの考え方を受け継いだチェコスロバキアのタトラの電車は、東欧とソ連の街に広まりました。その一つT3形は約1万4千両が造られ、世界で最も多く造られた型の路面電車と言われています。",
		en = "Around 1930, North America's streetcars were in trouble. Most of the more than 85,000 cars in service were twenty or thirty years old, and as the automobile came into everyday life, most companies were losing riders. The companies had to choose between new cars and a switch to buses. In 1929 the presidents of streetcar companies formed a committee to build, together, a new car that could hold its own against the automobile and the bus: what became the Electric Railway Presidents' Conference Committee. Its research was led by an outsider to railways, Clarence F. Hirshfeld, head of research at Detroit Edison. Riders' complaints at the time were excessive noise, vibration and poor ventilation. Hirshfeld's first studies concluded that the new car needed faster and quieter running and a good ride. Rubber was set between the wheels and the body, so that noise and vibration did not reach the car, and the gears were quiet hypoid gears. After some five years of research, in 1936 the \"PCC car\", named after the committee's initials, entered service in Brooklyn and Pittsburgh. When the first cars reached Brooklyn, Thomas Conway Jr., the railway president who had drawn up the industry's plan behind the committee, named \"above all, its uncanny quietness of operation\" among the new car's merits. By 1952 some 5,000 PCC cars had been built in North America; in regular service they ran in Toronto until 1995 and in Pittsburgh until 1999. After the war they were built in Europe too, and the Tatra trams of Czechoslovakia, which carried on the PCC's ideas, spread through the cities of Eastern Europe and the Soviet Union. Of one of them, the T3, some 14,000 were built, and it is said to be the most-built tram type in the world.",
	},
	-- what the mod does from now (as the era popup's game changes)
	game = {
		ja = filled({
			"PCC 型のトラム（ピッツバーグ鉄道 1643形・Toronto PCC A-7・タトラ T4 など）は、騒音が {1}倍になります。",
		}),
		en = filled({
			"PCC-type trams (Pittsburgh PCC 1643, Toronto PCC A-7, Tatra T4 and others) are quieter, at {1} times the noise.",
		}),
	},
	-- the picture's credit (shown under the picture only)
	artCredit = {
		ja = "1938年、ワシントンD.C.を走る流線形の路面電車（Harris & Ewing、米国議会図書館）、パブリックドメイン。切り抜き",
		en = "A streamlined streetcar in Washington, D.C., 1938 (Harris & Ewing, Library of Congress), public domain (cropped)",
	},
	-- the brochure's words, whose they are in the tooltip (as the container
	-- event's quotation button)
	button = { ja = "速く、静かに、なめらかに", en = "Fast, Quiet, Smooth" },
	buttonTooltip = {
		ja = "トロント交通委員会の1938年の冊子の表紙の言葉（トロント市公文書館）",
		en = "The cover of a Toronto Transportation Commission brochure, 1938 (City of Toronto Archives)",
	},
	-- kept for reference: the window shows the picture's credit only
	sources = {
		{ title = "Canadian Rail No.569 (2015, Exporail), \"The PCC Streetcar in Canada\": p.257 (over 85,000 cars around 1930, old cars, falling ridership, streetcar or bus, the committee of 1929), p.258 (Hirshfeld, May 1930, quieter running, rubber insulation, hypoid gears), p.261 (Conway's \"above all, its uncanny quietness of operation\", about 5,000 cars, about 15,000 in Europe), pp.285-286 (Toronto, 1995-12-08)", url = "https://exporail.org/canrail/canadian_rail_1990_plus/canadian-rail-569-2015.pdf" },
		{ title = "Detroit Transit History, \"The P.C.C. Era in Detroit - Part 1\" (the riders' three complaints, Hirshfeld from outside the railways, 4,978 cars)", url = "https://detroittransithistory.info/Print/DetroitPCC-1-p.html" },
		{ title = "hawkinsrails.net, \"Port Authority Streetcars\" (Pittsburgh car 100, 1936-07-26; the last service, September 1999)", url = "https://hawkinsrails.net/transit/pitts/pitts_pat.html" },
		{ title = "G. O'Regan, \"The PCC Car - Not So Standard\" (4,978 cars, 1936-1952)", url = "https://nycsubway.org/wiki/The_PCC_Car_-_Not_So_Standard" },
		{ title = "ČT24, 2017-11-21 (the T3, about 14,000 cars, the most-built type in the world, a four-axle car on the PCC's ideas)", url = "https://ct24.ceskatelevize.cz/domaci/2309707-legendarni-tramvaj-t3-zacala-brazdit-prazske-ulice-pred-55-lety" },
		{ title = "City of Toronto Archives, Fonds 516, Series 2211, File 21 (\"New Cars! Fast, Quiet, Smooth - for T.T.C. Passengers\", 1938)" },
		{ title = "The picture: Harris & Ewing, Streamlined street car, 1938, Library of Congress LCCN 2016873650 (Wikimedia Commons)" },
	},
}
