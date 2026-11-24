-- era_bgm: the decade's playlist on the first look, at a new decade and
-- after a load; a hand-picked playlist kept; a music player that fails or
-- is missing; the playlist files and their names.
local T = ...

local f = T.feature("era_bgm")
local logic = require "hummer_age_of_mobility::/features/era_bgm/logic.lua"
local registry = T.registry

-- a callable table, as the engine's musicPlayer functions are (their type()
-- is "userdata"/"table", not "function": 2026-11-16)
local function callable(fn) return setmetatable({}, { __call = function(_, ...) return fn(...) end }) end

-- a world with a music player. mp.current: the playlist playing; mp.set:
-- the names setPlaylist was called with; mp.getFails / mp.setFails raise.
local function world(year, current)
	local w = T.mock.world()
	w.year = year
	local mp = { current = current or logic.DEFAULT_PLAYLIST, set = {}, getFails = false, setFails = false, forwardFails = false, forwards = 0, index = 1 }
	_G.api.gui = { musicPlayer = {
		getPlaylist = callable(function()
			if mp.getFails then error("not ready") end
			return mp.current
		end),
		setPlaylist = callable(function(name)
			if mp.setFails then error("bad name") end
			mp.set[#mp.set + 1] = name
			mp.current = name
		end),
		getPlaylistIndex = callable(function() return mp.index end),
		goForward = callable(function()
			if mp.forwardFails then error("no track") end
			mp.forwards = mp.forwards + 1
		end),
	} }
	w.mp = mp
	logic.resetCache()
	return w
end

-- n frames of the GUI, the game time moving dtMs per frame
local function frames(w, n, dtMs)
	local s = T.gameScript({ f }, w)
	for _ = 1, n or 1 do
		w.gameTime = w.gameTime + (dtMs or 100)
		s.guiUpdate(nil, w.state, w.guiState)
	end
end

T.test("options: default keeps a hand-picked playlist", function()
	local o = T.options({ f }, {})
	T.eq(o.era_bgm.enabled, true)
	T.eq(o.era_bgm.follow, "aom_or_default")
	T.eq(T.options({ f }, { era_bgm__follow = 2 }).era_bgm.follow, "always")
end)

T.test("decade: clamped to the 1900s-2020s, nil / NaN / inf give nil", function()
	T.eq(logic.decade(1905), 1900)
	T.eq(logic.decade(1899), 1900)
	T.eq(logic.decade(1850), 1900)
	T.eq(logic.decade(1960), 1960)
	T.eq(logic.decade(2029), 2020)
	T.eq(logic.decade(2046), 2020)
	T.eq(logic.decade("1975"), 1970)
	T.eq(logic.decade(nil), nil)
	T.eq(logic.decade(0 / 0), nil)
	T.eq(logic.decade(math.huge), nil)
	T.eq(logic.decade({}), nil)
end)

T.test("playlist names: the music player's form, ours told from others", function()
	T.eq(logic.playlist(1930), "hummer_age_of_mobility::/music/aom_era_1930/aom_era_1930.plist")
	T.truthy(logic.isOurs(logic.playlist(2020)))
	T.truthy(not logic.isOurs(logic.DEFAULT_PLAYLIST))
	T.truthy(not logic.isOurs("::/all.plist"))
	T.truthy(not logic.isOurs(nil))
	T.truthy(not logic.isOurs(5))
	T.truthy(logic.mayReplace(logic.DEFAULT_PLAYLIST, "aom_or_default"))
	T.truthy(logic.mayReplace("", "aom_or_default"))
	T.truthy(logic.mayReplace(nil, "aom_or_default"))
	T.truthy(not logic.mayReplace("::/all.plist", "aom_or_default"))
	T.truthy(not logic.mayReplace("other_mod::/music/x/x.plist", nil))
	T.truthy(logic.mayReplace("other_mod::/music/x/x.plist", "always"))
end)

T.test("first look: vanilla's default playlist becomes the decade's", function()
	local w = world(1905)
	frames(w, 1)
	T.eq(#w.mp.set, 1)
	T.eq(w.mp.set[1], logic.playlist(1900))
	T.eq(w.logsWith("1900s: playlist ::/music/default/default.plist -> hummer_age_of_mobility::/music/aom_era_1900/aom_era_1900.plist"), 1)
end)

T.test("a switch starts the new playlist at once (goForward, as the base jukebox does)", function()
	local w = world(2046)
	frames(w, 1)
	T.eq(w.mp.set[1], logic.playlist(2020))
	T.eq(w.mp.forwards, 1)
	-- settled: later looks skip no track
	frames(w, 300)
	T.eq(w.mp.forwards, 1)
	-- a load finding the decade's playlist already on: no skip either
	w.gameTime = 0
	frames(w, logic.FRAMES_PER_LOOK * 3)
	T.eq(w.mp.forwards, 1)
	-- no goForward after a failed setPlaylist
	local s = world(1930)
	s.mp.setFails = true
	frames(s, 1)
	T.eq(s.mp.forwards, 0)
	-- a failing goForward is logged, the switch stands
	local g = world(1930)
	g.mp.forwardFails = true
	frames(g, 1)
	T.eq(g.mp.set[1], logic.playlist(1930))
	T.eq(g.logsWith(", goForward failed: "), 1)
	frames(g, 300)
	T.eq(#g.mp.set, 1)
end)

T.test("a load that finds the decade's playlist on: one line, the track list reloaded, no skip", function()
	local w = world(1909, logic.playlist(1900))
	frames(w, 300)
	-- away and back: the saved track list (a save keeps it, tracks added
	-- since are missing from it) is built again from the playlist file
	T.eq(#w.mp.set, 2)
	T.eq(w.mp.set[1], logic.DEFAULT_PLAYLIST)
	T.eq(w.mp.set[2], logic.playlist(1900))
	T.eq(w.mp.current, logic.playlist(1900))
	-- the track playing runs to its end
	T.eq(w.mp.forwards, 0)
	T.eq(w.logsWith("1900s: playlist already hummer_age_of_mobility::/music/aom_era_1900/aom_era_1900.plist, track list reloaded (track index 1 -> 1)"), 1)
	-- the next looks read the playlist again and settle: one line only
	T.eq(w.logsWith("playlist already"), 1)
	-- one more line and reload after a load (the game time going back) ...
	w.gameTime = 0
	frames(w, logic.FRAMES_PER_LOOK * 3)
	T.eq(w.logsWith("playlist already"), 2)
	T.eq(#w.mp.set, 4)
	-- ... and at a new decade the player had already picked by hand: the
	-- line, but no reload (a list made in this session is the file's)
	w.mp.current = logic.playlist(1910)
	w.year = 1910
	frames(w, 300)
	T.eq(w.logsWith("1910s: playlist already"), 1)
	T.eq(w.logsWith("1910s: playlist already hummer_age_of_mobility::/music/aom_era_1910/aom_era_1910.plist, track list"), 0)
	T.eq(#w.mp.set, 4)
	T.eq(w.mp.current, logic.playlist(1910))
	T.eq(w.mp.forwards, 0)
	-- after our own switch took: no "already" line, no reload
	local s = world(1950)
	frames(s, 300)
	T.eq(s.logsWith("already"), 0)
	T.eq(#s.mp.set, 1)
end)

T.test("track list reload: a failing call is logged, a failed way back is put right", function()
	-- the first call fails: the saved list stays, nothing else is tried
	local w = world(1909, logic.playlist(1900))
	w.mp.setFails = true
	frames(w, 300)
	T.eq(w.logsWith("already hummer_age_of_mobility::/music/aom_era_1900/aom_era_1900.plist, track list not reloaded: "), 1)
	T.eq(w.mp.current, logic.playlist(1900))
	T.eq(#w.mp.set, 0)
	-- the way back fails: vanilla's default is left on, and the next look
	-- switches to the decade's playlist (with goForward, as after a load)
	local b = world(1909, logic.playlist(1900))
	local mp = _G.api.gui.musicPlayer
	local calls = 0
	local realSet = mp.setPlaylist
	mp.setPlaylist = callable(function(name)
		calls = calls + 1
		if calls == 2 then error("busy") end
		return realSet(name)
	end)
	frames(b, 1)
	T.eq(b.logsWith(", track list reload failed: "), 1)
	T.eq(b.mp.current, logic.DEFAULT_PLAYLIST)
	frames(b, 300)
	T.eq(b.mp.current, logic.playlist(1900))
	T.eq(b.mp.forwards, 1)
	T.eq(b.logsWith("1900s: playlist ::/music/default/default.plist -> hummer_age_of_mobility::/music/aom_era_1900/aom_era_1900.plist"), 1)
	-- settled after that: no more calls
	local n = calls
	frames(b, 300)
	T.eq(calls, n)
end)

T.test("track list reload: once a load whatever the calls do, no endless calls", function()
	-- the way away does nothing and the way back raises: the playlist is
	-- still the decade's, the next look settles without calling again
	local w = world(1909, logic.playlist(1900))
	local mp = _G.api.gui.musicPlayer
	local calls = 0
	mp.setPlaylist = callable(function(name)
		calls = calls + 1
		if name ~= logic.DEFAULT_PLAYLIST then error("busy") end
	end)
	frames(w, 600)
	T.eq(calls, 2)
	T.eq(w.logsWith("track list reload failed: "), 1)
	T.eq(w.logsWith("playlist already"), 1)
	-- the way back does nothing without an error: vanilla's default is
	-- left on, read at the next look and switched as after a load
	local b = world(1909, logic.playlist(1900))
	local bmp = _G.api.gui.musicPlayer
	local realSet = bmp.setPlaylist
	local n = 0
	bmp.setPlaylist = callable(function(name)
		n = n + 1
		if n == 2 then return end
		return realSet(name)
	end)
	frames(b, 300)
	T.eq(b.mp.current, logic.playlist(1900))
	T.eq(b.mp.forwards, 1)
	T.eq(b.logsWith("1900s: playlist ::/music/default/default.plist -> hummer_age_of_mobility::/music/aom_era_1900/aom_era_1900.plist"), 1)
	-- no index to read: logged as "?", the reload stands
	local x = world(1955, logic.playlist(1950))
	_G.api.gui.musicPlayer.getPlaylistIndex = nil
	frames(x, 300)
	T.eq(x.logsWith("1950s: playlist already hummer_age_of_mobility::/music/aom_era_1950/aom_era_1950.plist, track list reloaded (track index ? -> ?)"), 1)
	T.eq(x.mp.current, logic.playlist(1950))
end)

T.test("track list reload: none after our own switch from the menu's playlist; the same under always", function()
	-- the menu first: our switch builds the list from the file, so the
	-- look that then finds the decade's playlist does not reload it
	local w = world(1909, logic.MENU_PLAYLIST)
	frames(w, 300)
	T.eq(#w.mp.set, 1)
	T.eq(w.mp.set[1], logic.playlist(1900))
	T.eq(w.mp.forwards, 1)
	T.eq(w.logsWith("track list"), 0)
	-- "always": the same reload on a load
	local a = world(1909, logic.playlist(1900))
	a.modParams = { era_bgm__follow = 2 }
	frames(a, 300)
	T.eq(#a.mp.set, 2)
	T.eq(a.mp.forwards, 0)
end)

T.test("same decade: no second switch, and frames in between read nothing", function()
	local w = world(1905)
	local reads = 0
	local gt = w.components[0].GAME_TIME
	w.components[0].GAME_TIME = setmetatable({}, { __index = function(_, k) reads = reads + 1; return gt[k] end })
	frames(w, 1)
	reads = 0
	-- 29 frames: no read of the game time at all
	frames(w, logic.FRAMES_PER_LOOK - 1)
	T.eq(reads, 0)
	frames(w, 300)
	T.eq(#w.mp.set, 1)
	T.eq(w.logsWith("playlist"), 1)
end)

T.test("new decade: switches once to the next decade's playlist", function()
	local w = world(1909)
	frames(w, 1)
	w.year = 1910
	frames(w, 100)
	T.eq(#w.mp.set, 2)
	T.eq(w.mp.set[2], logic.playlist(1910))
	-- the 2030s and later keep the 2020s
	w.year = 2020
	frames(w, 100)
	w.year = 2031
	frames(w, 100)
	T.eq(#w.mp.set, 3)
	T.eq(w.mp.set[3], logic.playlist(2020))
end)

T.test("hand-picked playlist: kept by default, taken over with always", function()
	local w = world(1950, "::/all.plist")
	frames(w, 1)
	T.eq(#w.mp.set, 0)
	T.eq(w.logsWith("1950s: keeping the playlist the player picked (::/all.plist)"), 1)
	-- kept at the next decade too, with one line per decade only
	frames(w, 100)
	w.year = 1960
	frames(w, 100)
	T.eq(#w.mp.set, 0)
	T.eq(w.logsWith("keeping"), 2)

	local a = world(1950, "::/all.plist")
	a.modParams = { era_bgm__follow = 2 }
	frames(a, 1)
	T.eq(a.mp.set[1], logic.playlist(1950))
end)

T.test("an earlier era playlist picked by hand stays until the decade changes", function()
	local w = world(1950, logic.playlist(1920))
	-- first look: ours, so it becomes the decade's
	frames(w, 1)
	T.eq(w.mp.set[1], logic.playlist(1950))
	-- the player picks the 1920s by hand: left alone within the decade
	w.mp.current = logic.playlist(1920)
	frames(w, 300)
	T.eq(#w.mp.set, 1)
	w.year = 1960
	frames(w, 100)
	T.eq(w.mp.set[2], logic.playlist(1960))
end)

T.test("load: the game time going back looks again in the same decade", function()
	local w = world(1955)
	w.gameTime = 500000
	frames(w, 1)
	T.eq(#w.mp.set, 1)
	-- another save of the same decade, vanilla's default restored
	w.mp.current = logic.DEFAULT_PLAYLIST
	w.gameTime = 1000
	frames(w, logic.FRAMES_PER_LOOK)
	T.eq(#w.mp.set, 2)
	T.eq(w.mp.set[2], logic.playlist(1950))
	-- a jump far ahead (a long frame) is not a load: the player's pick of
	-- "all" stays, also under "always"
	w.modParams = { era_bgm__follow = 2 }
	w.mp.current = "::/all.plist"
	w.gameTime = w.gameTime + 600000
	frames(w, logic.FRAMES_PER_LOOK * 3)
	T.eq(#w.mp.set, 2)
end)

T.test("music player unreadable: retried, warned once per failing spell, no crash", function()
	local w = world(1930)
	w.mp.getFails = true
	frames(w, 200)
	T.eq(#w.mp.set, 0)
	T.eq(w.logsWith("music player unreadable"), 1)
	w.mp.getFails = false
	frames(w, 100)
	T.eq(w.mp.set[1], logic.playlist(1930))
	-- a new failing spell after a good read is warned again
	w.mp.getFails = true
	w.year = 1940
	frames(w, 100)
	T.eq(w.logsWith("music player unreadable"), 2)
end)

T.test("setPlaylist failing: called again at the next looks, then given up for the decade", function()
	local w = world(1930)
	w.mp.setFails = true
	frames(w, 1)
	T.eq(w.logsWith("-> hummer_age_of_mobility::/music/aom_era_1930/aom_era_1930.plist failed: "), 1)
	frames(w, 300)
	T.eq(w.logsWith("failed: "), logic.MAX_TRIES)
	T.eq(w.logsWith("(call 3)"), 1)
	T.eq(w.logsWith("giving up for this decade"), 1)
	-- nothing more in the decade; the next decade tries again and works
	frames(w, 300)
	T.eq(w.logsWith("failed: "), logic.MAX_TRIES)
	w.mp.setFails = false
	w.year = 1940
	frames(w, 100)
	T.eq(w.mp.set[1], logic.playlist(1940))
end)

T.test("a switch the game undoes (or that does nothing) is made again at the next look", function()
	local w = world(1960)
	frames(w, 1)
	T.eq(#w.mp.set, 1)
	-- the game puts its default back while starting up
	w.mp.current = logic.DEFAULT_PLAYLIST
	frames(w, logic.FRAMES_PER_LOOK)
	T.eq(#w.mp.set, 2)
	T.eq(w.logsWith("(call 2)"), 1)
	T.eq(w.mp.forwards, 2)
	-- now it stays: settled, no more calls
	frames(w, 300)
	T.eq(#w.mp.set, 2)
	-- a setPlaylist that does nothing at all ends after MAX_TRIES calls
	local n = world(1960)
	_G.api.gui.musicPlayer.setPlaylist = callable(function(name) n.mp.set[#n.mp.set + 1] = name end)
	frames(n, 300)
	T.eq(#n.mp.set, logic.MAX_TRIES)
	T.eq(n.logsWith("playlist still ::/music/default/default.plist after 3 calls"), 1)
	-- the player picks a playlist right after our call: kept, no fight
	local p = world(1960)
	frames(p, 1)
	p.mp.current = "::/all.plist"
	frames(p, 300)
	T.eq(#p.mp.set, 1)
	T.eq(p.logsWith("keeping the playlist the player picked"), 1)
end)

T.test("pace: no look before CHECK_EVERY_MS of game time, paused looks at the frame pace", function()
	local w = world(1960)
	local years = 0
	_G.api.engine.util.getYear = function() years = years + 1; return w.year end
	frames(w, 1, 10)
	T.eq(years, 1)
	-- 10 game ms per frame: 30 frames are 300 ms, under the 3000 ms
	frames(w, logic.FRAMES_PER_LOOK * 9, 10)
	T.eq(years, 1)
	frames(w, logic.FRAMES_PER_LOOK, 10)
	T.eq(years, 2)
	-- paused (a load starts paused): the time stands still, a look every
	-- FRAMES_PER_LOOK frames; the game undoing the first switch is put
	-- right before the player unpauses
	local p = world(1960)
	frames(p, 1, 0)
	T.eq(#p.mp.set, 1)
	p.mp.current = logic.DEFAULT_PLAYLIST
	frames(p, logic.FRAMES_PER_LOOK, 0)
	T.eq(#p.mp.set, 2)
end)

T.test("after our call the player picks another decade's AoM playlist: kept in this decade", function()
	local w = world(1960)
	frames(w, 1)
	w.mp.current = logic.playlist(1920)
	frames(w, 300)
	T.eq(#w.mp.set, 1)
	-- by design an AoM era playlist follows at the next decade
	w.year = 1970
	frames(w, 100)
	T.eq(w.mp.set[2], logic.playlist(1970))
end)

T.test("menu playlist still reported after the main menu: replaced", function()
	local w = world(1920, logic.MENU_PLAYLIST)
	frames(w, 1)
	T.eq(w.mp.set[1], logic.playlist(1920))
end)

T.test("always: takes a hand-picked playlist over at the next decade", function()
	local w = world(1950)
	w.modParams = { era_bgm__follow = 2 }
	frames(w, 1)
	w.mp.current = "other_mod::/music/x/x.plist"
	frames(w, 300)
	T.eq(#w.mp.set, 1)
	w.year = 1960
	frames(w, 100)
	T.eq(w.mp.set[2], logic.playlist(1960))
end)

T.test("edge cases: no api.gui, no year, no game time, switched off", function()
	local w = world(1930)
	_G.api.gui = nil
	frames(w, 100)
	T.eq(w.logsWith("music player unreadable"), 1)

	local n = world(nil)
	frames(n, 100)
	T.eq(#n.mp.set, 0)
	n.year = 1980
	frames(n, 100)
	T.eq(n.mp.set[1], logic.playlist(1980))

	-- no game time (getWorld raises): looks at the frame pace alone, one
	-- look per FRAMES_PER_LOOK frames
	local g = world(1990)
	_G.api.engine.util.getWorld = function() error("no world") end
	local years = 0
	_G.api.engine.util.getYear = function() years = years + 1; return g.year end
	frames(g, 1)
	T.eq(g.mp.set[1], logic.playlist(1990))
	years = 0
	frames(g, logic.FRAMES_PER_LOOK * 4)
	T.eq(years, 4)

	local o = world(1930)
	o.modParams = { era_bgm = 1 }
	frames(o, 100)
	T.eq(#o.mp.set, 0)
end)

-- the playlist files: one per decade, three existing tracks each, the name a
-- key this feature writes to strings.json
local function readPlist(d)
	local path = T.root .. "/content/music/aom_era_" .. d .. "/aom_era_" .. d .. ".plist.lua"
	local env = setmetatable({ _ = function(s) return s end }, { __index = _G })
	local chunk = assert(loadfile(path, "t", env))
	chunk()
	return env.data(), path:match("^(.*)/[^/]*$")
end

T.test("playlist files: 13 decades, three tagged-name tracks each, names in strings", function()
	local n = 0
	for d = logic.FIRST, logic.LAST, 10 do
		n = n + 1
		local p, dir = readPlist(d)
		T.eq(p.name, registry.stringKey("era_bgm", "playlist_" .. d), d .. " name key")
		T.truthy(f.strings["playlist_" .. d], d .. " string")
		T.eq(#p.tracks, 3, d .. " tracks")
		T.eq(p.hidden, nil, d .. " shown in the jukebox")
		for _, t in ipairs(p.tracks) do
			local fh = io.open(dir .. "/" .. t.fileName, "rb")
			T.truthy(fh, d .. " " .. t.fileName)
			if fh then
				T.eq(fh:read(4), "OggS", t.fileName)
				fh:close()
			end
		end
	end
	T.eq(n, 13)
	-- one string per playlist, nothing else
	local keys = 0
	for _ in pairs(f.strings) do keys = keys + 1 end
	T.eq(keys, 13)
end)
