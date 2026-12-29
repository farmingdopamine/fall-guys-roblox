local Config = require("../src/shared/Config")
local LevelData = require("../src/shared/LevelData")
local Simulation = require("../src/shared/Simulation")

local STEP = 1 / 60
local RADIUS = Config.Physics.CharacterRadius
local FORWARD = { moveX = 0, moveZ = -1 }

local function near(actual, expected, tolerance)
	assert(
		math.abs(actual - expected) <= (tolerance or 1e-9),
		string.format("Expected %.6g, got %.6g", expected, actual)
	)
end

local function equal(actual, expected)
	assert(actual == expected, string.format("Expected %s, got %s", tostring(expected), tostring(actual)))
end

local function trigger(kind, z, index)
	return {
		kind = kind,
		index = index,
		x = 0,
		y = 4,
		z = z,
		size = { x = 20, y = 8, z = 2 },
		respawn = { x = 0, y = RADIUS, z = z },
	}
end

-- A flat 60-stud run with checkpoints 20 and 40 studs in.
local function flatCourse(options)
	options = options or {}
	local platform = { kind = "platform", x = 0, y = -1, z = -30, size = { x = options.width or 20, y = 2, z = 80 } }
	local first, second, finish = trigger("checkpoint", -20, 1), trigger("checkpoint", -40, 2), trigger("finish", -60)
	local course = {
		spawn = { x = 0, y = RADIUS, z = 0 },
		length = 60,
		killY = -14,
		platforms = { platform },
		spinners = options.spinners or {},
		movers = {},
		checkpoints = { first, second },
		finish = finish,
		objects = { platform, first, second, finish },
	}
	for _, spinner in ipairs(course.spinners) do
		table.insert(course.objects, spinner)
	end
	return course
end

local function start(course)
	local state = Simulation.createState(course, Config)
	Simulation.update(state, STEP, {}, course, Config)
	assert(state.player.grounded, "The player should start on the ground")
	return state
end

local function update(state, course, input, dt)
	return Simulation.update(state, dt or STEP, input, course, Config)
end

-- Updates until `predicate` holds and fails after `seconds` of course time.
local function runUntil(state, course, input, seconds, predicate)
	for _ = 1, math.ceil(seconds / STEP) do
		update(state, course, input)
		if predicate(state) then
			return state
		end
	end
	error("The expected state was not reached", 2)
end

local function hasEvent(state, kind)
	for _, event in ipairs(state.events) do
		if event.kind == kind then
			return true
		end
	end
	return false
end

local function moveTo(state, position)
	state.player.x, state.player.y, state.player.z = position.x, position.y, position.z
	state.player.vx, state.player.vy, state.player.vz = 0, 0, 0
end

local function drop(state, course)
	moveTo(state, { x = 500, y = 0, z = state.player.z })
	return runUntil(state, course, {}, 5, function()
		return state.status == "dead"
	end)
end

local function assertSame(a, b, path)
	equal(type(a), type(b))
	if type(a) ~= "table" then
		assert(a == b, string.format("%s differs: %s and %s", path, tostring(a), tostring(b)))
		return
	end
	for key, value in pairs(a) do
		assertSame(value, b[key], path .. "." .. tostring(key))
	end
	for key in pairs(b) do
		assert(a[key] ~= nil, path .. "." .. tostring(key) .. " is missing")
	end
end

local tests = {}

function tests.initialState()
	local course = flatCourse()
	local state = Simulation.createState(course, Config)
	equal(state.status, "playing")
	equal(state.checkpoint, 0)
	equal(state.progress, 0)
	equal(state.time, 0)
	equal(state.deaths, 0)
	equal(state.attempts, 1)
	equal(state.player.z, 0)
	equal(update(state, course, nil), state)
end

function tests.movement()
	local course = flatCourse()
	local state = start(course)
	for _ = 1, 60 do
		update(state, course, FORWARD)
	end
	near(state.player.vz, -Config.Physics.MoveSpeed)
	near(state.player.x, 0)
	near(state.time, 61 * STEP)
	near(state.progress, -state.player.z / 60)
	assert(state.player.z < -9 and state.player.z > -10, "One second should cover almost MoveSpeed studs")
end

function tests.progressStaysInRange()
	local course = flatCourse()
	local state = start(course)
	moveTo(state, { x = 0, y = RADIUS, z = 5 })
	update(state, course, {})
	equal(state.progress, 0)
	moveTo(state, { x = 0, y = RADIUS, z = -65 })
	update(state, course, {})
	equal(state.status, "playing")
	equal(state.progress, 1)
end

function tests.jumpFiresOncePerPress()
	local course = flatCourse()
	local state = start(course)
	update(state, course, { jump = true })
	assert(state.player.vy > 13 and not state.player.grounded, "Jump should launch the player")
	runUntil(state, course, { jump = true }, 2, function()
		return state.player.grounded
	end)
	for _ = 1, 30 do
		update(state, course, { jump = true })
		assert(state.player.grounded, "Holding jump should not jump again")
	end
	update(state, course, {})
	update(state, course, { jump = true })
	assert(not state.player.grounded, "A second press should jump again")
