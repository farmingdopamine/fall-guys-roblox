-- Pure, deterministic platformer math. Distances are studs, angles are radians,
-- y is up, and courses run toward -Z. Object positions mark their centers.
--
-- Contract for callers (docs/courses.md has the full field lists):
-- * moveCharacter advances character.time, the obstacle clock, by dt. Do not also
--   advance it. checkCollisions then poses obstacles at that same time.
-- * moveCharacter applies spinner and mover knockback itself and reports it in
--   character.hit. checkCollisions events for them are for effects only.
-- * It sets character.fallen below level.killY; the caller chooses what follows.
-- * Use createCharacter and respawn so that every timer field exists.
local Physics = {}

-- Feel constants that Config does not own.
local GROUND_ACCELERATION = 90
local AIR_ACCELERATION = 45
local STUN_DRAG = 8
local SLIDE_FRICTION = 60
local TERMINAL_SPEED = 60
local STEP_HEIGHT = 0.35
local COYOTE_TIME = 0.1
local JUMP_BUFFER_TIME = 0.1
local DIVE_HOP = 6
local DIVE_RECOVERY_TIME = 0.8
local KNOCK_LIFT = 7
local KNOCK_STUN_TIME = 0.45
local KNOCK_IMMUNITY_TIME = 0.7
local DEFAULT_KNOCKBACK = 14
local DEFAULT_RADIUS = 0.75
local EPSILON = 1e-6
local TAU = 2 * math.pi

function Physics.clamp(value, minimum, maximum)
	return math.clamp(value, minimum, maximum)
end

-- Returns a unit vector, or zero for a zero vector.
function Physics.normalize(x, z)
	local scale = math.max(math.abs(x), math.abs(z))
	if scale == 0 then
		return 0, 0
	end
	x /= scale
	z /= scale
	local length = math.sqrt(x * x + z * z)
	return x / length, z / length
end

-- Arm `index` (0-based) points along (cos(angle), sin(angle)) in the XZ plane.
function Physics.getSpinnerAngle(spinner, time, index)
	return (spinner.phase or 0) + spinner.speed * time + (index or 0) * TAU / spinner.arms
end

function Physics.getMoverPosition(mover, time)
	local offset = mover.amplitude * math.sin(TAU * time / mover.period + (mover.phase or 0))
	return mover.x + mover.axis.x * offset, mover.y + mover.axis.y * offset, mover.z + mover.axis.z * offset
end

-- Vector and distance from the closest point of a rectangle to (x, z).
local function offsetFromRectangle(x, z, centerX, centerZ, sizeX, sizeZ)
	local dx = x - math.clamp(x, centerX - sizeX / 2, centerX + sizeX / 2)
	local dz = z - math.clamp(z, centerZ - sizeZ / 2, centerZ + sizeZ / 2)
	return dx, dz, math.sqrt(dx * dx + dz * dz)
end

-- The character is an upright cylinder: `radius` wide and `2 * radius` tall.
local function touchesBox(character, radius, x, y, z, size, margin)
	if math.abs(character.y - y) > radius + size.y / 2 + margin then
		return false
	end
	local dx, dz, distance = offsetFromRectangle(character.x, character.z, x, z, size.x, size.z)
	return distance <= radius + margin, dx, dz
end

-- Returns whether the character touches the spinner and the push direction.
local function touchSpinner(character, radius, spinner, time)
	if math.abs(character.y - spinner.y) > radius + spinner.height / 2 then
		return false, 0, 0
	end
	local relativeX, relativeZ = character.x - spinner.x, character.z - spinner.z
	for index = 0, spinner.arms - 1 do
		local angle = Physics.getSpinnerAngle(spinner, time, index)
		local armX, armZ = math.cos(angle), math.sin(angle)
		local along = math.clamp(relativeX * armX + relativeZ * armZ, 0, spinner.radius)
		local dx, dz = relativeX - armX * along, relativeZ - armZ * along
		if math.sqrt(dx * dx + dz * dz) <= radius + spinner.thickness / 2 then
			if math.abs(dx) + math.abs(dz) < EPSILON then
				-- Dead center on the arm: follow the sweep.
				local direction = if spinner.speed < 0 then -1 else 1
				dx, dz = -armZ * direction, armX * direction
			end
			return true, Physics.normalize(dx, dz)
		end
	end
	return false, 0, 0
end

local function touchMover(character, radius, mover, time)
	local x, y, z = Physics.getMoverPosition(mover, time)
	local touching, dx, dz = touchesBox(character, radius, x, y, z, mover.size, 0)
	if not touching then
		return false, 0, 0
	end
	if math.abs(dx) + math.abs(dz) < EPSILON then
		-- Inside the footprint: follow the hazard, or leave through its center line.
		local direction = if math.cos(TAU * time / mover.period + (mover.phase or 0)) < 0 then -1 else 1
		dx, dz = mover.axis.x * direction, mover.axis.z * direction
		if math.abs(dx) + math.abs(dz) < EPSILON then
			dx, dz = character.x - x, character.z - z
			if math.abs(dx) + math.abs(dz) < EPSILON then
				dz = 1
			end
		end
	end
	return true, Physics.normalize(dx, dz)
