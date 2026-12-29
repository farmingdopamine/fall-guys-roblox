-- Ordered obstacle courses. Courses start at z = 0 and run toward -Z.
-- Positions are object centers in studs and colors are RGB bytes. Treat every
-- table as read-only; docs/courses.md documents the shapes and editing rules.
local Config = if script then require(script.Parent.Config) else require("./Config")

local PLATFORM_HEIGHT = 2
local TRIGGER_HEIGHT = 8
-- Checkpoints overhang both sides so drifting jumps still count.
local CHECKPOINT_OVERHANG = 3
local KILL_DEPTH = 14

local PINK = { 255, 122, 198 }
local PURPLE = { 160, 118, 255 }
local YELLOW = { 255, 222, 89 }
local ORANGE = { 255, 158, 74 }
local MINT = { 110, 235, 190 }
local SKY = Config.Colors.Platform
local HAZARD = Config.Colors.Hazard

local function course(info)
	local level = {
		id = info.id,
		name = info.name,
		difficulty = info.difficulty,
		description = info.description,
		background = info.background,
		platforms = {},
		spinners = {},
		movers = {},
		checkpoints = {},
		objects = {},
	}
	local radius = Config.Physics.CharacterRadius
	local builder = {}
	local edgeZ, top, lowestTop = 0, 0, 0
	local current

	local function add(list, prefix, object)
		table.insert(list, object)
		object.id = string.format("%s-%s-%d", info.id, prefix, #list)
		table.insert(level.objects, object)
		return object
	end

	local function standAt(z)
		return { x = current.x, y = top + radius, z = z }
	end

	-- Adds the next platform after `gap` studs, `rise` studs above the last one.
	function builder.platform(length, width, options)
		options = options or {}
		top += options.rise or 0
		lowestTop = math.min(lowestTop, top)
		local front = edgeZ - (options.gap or 0)
		current = add(level.platforms, "platform", {
			kind = "platform",
			x = options.x or 0,
			y = top - PLATFORM_HEIGHT / 2,
			z = front - length / 2,
			size = { x = width, y = PLATFORM_HEIGHT, z = length },
			color = info.palette[#level.platforms % #info.palette + 1],
		})
		edgeZ = front - length
	end

	-- Obstacles sit on the current platform. `along` is studs from its center
	-- toward the finish and `lift` raises the underside above the surface.
	function builder.spinner(options)
		local height = options.height or 1
		add(level.spinners, "spinner", {
			kind = "spinner",
			x = current.x + (options.x or 0),
			y = top + (options.lift or 0.1) + height / 2,
			z = current.z - (options.along or 0),
			radius = options.radius,
			arms = options.arms or 2,
			thickness = options.thickness or 1,
			height = height,
			speed = options.speed,
			phase = options.phase or 0,
			knockback = options.knockback or 14,
			color = options.color or HAZARD,
		})
	end

	function builder.mover(options)
		local size = options.size
		local axis = options.axis or { x = 1, y = 0, z = 0 }
		add(level.movers, "mover", {
			kind = "mover",
			x = current.x + (options.x or 0),
			-- Vertical movers touch down at the bottom of their stroke.
			y = top + 0.1 + size.y / 2 + axis.y * options.amplitude,
			z = current.z - (options.along or 0),
			size = size,
			axis = axis,
			amplitude = options.amplitude,
			period = options.period,
			phase = options.phase or 0,
			knockback = options.knockback or 14,
			color = options.color or HAZARD,
		})
	end

	local function trigger(kind, color)
		return {
			kind = kind,
			x = current.x,
			y = top + TRIGGER_HEIGHT / 2,
			z = current.z,
			size = { x = current.size.x, y = TRIGGER_HEIGHT, z = 2 },
			color = color,
		}
	end

	function builder.checkpoint()
		local checkpoint = add(level.checkpoints, "checkpoint", trigger("checkpoint", Config.Colors.Checkpoint))
		checkpoint.size.x += 2 * CHECKPOINT_OVERHANG
		checkpoint.index = #level.checkpoints
		checkpoint.respawn = standAt(current.z)
	end

	function builder.finish()
		level.finish = trigger("finish", Config.Colors.Finish)
		level.finish.id = info.id .. "-finish"
		table.insert(level.objects, level.finish)
	end

	info.build(builder, function()
		level.spawn = standAt(current.z)
	end)
	level.length = level.spawn.z - level.finish.z
	level.killY = lowestTop - KILL_DEPTH
	return level
end

return {
	course({
		id = "gumdrop-gallop",
		name = "Gumdrop Gallop",
		difficulty = "Easy",
		description = "Hop the gumdrops, skip the lazy spinner, and slip past two sliding blocks.",
		background = { 126, 208, 255 },
		palette = { SKY, PINK, YELLOW, MINT },
		build = function(add, spawnHere)
			add.platform(14, 16)
			spawnHere()
			add.platform(12, 14, { gap = 3 })
			add.platform(10, 12, { gap = 3, rise = 1 })
			add.platform(20, 12, { gap = 3 })
			add.spinner({ radius = 7.5, speed = 0.9 })
			add.platform(8, 12, { gap = 3 })
			add.checkpoint()
			add.platform(6, 6, { gap = 3, x = -3 })
			add.platform(6, 6, { gap = 3, x = 3, rise = 0.5 })
			add.platform(6, 6, { gap = 3, x = -3, rise = 0.5 })
			add.platform(26, 14, { gap = 3 })
			add.mover({ along = -5, size = { x = 4, y = 3, z = 2 }, amplitude = 5, period = 4.5 })
			add.mover({ along = 6, size = { x = 4, y = 3, z = 2 }, amplitude = 5, period = 4.5, phase = math.pi })
			add.platform(14, 16, { gap = 3 })
			add.finish()
		end,
	}),
	course({
		id = "jelly-jamboree",
		name = "Jelly Jamboree",
		difficulty = "Medium",
		description = "Twin spinners guard a bridge of sliding jellies and a row of stompers.",
		background = { 255, 176, 214 },
		palette = { PURPLE, MINT, ORANGE, PINK },
		build = function(add, spawnHere)
			add.platform(14, 16)
			spawnHere()
			add.platform(8, 10, { gap = 4, x = -3 })
			add.platform(8, 10, { gap = 4, x = 3, rise = 1 })
			add.platform(18, 11, { gap = 4 })
			add.spinner({ radius = 7, speed = 1.3 })
			add.platform(18, 11, { gap = 4 })
			add.spinner({ radius = 7, arms = 3, speed = -0.9, color = ORANGE })
			add.platform(8, 12, { gap = 4 })
			add.checkpoint()
			add.platform(34, 11, { gap = 4, rise = 1 })
			add.mover({ along = -10, size = { x = 4, y = 3, z = 2 }, amplitude = 4, period = 3.4 })
			add.mover({ along = 0, size = { x = 4, y = 3, z = 2 }, amplitude = 4, period = 3, phase = math.pi / 2 })
			add.mover({ along = 10, size = { x = 4, y = 3, z = 2 }, amplitude = 4, period = 3.4, phase = math.pi })
			add.platform(8, 12, { gap = 4 })
			add.checkpoint()
			add.platform(5, 5, { gap = 4, x = 3, rise = 1 })
			add.platform(5, 5, { gap = 4, x = -2, rise = 1 })
			add.platform(24, 9, { gap = 4 })
			local up = { x = 0, y = 1, z = 0 }
			add.mover({ along = -5, size = { x = 9, y = 2, z = 3 }, axis = up, amplitude = 3, period = 3 })
			add.mover({
				along = 5,
				size = { x = 9, y = 2, z = 3 },
				axis = up,
				amplitude = 3,
				period = 3,
				phase = math.pi,
			})
			add.platform(14, 16, { gap = 4, rise = -1 })
			add.finish()
		end,
	}),
	course({
		id = "whirligig-summit",
		name = "Whirligig Summit",
		difficulty = "Hard",
		description = "Climb narrow steps through stacked spinners, fast sliders, and one last whirligig.",
		background = { 94, 78, 190 },
		palette = { ORANGE, PURPLE, SKY, YELLOW },
		build = function(add, spawnHere)
			add.platform(14, 16)
			spawnHere()
			add.platform(6, 6, { gap = 5, x = -3, rise = 1 })
			add.platform(6, 6, { gap = 5, x = 2, rise = 1 })
			add.platform(18, 11, { gap = 5, rise = 1 })
			add.spinner({ radius = 6.5, speed = 1.6 })
			add.spinner({ radius = 6.5, speed = -0.8, lift = 3.2, height = 0.8, color = YELLOW })
			add.platform(8, 10, { gap = 5 })
			add.checkpoint()
			add.platform(30, 9, { gap = 5, rise = 1 })
			add.mover({ along = -9, size = { x = 3.5, y = 3, z = 2 }, amplitude = 3.5, period = 2.4 })
			add.mover({ along = 0, size = { x = 3.5, y = 3, z = 2 }, amplitude = 3.5, period = 2.4, phase = math.pi })
			add.mover({ along = 9, size = { x = 3.5, y = 3, z = 2 }, amplitude = 3.5, period = 2 })
			add.platform(8, 10, { gap = 5 })
			add.checkpoint()
			add.platform(4, 4, { gap = 5, x = 3, rise = 1.5 })
			add.platform(4, 4, { gap = 5, x = -1, rise = 1.5 })
			add.platform(4, 4, { gap = 5, x = 3, rise = 1.5 })
			add.platform(16, 10, { gap = 5 })
			add.spinner({ radius = 6, arms = 4, speed = 0.9 })
			add.platform(8, 10, { gap = 5 })
			add.checkpoint()
			add.platform(20, 8, { gap = 5, rise = 1 })
			local up = { x = 0, y = 1, z = 0 }
			add.mover({ along = -4, size = { x = 8, y = 2, z = 3 }, axis = up, amplitude = 3, period = 2.2 })
			add.mover({ along = 5, size = { x = 3, y = 3, z = 2 }, amplitude = 3.2, period = 2.2, phase = math.pi / 2 })
			add.platform(20, 11, { gap = 5, rise = 1 })
			add.spinner({ radius = 7, arms = 3, speed = -1.2, color = ORANGE })
			add.platform(14, 16, { gap = 5 })
			add.finish()
		end,
	}),
}
