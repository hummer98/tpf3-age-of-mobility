-- The version: content/core/version.lua, mod.json's revision derived from
-- it, CHANGELOG.md in step with it, the load log lines that carry it
local T = ...
local G = dofile(T.root .. "/tools/generate.lua")

T.test("version.lua holds MAJOR.MINOR.PATCH and the core hands it out", function()
	local v = assert(G.readVersion(T.root))
	T.truthy(v:match("^%d+%.%d+%.%d+$"), v)
	T.fresh()
	T.eq(T.core.VERSION, v, "core.VERSION (what a GUI page reads)")
	T.eq(type(T.core.BUILD), "string")
end)

T.test("version: format rules", function()
	local a, b, c = G.parseVersion("0.9.0")
	T.eq(a, 0); T.eq(b, 9); T.eq(c, 0)
	a, b, c = G.parseVersion("10.99.99")
	T.eq(a, 10); T.eq(b, 99); T.eq(c, 99)
	for _, bad in ipairs({ "1", "1.2", "1.2.3.4", "v1.2.3", "1.2.3-rc.1", "1.2.3+x", "01.2.3", "1.02.3", "1.2.03",
		"1.100.0", "1.2.100", "1000.0.0", " 1.2.3", "1.2.3\n", "", "a.b.c" }) do
		T.eq(G.parseVersion(bad), nil, bad)
	end
	T.eq(G.parseVersion(nil), nil)
	T.eq(G.parseVersion(1), nil, "a number is not a version")
end)

T.test("version: revision follows the version's order", function()
	T.eq(G.revisionOf("0.9.0"), 900)
	T.eq(G.revisionOf("1.2.3"), 10203)
	T.eq(G.revisionOf("0.0.1"), 1)
	local ordered = { "0.0.1", "0.1.0", "0.1.99", "0.9.0", "0.10.0", "0.99.99", "1.0.0", "1.0.1", "1.1.0", "2.0.0" }
	for i = 2, #ordered do
		T.truthy(G.revisionOf(ordered[i]) > G.revisionOf(ordered[i - 1]), ordered[i - 1] .. " < " .. ordered[i])
	end
	T.raises(function() G.revisionOf("1.2") end)
end)

T.test("version: CHANGELOG.md's newest release must be the version", function()
	local head = "# Changelog\n\n## [Unreleased]\n\n- x\n\n"
	T.eq(G.changelogMismatch(nil, "0.9.0"), nil, "no changelog")
	T.eq(G.changelogMismatch(head, "0.9.0"), nil, "nothing released yet")
	T.eq(G.changelogMismatch(head .. "## [0.9.0] - 2026-11-18\n\n- a\n", "0.9.0"), nil)
	T.eq(G.changelogMismatch(head .. "## [0.9.1] - 2026-11-19\n\n- b\n\n## [0.9.0] - 2026-11-18\n", "0.9.1"), nil,
		"only the newest counts")
	T.truthy(G.changelogMismatch(head .. "## [0.9.0] - 2026-11-18\n", "0.9.1"), "version raised by hand")
	T.truthy(G.changelogMismatch(head .. "## [1.0.0] - 2026-11-18\n", "0.9.0"), "changelog ahead")
end)

T.test("version: the repository's CHANGELOG.md agrees with version.lua", function()
	local text = G.readFile(T.root .. "/CHANGELOG.md")
	T.truthy(text, "CHANGELOG.md")
	T.truthy(text:find("\n## %[Unreleased%]"), "an Unreleased section")
	T.eq(G.changelogMismatch(text, assert(G.readVersion(T.root))), nil)
end)

T.test("version: the load lines say running vX.Y.Z (build <hash>)", function()
	T.fresh()
	local w = T.mock.world()
	T.modScript().runFn({}, nil, nil)
	T.eq(w.logsWith("[AgeOfMobility] running v" .. T.core.VERSION .. " (build " .. T.core.BUILD .. "): "), 1)
	local n = 0
	for _, line in ipairs(w.logs) do
		if line:match("^%[AgeOfMobility%] running v%d+%.%d+%.%d+ %(build %x%x%x%x%x%x%x%x%): ") then n = n + 1 end
	end
	T.eq(n, 1, "the line's form")
end)

