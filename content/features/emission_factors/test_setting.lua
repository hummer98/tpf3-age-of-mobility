-- The test setting of emission_factors: one industry, picked by entity
-- number, gets a factor of 0.5 or 1.5, to check the wrapper in game
-- (docs/emission_factors_ingame.md). A module of its own: a feature file
-- may only return the known fields, and the wrapper reads the target too.
-- Development only, all in this file: "Test: factor" = Off is the switch
-- (mod settings cannot nest a switch under a feature's own), and it works
-- only with the development test tools on (dev: dev_tests/switch.lua). To
-- drop it, make M.params() return {} and M.factors() return {}.
local factors = require "hummer_age_of_mobility::/features/emission_factors/factors.lua"

local M = {}

-- one combo per decimal digit (mod settings have no number field)
M.DIGITS = 7
local PLACES_JA = { "一", "十", "百", "千", "万", "十万", "百万" }

local function digitParam(i)
	local values = {}
	for d = 0, 9 do values[#values + 1] = { value = d, ja = tostring(d), en = tostring(d) } end
	local place = string.format("%d", 10 ^ (i - 1))
	return {
		key = "test_d" .. (i - 1),
		name = { ja = "（開発用）試験: 産業の番号（" .. PLACES_JA[i] .. "の位）", en = "(dev) Test: industry number, " .. place .. "s digit" },
		tooltip = {
			ja = "試験の係数を掛ける産業のエンティティ番号の" .. PLACES_JA[i] .. "の位。番号は月1回のログ（[AgeOfMobility] emission_factors:）に出ます。",
			en = "The " .. place .. "s digit of the entity number of the industry the test factor applies to. Numbers are in the monthly log line ([AgeOfMobility] emission_factors:).",
		},
		values = values,
		default = 1,
	}
end

-- F.params: the factor first, then the digits, highest first
function M.params()
	local out = {
		{
			key = "test_factor",
			name = { ja = "（開発用）試験: 係数（オフで試験なし）", en = "(dev) Test: factor (Off = no test)" },
			tooltip = {
				ja = "開発用。オフなら下の番号は使われません。下の番号の産業1つに、この係数を掛けます（公害・騒音とも）。「開発用の試験の機能」がオンのときだけ効きます。普段はオフ。",
				en = "Development only; with Off the number below is unused. One industry (number below) gets this factor on its pollution and noise. Works only while \"Development test tools\" is on. Normally off.",
			},
			values = {
				{ value = 1, ja = "オフ", en = "Off" },
				{ value = 0.5, ja = "×0.5", en = "x0.5" },
				{ value = 1.5, ja = "×1.5", en = "x1.5" },
			},
			default = 1,
		},
	}
	for i = M.DIGITS, 1, -1 do out[#out + 1] = digitParam(i) end
	return out
end

-- the industry and factor of the setting, nil when off, no number, or the
-- development test tools off (dev ~= true)
function M.target(opts, dev)
	if dev ~= true or type(opts) ~= "table" then return nil end
	local f = tonumber(opts.test_factor)
	if f == nil or math.abs(f - 1) <= factors.EPS then return nil end
	local e = 0
	for i = M.DIGITS, 1, -1 do
		e = e * 10 + (tonumber(opts["test_d" .. (i - 1)]) or 0)
	end
	if e <= 0 then return nil end
	return e, f
end

-- the setting as { [industry] = f }, empty when off
function M.factors(opts, dev)
	local e, f = M.target(opts, dev)
	if e == nil then return {} end
	return { [e] = f }
end

return M
