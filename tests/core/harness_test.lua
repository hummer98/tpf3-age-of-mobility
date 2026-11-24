-- the harness's own helpers (tests/run.lua) that the other tests lean on
local T = ...

local function shell(cmd)
	local p = io.popen(cmd)
	local out = p:read("*l")
	p:close()
	return out
end

local function isDir(path)
	local ok = os.execute('test -d "' .. path .. '"')
	return ok == 0 or ok == true
end

-- the absolute form of a folder, as the shell sees it from the current cwd
local function abs(path)
	return shell('cd "' .. path .. '" && pwd')
end

T.test("tempDir: a fresh absolute folder named after the prefix, under TMPDIR or tests/tmp", function()
	local a, b = T.tempDir("aom_harness_test")
	-- b inside the pcall: a goes even when the second mktemp fails
	local ok, err = pcall(function()
		b = T.tempDir("aom_harness_test")
		T.truthy(a ~= b, "a new folder each call")
		for _, dir in ipairs({ a, b }) do
			T.truthy(dir:sub(1, 1) == "/", "absolute: " .. dir)
			T.truthy(isDir(dir), "made: " .. dir)
			T.truthy(dir:match("/aom_harness_test%.[%w]+$"), "named after the prefix: " .. dir)
		end
		local base = os.getenv("TMPDIR")
		if not base or base == "" then base = T.root .. "/tests/tmp" end
		T.eq(a:match("^(.*)/[^/]*$"), abs(base), "parent")
	end)
	os.execute('rm -rf "' .. a .. '"')
	if b then os.execute('rm -rf "' .. b .. '"') end
	if not ok then error(err, 0) end
end)

T.test("tempDir: a relative TMPDIR is made absolute; no TMPDIR means tests/tmp in the checkout", function()
	local outer = T.tempDir("aom_harness_test")
	local made
	local ok, err = pcall(function()
		-- run from another folder, as a tool started elsewhere would
		local rel = shell('(cd "' .. outer .. '" && export TMPDIR=rel/x && ' .. T.tempDirShell("aom_harness_rel") .. ')')
		T.truthy(rel and rel:find(outer .. "/rel/x/aom_harness_rel.", 1, true) == 1, "under cwd/rel/x: " .. tostring(rel))
		T.truthy(isDir(rel), "made")
		-- (no cd here: T.root may itself be relative to the cwd)
		made = shell('(unset TMPDIR && ' .. T.tempDirShell("aom_harness_unset") .. ')')
		T.truthy(made and made:find(abs(T.root) .. "/tests/tmp/aom_harness_unset.", 1, true) == 1, "under tests/tmp: " .. tostring(made))
	end)
	os.execute('rm -rf "' .. outer .. '"')
	if made and made ~= "" then os.execute('rm -rf "' .. made .. '"') end
	if not ok then error(err, 0) end
end)

T.test("tempDir: a prefix that is not a plain name is refused (it goes into a shell line)", function()
	for _, bad in ipairs({ "", "a b", "a/b", 'x"; rm -rf "', "a.b" }) do
		T.raises(function() T.tempDir(bad) end, bad)
	end
	T.raises(function() T.tempDir(nil) end, "nil")
	T.raises(function() T.tempDir({}) end, "table")
end)
