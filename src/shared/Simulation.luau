-- Pure, deterministic run state for one LevelData course. The same course and
-- sequence of (dt, input) calls always produces the same state.
--
-- State fields:
--   status      "playing", "paused", "dead", or "won"
--   player      Physics character: x, y, z, vx, vy, vz, grounded, diving, ...
--   checkpoint  index of the furthest checkpoint reached; 0 means the start
--   progress    0 at the spawn, 1 at the finish
--   time        seconds spent playing this run, across deaths
--   deaths      falls this run
--   attempts    runs started, including this one
--   events      what happened in the latest update, as { kind, object } in order:
--               "hit", "checkpoint", "dead", "won", "respawn", "restart"
--
-- Obstacles are posed at state.player.time, which keeps running across respawns.
local Physics = if script then require(script.Parent.Physics) else require("./Physics")

local Simulation = {}

local function emit(state, kind, object)
	table.insert(state.events, { kind = kind, object = object })
end

function Simulation.createState(levelData, config)
	local player = Physics.createCharacter(levelData, config)
	-- Spawn points are standing positions, so a first-frame dive is a ground dive.
	player.grounded = true
	return {
		status = "playing",
		player = player,
		checkpoint = 0,
		progress = 0,
		time = 0,
		deaths = 0,
		attempts = 1,
		events = {},
		pauseHeld = false,
		restartHeld = false,
	}
end

local function restart(state, levelData, config)
	local attempts = state.attempts + 1
	for key, value in pairs(Simulation.createState(levelData, config)) do
		state[key] = value
	end
	state.attempts = attempts
	emit(state, "restart")
end

local function updateProgress(state, levelData)
	state.progress = Physics.clamp((levelData.spawn.z - state.player.z) / levelData.length, 0, 1)
end

local function respawn(state, levelData)
	local checkpoint = levelData.checkpoints[state.checkpoint]
	Physics.respawn(state.player, if checkpoint then checkpoint.respawn else levelData.spawn)
	state.player.grounded = true
	state.status = "playing"
	updateProgress(state, levelData)
	emit(state, "respawn", checkpoint)
end

local function step(state, dt, input, levelData, config)
	local player = state.player
	Physics.moveCharacter(player, input, dt, levelData, config)
	state.time += dt
	updateProgress(state, levelData)
	if player.jumped then
		emit(state, "jump")
	end
	if player.dived then
		emit(state, "dive")
	end
	if player.landed then
		emit(state, "land", player.landed)
	end
	if
		not player.grounded
		and player.lastGroundY
		and not player.fallingCued
		and player.y < player.lastGroundY - 2.5
	then
		player.fallingCued = true
		emit(state, "falling")
	end
	if player.hit then
		emit(state, "hit", player.hit)
	end
	if player.fallen then
		state.status = "dead"
		state.deaths += 1
		emit(state, "dead")
		return
	end

	for _, event in ipairs(Physics.checkCollisions(player, levelData.objects)) do
		local object = event.object
		if event.kind == "checkpoint" and object.index > state.checkpoint then
			state.checkpoint = object.index
			emit(state, "checkpoint", object)
		elseif event.kind == "finish" then
			state.status = "won"
			state.progress = 1
			emit(state, "won", object)
			return
		end
	end
end

-- Pass buttons as held; each press acts once. Besides the documented input
-- fields, `pause` toggles between playing and paused. `restart` returns a dead
-- player to the last checkpoint, and starts a new run in every other status.
function Simulation.update(state, dt, input, levelData, config)
	input = input or {}
	state.events = {}
	local pausePressed = input.pause == true and not state.pauseHeld
	local restartPressed = input.restart == true and not state.restartHeld
	state.pauseHeld = input.pause == true
	state.restartHeld = input.restart == true

	local wasPlaying = state.status == "playing"
	if restartPressed then
		if
			state.status == "dead"
			or (
				state.status == "playing"
				and (
					state.player.fallen
					or (state.player.lastGroundY and state.player.y < state.player.lastGroundY - 2.5)
				)
			)
		then
			respawn(state, levelData)
		else
			restart(state, levelData, config)
			state.pauseHeld = input.pause == true
			state.restartHeld = true
		end
	elseif pausePressed then
		if state.status == "playing" then
			state.status = "paused"
			emit(state, "pause")
		elseif state.status == "paused" then
			state.status = "playing"
			emit(state, "resume")
		end
	end

	if restartPressed or not wasPlaying then
		-- A button already down when play begins is not a new press.
		state.player.jumpHeld = input.jump == true
		state.player.diveHeld = input.dive == true
	end
	if restartPressed or state.status ~= "playing" then
		return state
	end

	dt = math.max(dt, 0)
	local steps = math.max(1, math.ceil(dt / config.Physics.MaxDelta))
	for _ = 1, steps do
		step(state, dt / steps, input, levelData, config)
		if state.status ~= "playing" then
			break
		end
	end
	return state
end

return Simulation
