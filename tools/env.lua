-- Makes require "hummer_age_of_mobility::/x.lua" read content/x.lua, as the game
-- does, for the tests and the tools. Returns the mod's root directory.
--   local root = dofile(<root>/tools/env.lua)(<root>)
return function(root)
	local loaders = package.loaders or package.searchers
	if not package.loaded["__age_of_mobility_loader"] then
		package.loaded["__age_of_mobility_loader"] = true
		table.insert(loaders, 2, function(name)
			local rel = name:match("^hummer_age_of_mobility::/(.*)$")
			if rel then
				local chunk, err = loadfile(root .. "/content/" .. rel)
				if not chunk then error(err, 0) end
				return chunk
			end
		end)
	end
	return root
end