end

function tests.diveFiresOncePerPress()
	local course = flatCourse()
	local state = start(course)
	update(state, course, { moveX = 1, moveZ = 0, dive = true })
	assert(state.player.diving, "Dive should start")
	near(state.player.vx, Config.Physics.DiveSpeed)
	runUntil(state, course, { dive = true }, 2, function()
		return state.player.grounded
	end)
	for _ = 1, 90 do
		update(state, course, { dive = true })
		assert(not state.player.diving, "Holding dive should not dive again")
	end
end

function tests.firstFrameDivesLeaveTheGround()
	local course = flatCourse()
	local function assertDives(state)
		update(state, course, { dive = true })
		assert(state.player.diving and state.player.vy > 0, "A dive from a spawn point should hop")
	end
	local state = Simulation.createState(course, Config)
	assertDives(state)
	update(state, course, { restart = true })
	assertDives(state)
	drop(state, course)
	update(state, course, { restart = true })
	equal(state.attempts, 2)
	assertDives(state)
end

function tests.longFramesMatchSubsteps()
	local course = flatCourse()
	local long, short = start(course), start(course)
	update(long, course, FORWARD, 0.5)
	for _ = 1, 10 do
		update(short, course, FORWARD, 0.05)
	end
	near(long.player.z, short.player.z)
	near(long.time, short.time)
	update(long, course, FORWARD, 60)
	equal(long.status, "won")
	assert(hasEvent(long, "checkpoint"), "A long frame should not skip checkpoints")
	assert(long.time < 10, "The clock should stop at the finish")
end

function tests.emptyAndNegativeFrames()
	local course = flatCourse()
	local state = start(course)
	local z, time = state.player.z, state.time
	update(state, course, FORWARD, 0)
	update(state, course, FORWARD, -1)
	equal(state.player.z, z)
	equal(state.time, time)
	update(state, course, { jump = true }, 0)
	update(state, course, {})
	assert(state.player.vy > 0, "A press on an empty frame should still count")
end

