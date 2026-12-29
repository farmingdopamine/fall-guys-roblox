-- Bean characters and optional transient entities for the client.
local Workspace = game:GetService("Workspace")

local EntityView = {}
local root
local models = {}
local extras = {}

local PALETTE = {
	Color3.fromRGB(255, 92, 122),
	Color3.fromRGB(80, 190, 255),
	Color3.fromRGB(255, 209, 92),
	Color3.fromRGB(102, 221, 151),
	Color3.fromRGB(185, 124, 255),
	Color3.fromRGB(255, 143, 214),
}

local function getColor(value, index)
	if typeof(value) == "Color3" then
		return value
	end
	if type(value) == "table" then
		return Color3.fromRGB(value[1] or value.r or 255, value[2] or value.g or 255, value[3] or value.b or 255)
	end
	if type(value) == "number" then
		return PALETTE[(value - 1) % #PALETTE + 1]
	end
	return PALETTE[((index or 1) - 1) % #PALETTE + 1]
end

local function makePart(parent, name, size, tint, offset, meshScale)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size or Vector3.one
	part.Color = tint
	part.Material = Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = false
	part.Massless = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if offset then
		part.CFrame = offset
	end
	if meshScale then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Scale = meshScale
		mesh.Parent = part
	end
	part.Parent = parent
	return part
end

local function createBean(name, tint, index)
	local model = Instance.new("Model")
	model.Name = name
	local bodyColor = getColor(tint, index)
	local rootPart = makePart(model, "BeanRoot", Vector3.one, bodyColor, CFrame.new())
	rootPart.Transparency = 1
	makePart(model, "BeanBody", Vector3.one, bodyColor, CFrame.new(0, 0.15, 0), Vector3.new(1.45, 1.8, 1.12))
	makePart(
		model,
		"Belly",
		Vector3.one,
		bodyColor:Lerp(Color3.new(1, 1, 1), 0.22),
		CFrame.new(0, 0.06, -0.5),
		Vector3.new(0.9, 1.26, 0.16)
	)
	makePart(model, "FaceVisor", Vector3.new(0.98, 0.42, 0.12), Color3.fromRGB(30, 38, 63), CFrame.new(0, 0.48, -0.55))
	makePart(
		model,
		"EyeLeft",
		Vector3.one,
		Color3.new(1, 1, 1),
		CFrame.new(-0.21, 0.49, -0.618),
		Vector3.new(0.12, 0.19, 0.07)
	)
	makePart(
		model,
		"EyeRight",
		Vector3.one,
		Color3.new(1, 1, 1),
		CFrame.new(0.21, 0.49, -0.618),
		Vector3.new(0.12, 0.19, 0.07)
	)
	makePart(
		model,
		"FootLeft",
		Vector3.one,
		bodyColor:Lerp(Color3.new(0, 0, 0), 0.12),
		CFrame.new(-0.38, -0.55, 0.02),
		Vector3.new(0.62, 0.35, 0.72)
	)
	makePart(
		model,
		"FootRight",
		Vector3.one,
		bodyColor:Lerp(Color3.new(0, 0, 0), 0.12),
		CFrame.new(0.38, -0.55, 0.02),
		Vector3.new(0.62, 0.35, 0.72)
	)
	model.PrimaryPart = rootPart
	model.Parent = root
	model:SetAttribute("TintIndex", index or 1)
	return model
end

local function tintBean(model, tint, index)
	local bodyColor = getColor(tint, index)
	local shades = {
		BeanBody = bodyColor,
		Belly = bodyColor:Lerp(Color3.new(1, 1, 1), 0.22),
		FootLeft = bodyColor:Lerp(Color3.new(0, 0, 0), 0.12),
		FootRight = bodyColor:Lerp(Color3.new(0, 0, 0), 0.12),
	}
	for _, descendant in ipairs(model:GetChildren()) do
		local tintForPart = shades[descendant.Name]
		if tintForPart then
			descendant.Color = tintForPart
		end
	end
end

local function ensureEntity(key, description, index)
	local model = models[key]
	local tint = description.color or description.tint
	if not model or not model.Parent then
		model = createBean(description.name or (key == "player" and "PlayerBean" or "RivalBean"), tint, index)
		models[key] = model
	else
		tintBean(model, tint, index)
	end
	return model
end

local function entityPosition(entity)
	if typeof(entity.position) == "Vector3" then
		return entity.position
	end
	return Vector3.new(entity.x or 0, entity.y or 0, entity.z or 0)
end

local function entityFacing(entity)
	if typeof(entity.facing) == "Vector3" then
		return entity.facing
	end
	return Vector3.new(entity.facingX or 0, 0, entity.facingZ or -1)
end

local function moveModel(model, entity, phase)
	local base = entityPosition(entity)
	local facing = entityFacing(entity)
	local flat = Vector3.new(facing.X, 0, facing.Z)
	if flat.Magnitude < 0.01 then
		flat = Vector3.new(0, 0, -1)
	end
	local bob = math.sin(phase or 0) * 0.045
	model:PivotTo(CFrame.lookAt(base + Vector3.new(0, bob, 0), base + Vector3.new(0, bob, 0) + flat.Unit))
end

local function drawOptionalEntities(collection, seen, phase)
	if type(collection) ~= "table" then
		return
	end
	for index, entity in ipairs(collection) do
		if type(entity) == "table" then
			local key = tostring(entity.id or index)
			seen[key] = true
			local model = ensureEntity(key, entity, index + 1)
			moveModel(model, entity, phase + index)
		end
	end
end

function EntityView.init(parent)
	if root then
		root:Destroy()
	end
	root = Instance.new("Folder")
	root.Name = "FallGuysEntities"
	root.Parent = parent or Workspace
	models = {}
	extras = {}
	return root
end

function EntityView.update(state, _dt)
	if not root then
		EntityView.init()
	end
	state = state or {}
	local player = state.player or state.character
	local seen = {}
	local phase = 0
	if type(player) == "table" then
		phase = player.time or 0
		local playerModel = ensureEntity("player", player, 1)
		moveModel(playerModel, player, phase * 9)
		seen.player = true
	end
	drawOptionalEntities(state.rivals, seen, phase * 8)
	for key, model in pairs(models) do
		if not seen[key] then
			model:Destroy()
			models[key] = nil
		end
	end
	local transient = state.entities or {}
	local seenExtras = {}
	if type(transient) == "table" then
		for index, entity in ipairs(transient) do
			local key = tostring(entity.id or ("extra-" .. index))
			seenExtras[key] = true
			local part = extras[key]
			if not part or not part.Parent then
				part = makePart(
					root,
					entity.name or "TransientObstacle",
					entity.size or Vector3.new(3, 3, 3),
					getColor(entity.color, index + 2)
				)
				extras[key] = part
			end
			part.Position = entityPosition(entity)
		end
	end
	for key, part in pairs(extras) do
		if not seenExtras[key] then
			part:Destroy()
			extras[key] = nil
		end
	end
end

function EntityView.destroy()
	if root then
		root:Destroy()
	end
	root = nil
	table.clear(models)
	table.clear(extras)
end

return EntityView
