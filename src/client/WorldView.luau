-- Client-side course geometry, lighting, camera, and pooled world effects.
local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Physics = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Physics"))

local WorldView = {}
local folder
local effectFolder
local camera
local previousCameraType
local previousFieldOfView
local config
local effectPool = {}
local activeEffects = {}
local spinnerVisuals = {}
local moverVisuals = {}
local originalLighting = nil
local atmosphere
local originalAtmosphere
local createdAtmosphere = false

local COLORS = {
	Color3.fromRGB(80, 190, 255),
	Color3.fromRGB(255, 92, 122),
	Color3.fromRGB(102, 221, 151),
	Color3.fromRGB(255, 209, 92),
	Color3.fromRGB(185, 124, 255),
	Color3.fromRGB(255, 143, 214),
}

local function vector(value, fallback)
	if typeof(value) == "Vector3" then
		return value
	end
	if type(value) == "table" then
		return Vector3.new(
			value.x or value.X or value.width or value[1] or fallback.X,
			value.y or value.Y or value.height or value[2] or fallback.Y,
			value.z or value.Z or value.depth or value[3] or fallback.Z
		)
	end
	return fallback
end

local function color(value, fallback)
	if typeof(value) == "Color3" then
		return value
	end
	if type(value) == "table" then
		local r, g, b = value[1] or value.r or 255, value[2] or value.g or 255, value[3] or value.b or 255
		return Color3.fromRGB(r, g, b)
	end
	if type(value) == "number" then
		return COLORS[(value - 1) % #COLORS + 1]
	end
	return fallback
end

local function makePart(parent, name, position, size, tint, shape, material)
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CastShadow = true
	part.Size = size
	part.Position = position
	part.Color = tint
	part.Material = material or Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		part.Shape = shape
	end
	part.Parent = parent
	return part
end

local function addPlatform(item)
	local pos = Vector3.new(item.x or 0, item.y or 0, item.z or 0)
	local size = vector(item.size, Vector3.new(12, 1, 12))
	local tint = color(item.color, COLORS[1])
	local base = makePart(folder, item.name or "CoursePlatform", pos, size, tint)
	base.CanCollide = true
	base.Material = Enum.Material.SmoothPlastic
	local trim = makePart(
		folder,
		"PlatformColorTrim",
		pos - Vector3.new(0, size.Y * 0.55, 0),
		Vector3.new(size.X + 0.4, 0.22, size.Z + 0.4),
		tint:Lerp(Color3.new(1, 1, 1), 0.28)
	)
	trim.CanCollide = false
	if item.rotation then
		base.Orientation = vector(item.rotation, Vector3.zero)
	end
	if item.checkpoint then
		local pad = makePart(
			folder,
			"CheckpointGlow",
			pos + Vector3.new(0, size.Y / 2 + 0.08, 0),
			Vector3.new(size.X * 0.8, 0.16, size.Z * 0.8),
			color(item.checkpointColor, Color3.fromRGB(102, 221, 151))
		)
		pad.Transparency = 0.2
	end
end

local function addObstacle(item, name)
	local pos = Vector3.new(item.x or 0, item.y or 2, item.z or 0)
	local size = vector(item.size, Vector3.new(4, item.height or 3, 2))
	local p = makePart(
		folder,
		item.name or name,
		pos,
		size,
		color(item.color, COLORS[2]),
		item.shape == "ball" and Enum.PartType.Ball or nil
	)
	p.Material = Enum.Material.Neon
	return p
end

local function addSpinner(spinner)
	local armParts = {}
	for index = 0, spinner.arms - 1 do
		local arm = makePart(
			folder,
			"SpinnerArm",
			Vector3.new(spinner.x, spinner.y, spinner.z),
			Vector3.new(spinner.radius, spinner.height, spinner.thickness),
			color(spinner.color, COLORS[2]),
			nil,
			Enum.Material.Neon
		)
		armParts[index + 1] = arm
	end
	table.insert(spinnerVisuals, { data = spinner, arms = armParts })
end

local function addMover(mover)
	local visual = addObstacle(mover, "MovingHazard")
	visual.Size = vector(mover.size, Vector3.new(4, 3, 2))
	table.insert(moverVisuals, { data = mover, part = visual })
end

local function addTrigger(item, name, tint)
	local center = Vector3.new(item.x or 0, item.y or 0, item.z or 0)
	local size = vector(item.size, Vector3.new(8, 8, 2))
	local padY = center.Y - size.Y / 2 + 0.12
	local pad = makePart(
		folder,
		name .. "Pad",
		Vector3.new(center.X, padY, center.Z),
		Vector3.new(size.X * 0.78, 0.16, math.max(1, size.Z * 0.75)),
		tint,
		nil,
		Enum.Material.Neon
	)
	pad.Transparency = 0.16
	if name == "Checkpoint" then
		for _, side in ipairs({ -1, 1 }) do
			local post = makePart(
				folder,
				"CheckpointPost",
				Vector3.new(center.X + side * size.X * 0.38, padY + 2.1, center.Z),
				Vector3.new(0.28, 4.2, 0.28),
				tint,
				nil,
				Enum.Material.Neon
			)
			post.Transparency = 0.12
		end
	end
end

local function addFinish(finish, tint)
	local center = Vector3.new(finish.x or 0, finish.y or 0, finish.z or 0)
	local size = vector(finish.size, Vector3.new(12, 8, 2))
	local height, halfWidth = math.max(4, size.Y), size.X / 2
	local accent = color(finish.color, tint)
	for _, side in ipairs({ -1, 1 }) do
		makePart(
			folder,
			"FinishPost",
			center + Vector3.new(side * halfWidth, 0, 0),
			Vector3.new(0.55, height, 0.65),
			accent,
			nil,
			Enum.Material.Neon
		)
	end
	makePart(
		folder,
		"FinishHeader",
		center + Vector3.new(0, height / 2, 0),
		Vector3.new(size.X + 0.55, 0.6, 0.65),
		accent,
		nil,
		Enum.Material.Neon
	)
end

local function renderCollection(collection, callback, label)
	if type(collection) ~= "table" then
		return
	end
	for index, item in ipairs(collection) do
		if type(item) == "table" then
			local ok, err = pcall(callback, item)
			if not ok then
				warn(("WorldView skipped %s %d: %s"):format(label, index, tostring(err)))
			end
		end
	end
end

function WorldView.init(levelData, gameConfig)
	if folder then
		folder:Destroy()
	end
	folder = Instance.new("Folder")
	folder.Name = "FallGuysWorld"
	folder.Parent = Workspace
	effectFolder = Instance.new("Folder")
	effectFolder.Name = "PooledEffects"
	effectFolder.Parent = folder
	effectPool = {}
	activeEffects = {}
	spinnerVisuals = {}
	moverVisuals = {}
	config = gameConfig or {}
	local colors = config.Colors or {}
	if not originalLighting then
		originalLighting = {
			ClockTime = Lighting.ClockTime,
			Brightness = Lighting.Brightness,
			Ambient = Lighting.Ambient,
			OutdoorAmbient = Lighting.OutdoorAmbient,
			EnvironmentDiffuseScale = Lighting.EnvironmentDiffuseScale,
			EnvironmentSpecularScale = Lighting.EnvironmentSpecularScale,
		}
	end
	Lighting.ClockTime = 14
	Lighting.Brightness = 2.4
	Lighting.Ambient = Color3.fromRGB(150, 165, 205)
	Lighting.OutdoorAmbient = Color3.fromRGB(185, 198, 230)
	Lighting.EnvironmentDiffuseScale = 0.55
	Lighting.EnvironmentSpecularScale = 0.45
	atmosphere = Lighting:FindFirstChild("FallGuysAtmosphere")
	if atmosphere and not originalAtmosphere then
		originalAtmosphere = {
			Color = atmosphere.Color,
			Decay = atmosphere.Decay,
			Density = atmosphere.Density,
			Haze = atmosphere.Haze,
		}
	elseif not atmosphere then
		atmosphere = Instance.new("Atmosphere")
		createdAtmosphere = true
	end
	atmosphere.Name = "FallGuysAtmosphere"
	local background = color(levelData and levelData.background, Color3.fromRGB(199, 224, 255))
	atmosphere.Color = background:Lerp(Color3.new(1, 1, 1), 0.35)
	atmosphere.Decay = Color3.fromRGB(118, 142, 212)
	atmosphere.Density = 0.22
	atmosphere.Haze = 1.2
	atmosphere.Parent = Lighting

	local platforms = levelData and (levelData.platforms or levelData.Platforms)
	renderCollection(platforms, addPlatform, "platform")
	renderCollection(levelData and levelData.spinners, addSpinner, "spinner")
	renderCollection(levelData and levelData.movers, addMover, "mover")
	renderCollection(levelData and levelData.checkpoints, function(item)
		addTrigger(item, "Checkpoint", color(item.color, color(colors.Checkpoint, Color3.fromRGB(102, 221, 151))))
	end, "checkpoint")
	if levelData and levelData.finish then
		addFinish(levelData.finish, color(colors.Finish, COLORS[4]))
	end
	if #folder:GetChildren() <= 1 then
		local base = makePart(folder, "StarterPlatform", Vector3.new(0, 0, 0), Vector3.new(44, 1, 110), COLORS[1])
		base.CanCollide = true
		for n = 1, 8 do
			local x = (n % 2 == 0) and -14 or 14
			addObstacle({
				name = "ColorBumper",
				x = x,
				y = 2.4,
				z = -n * 10,
				size = Vector3.new(4, 4, 4),
				shape = "ball",
				color = COLORS[(n % #COLORS) + 1],
			}, "Bumper")
		end
	end
	camera = Workspace.CurrentCamera
	if camera then
		if not previousCameraType then
			previousCameraType = camera.CameraType
			previousFieldOfView = camera.FieldOfView
		end
		camera.CameraType = Enum.CameraType.Scriptable
		camera.FieldOfView = (config.Camera and config.Camera.FieldOfView) or 55
	end
	return folder
end

function WorldView.emit(position, tint, lifetime)
	if not effectFolder then
		return
	end
	local puff = table.remove(effectPool)
	if not puff then
		puff = Instance.new("Part")
		puff.Name = "PooledSpark"
		puff.Shape = Enum.PartType.Ball
		puff.Anchored = true
		puff.CanCollide = false
		puff.Material = Enum.Material.Neon
	end
	puff.Size = Vector3.new(0.5, 0.5, 0.5)
	puff.Position = vector(position, Vector3.zero)
	puff.Color = color(tint, COLORS[4])
	puff.Transparency = 0
	puff.Parent = effectFolder
	table.insert(activeEffects, { part = puff, age = 0, duration = math.max(lifetime or 0.45, 0.01) })
end

function WorldView.update(state, dt)
	dt = math.min(dt or 0, 0.1)
	local player = state and (state.player or state.character)
	local point = Vector3.zero
	local clock = 0
	if type(player) == "table" then
		point = Vector3.new(player.x or 0, player.y or 0, player.z or 0)
		clock = player.time or 0
	end
	if camera then
		local cameraConfig = config and config.Camera or {}
		local offset = Vector3.new(0, cameraConfig.Height or 34, cameraConfig.OffsetZ or 24)
		camera.CFrame = CFrame.lookAt(point + offset, point)
	end
	for _, spinner in ipairs(spinnerVisuals) do
		for index, arm in ipairs(spinner.arms) do
			local angle = -Physics.getSpinnerAngle(spinner.data, clock, index - 1)
			arm.CFrame = CFrame.new(spinner.data.x, spinner.data.y, spinner.data.z)
				* CFrame.Angles(0, angle, 0)
				* CFrame.new(spinner.data.radius / 2, 0, 0)
		end
	end
	for _, mover in ipairs(moverVisuals) do
		local x, y, z = Physics.getMoverPosition(mover.data, clock)
		mover.part.Position = Vector3.new(x, y, z)
	end
	for _, event in ipairs(state and state.events or {}) do
		local source = event.object or player
		if type(source) == "table" then
			local tint = COLORS[4]
			if event.kind == "hit" then
				tint = color(source.color, color(config and config.Colors and config.Colors.Hazard, COLORS[2]))
			elseif event.kind == "checkpoint" then
				tint = color(config and config.Colors and config.Colors.Checkpoint, COLORS[3])
			elseif event.kind == "won" then
				tint = color(config and config.Colors and config.Colors.Finish, COLORS[4])
			end
			WorldView.emit(Vector3.new(source.x or 0, source.y or 0, source.z or 0), tint)
		end
	end
	for index = #activeEffects, 1, -1 do
		local effect = activeEffects[index]
		effect.age += dt
		local alpha = math.clamp(effect.age / effect.duration, 0, 1)
		effect.part.Transparency = alpha
		effect.part.Size = Vector3.one * (0.5 + alpha * 1.8)
		if alpha >= 1 then
			effect.part.Parent = nil
			table.remove(activeEffects, index)
			if #effectPool < 32 then
				table.insert(effectPool, effect.part)
			end
		end
	end
end

function WorldView.destroy()
	if folder then
		folder:Destroy()
	end
	if camera and previousCameraType then
		camera.CameraType = previousCameraType
		if previousFieldOfView then
			camera.FieldOfView = previousFieldOfView
		end
	end
	folder, effectFolder, camera = nil, nil, nil
	previousCameraType, previousFieldOfView = nil, nil
	if originalLighting then
		for property, value in pairs(originalLighting) do
			Lighting[property] = value
		end
		originalLighting = nil
	end
	if atmosphere then
		if createdAtmosphere then
			atmosphere:Destroy()
		elseif originalAtmosphere then
			for property, value in pairs(originalAtmosphere) do
				atmosphere[property] = value
			end
		end
	end
	atmosphere, originalAtmosphere, createdAtmosphere = nil, nil, false
	table.clear(spinnerVisuals)
	table.clear(moverVisuals)
	table.clear(effectPool)
	table.clear(activeEffects)
end

return WorldView