-- generate.lua run on a copy of the repository's Lua and generated files:
-- returns its exit code and output
local function copyTree()
	local dir = T.tempDir("aom_version_test")
	local ok = os.execute('cd "' .. T.root .. '" && find content tools -name "*.lua" -type f -print0 | xargs -0 cp --parents -t "' .. dir .. '"'
		.. ' && cp --parents mod.json strings.json _metadata/modinfo.json CHANGELOG.md "' .. dir .. '"')
	-- the caller's pcall is not yet around the folder: removed here
	if not (ok == 0 or ok == true) then os.execute('rm -rf "' .. dir .. '"') end
	T.truthy(ok == 0 or ok == true, "copy")
	return dir
end

local function generate(dir, flag)
	local p = io.popen('luajit "' .. dir .. '/tools/generate.lua" ' .. (flag or "") .. ' 2>&1; echo "rc=$?"')
	local out = p:read("*a")
	p:close()
	local body, rc = out:match("^(.*)rc=(%d+)\n$")
	return tonumber(rc), body
end

local function put(path, text)
	local f = assert(io.open(path, "wb")); f:write(text); f:close()
end

T.test("generate --check: catches a revision, version or changelog out of step", function()
	local dir = copyTree()
	local ok, err = pcall(function()
		local rc, out = generate(dir, "--check")
		T.eq(rc, 0, "a faithful copy is up to date: " .. tostring(out))
		-- mod.json edited by hand
		local mj = G.readFile(dir .. "/mod.json")
		put(dir .. "/mod.json", (mj:gsub('"revision": %d+', '"revision": 1')))
		rc, out = generate(dir, "--check")
		T.eq(rc, 1); T.truthy(out:find("mod.json is out of date", 1, true), out)
		put(dir .. "/mod.json", mj)
		-- version raised without a release: the changelog's newest no longer matches
		local cl = G.readFile(dir .. "/CHANGELOG.md")
		-- (put as the newest, right below Unreleased: the copy may already
		-- hold released sections)
		local v0 = assert(G.readVersion(dir))
		local function withRelease(v)
			local s, n = cl:gsub("\n## %[Unreleased%][^\n]*\n", "%0\n## [" .. v .. "] - 2000-01-01\n\n- x\n", 1)
			T.eq(n, 1, "Unreleased heading")
			return s
		end
		put(dir .. "/CHANGELOG.md", withRelease("0.0.1"))
		rc, out = generate(dir, "--check")
		T.eq(rc, 1); T.truthy(out:find("CHANGELOG.md's newest release is 0.0.1", 1, true), out)
		-- a release of the version as release.py cuts it is in step
		put(dir .. "/CHANGELOG.md", withRelease(v0))
		rc, out = generate(dir, "--check")
		T.eq(rc, 0, out)
		put(dir .. "/CHANGELOG.md", cl)
		-- a malformed version stops generate before it writes anything
		local vl = G.readFile(dir .. "/" .. G.VERSION_FILE)
		put(dir .. "/" .. G.VERSION_FILE, 'return "1.2"\n')
		rc, out = generate(dir, "")
		T.eq(rc, 2); T.truthy(out:find("not MAJOR.MINOR.PATCH", 1, true), out)
		T.eq(G.readFile(dir .. "/mod.json"), mj, "nothing written")
		-- a new version: mod.json and the build id follow
		put(dir .. "/" .. G.VERSION_FILE, (vl:gsub('return "[^"]*"', 'return "3.4.5"')))
		put(dir .. "/CHANGELOG.md", withRelease("3.4.5"))
		rc, out = generate(dir, "--check")
		T.eq(rc, 1)
		T.truthy(out:find("mod.json is out of date", 1, true) and out:find("build.lua is out of date", 1, true), out)
		rc = generate(dir, "")
		T.eq(rc, 0)
		T.truthy(G.readFile(dir .. "/mod.json"):find('"revision": 30405,', 1, true))
		T.eq(generate(dir, "--check"), 0)
	end)
	os.execute('rm -rf "' .. dir .. '"')
	if not ok then error(err, 0) end
end)
