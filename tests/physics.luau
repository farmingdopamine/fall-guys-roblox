local Config = require("../src/shared/Config")
local LevelData = require("../src/shared/LevelData")
local Physics = require("../src/shared/Physics")

local STEP = 1 / 60
local RADIUS = Config.Physics.CharacterRadius
local FORWARD = { moveX = 0, moveZ = -1 }
local TAU = 2 * math.pi

local function near(actual, expected, tolerance)
	assert(
		math.abs(actual - expected) <= (tolerance or 1e-9),
		string.format("Expected %.6g, got %.6g", expected, actual)
	)
end

local function platform(x, top, z, sizeX, sizeZ)
	return { kind = "platform", x = x, y = top - 1, z = z, size = { x = sizeX, y = 2, z = sizeZ } }
end

local function flatLevel(extra)
	local level = {
		spawn = { x = 0, y = RADIUS, z = 0 },
		killY = -14,
		platforms = { platform(0, 0, 0, 200, 200) },
	}
	for key, value in pairs(extra or {}) do
		level[key] = value
	end
	return level
end

local function run(character, input, seconds, level, dt)
	dt = dt or STEP
	for _ = 1, math.round(seconds / dt) do
		Physics.moveCharacter(character, input, dt, level, Config)
	end
	return character
end

local function standing(level)
	return run(Physics.createCharacter(level, Config), {}, STEP, level)
end

local tests = {}

function tests.helpers()
	local x, z = Physics.normalize(3, -4)
	near(x, 0.6)
	near(z, -0.8)
	x, z = Physics.normalize(0, 0)
	assert(x == 0 and z == 0, "Zero vector should stay zero")
	x, z = Physics.normalize(1e200, 1e200)
	near(x, math.sqrt(0.5))
	near(z, math.sqrt(0.5))
	assert(
		Physics.clamp(-1, 0, 2) == 0 and Physics.clamp(1, 0, 2) == 1 and Physics.clamp(3, 0, 2) == 2,
		"Clamp should enforce both bounds"
	)
end

function tests.runsAtMoveSpeed()
	local level = flatLevel()
	local character = standing(level)
	assert(character.grounded and character.ground == level.platforms[1], "Character should rest on the floor")
	assert(Physics.moveCharacter(character, FORWARD, STEP, level, Config) == character, "State should be reused")
	run(character, FORWARD, 1, level)
	near(character.vz, -Config.Physics.MoveSpeed)
	run(character, { moveX = 1, moveZ = -1 }, 1, level)
	near(math.sqrt(character.vx ^ 2 + character.vz ^ 2), Config.Physics.MoveSpeed)
	run(character, { moveX = 0.5, moveZ = 0 }, 1, level)
	near(character.vx, Config.Physics.MoveSpeed / 2)
	run(character, {}, 1, level)
	near(character.vx, 0)
	near(character.y, RADIUS)
end

function tests.jumpArcIgnoresFrameRate()
	local apex = Config.Physics.JumpVelocity ^ 2 / (2 * Config.Physics.Gravity)
	for _, rate in ipairs({ 20, 30, 60, 144, 240 }) do
		local level = flatLevel()
		local character = standing(level)
		local highest, airtime = 0, 0
		repeat
			Physics.moveCharacter(character, { jump = true }, 1 / rate, level, Config)
			highest = math.max(highest, character.y - RADIUS)
			airtime += 1 / rate
		until character.grounded or airtime > 2
		near(highest, apex, 0.05)
		near(airtime, 0.875, 1 / rate)
		run(character, { jump = true }, 0.5, level, 1 / rate)
		assert(character.grounded, "Holding jump should not bounce")
	end
end

function tests.jumpBufferAndCoyoteTime()
	local level = flatLevel()
	local character = standing(level)
	Physics.moveCharacter(character, { jump = true }, 0, level, Config)
	assert(character.vy > 0, "A press during a zero-length step should count")
	near(character.y, RADIUS)

	character = Physics.createCharacter(level, Config)
	character.y = RADIUS + 0.05
	Physics.moveCharacter(character, { jump = true }, STEP, level, Config)
	run(character, {}, 0.1, level)
	assert(character.vy > 0, "A press just before landing should be buffered")

	level = flatLevel({ platforms = { platform(0, 0, 0, 10, 10) } })
	local function walkOff(delay)
		local walker = standing(level)
		while walker.grounded do
			Physics.moveCharacter(walker, FORWARD, STEP, level, Config)
		end
		run(walker, FORWARD, delay, level)
		return Physics.moveCharacter(walker, { moveZ = -1, jump = true }, STEP, level, Config)
	end
	assert(walkOff(0.05).vy > 0, "Coyote time should allow a late jump")
	assert(walkOff(0.2).vy < 0, "Coyote time should expire")
