-- The GUI work of era_bgm, apart from the feature file so the tests can
-- reach it. The GUI has one Lua state per load (CONTRIBUTING.md), so the
-- module locals below are this load's memory of the decade handled; the
-- game time going back (a load in the same state) starts them over too.
local eraLogic = require "hummer_age_of_mobility::/features/era_and_region/logic.lua"

local M = {}

M.MOD_ID = "hummer_age_of_mobility"
M.FIRST, M.LAST = 1900, 2020
-- vanilla's playlist on a new game (api.gui.musicPlayer.getPlaylist())
M.DEFAULT_PLAYLIST = "::/music/default/default.plist"
-- vanilla's main menu playlist (hidden, so never picked by hand): may still
-- be reported on the first frames after the menu
M.MENU_PLAYLIST = "::/music/menu.plist"
-- frames between two reads of the game time: the update runs every frame
-- and the year changes once a game year, so most frames do nothing at all
M.FRAMES_PER_LOOK = 30
-- game ms between two looks at the year and the playlist
M.CHECK_EVERY_MS = 3000
-- setPlaylist calls per decade: a look after each call reads the playlist
-- again, and calls again while it is not the decade's (a call that failed,
-- did nothing, or that the game undid while starting up)
M.MAX_TRIES = 3

local frames, looked, lastLook = 0, false, nil
-- the decade handled, the setPlaylist calls made for it, whether it is
-- settled (playing, kept for the player, or given up)
local decadeSeen, tries, settled = nil, 0, false
local readWarned = false
-- loadLook: no playlist read yet in this load; reloaded: the track list
-- reload of this load is done (tried once at most, see M.reload); told:
-- the "already" line of this decade is in the log
local loadLook, reloaded, told = true, false, false

function M.resetCache()
	frames, looked, lastLook = 0, false, nil
	decadeSeen, tries, settled = nil, 0, false
	readWarned = false
	loadLook, reloaded, told = true, false, false
end

-- the decade whose playlist plays in year y: before 1900 the 1900s, after
-- the 2020s the 2020s (there is no later music). nil for no year.
function M.decade(y)
	y = tonumber(y)
	if y == nil or y ~= y or y == math.huge or y == -math.huge then return nil end
	local d = math.floor(y / 10) * 10
	if d < M.FIRST then return M.FIRST end
	if d > M.LAST then return M.LAST end
	return d
end

-- the resource name the music player knows the decade's playlist by
-- (content/music/aom_era_<d>/aom_era_<d>.plist.lua)
function M.playlist(d)
	return M.MOD_ID .. "::/music/aom_era_" .. d .. "/aom_era_" .. d .. ".plist"
end

function M.isOurs(name)
	return type(name) == "string" and name:match("^hummer_age_of_mobility::/music/aom_era_%d%d%d%d/") ~= nil
end

-- whether the playlist playing may be swapped: "aom_or_default" keeps one
-- the player picked by hand (vanilla's others, another mod's); "always"
-- takes over at every new decade
function M.mayReplace(current, follow)
	if follow == "always" then return true end
	return M.isUnpicked(current) or M.isOurs(current)
end

-- nothing the player chose: no playlist, vanilla's default or the menu's
function M.isUnpicked(current)
	return current == nil or current == "" or current == M.DEFAULT_PLAYLIST or current == M.MENU_PLAYLIST
end

-- the music player's calls, under pcall: they are callable engine values
-- whose type() is not "function" (2026-11-16, hummer_era_bgm_test), so no
-- type check
local function player(fn, arg)
	return pcall(function()
		local mp = api.gui.musicPlayer
		if arg == nil then return mp[fn]() end
		return mp[fn](arg)
	end)
end

-- A save keeps the track list itself, not only the playlist's name: a save
-- made while the 1900s had two tracks played A, B, A again after a third
-- was added (aom-test-1909, 2026-11-18; its .sav names era_1900_a/b.ogg
-- only, the playlist resource has 3; the player steps (index + 1) % count).
-- setPlaylist builds the list anew from the playlist file; going through
-- vanilla's default first makes it a change of playlist whatever the game
-- does with a call naming the one already set. No goForward: the track
-- playing runs to its end. The caller reads the playlist again at the next
-- look. Returns the text for the log line, with the track index before and
-- after (whether the game keeps it is not known yet).
-- the player's track index, "?" when it cannot be read
function M.trackIndex()
	local ok, i = player("getPlaylistIndex")
	if not ok then return "?" end
	return i
end

