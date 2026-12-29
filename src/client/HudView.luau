-- Polished, resolution-independent progress HUD and match-state panels.
local HudView = {}
HudView.__index = HudView
local UserInputService = game:GetService("UserInputService")

local INK = Color3.fromRGB(29, 35, 62)
local WHITE = Color3.fromRGB(255, 255, 255)
local CYAN = Color3.fromRGB(91, 214, 255)
local GOLD = Color3.fromRGB(255, 203, 94)

local function rounded(parent, name, size, position, color, transparency, radius)
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.Size = size
	frame.Position = position
	frame.BackgroundColor3 = color
	frame.BackgroundTransparency = transparency or 0
	frame.BorderSizePixel = 0
	frame.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius or 18)
	corner.Parent = frame
	return frame
end

local function label(parent, name, text, size, position, fontSize, color, font, alignment)
	local item = Instance.new("TextLabel")
	item.Name = name
	item.Size = size
	item.Position = position
	item.BackgroundTransparency = 1
	item.Text = text
	item.TextColor3 = color or WHITE
	item.TextSize = fontSize
	item.Font = font or Enum.Font.GothamBold
	item.TextXAlignment = alignment or Enum.TextXAlignment.Left
	item.TextYAlignment = Enum.TextYAlignment.Center
	item.Parent = parent
	return item
end

local function button(parent, name, text, size, position, color)
	local item = Instance.new("TextButton")
	item.Name = name
	item.Size = size
	item.Position = position
	item.BackgroundColor3 = color
	item.BorderSizePixel = 0
	item.AutoButtonColor = true
	item.Text = text
	item.TextColor3 = WHITE
	item.TextSize = 15
	item.Font = Enum.Font.GothamBold
	item.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 13)
	corner.Parent = item
	return item
end

local function getProgress(state, level)
	local candidate = state.progress or state.courseProgress or state.fraction
	if type(candidate) == "number" then
		return math.clamp(candidate, 0, 1)
	end
	local player = state.player or state.character
	local position = player and (player.position or player.Position)
	local startPoint = level and (level.start or level.startPosition)
	local finishPoint = level and (level.finish or level.finishPosition)
	if typeof(position) == "Vector3" and typeof(startPoint) == "Vector3" and typeof(finishPoint) == "Vector3" then
		local path = finishPoint - startPoint
		if path.Magnitude > 0 then
			return math.clamp((position - startPoint):Dot(path.Unit) / path.Magnitude, 0, 1)
		end
	end
	return 0
end

