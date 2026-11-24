-- The repository is public: no tracked file may point at the maintainer's
-- own machine, private notes, internal tools or branches, or name people.
-- Scans what git tracks (this file aside, it holds the patterns); outside
-- a git checkout (a mod.io download) there is nothing to scan.
--
-- This file is public too, so it holds no private value itself: the
-- maintainer's ID, paths and address are refused by their shape, and the
-- few private words with no shape of their own (names) are read from a
-- file outside the tree (PRIVATE_WORDS_FILE, one word per line), skipped
-- with a note where it is missing (a contributor's checkout).

local T = ...

-- plain internal words and names, case as written
local PATTERNS = {
	"tf3_research", "tf3_base_snapshot", "7f's", "aom%-master", "aom%-dev",
	"remote_probe", "tf3ctl", "BUG%.md", "wt/", "overhaul_design", "Claude's",
}
-- notes on who decided or approved what, read case-blind ("The user" at a
-- sentence start too; "the users" of a line or a town passes). Only the phrasings of a missing approval: a bare
-- "approved" or "approval" stays allowed, as the code calls the adopted
-- texts "the approved paragraphs" and the history texts use the word.
-- Frontiers keep "OK'd" and "OKed" from matching "invoked" or "smoked".
local PATTERNS_CI = {
	"the user%f[%W]", "not yet approved", "not approved", "approved yet",
	"unapproved", "explicit ok", "%f[%w]no ok%f[%W]", "%f[%w]ok'd%f[%W]",
	"%f[%w]oked%f[%W]", "pending approval", "awaiting approval",
	"approval pending", "未承認",
}
-- a home folder with a name after it (/home/<name>, also under /var), at
-- a path's start: not after a letter, digit, "." or "/" (a web page's
-- example.org/home/index.html passes), or in a file:// URL. A placeholder like /home/<you>
-- starts with "<" and passes.
local function home_path(line)
	if line:find("/var" .. "/home/[%w_]") or line:find("file:/*/home/[%w_]") then return true end
	for pre in ("\n" .. line):gmatch("(.)/home/[%w_]") do
		if not pre:match("[%w./]") then return true end
	end
	return false
end
-- a Steam account's number in a path: Steam/userdata/<8 or more digits>/
-- (a bare long number is no sign: hashes' moduli, random seeds, URLs and
-- the decision numbers' dates have them too; the account's own number as
-- a word comes from the private word list)
local function userdata_id(line)
	return line:lower():find("userdata[/\\]+%d%d%d%d%d%d%d%d") ~= nil
end
-- an e-mail address: a domain ending in a letters-only top level part.
-- Icon names (strawberries@2x.tga) end in a file's extension, and the
-- game's script@function references (modules.script@mediumPier.updateFn)
-- have a camelCase part or a one-letter end, so neither counts. The
-- reserved example domains (RFC 2606) the tool tests use are allowed.
local FILE_EXT = { tga = true, dds = true, png = true, jpg = true, lua = true,
	mdl = true, msh = true, mtl = true, ogg = true, wav = true, json = true }
local function email(line)
	for addr, tld in line:gmatch("([%w._%%+-]+@[%w-]+%.[%w.-]-(%a%a+))%f[^%w.-]") do
		local domain = addr:match("@(.*)")
		if not FILE_EXT[tld:lower()] and not domain:find("%l%u")
			and not domain:lower():find("^example%.") then return true end
	end
	return false
end

local SELF = "tests/core/publish_refs_test.lua"
local PRIVATE_WORDS_NAME = "$HOME/.config/aom/private_words.txt"
local PRIVATE_WORDS_FILE = os.getenv("AOM_PRIVATE_WORDS_FILE")
	or ((os.getenv("HOME") or "") .. "/.config/aom/private_words.txt")

