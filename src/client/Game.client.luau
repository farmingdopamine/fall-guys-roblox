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

local level = if type(LevelData) == "table" and #LevelData > 0 then LevelData[1] else LevelData

local state = Simulation.createState(level, Config)
local world = WorldView.init(level, Config)
EntityView.init(world)
local audio = Audio.new()
local input = Input.new()
local hud
local previousStatus = state.status
local jumpWasHeld = false
local diveWasHeld = false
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
	if frameInput.jump and not jumpWasHeld then
		audio:play("jump")
	end
	if frameInput.dive and not diveWasHeld then
		audio:play("dive")
	end
	jumpWasHeld = frameInput.jump
	diveWasHeld = frameInput.dive
	Simulation.update(state, math.min(dt, Config.Physics.MaxDelta or dt), frameInput, level, Config)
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
		if event.kind == "dead" then
			audio:play("fall")
		elseif event.kind == "won" then
			audio:play("finish")
		elseif event.kind == "checkpoint" then
			audio:play("checkpoint")
		elseif event.kind == "restart" or event.kind == "respawn" then
			audio:play("restart")
		elseif event.kind == "hit" then
			audio:play("hit")
		end
	end
	if state.status ~= previousStatus then
		if state.status == "paused" then
			audio:play("pause")
		elseif state.status == "playing" and previousStatus == "paused" then
			audio:play("resume")
		end
		previousStatus = state.status
	end
end)
