-- Client composition root: simulation owns rules; views own presentation.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local shared = ReplicatedStorage:WaitForChild("Shared")
local client = script.Parent

local Config = require(shared:WaitForChild("Config"))
local LevelData = require(shared:WaitForChild("LevelData"))
local Simulation = require(shared:WaitForChild("Simulation"))
local WorldView = require(client:WaitForChild("WorldView"))
local EntityView = require(client:WaitForChild("EntityView"))
local HudView = require(client:WaitForChild("HudView"))
local Input = require(client:WaitForChild("Input"))
local Audio = require(client:WaitForChild("Audio"))

local courses = if type(LevelData) == "table" and #LevelData > 0 then LevelData else { LevelData }
local courseIndex = 1
local level = courses[courseIndex]

local state = Simulation.createState(level, Config)
local world = WorldView.init(level, Config)
EntityView.init(world)
local audio = Audio.new()
local input = Input.new()
local hud
local pendingRestart = false
local pendingPause = false
local alive = true

hud = HudView.new(player:WaitForChild("PlayerGui"), {
	onRestart = function()
		pendingRestart = true
	end,
	onPause = function()
		pendingPause = true
	end,
})

local function loadCourse(index)
	courseIndex = ((index - 1) % #courses) + 1
	level = courses[courseIndex]
	state = Simulation.createState(level, Config)
	world = WorldView.init(level, Config)
	EntityView.init(world)
end

local function destroy()
	if not alive then
		return
	end
	alive = false
	input:destroy()
	hud:destroy()
	audio:destroy()
	RunService:UnbindFromRenderStep("FallGuysClient")
	EntityView.destroy()
	WorldView.destroy()
end

player.AncestryChanged:Connect(function(_, parent)
	if parent == nil then
		destroy()
	end
end)

RunService:BindToRenderStep("FallGuysClient", Enum.RenderPriority.Camera.Value + 1, function(dt)
	if not alive then
		return
	end

	local frameInput = input:read()
	frameInput.restart = frameInput.restart or pendingRestart
	frameInput.pause = frameInput.pause or pendingPause
	pendingRestart, pendingPause = false, false
	Simulation.update(state, dt, frameInput, level, Config)
	local character = state.player
	if character then
		character.position = Vector3.new(character.x or 0, character.y or 0, character.z or 0)
		character.facing = Vector3.new(character.facingX or 0, 0, character.facingZ or -1)
	end

	local frameDt = math.min(dt, Config.Physics.MaxDelta or dt)
	WorldView.update(state, frameDt)
	EntityView.update(state, frameDt)
	hud:update(state, level, frameDt)

	for _, event in ipairs(state.events or {}) do
		local kind = event.kind
		if kind == "jump" then
			audio:play("jump")
		elseif kind == "dive" then
			audio:play("dive")
		elseif kind == "land" then
			audio:play("land")
		elseif kind == "falling" then
			audio:play("fall")
		elseif kind == "dead" then
			audio:play("wipeout")
		elseif kind == "won" then
			audio:play("finish")
			task.delay(2, function()
				if alive then
					loadCourse(courseIndex + 1)
				end
			end)
		elseif kind == "checkpoint" then
			audio:play("checkpoint")
		elseif kind == "restart" or kind == "respawn" then
			audio:play("restart")
		elseif kind == "hit" then
			audio:play("hit", event.object)
		elseif kind == "pause" then
			audio:play("pause")
		elseif kind == "resume" then
			audio:play("resume")
		end
	end
	audio:setState(state.status)
end)
