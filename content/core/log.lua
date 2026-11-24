-- Log helpers. Every line starts with [AgeOfMobility] so one grep finds all of
-- the mod's lines in stdout.txt; a feature's lines add its id, so a log
-- made with several features on still tells them apart.
local M = {}

M.PREFIX = "[AgeOfMobility] "

-- the game's log.message when there is one, print in the tests and tools;
-- looked up per call: tests swap the global between cases
local function out(line)
	local f = log and log.message or print
	f(line)
end

function M.say(msg)
	out(M.PREFIX .. tostring(msg))
end

-- Debug lines only when a measured value crosses its limit: a line per tick
-- or per event floods the log on big maps and hides what matters. Returns
-- true when it logged, so callers can count or cap.
local function over(prefix, label, value, limit, detail)
	local v, l = tonumber(value), tonumber(limit)
	if not v or not l or v <= l then return false end
	out(M.PREFIX .. prefix .. tostring(label) .. " " .. tostring(value) .. " > " .. tostring(limit) ..
		(detail ~= nil and (": " .. tostring(detail)) or ""))
	return true
end

function M.over(label, value, limit, detail)
	return over("", label, value, limit, detail)
end

-- logger for one feature: ctx.log in every hook
function M.named(id)
	local prefix = tostring(id) .. ": "
	return {
		info = function(msg) out(M.PREFIX .. prefix .. tostring(msg)) end,
		warn = function(msg) out(M.PREFIX .. prefix .. "WARNING " .. tostring(msg)) end,
		over = function(label, value, limit, detail) return over(prefix, label, value, limit, detail) end,
	}
end

return M
