-- A month with its year as the big events' texts have it ("March 1965",
-- 1965年3月). The game writes whole dates and years, no month alone.
local M = {}

local NAMES = {
	en = { "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" },
	de = { "Januar", "Februar", "März", "April", "Mai", "Juni", "Juli", "August", "September", "Oktober", "November", "Dezember" },
	es = { "enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre" },
	fr = { "janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre" },
	it = { "gennaio", "febbraio", "marzo", "aprile", "maggio", "giugno", "luglio", "agosto", "settembre", "ottobre", "novembre", "dicembre" },
	nl = { "januari", "februari", "maart", "april", "mei", "juni", "juli", "augustus", "september", "oktober", "november", "december" },
	-- (the case a month alone has: the translations put it where that is right)
	pl = { "styczeń", "luty", "marzec", "kwiecień", "maj", "czerwiec", "lipiec", "sierpień", "wrzesień", "październik", "listopad", "grudzień" },
	pt_BR = { "janeiro", "fevereiro", "março", "abril", "maio", "junho", "julho", "agosto", "setembro", "outubro", "novembro", "dezembro" },
	ru = { "январь", "февраль", "март", "апрель", "май", "июнь", "июль", "август", "сентябрь", "октябрь", "ноябрь", "декабрь" },
}
-- %s the month, %d the year
local FORM = { es = "%s de %d", pt_BR = "%s de %d", ru = "%s %d г." }
-- the year first, in figures
local FIGURES = { ja = "%d年%d月", zh_CN = "%d年%d月", zh_TW = "%d年%d月", ko = "%d년 %d월" }

-- d: { y, m }; "" without one
function M.text(d, lang)
	if type(d) ~= "table" then return "" end
	if FIGURES[lang] then return string.format(FIGURES[lang], d.y, d.m) end
	return string.format(FORM[lang] or "%s %d", (NAMES[lang] or NAMES.en)[d.m], d.y)
end

return M