end

-- Returns { kind, object } for every touched object, in input order. Moving
-- objects are posed at character.time, so call this right after moveCharacter.
function Physics.checkCollisions(character, objects)
	local events = {}
	local radius = character.radius or DEFAULT_RADIUS
	local time = character.time or 0
	for _, object in ipairs(objects) do
		local touching
		if object.kind == "spinner" then
			touching = touchSpinner(character, radius, object, time)
		elseif object.kind == "mover" then
			touching = touchMover(character, radius, object, time)
		else
			touching = touchesBox(character, radius, object.x, object.y, object.z, object.size, EPSILON)
		end
		if touching then
			table.insert(events, { kind = object.kind, object = object })
		end
	end
	return events
end

-- Moves a character to a level.spawn or checkpoint.respawn point. The obstacle
-- clock and held buttons survive so hazards do not jump and input does not repeat.
function Physics.respawn(character, position)
	character.x, character.y, character.z = position.x, position.y, position.z
	character.vx, character.vy, character.vz = 0, 0, 0
	character.facingX, character.facingZ = 0, -1
	character.grounded = false
	character.ground = nil
	character.hit = nil
	character.jumped = nil
	character.dived = nil
	character.landed = nil
	character.fallingCued = false
	character.lastGroundY = position.y - (character.radius or 0)
	character.diving = false
	character.fallen = false
	character.stunTime = 0
	character.immuneTime = 0
	character.recoveryTime = 0
	character.coyoteTime = 0
	character.jumpBufferTime = 0
	return character
end

function Physics.createCharacter(level, config)
	return Physics.respawn({ radius = config.Physics.CharacterRadius, time = 0 }, level.spawn)
end

local function readInput(character, input, dt, tuning)
	local jump, dive = input.jump == true, input.dive == true
	if jump and not character.jumpHeld then
		-- This step also counts down, so add it back to keep the full window.
		character.jumpBufferTime = JUMP_BUFFER_TIME + dt
	end
	local divePressed = dive and not character.diveHeld
	character.jumpHeld, character.diveHeld = jump, dive

	local x, z = input.moveX or 0, input.moveZ or 0
	if x * x + z * z > 1 then
		x, z = Physics.normalize(x, z)
	end

	local inControl = character.stunTime <= 0 and character.recoveryTime <= 0 and not character.diving
	if not inControl then
		return x, z
	end
	if x ~= 0 or z ~= 0 then
		character.facingX, character.facingZ = Physics.normalize(x, z)
	end
	if character.jumpBufferTime > 0 and character.coyoteTime > 0 then
		character.vy = tuning.JumpVelocity
		character.grounded = false
		character.coyoteTime = 0
		character.jumpBufferTime = 0
		character.jumped = true
	end
	if divePressed then
		if character.grounded then
			character.vy = DIVE_HOP
		end
		character.vx = character.facingX * tuning.DiveSpeed
		character.vz = character.facingZ * tuning.DiveSpeed
		character.diving = true
		character.grounded = false
		character.coyoteTime = 0
		character.dived = true
	end
	return x, z
end

local function accelerate(character, moveX, moveZ, dt, tuning)
	local targetX, targetZ, rate = 0, 0, 0
	if character.stunTime > 0 then
		rate = STUN_DRAG
	elseif character.recoveryTime > 0 then
		rate = SLIDE_FRICTION
	elseif not character.diving then
		targetX, targetZ = moveX * tuning.MoveSpeed, moveZ * tuning.MoveSpeed
		rate = if character.grounded then GROUND_ACCELERATION else AIR_ACCELERATION
	end
	local dx, dz = targetX - character.vx, targetZ - character.vz
	local distance = math.sqrt(dx * dx + dz * dz)
	local blend = if distance <= rate * dt then 1 else rate * dt / distance
	character.vx += dx * blend
	character.vz += dz * blend
end

local function resolveVertical(character, previousY, radius, platforms)
	local previousBottom, previousHead = previousY - radius, previousY + radius
	local bottom, head = character.y - radius, character.y + radius
	local landing, landingTop = nil, -math.huge
	local ceiling = math.huge
	for _, platform in ipairs(platforms) do
		local size = platform.size
		local _, _, distance = offsetFromRectangle(character.x, character.z, platform.x, platform.z, size.x, size.z)
		if distance < radius then
			local top, underside = platform.y + size.y / 2, platform.y - size.y / 2
			-- Near its peak a character can rise into a ceiling yet end the step falling.
			if previousHead <= underside + EPSILON and head > underside then
				ceiling = math.min(ceiling, underside)
			elseif character.vy <= 0 and bottom <= top and previousBottom >= top - STEP_HEIGHT and top > landingTop then
				landing, landingTop = platform, top
			end
		end
	end

	character.grounded = landing ~= nil
	character.ground = landing
	if landing then
		local impactSpeed = -character.vy
		local wasDiving = character.diving
		character.y = landingTop + radius
		character.vy = 0
		character.coyoteTime = COYOTE_TIME
		character.lastGroundY = landingTop
		character.fallingCued = false
		if impactSpeed > 2 then
			character.landed = { speed = impactSpeed, diving = wasDiving }
		end
		if character.diving then
			character.diving = false
			character.recoveryTime = DIVE_RECOVERY_TIME
		end
	elseif ceiling < math.huge then
		character.y = ceiling - radius
		character.vy = math.min(character.vy, 0)
	end