local function tracked()
	local p = io.popen('cd "' .. T.root .. '" && git ls-files 2>/dev/null')
	if not p then return nil end
	local out = {}
	for line in p:lines() do out[#out + 1] = line end
	p:close()
	return out
end

-- the private words, lower-cased; nil when the file is not there
local function private_words(path)
	local f = io.open(path, "rb")
	if not f then return nil end
	local words = {}
	for line in f:lines() do
		local w = line:gsub("^%s+", ""):gsub("%s+$", "")
		if w ~= "" and w:sub(1, 1) ~= "#" then words[#words + 1] = w:lower() end
	end
	f:close()
	return words
end

-- what a line is refused for (the pattern's name, never the matched text,
-- so a failure does not print a private value either)
local function refusals(line, words)
	local out = {}
	for _, pat in ipairs(PATTERNS) do
		if line:find(pat) then out[#out + 1] = pat end
	end
	local low = line:lower()
	for _, pat in ipairs(PATTERNS_CI) do
		if low:find(pat) then out[#out + 1] = pat end
	end
	if home_path(line) then out[#out + 1] = "home path" end
	if userdata_id(line) then out[#out + 1] = "userdata id" end
	if email(line) then out[#out + 1] = "e-mail address" end
	for i, w in ipairs(words or {}) do
		if low:find(w, 1, true) then out[#out + 1] = "private word #" .. i end
	end
	return out
end

T.test("publish: the refusal patterns catch their shapes and pass ordinary text", function()
	local function refused(s) return #refusals(s, { "secretco" }) > 0 end
	-- caught (made-up values)
	T.truthy(refused("see /home/someone/x"), "home path")
	T.truthy(refused("see /var" .. "/home/someone/x"), "var home path")
	T.truthy(refused("userdata/12345678/local"), "8 digit id")
	T.truthy(refused("Steam\\userdata\\987654321\\x"), "9 digit id, backslashes")
	T.truthy(refused("mail me: a.b+c@mail-host.net"), "e-mail")
	T.truthy(refused("-- The user kept this"), "The user, capital")
	T.truthy(refused("a draft, not yet approved"), "not yet approved")
	T.truthy(refused("(2026-11-20, no explicit OK)"), "explicit OK")
	T.truthy(refused("the wording was OK'd"), "OK'd")
	T.truthy(refused("SecretCo's tool"), "private word, case-blind")
	T.truthy(refused("-- aom-dev 1234abc"), "private repository")
	T.truthy(refused("x@Mailhost.com"), "e-mail, capital domain")
	T.truthy(refused("A@HOST.COM"), "e-mail, capitals")
	T.truthy(refused("/home/someone/x"), "home path at the line start")
	T.truthy(refused("file:///home/someone/x"), "home path in a file URL")
	T.truthy(refused("awaiting approval"), "awaiting approval")
	-- passed
	T.truthy(not refused("icon = \"ui/aom_logo@2x.tga\""), "icon name")
	T.truthy(not refused("cargotype.script@incomeFactors.constantFn"), "script reference")
	T.truthy(not refused("x = 0.29999999999999999"), "float")
	T.truthy(not refused("(D-20261123-05; stdout-20261121T101010Z.txt)"), "dates")
	T.truthy(not refused("math.random(1, 1000000000)"), "long number in code")
	T.truthy(not refused("userdata/<your Steam ID>/local"), "placeholder id")
	T.truthy(not refused("modules.script@mediumPier.updateFn"), "script reference, camelCase")
	T.truthy(not refused("see https://www.example.org/home/index.html"), "home in a URL")
	T.truthy(not refused("国会承認を経て"), "approval in history")
	T.truthy(not refused("user = \"test@example.com\""), "example domain")
	T.truthy(not refused("the approved paragraphs of backgrounds.lua"), "approved, ordinary")
	T.truthy(not refused("the line was approved by the National Assembly"), "approved, history")
	T.truthy(not refused("invoked when the smoke stack is evoked"), "ok inside words")
	T.truthy(not refused("the users' trips, as a player sees them"), "player")
	T.truthy(not refused("the folder <your Steam ID> under /home/<you>"), "placeholders")
end)

T.test("publish: the private word list: comments, blank lines, spaces and case", function()
	local dir = T.tempDir("publish_words")
	local path = dir .. "/words.txt"
	local f = assert(io.open(path, "wb"))
	f:write("# a comment\n\n  Word\r\nOther\n")
	f:close()
	local words = private_words(path)
	os.remove(path)
	os.remove(dir)
	T.eq(#words, 2, "two words")
	T.eq(words[1], "word"); T.eq(words[2], "other")
	T.eq(private_words(dir .. "/none.txt"), nil, "no file: nil")
end)

T.test("publish: no tracked file holds an internal path, name or reference", function()
	local files = tracked()
	if not files or #files == 0 then
		print("SKIP publish reference scan: not a git checkout")
		return
	end
	local words = private_words(PRIVATE_WORDS_FILE)
	if not words then
		-- a release build may ask for the list (AOM_REQUIRE_PRIVATE_WORDS=1);
		-- a contributor's checkout has none and passes with the note
		T.truthy(os.getenv("AOM_REQUIRE_PRIVATE_WORDS") ~= "1",
			"private word list required but missing (" .. PRIVATE_WORDS_NAME .. ")")
		print("NOTE publish reference scan: no private word list (" .. PRIVATE_WORDS_NAME
			.. " or AOM_PRIVATE_WORDS_FILE), the names without a shape are not checked")
	end
	local bad = {}
	for _, rel in ipairs(files) do
		local f = rel ~= SELF and io.open(T.root .. "/" .. rel, "rb")
		if f then
			local text = f:read("*a")
			f:close()
			-- pictures and sounds: their bytes are no text to read
			if not text:find("\0", 1, true) then
				local n = 0
				for line in (text .. "\n"):gmatch("(.-)\n") do
					n = n + 1
					for _, why in ipairs(refusals(line, words)) do
						bad[#bad + 1] = rel .. ":" .. n .. " " .. why
					end
				end
			end
		end
	end
	T.eq(#bad, 0, table.concat(bad, "\n     "))
	T.truthy(#files > 50, "tracked files found")
end)