end

function tests.diveCommitsThenRecovers()
	local level = flatLevel({ platforms = { platform(0, 0, 0, 2000, 2000) } })
	local character = standing(level)
	Physics.moveCharacter(character, { dive = true }, STEP, level, Config)
	assert(character.diving and not character.grounded, "Dive should launch from the ground")
	near(character.vz, -Config.Physics.DiveSpeed)
	run(character, { moveX = 1, dive = true }, 0.2, level)
	near(character.vx, 0)
	near(character.vz, -Config.Physics.DiveSpeed)
	while character.diving do
		Physics.moveCharacter(character, { dive = true }, STEP, level, Config)
	end
	assert(character.recoveryTime > 0, "Landing a dive should start recovery")
	run(character, { jump = true, dive = true }, 0.4, level)
	assert(character.grounded and not character.diving, "Recovery should block jumping and diving")
	run(character, FORWARD, 0.6, level)
	near(character.vz, -Config.Physics.MoveSpeed)

	-- Chaining ground dives must not beat running.
	local runner, diver = standing(level), standing(level)
	run(runner, FORWARD, 8, level)
	for index = 1, 480 do
		Physics.moveCharacter(diver, { moveZ = -1, dive = index % 2 == 0 }, STEP, level, Config)
	end
	assert(runner.z < diver.z, "Dive spam should be slower than running")

	-- Nor may jump-dives on their best timing. A minute outweighs any lead mid-dive.
	for _, rate in ipairs({ 20, 60, 144 }) do
		runner, diver = standing(level), standing(level)
		run(runner, FORWARD, 60, level, 1 / rate)
		for _ = 1, 60 * rate do
			local ready = diver.grounded and diver.recoveryTime <= 0 and not diver.jumpHeld
			Physics.moveCharacter(diver, { moveZ = -1, jump = ready, dive = ready }, 1 / rate, level, Config)
		end
		assert(runner.z < diver.z, "Jump-dive chains should be slower than running")
	end
end

function tests.noMidairExtras()
	local level = flatLevel()
	local character = standing(level)
	local highest = 0
	for index = 1, 60 do
		-- Tap twice, three steps apart, while coyote time could still be open.
		Physics.moveCharacter(character, { jump = index == 1 or index == 4 }, STEP, level, Config)
		highest = math.max(highest, character.y - RADIUS)
	end
	near(highest, 3.0625, 0.01)

	character = standing(level)
	Physics.moveCharacter(character, { moveZ = -1, jump = true, dive = true }, STEP, level, Config)
	Physics.moveCharacter(character, { moveZ = 1 }, STEP, level, Config)
	Physics.moveCharacter(character, { moveZ = 1, dive = true }, STEP, level, Config)
	near(character.vz, -Config.Physics.DiveSpeed)
end

function tests.jumpBufferWindow()
	local level = flatLevel()
	for _, rate in ipairs({ 20, 30, 60, 240 }) do
		-- Returns whether a tap `early` steps before touchdown still jumps.
		local function tap(early)
			local character = standing(level)
			local landing = 0
			local probe = table.clone(character)
			Physics.moveCharacter(probe, { jump = true }, 1 / rate, level, Config)
			repeat
				landing += 1
				Physics.moveCharacter(probe, {}, 1 / rate, level, Config)
			until probe.grounded
			Physics.moveCharacter(character, { jump = true }, 1 / rate, level, Config)
			for index = 1, landing + 2 do
				Physics.moveCharacter(character, { jump = index == landing - early + 1 }, 1 / rate, level, Config)
			end
			return character.vy > 0
		end
		assert(tap(math.round(0.1 * rate)), "The full buffer should work at every rate")
		assert(not tap(math.ceil(0.15 * rate) + 1), "The buffer should expire")
	end