function HudView.new(playerGui, callbacks)
	local self = setmetatable({ callbacks = callbacks or {}, elapsed = 0 }, HudView)
	local gui = Instance.new("ScreenGui")
	gui.Name = "FallGuysHUD"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 10
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui
	self.gui = gui

	local top = rounded(gui, "TopPanel", UDim2.new(0.84, 0, 0, 82), UDim2.new(0.08, 0, 0, 24), INK, 0.08, 24)
	local topConstraint = Instance.new("UISizeConstraint")
	topConstraint.MinSize = Vector2.new(290, 0)
	topConstraint.MaxSize = Vector2.new(440, math.huge)
	topConstraint.Parent = top
	local topStroke = Instance.new("UIStroke")
	topStroke.Color = Color3.fromRGB(255, 255, 255)
	topStroke.Transparency = 0.78
	topStroke.Thickness = 1.5
	topStroke.Parent = top
	local topGradient = Instance.new("UIGradient")
	topGradient.Color = ColorSequence.new(Color3.fromRGB(51, 62, 105), Color3.fromRGB(34, 41, 76))
	topGradient.Rotation = 0
	topGradient.Parent = top

	label(
		top,
		"RoundEyebrow",
		"OBSTACLE COURSE  •  SOLO RUN",
		UDim2.new(1, -40, 0, 20),
		UDim2.new(0, 20, 0, 11),
		10,
		CYAN
	)
	self.progressText =
		label(top, "ProgressText", "0% COMPLETE", UDim2.new(0.5, -24, 0, 25), UDim2.new(0, 20, 0, 31), 17, WHITE)
	self.progressText.TextXAlignment = Enum.TextXAlignment.Left
	self.checkpointText = label(
		top,
		"CheckpointText",
		"CHECKPOINT 01",
		UDim2.new(0.5, -18, 0, 22),
		UDim2.new(0.5, 0, 0, 34),
		11,
		GOLD,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Right
	)
	local track = rounded(
		top,
		"ProgressTrack",
		UDim2.new(1, -40, 0, 7),
		UDim2.new(0, 20, 1, -16),
		Color3.fromRGB(18, 23, 43),
		0,
		4
	)
	self.progressFill = rounded(track, "ProgressFill", UDim2.fromScale(0, 1), UDim2.fromScale(0, 0), CYAN, 0, 4)
	local fillGradient = Instance.new("UIGradient")
	fillGradient.Color = ColorSequence.new(Color3.fromRGB(73, 221, 255), Color3.fromRGB(104, 255, 197))
	fillGradient.Parent = self.progressFill

	local controls = rounded(gui, "ControlLegend", UDim2.new(0, 250, 0, 42), UDim2.new(0, 24, 1, -24), INK, 0.14, 14)
	controls.Visible = not UserInputService.TouchEnabled
	label(
		controls,
		"Legend",
		"WASD  MOVE     SPACE  JUMP     SHIFT  DIVE",
		UDim2.new(1, -24, 1, 0),
		UDim2.new(0, 12, 0, 0),
		10,
		Color3.fromRGB(219, 228, 255),
		Enum.Font.GothamBold
	)
	self.pauseButton = button(gui, "PauseButton", "Ⅱ", UDim2.fromOffset(48, 48), UDim2.new(1, -72, 0, 28), INK)
	local pauseStroke = Instance.new("UIStroke")
	pauseStroke.Color = Color3.fromRGB(255, 255, 255)
	pauseStroke.Transparency = 0.78
	pauseStroke.Thickness = 1
	pauseStroke.Parent = self.pauseButton
	self.pauseButton.Activated:Connect(function()
		if self.callbacks.onPause then
			self.callbacks.onPause()
		end
	end)

	local overlay = Instance.new("Frame")
	overlay.Name = "StateOverlay"
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundColor3 = Color3.fromRGB(13, 17, 34)
	overlay.BackgroundTransparency = 0.3
	overlay.Visible = false
	overlay.Parent = gui
	self.overlay = overlay
	local card = rounded(
		overlay,
		"StateCard",
		UDim2.new(0, 360, 0, 250),
		UDim2.new(0.5, -180, 0.5, -125),
		Color3.fromRGB(36, 44, 78),
		0,
		26
	)
	local cardStroke = Instance.new("UIStroke")
	cardStroke.Color = Color3.fromRGB(255, 255, 255)
	cardStroke.Transparency = 0.75
	cardStroke.Thickness = 1.5
	cardStroke.Parent = card
	self.overlayEyebrow =
		label(card, "StateEyebrow", "RACE STATUS", UDim2.new(1, -52, 0, 20), UDim2.new(0, 26, 0, 27), 10, CYAN)
	self.overlayTitle =
		label(card, "StateTitle", "PAUSED", UDim2.new(1, -52, 0, 48), UDim2.new(0, 26, 0, 53), 32, WHITE)
	self.overlayBody = label(
		card,
		"StateBody",
		"Catch your breath. The finish line is waiting.",
		UDim2.new(1, -52, 0, 38),
		UDim2.new(0, 26, 0, 105),
		14,
		Color3.fromRGB(209, 218, 245),
		Enum.Font.GothamMedium
	)
	self.actionButton = button(
		card,
		"PrimaryAction",
		"KEEP GOING",
		UDim2.new(1, -52, 0, 48),
		UDim2.new(0, 26, 1, -72),
		Color3.fromRGB(74, 178, 233)
	)
	self.actionButton.Activated:Connect(function()
		if self.overlayMode == "paused" and self.callbacks.onPause then
			self.callbacks.onPause()
		elseif self.callbacks.onRestart then
			self.callbacks.onRestart()
		end
	end)
	return self
end

function HudView:update(state, level, dt)
	if (state.status or "playing") == "playing" then
		self.elapsed += dt or 0
	end
	local progress = getProgress(state, level)
	self.progressText.Text = ("%d%% COMPLETE"):format(math.floor(progress * 100 + 0.5))
	self.progressFill.Size = UDim2.fromScale(progress, 1)
	local checkpoint = tonumber(state.checkpoint) or 0
	local checkpointTotal = level and level.checkpoints and #level.checkpoints or 0
	self.checkpointText.Text = ("CHECKPOINT %d/%d"):format(checkpoint, checkpointTotal)

	local status = state.status or "playing"
	self.overlay.Visible = status ~= "playing"
	self.overlayMode = status
	if status == "paused" then
		self.overlayEyebrow.Text = "TAKE YOUR TIME"
		self.overlayTitle.Text = "PAUSED"
		self.overlayBody.Text = "Catch your breath. The finish line is waiting."
		self.actionButton.Text = "KEEP GOING"
	elseif status == "dead" then
		self.overlayEyebrow.Text = "WHOOPS!"
		self.overlayTitle.Text = "WIPEOUT"
		self.overlayBody.Text = "That course got the better of you. Ready for another run?"
		self.actionButton.Text = "TRY AGAIN"
	elseif status == "won" then
		self.overlayEyebrow.Text = "YOU MADE IT!"
		self.overlayTitle.Text = "CROWNED!"
		local finishTime = state.time or self.elapsed
		self.overlayBody.Text = ("Finish time  %02d:%02d"):format(
			math.floor(finishTime / 60),
			math.floor(finishTime % 60)
		)
		self.actionButton.Text = "RACE AGAIN"
	end
end

function HudView:destroy()
	if self.gui then
		self.gui:Destroy()
		self.gui = nil
	end
end

return HudView