function M.reload(target)
	local before = M.trackIndex()
	local away, aerr = player("setPlaylist", M.DEFAULT_PLAYLIST)
	if not away then return ", track list not reloaded: " .. tostring(aerr) end
	local back, berr = player("setPlaylist", target)
	-- a failed way back leaves vanilla's default on: the next look switches
	-- to the decade's playlist as after any load
	if not back then return ", track list reload failed: " .. tostring(berr) end
	local after = M.trackIndex()
	return ", track list reloaded (track index " .. tostring(before) .. " -> " .. tostring(after) .. ")"
end

-- true when this frame should look (and remembers it); a game time that
-- went back is a load: the decade is handled again
function M.due(gameTime)
	frames = frames + 1
	if looked and frames < M.FRAMES_PER_LOOK then return false end
	frames = 0
	local now = gameTime and gameTime()
	if now ~= nil then
		-- a paused game (the time standing still) looks at the frame pace,
		-- so a switch the game undid right after a load is put right before
		-- the player unpauses
		if lastLook ~= nil and now > lastLook and now - lastLook < M.CHECK_EVERY_MS then return false end
		if lastLook ~= nil and now < lastLook then
			decadeSeen, tries, settled, readWarned = nil, 0, false, false
			loadLook, reloaded, told = true, false, false
		end
		lastLook = now
	end
	-- without a game time the frame pace alone spaces the looks
	looked = true
	return true
end

-- One look: at the first look of a load and whenever the decade changes,
-- switch to that decade's playlist unless the player has picked another
-- one (see mayReplace), and check at the next looks that it took.
-- gameTime: a function returning the game ms or nil (engine.gameTime),
-- read only on a looking frame.
function M.step(ctx, gameTime, follow)
	if not M.due(gameTime) then return end
	local d = M.decade(eraLogic.year())
	if d == nil then return end
	if d ~= decadeSeen then decadeSeen, tries, settled, told = d, 0, false, false end
	if settled then return end
	local target = M.playlist(d)
	local ok, current = player("getPlaylist")
	if not ok then
		-- no player yet (or no api.gui): try again at the next look
		if not readWarned then
			readWarned = true
			ctx.log.warn("music player unreadable (" .. tostring(current) .. "), trying again")
		end
		return
	end
	readWarned = false
	-- the menu's playlist (or none) on the first frames is not the save's
	local first = loadLook
	if not (current == nil or current == "" or current == M.MENU_PLAYLIST) then loadLook = false end
	if current == target then
		-- the load's first read finds the decade's playlist: the save's
		-- track list may be older than the playlist file. Once a load, and
		-- not settled: the next look reads what the calls left
		if first and not reloaded then
			reloaded, told = true, true
			ctx.log.info(d .. "s: playlist already " .. target .. M.reload(target))
			return
		end
		settled = true
		-- one line per load and decade: a save kept the decade's playlist
		-- (saved with era_bgm on), so "no switch line" is not "not running"
		if tries == 0 and not told then
			told = true
			ctx.log.info(d .. "s: playlist already " .. target)
		end
		return
	end
	-- after a call of ours only the game's own playlists are put right: any
	-- other one there (another decade's included) is the player's pick made
	-- in between, under "always" too
	local free
	if tries > 0 then free = M.isUnpicked(current) else free = M.mayReplace(current, follow) end
	if not free then
		settled = true
		ctx.log.info(d .. "s: keeping the playlist the player picked (" .. tostring(current) .. ")")
		return
	end
	if tries >= M.MAX_TRIES then
		settled = true
		ctx.log.warn(d .. "s: playlist still " .. tostring(current) .. " after " .. tries .. " calls to switch to " .. target .. ", giving up for this decade")
		return
	end
	tries = tries + 1
	-- a list set by our own call is built from the file: no reload after it
	reloaded = true
	local set, err = player("setPlaylist", target)
	-- setPlaylist alone lets the track playing run to its end (a vanilla
	-- track of 4 minutes was still on after a load, 2026-11-17); the base
	-- game's jukebox (gui/music_player/music_player.tl) calls goForward
	-- right after it, so the new playlist starts at once
	local fwd, ferr = true, nil
	if set then fwd, ferr = player("goForward") end
	ctx.log.info(d .. "s: playlist " .. tostring(current) .. " -> " .. target ..
		(tries > 1 and (" (call " .. tries .. ")") or "") .. (set and "" or (" failed: " .. tostring(err))) ..
		(fwd and "" or (", goForward failed: " .. tostring(ferr))))
end

return M