end

function tests.platformsAreSolid()
	local level = flatLevel({
		platforms = {
			platform(0, 0, 0, 40, 40),
			platform(0, 2, -6, 10, 2),
			platform(10, 0.3, -6, 6, 2),
			platform(-10, 5, 0, 6, 6),
		},
	})
	local walker = run(standing(level), FORWARD, 2, level)
	near(walker.z, -5 + RADIUS, 1e-4)
	near(walker.vz, 0)

	local stepper = Physics.createCharacter(level, Config)
	stepper.x = 10
	run(stepper, FORWARD, 0.65, level)
	near(stepper.y, 0.3 + RADIUS)

	local jumper = standing(level)
	jumper.x = -10
	level.platforms[4].y = 3.5
	local highest = 0
	for _ = 1, 60 do
		Physics.moveCharacter(jumper, { jump = true }, STEP, level, Config)
		highest = math.max(highest, jumper.y)
	end
	near(highest, 2.5 - RADIUS)

	-- A ceiling met at the very peak must stop the jump, not shove it sideways.
	for _, rate in ipairs({ 20, 25, 60 }) do
		for offset = 0, 30 do
			local low = flatLevel()
			table.insert(low.platforms, platform(0, 6.3 + offset / 100, 0, 8, 8))
			local peak = standing(low)
			for _ = 1, rate do
				Physics.moveCharacter(peak, { jump = true }, 1 / rate, low, Config)
				assert(peak.x == 0 and peak.z == 0, "A ceiling should not push sideways")
			end
		end
	end

	local faller = Physics.createCharacter(level, Config)
	faller.y, faller.vy = 30, -60
	run(faller, {}, 1, level, 0.05)
	near(faller.y, RADIUS)
end