function tests.obstacleHit()
	local spinner = {
		kind = "spinner",
		x = 0,
		y = 0.6,
		z = -8,
		radius = 6,
		arms = 2,
		thickness = 1,
		height = 1,
		speed = 0,
		phase = 0,
		knockback = 14,
	}
	local course = flatCourse({ spinners = { spinner } })
	local state = start(course)
	runUntil(state, course, FORWARD, 2, function()
		return hasEvent(state, "hit")
	end)
	equal(state.events[1].object, spinner)
	equal(state.status, "playing")
	near(state.player.vz, 14)
	update(state, course, FORWARD)
	equal(#state.events, 0)
end

function tests.checkpointsOnlyAdvance()
	local course = flatCourse()
	local state = start(course)
	runUntil(state, course, FORWARD, 5, function()
		return state.checkpoint == 1
	end)
	equal(state.events[1].object, course.checkpoints[1])
	update(state, course, FORWARD)
	equal(#state.events, 0)
	runUntil(state, course, FORWARD, 5, function()
		return state.checkpoint == 2
	end)
	moveTo(state, course.checkpoints[1].respawn)
	update(state, course, {})
	equal(state.checkpoint, 2)
	equal(#state.events, 0)
end

function tests.deathFreezesTheRun()
	local course = flatCourse()
	local state = drop(start(course), course)
	equal(state.deaths, 1)
	assert(hasEvent(state, "dead"), "Falling should report a death")
	assert(state.player.y < course.killY, "Death should wait for the kill height")
	local y, time = state.player.y, state.time
	update(state, course, { moveX = 1, moveZ = 0, jump = true, dive = true, pause = true }, 1)
	equal(state.status, "dead")
	equal(state.player.y, y)
	equal(state.time, time)
	equal(state.deaths, 1)
	equal(#state.events, 0)
end

function tests.deadPlayersReturnToTheirCheckpoint()
	local course = flatCourse()
	local state = drop(start(course), course)
	update(state, course, { restart = true })
	equal(state.status, "playing")
	equal(state.player.z, course.spawn.z)
	equal(state.progress, 0)

	moveTo(state, course.checkpoints[2].respawn)
	update(state, course, {})
	state.player.z = -50
	drop(state, course)
	near(state.progress, 50 / 60)
	local time, clock = state.time, state.player.time
	update(state, course, { restart = true, jump = true })
	equal(state.status, "playing")
	equal(state.checkpoint, 2)
	equal(state.player.x, 0)
	equal(state.player.z, -40)
	near(state.progress, 40 / 60)
	equal(state.time, time)
	equal(state.player.time, clock)
	equal(state.deaths, 2)
	equal(state.attempts, 1)
	equal(#state.events, 1)
	equal(state.events[1].kind, "respawn")
	equal(state.events[1].object, course.checkpoints[2])

	for _ = 1, 30 do
		update(state, course, { restart = true, jump = true })
	end
	equal(state.checkpoint, 2)
	assert(state.player.grounded, "Holding jump through a respawn should not jump")
end

function tests.restartStartsANewRun()
	local course = flatCourse()
	for _, status in ipairs({ "playing", "paused", "won" }) do
		local state = start(course)
		runUntil(state, course, FORWARD, 5, function()
			return state.checkpoint == 1
		end)
		state.deaths = 3
		state.status = status
		equal(update(state, course, { restart = true }), state)
		equal(state.status, "playing")
		equal(state.checkpoint, 0)
		equal(state.progress, 0)
		equal(state.time, 0)
		equal(state.deaths, 0)
		equal(state.player.z, 0)
		equal(state.player.time, 0)
		equal(state.attempts, 2)
		assert(hasEvent(state, "restart"), "Restarting should report an event")
		update(state, course, { restart = true })
		equal(state.attempts, 2)
	end
end

function tests.buttonsHeldThroughRestart()
	local course = flatCourse()
	local state = start(course)
	update(state, course, { restart = true, pause = true, jump = true, dive = true })
	equal(state.status, "playing")
	for _ = 1, 30 do
		update(state, course, { pause = true, jump = true, dive = true })
		equal(state.status, "playing")
		assert(state.player.grounded and not state.player.diving, "Buttons held through a restart should not act")
	end

	update(state, course, {})
	update(state, course, { pause = true })
	equal(state.status, "paused")
	update(state, course, { pause = true, restart = true })
	update(state, course, { pause = true })
	equal(state.status, "playing")
end

function tests.pause()
	local course = flatCourse()
	local state = start(course)
	for _ = 1, 10 do
		update(state, course, FORWARD)
	end
	local z, time = state.player.z, state.time
	update(state, course, { moveX = 0, moveZ = -1, pause = true })
	equal(state.status, "paused")
	update(state, course, { moveX = 0, moveZ = -1, pause = true }, 1)
	equal(state.status, "paused")
	update(state, course, { moveX = 0, moveZ = -1, jump = true, dive = true })
	equal(state.player.z, z)
	equal(state.player.time, time)
	equal(state.time, time)
	update(state, course, { moveX = 0, moveZ = -1, jump = true, dive = true, pause = true })
	equal(state.status, "playing")
	assert(state.player.z < z, "Resuming should continue the run")
	assert(state.player.grounded and not state.player.diving, "Buttons pressed while paused should not act on resume")
end

function tests.winFreezesTheRun()
	local course = flatCourse()
	local state = start(course)
	runUntil(state, course, FORWARD, 10, function()
		return state.status == "won"
	end)
	equal(state.progress, 1)
	equal(state.checkpoint, 2)
	equal(state.deaths, 0)
	equal(state.events[1].object, course.finish)
	local z, time = state.player.z, state.time
	update(state, course, { moveX = 0, moveZ = -1, pause = true }, 1)
	equal(state.status, "won")
	equal(state.player.z, z)
	equal(state.time, time)
	equal(state.progress, 1)
end

function tests.runsAreDeterministic()
	local course = LevelData[1]
	local function play()
		local random = 1
		local state = Simulation.createState(course, Config)
		local function roll(limit)
			random = (random * 48271) % 2147483647
			return random % limit
		end
		for _ = 1, 3600 do
			local input = {
				moveX = roll(3) - 1,
				moveZ = -roll(2),
				jump = roll(4) == 0,
				dive = roll(40) == 0,
				restart = state.status == "dead",
			}
			update(state, course, input, (roll(5) + 1) / 100)
		end
		return state
	end
	local first = play()
	assertSame(first, play(), "state")
	assert(first.deaths > 0, "The random run should cover a death")
end

function tests.shippedCourses()
	for _, course in ipairs(LevelData) do
		local state = start(course)
		for index, checkpoint in ipairs(course.checkpoints) do
			moveTo(state, checkpoint.respawn)
			update(state, course, {})
			equal(state.checkpoint, index)
			drop(state, course)
			update(state, course, { restart = true })
			update(state, course, {})
			equal(state.status, "playing")
			assert(state.player.grounded, "Checkpoints should return the player to solid ground")
			equal(state.player.z, checkpoint.respawn.z)
		end
		moveTo(state, course.finish)
		update(state, course, {})
		equal(state.status, "won")
	end
end

local names = {}
for name in pairs(tests) do
	table.insert(names, name)
end
table.sort(names)
for _, name in ipairs(names) do
	local passed, message = pcall(tests[name])
	assert(passed, string.format("%s: %s", name, tostring(message)))
end
print(string.format("simulation: %d tests passed", #names))