end

local function resolveWalls(character, radius, platforms)
	for _, platform in ipairs(platforms) do
		local size = platform.size
		if math.abs(character.y - platform.y) < radius + size.y / 2 - EPSILON then
			local dx, dz, distance =
				offsetFromRectangle(character.x, character.z, platform.x, platform.z, size.x, size.z)
			if distance < radius then
				local normalX, normalZ, push
				if distance > EPSILON then
					normalX, normalZ, push = dx / distance, dz / distance, radius - distance
				else
					-- The center is inside, so leave through the nearest face.
					local localX, localZ = character.x - platform.x, character.z - platform.z
					local depthX, depthZ = size.x / 2 - math.abs(localX), size.z / 2 - math.abs(localZ)
					if depthX < depthZ then
						normalX, normalZ, push = if localX < 0 then -1 else 1, 0, depthX + radius
					else
						normalX, normalZ, push = 0, if localZ < 0 then -1 else 1, depthZ + radius
					end
				end
				character.x += normalX * push
				character.z += normalZ * push
				local inward = character.vx * normalX + character.vz * normalZ
				if inward < 0 then
					character.vx -= normalX * inward
					character.vz -= normalZ * inward
				end
			end
		end
	end
end

local function applyHit(character, object, directionX, directionZ)
	local strength = object.knockback or DEFAULT_KNOCKBACK
	character.vx, character.vz = directionX * strength, directionZ * strength
	character.vy = KNOCK_LIFT
	character.grounded = false
	character.ground = nil
	character.diving = false
	character.recoveryTime = 0
	character.coyoteTime = 0
	character.jumpBufferTime = 0
	character.stunTime = KNOCK_STUN_TIME
	character.immuneTime = KNOCK_IMMUNITY_TIME
	character.hit = object
end

local function resolveHazards(character, radius, level)
	if character.immuneTime > 0 then
		return
	end
	for _, spinner in ipairs(level.spinners or {}) do
		local touching, x, z = touchSpinner(character, radius, spinner, character.time)
		if touching then
			applyHit(character, spinner, x, z)
			return
		end
	end
	for _, mover in ipairs(level.movers or {}) do
		local touching, x, z = touchMover(character, radius, mover, character.time)
		if touching then
			applyHit(character, mover, x, z)
			return
		end
	end
end

-- Advances one step of at most config.Physics.MaxDelta; split longer frames.
-- Jump and dive fire once per press. character.hit is the obstacle that knocked
-- the character during this step, and character.fallen is set below level.killY.
function Physics.moveCharacter(character, input, dt, level, config)
	local tuning = config.Physics
	dt = if dt > 0 then math.min(dt, tuning.MaxDelta) else 0
	local radius = character.radius or tuning.CharacterRadius
	character.radius = radius
	character.hit = nil
	character.jumped = nil
	character.dived = nil
	character.landed = nil

	local moveX, moveZ = readInput(character, input or {}, dt, tuning)
	if dt == 0 then
		return character
	end

	-- Averaging velocity over the step keeps jump arcs independent of frame rate.
	local previousY = character.y
	local previousVx, previousVy, previousVz = character.vx, character.vy, character.vz
	accelerate(character, moveX, moveZ, dt, tuning)
	character.vy = math.max(previousVy - tuning.Gravity * dt, -TERMINAL_SPEED)
	character.x += (previousVx + character.vx) / 2 * dt
	character.y += (previousVy + character.vy) / 2 * dt
	character.z += (previousVz + character.vz) / 2 * dt

	character.time = (character.time or 0) + dt
	character.stunTime = math.max(0, character.stunTime - dt)
	character.immuneTime = math.max(0, character.immuneTime - dt)
	character.recoveryTime = math.max(0, character.recoveryTime - dt)
	character.coyoteTime = math.max(0, character.coyoteTime - dt)
	character.jumpBufferTime = math.max(0, character.jumpBufferTime - dt)

	local platforms = level.platforms or {}
	resolveVertical(character, previousY, radius, platforms)
	resolveWalls(character, radius, platforms)
	resolveHazards(character, radius, level)
	character.fallen = level.killY ~= nil and character.y < level.killY
	return character
end

return Physics
