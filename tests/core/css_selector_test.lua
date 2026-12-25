-- Every selector of the mod's stylesheets, read as base's stylesheetutil
-- reads it (gui/main/stylesheetutil.lua): per level an id #[%a%d%-%.]+,
-- an element [%a%d%-]+ (with up to two ::parts, as R::Name), classes
-- ![%a%d%-]+ and pseudo classes :[%a%d%-]+. Whatever is left over is
-- dropped without a word, and the rule then matches something else or
-- nothing: "R::AoM_Button" became the element "R::AoM", and the AoM
-- button never got its size.
local T = ...

-- the part of one level base's parser does not read ("" when it reads all)
local function leftover(level)
	level = level:gsub(">+$", "")
	local id = level:match("#[%a%d%-%.]+")
	if id then
		local _, e = level:find(id, nil, true)
		level = level:sub(e + 1)
	end
	local el = level:match("^[%a%d%-]+::[%a%d%-]+::[%a%d%-]+")
		or level:match("^[%a%d%-]+::[%a%d%-]+")
		or level:match("^[%a%d%-]+") or level:match("^%*")
	if el then level = level:sub(#el + 1) end
	level = level:gsub("![%a%d%-]+", ""):gsub(":[%a%d%-]+", "")
	return level
end

local function selectors(sel)
	sel = sel:gsub("%s+", " "):gsub(" >", ">")
	local out = {}
	for part in sel:gmatch("[^,]+") do
		part = part:match("^%s*(.-)%s*$")
		if part ~= "" then out[#out + 1] = part end
	end
	return out
end

local function stylesheets()
	local p = io.popen('find "' .. T.root .. '/content" -name "*.css.lua" | sort')
	local files = {}
	for line in p:lines() do files[#files + 1] = line end
	p:close()
	return files
end

-- the selectors a stylesheet adds (base's modules it may ask for absent,
-- as the stylesheets fall back without them)
local function read(file)
	local sels = {}
	local env = setmetatable({}, { __index = _G })
	env.require = function(name)
		if name == "::/gui/main/stylesheetutil.lua" then
			return { makeAdder = function() return function(sel) sels[#sels + 1] = sel end end }
		end
		if name:find("^::/") then error("no base module here: " .. name) end
		return require(name)
	end
	assert(loadfile(file, "t", env))()
	env.data()
	return sels
end

T.test("css: the checker reads what base's parser reads, and catches a cut name", function()
	T.eq(leftover("R::GameBarEarningsPlugin"), "")
	T.eq(leftover("ToggleButton!aom-button:hover"), "")
	T.eq(leftover("Window::Content"), "")
	T.eq(leftover("#hummer.x"), "")
	T.eq(leftover("R::AoM_Button"), "_Button")
	T.eq(leftover("!aom_x"), "_x")
	T.eq(leftover("#hummer_age_of_mobility.aom_window"), "_age_of_mobility.aom_window")
end)

T.test("css: every selector of every stylesheet is read whole by base's parser", function()
	local files = stylesheets()
	T.truthy(#files >= 5, "the stylesheets found: " .. #files)
	local n = 0
	for _, file in ipairs(files) do
		for _, sel in ipairs(read(file)) do
			for _, one in ipairs(selectors(sel)) do
				for level in one:gmatch("%S+") do
					n = n + 1
					T.eq(leftover(level), "", file:match("[^/]+$") .. ": " .. one)
				end
			end
		end
	end
	T.truthy(n > 100, "levels checked: " .. n)
end)