function tests.spinnerKnocks()
	local spinner = {
		kind = "spinner",
		x = 0,
		y = 0.6,
		z = 0,
		radius = 6,
		arms = 2,
		thickness = 1,
		height = 1,
		speed = 1.5,
		phase = 0,
		knockback = 14,
	}
	near(Physics.getSpinnerAngle(spinner, 2), 3)
	near(Physics.getSpinnerAngle(spinner, 0, 1), math.pi)

	-- Positive speed sweeps +X toward +Z, so the arm throws this character to +Z.
	local level = flatLevel({ spinners = { spinner }, spawn = { x = 4, y = RADIUS, z = 3 } })
	local character = Physics.createCharacter(level, Config)
	local hits = 0
	for _ = 1, 60 do
		Physics.moveCharacter(character, {}, STEP, level, Config)
		if character.hit then
			hits += 1
			assert(
				character.hit == spinner and character.vz > 0 and character.vy > 0,
				"Arm should throw along its sweep"
			)
			assert(Physics.checkCollisions(character, { spinner })[1].object == spinner, "Hit should emit an event")
			local vx = character.vx
			Physics.moveCharacter(character, { moveX = 1, jump = true, dive = true }, STEP, level, Config)
			assert(not character.diving and character.vx <= math.max(vx, 0) + 0.2, "Stun should remove control")
		end
	end
	assert(hits == 1, "One sweep should knock once")

	character = Physics.createCharacter(level, Config)
	character.x, character.y, character.z = 3, 1.1 + RADIUS + 0.01, 0
	assert(#Physics.checkCollisions(character, { spinner }) == 0, "Clearing the arm should be safe")
	character.x, character.y = 6 + 0.5 + RADIUS + 0.01, RADIUS
	assert(#Physics.checkCollisions(character, { spinner }) == 0, "Standing beyond the arm should be safe")
	character.x = -4
	assert(#Physics.checkCollisions(character, { spinner }) == 1, "Every arm should collide")
	Physics.moveCharacter(character, {}, STEP, level, Config)
	assert(character.hit == spinner, "Every arm should knock")

	Physics.respawn(character, level.spawn)
	assert(character.stunTime == 0 and character.immuneTime == 0, "Respawn should clear a knock")
	Physics.moveCharacter(character, FORWARD, STEP, level, Config)
	assert(character.vz < 0, "Respawn should restore control")

	-- Pin the character inside an arm to measure how soon it can be hit again.
	spinner.speed = 0
	character = Physics.createCharacter(level, Config)
	local firstHit, secondHit
	for _ = 1, 120 do
		character.x, character.y, character.z = 3, RADIUS, 0.5
		Physics.moveCharacter(character, {}, STEP, level, Config)
		if character.hit then
			if firstHit then
				secondHit = secondHit or character.time
			else
				firstHit = character.time
			end
		end
	end
	near(secondHit - firstHit, 0.7, 2 * STEP)
end

function tests.moverKnocks()
	local mover = {
		kind = "mover",
		x = 0,
		y = 1.6,
		z = 0,
		size = { x = 2, y = 3, z = 2 },
		axis = { x = 1, y = 0, z = 0 },
		amplitude = 5,
		period = 4,
		phase = 0,
		knockback = 12,
	}
	local x, y, z = Physics.getMoverPosition(mover, 1)
	near(x, 5)
	near(y, 1.6)
	near(z, 0)
	x = Physics.getMoverPosition(mover, 5)
	near(x, 5)

	local stomper = table.clone(mover)
	stomper.axis, stomper.phase, stomper.amplitude = { x = 0, y = 1, z = 0 }, math.pi, 3
	x, y = Physics.getMoverPosition(stomper, 1)
	near(x, 0)
	near(y, -1.4)
	local watcher = { x = 5, y = RADIUS, z = 0, radius = RADIUS, time = 1 }
	assert(#Physics.checkCollisions(watcher, { mover }) == 1, "Events should use the current mover position")
	watcher.x = 0
	assert(#Physics.checkCollisions(watcher, { mover }) == 0, "Events should not use the mover's center")

	local level = flatLevel({ movers = { mover }, spawn = { x = 4, y = RADIUS, z = 0 } })
	local character = Physics.createCharacter(level, Config)
	repeat
		Physics.moveCharacter(character, {}, STEP, level, Config)
	until character.hit or character.time > 2
	assert(character.hit == mover, "Moving hazard should hit")
	near(character.vx, 12)
	assert(character.time < 1, "Hazard should connect on its first pass")
end

function tests.eventsAndRespawn()
	local checkpoint = { kind = "checkpoint", x = 0, y = 4, z = 0, size = { x = 4, y = 8, z = 2 } }
	local finish = { kind = "finish", x = 0, y = 4, z = -20, size = { x = 4, y = 8, z = 2 } }
	local level = flatLevel()
	local character = standing(level)
	local events = Physics.checkCollisions(character, { finish, checkpoint, level.platforms[1] })
	assert(#events == 2 and events[1].kind == "checkpoint" and events[2].kind == "platform", "Expected two events")
	assert(events[1].object == checkpoint, "Events should carry their object")
	assert(#Physics.checkCollisions(character, {}) == 0, "No objects should mean no events")

	character.y, character.x = -20, 500
	Physics.moveCharacter(character, { jump = true }, STEP, level, Config)
	assert(character.fallen, "Dropping below killY should mark a fall")
	local time = character.time
	assert(Physics.respawn(character, level.spawn) == character, "Respawn should reuse the state")
	assert(character.time == time and not character.fallen, "Respawn should keep the obstacle clock")
	run(character, { jump = true }, 0.2, level)
	assert(character.grounded, "A button held through respawn should not jump")
end

function tests.badDeltas()
	local level = flatLevel()
	local character = standing(level)
	for _, dt in ipairs({ 0, -1, 0 / 0 }) do
		Physics.moveCharacter(character, FORWARD, dt, level, Config)
		assert(character.x == 0 and character.z == 0 and character.y == RADIUS, "Bad delta should not move")
	end
	run(character, FORWARD, 1, level)
	local z = character.z
	Physics.moveCharacter(character, FORWARD, 10, level, Config)
	near(z - character.z, Config.Physics.MoveSpeed * Config.Physics.MaxDelta)
end

local function assertColor(color)
	assert(#color == 3, "Colors need three channels")
	for _, channel in ipairs(color) do
		assert(channel >= 0 and channel <= 255 and channel % 1 == 0, "Channels should be bytes")
	end
end

function tests.courseData()
	assert(#LevelData >= 3, "Expected at least three courses")
	local courseIds = {}
	for _, level in ipairs(LevelData) do
		assert(not courseIds[level.id], "Course ids should be unique")
		courseIds[level.id] = true
		assertColor(level.background)
		assert(
			#level.platforms > 0 and #level.spinners > 0 and #level.movers > 0 and #level.checkpoints > 0,
			"Missing object kind"
		)
		near(level.length, level.spawn.z - level.finish.z)

		local objectIds, colors, colorCount, seen = {}, {}, 0, {}
		for _, object in ipairs(level.objects) do
			assert(not objectIds[object.id], "Duplicate object id " .. object.id)
			objectIds[object.id], seen[object] = true, true
			assertColor(object.color)
			local key = table.concat(object.color, ",")
			if not colors[key] then
				colors[key] = true
				colorCount += 1
			end
		end
		assert(colorCount >= 6, level.name .. " should be colorful")
		assert(seen[level.finish], "The finish should be in objects")
		local total = 1
		for _, list in ipairs({ level.platforms, level.spinners, level.movers, level.checkpoints }) do
			total += #list
			for _, object in ipairs(list) do
				assert(seen[object], "objects should share the grouped tables")
			end
		end
		assert(total == #level.objects, "objects should hold every grouped table")

		-- Every spawn point is supported, moves the player forward, and stays clear of hazards.
		local spawns, previousZ = { level.spawn }, math.huge
		for index, checkpoint in ipairs(level.checkpoints) do
			assert(checkpoint.index == index, "Checkpoints should be numbered in order")
			table.insert(spawns, checkpoint.respawn)
		end
		for _, spawn in ipairs(spawns) do
			assert(spawn.z < previousZ and spawn.z > level.finish.z, "Spawns should follow the route")
			previousZ = spawn.z
			local character = Physics.respawn(Physics.createCharacter(level, Config), spawn)
			for _ = 1, 1200 do
				Physics.moveCharacter(character, {}, STEP, level, Config)
				assert(character.grounded and not character.hit, "Spawn should be safe in " .. level.name)
			end
		end

		-- Each jump leaves at least 15% of the flat-out range in reserve.
		local physics = Config.Physics
		for index = 2, #level.platforms do
			local from, to = level.platforms[index - 1], level.platforms[index]
			local rise = to.y + to.size.y / 2 - from.y - from.size.y / 2
			local gapX = math.max(0, math.abs(to.x - from.x) - (to.size.x + from.size.x) / 2)
			local gapZ = math.max(0, math.abs(to.z - from.z) - (to.size.z + from.size.z) / 2)
			local airtime = (physics.JumpVelocity + math.sqrt(physics.JumpVelocity ^ 2 - 2 * physics.Gravity * rise))
				/ physics.Gravity
			assert(
				math.sqrt(gapX ^ 2 + gapZ ^ 2) <= physics.MoveSpeed * airtime * 0.85,
				string.format("Jump to %s is too far", to.id)
			)
		end

		-- Hazards reach both platform edges, so no lane is permanently safe.
		local function platformUnder(object)
			for _, candidate in ipairs(level.platforms) do
				if math.abs(object.z - candidate.z) < candidate.size.z / 2 then
					return candidate
				end
			end
			error(object.id .. " is not above a platform")
		end
		for _, spinner in ipairs(level.spinners) do
			local under = platformUnder(spinner)
			local reach = spinner.radius + spinner.thickness / 2
			assert(reach - math.abs(spinner.x - under.x) >= under.size.x / 2, spinner.id .. " leaves a safe lane")
			assert(spinner.radius + 1 < under.size.z / 2, spinner.id .. " covers its landing area")
		end
		for _, mover in ipairs(level.movers) do
			local under = platformUnder(mover)
			local reach = mover.size.x / 2 + math.abs(mover.axis.x) * mover.amplitude
			assert(reach - math.abs(mover.x - under.x) >= under.size.x / 2, mover.id .. " leaves a safe lane")
		end
		for _, checkpoint in ipairs(level.checkpoints) do
			assert(checkpoint.size.x >= platformUnder(checkpoint).size.x + 6, "Checkpoints should overhang")
		end

		-- Nothing may cross a whole character and obstacle in one maximum step.
		for _, spinner in ipairs(level.spinners) do
			local travel = (math.abs(spinner.speed) * spinner.radius + physics.DiveSpeed) * physics.MaxDelta
			assert(travel < spinner.thickness + 2 * RADIUS, spinner.id .. " could tunnel")
		end
		for _, mover in ipairs(level.movers) do
			local travel = (TAU * mover.amplitude / mover.period + physics.DiveSpeed) * physics.MaxDelta
			local thickness = math.min(mover.size.x, mover.size.y, mover.size.z)
			assert(travel < thickness + 2 * RADIUS, mover.id .. " could tunnel")
		end
	end
end

-- A small planner plays each course through the public API. It tries a few moves
-- with moveCharacter itself and keeps the one that gets furthest without a hit.
local function playCourse(level, dt)
	local character = Physics.createCharacter(level, Config)
	local respawn, target, falls = level.spawn, 1, 0
	local trace = {}
	local decisionSteps = math.round(0.1 / dt)

	-- `target` is the last platform touched, so aim for the one after it.
	local function steer(body, offset)
		local goal = level.platforms[target + 1] or level.platforms[target]
		return Physics.normalize(goal.x + offset - body.x, goal.z - body.z)
	end

	-- Acts for `actSteps` and until landing, then stands still to see what follows.
	local function score(speed, jump, actSteps, offset)
		local ghost = table.clone(character)
		local penalty = 0
		for index = 1, math.round(1.3 / dt) do
			local acting = index <= actSteps or not ghost.grounded
			local x, z = steer(ghost, offset)
			local input = {
				moveX = if acting then x * speed else 0,
				moveZ = if acting then z * speed else 0,
				jump = jump and index < decisionSteps,
			}
			Physics.moveCharacter(ghost, input, dt, level, Config)
			if ghost.hit then
				penalty += 20
			end
		end
		-- A ghost that ends below its platform has missed a jump.
		if not ghost.grounded and ghost.y < level.platforms[target].y then
			penalty += 200
		end
		return -ghost.z - penalty
	end

	while character.time < 240 do
		local best, speed, jump, offset = -math.huge, 0, false, 0
		for _, candidateOffset in ipairs({ 0, -4, 4 }) do
			for _, candidate in ipairs({
				{ 1, false, decisionSteps },
				{ 1, false, 5 * decisionSteps },
				{ 1, true, decisionSteps },
				{ 0, false, 0 },
				{ 0, true, 0 },
			}) do
				local value = score(candidate[1], candidate[2], candidate[3], candidateOffset)
				if value > best + 1e-6 then
					best, speed, jump, offset = value, candidate[1], candidate[2], candidateOffset
				end
			end
		end
		for index = 1, decisionSteps do
			local x, z = steer(character, offset)
			-- Release between decisions so each jump is a fresh press.
			local input = { moveX = x * speed, moveZ = z * speed, jump = jump and index < decisionSteps }
			Physics.moveCharacter(character, input, dt, level, Config)
			for _, event in ipairs(Physics.checkCollisions(character, level.objects)) do
				if event.kind == "checkpoint" then
					respawn = event.object.respawn
				elseif event.kind == "finish" then
					return { time = character.time, falls = falls, trace = table.concat(trace, " ") }
				end
			end
			if character.fallen then
				falls += 1
				Physics.respawn(character, respawn)
				target = 1
			end
			local ground = table.find(level.platforms, character.ground)
			if ground then
				target = ground
			end
		end
		table.insert(trace, string.format("%.17g,%.17g,%.17g", character.x, character.y, character.z))
	end
	error(string.format("%s was not finished: z = %.1f, falls = %d", level.name, character.z, falls))
end

function tests.coursesAreBeatableAndDeterministic()
	for _, level in ipairs(LevelData) do
		local first = playCourse(level, 1 / 60)
		local second = playCourse(level, 1 / 60)
		assert(first.trace == second.trace and first.time == second.time, level.name .. " should replay exactly")
		local slow = playCourse(level, 1 / 30)
		print(
			string.format(
				"  %s: 60 Hz %.1f s, %d falls; 30 Hz %.1f s, %d falls",
				level.name,
				first.time,
				first.falls,
				slow.time,
				slow.falls
			)
		)
	end
end

local names = {}
for name in pairs(tests) do
	table.insert(names, name)
end
table.sort(names)
for _, name in ipairs(names) do
	tests[name]()
	print("ok " .. name)
end
