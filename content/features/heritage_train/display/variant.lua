-- The display variant of a train vehicle's model: the same geometry with a
-- metadata of its own. No game call in here.
--
-- Why not the vehicle's own model: in a building it smokes, and the engine
-- gives the building the vehicle's idle noise and pollution (measured
-- 2026-12-27). It also shows parts a train shows only at times: raised and
-- folded pantographs, head and tail lights. Those have two animations in the
-- .mdl, "<state>_on" (as it is) and "<state>_off" (scaled to nothing); the
-- train's transformator picks one, but in a building it has no vehicle to
-- ask and picks none, so all of them show. The variant's own transformator
-- (pose.script.lua) always picks the states of one place in a standing train.
local M = {}

-- Never to be changed once published: a save keeps these names, and a
-- building whose model is not found does not get it back. They are not
-- files, so they stay out of features/, whose folders may move.
M.PREFIX = "hummer_age_of_mobility::/heritage_display/"
M.TRANSFORMATOR = "hummer_age_of_mobility::/features/heritage_train/display/pose.trf"
M.PARAM = "hummer_aom_pose"

-- The place in the train: its first vehicle, or its last one. One vehicle
-- alone is a lead too: vanilla's states for both ends at once would put red
-- lights on the nose of a car with one cab (its tail lights for running
-- last are there) and show its folded and its raised pantograph together.
M.POSES = { "lead", "tail" }

-- as transformator_util.addAnimationStatesRailVehicles gives them for a
-- train facing +x that is not reversed; the brake lights as when not braking
local SAME = {
	"front_backward_parts_off", "back_backward_parts_off", "inner_backward_parts_off", "single_backward_parts_off",
	"inner_forward_parts_off", "single_forward_parts_off", "forward_parts_on", "backward_parts_off", "brake_lights_off",
}
local STATES = {
	lead = { "front_forward_parts_on", "back_forward_parts_off", "has_previous_off", "has_no_previous_on", "has_next_on", "has_no_next_off" },
	tail = { "front_forward_parts_off", "back_forward_parts_on", "has_previous_on", "has_no_previous_off", "has_next_off", "has_no_next_on" },
}
for _, list in pairs(STATES) do
	for _, s in ipairs(SAME) do list[#list + 1] = s end
end
function M.states(pose) return STATES[pose] or STATES.lead end

-- "m::/a/b.mdl" -> "<PREFIX>lead/m/a/b.mdl"; the base game's own have no mod
-- id and get "_". From the source's name alone, so that every load gives a
-- saved building the same one. nil for a name of another form.
function M.name(model, pose)
	local owner, path = model:match("^(.-)::/(.+)$")
	if not owner then return nil end
	return M.PREFIX .. pose .. "/" .. (owner == "" and "_" or owner) .. "/" .. path
end

local function copy(t)
	if type(t) ~= "table" then return t end
	local out = {}
	for k, v in pairs(t) do out[k] = copy(v) end
	return out
end

-- where a source's table says its geometry is; nil when it says nothing (a
-- mod's own copy of a model says so, its name is no file)
function M.ownPath(source)
	local path = source.modelPath
	return type(path) == "string" and path ~= "" and path or nil
end

-- The variant's table for addAsTable; source (the vehicle's, as getAsTable
-- gives it) is not changed and shares no table with it. The metadata starts
-- empty, as in the base game's own display copies of vehicles
-- (::/assets/industries/vehicles/): without emissions, sound, smoke, crew,
-- price or vehicle, nothing that looks for vehicles finds it. Only the
-- lights and the transformator go in.
function M.make(source, model, pose)
	local out, meta = {}, type(source.metadata) == "table" and source.metadata or {}
	for k, v in pairs(source) do
		if k ~= "metadata" then out[k] = copy(v) end
	end
	out.modelPath = M.ownPath(source) or model
	out.metadata = {}
	if type(meta.transformatorConfig) == "table" then
		local config = copy(meta.transformatorConfig) -- keeps its own skipFromLod
		config.transformator = { name = M.TRANSFORMATOR }
		config.params = { [M.PARAM] = pose }
		out.metadata.transformatorConfig = config
	end
	if type(meta.lightSourceList) == "table" then out.metadata.lightSourceList = copy(meta.lightSourceList) end
	return out
end

-- Trams are rail vehicles too, and so are the game's stand-ins for missing
-- ones. Light rail on the railway (carrier RAIL) gets its variants: it never
-- becomes the heritage train, but whether it is light rail is told from the
-- running train, and a vehicle without a variant would be the worse mistake.
function M.wanted(source, model)
	if model:find("::/placeholders/", 1, true) == 1 then return false end
	local meta = type(source.metadata) == "table" and source.metadata or {}
	local transport = type(meta.transportVehicle) == "table" and meta.transportVehicle or {}
	return transport.carrier ~= "TRAM"
end

return M
