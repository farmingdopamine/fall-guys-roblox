-- Unified keyboard, mouse, touch and gamepad input.
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Input = {}
Input.__index = Input

local DEADZONE = 0.18

local function deadzone(value)
	if math.abs(value) < DEADZONE then
		return 0
	end
	return math.clamp(value, -1, 1)
end

function Input.new()
	local self = setmetatable({
		keys = {},
		jumpHeld = false,
		diveHeld = false,
		jumpTap = false,
		diveTap = false,
		restartTap = false,
		pauseTap = false,
		stick = Vector2.zero,
		touchMove = Vector2.zero,
		connections = {},
		buttons = {},
	}, Input)

	table.insert(
		self.connections,
		UserInputService.InputBegan:Connect(function(input, processed)
			if processed then
				return
			end
			local key = input.KeyCode
			if key == Enum.KeyCode.W or key == Enum.KeyCode.Up then
				self.keys.forward = true
			elseif key == Enum.KeyCode.S or key == Enum.KeyCode.Down then
				self.keys.back = true
			elseif key == Enum.KeyCode.A or key == Enum.KeyCode.Left then
				self.keys.left = true
			elseif key == Enum.KeyCode.D or key == Enum.KeyCode.Right then
				self.keys.right = true
			elseif
				key == Enum.KeyCode.Space
				or key == Enum.KeyCode.ButtonA
				or input.UserInputType == Enum.UserInputType.MouseButton2
			then
				self.jumpHeld = true
				self.jumpTap = true
			elseif
				key == Enum.KeyCode.LeftShift
				or key == Enum.KeyCode.RightShift
				or key == Enum.KeyCode.ButtonX
				or input.UserInputType == Enum.UserInputType.MouseButton1
			then
				self.diveHeld = true
				self.diveTap = true
			elseif key == Enum.KeyCode.R or key == Enum.KeyCode.ButtonY then
				self.restartTap = true
			elseif key == Enum.KeyCode.P or key == Enum.KeyCode.ButtonStart then
				self.pauseTap = true
			end
		end)
	)

	table.insert(
		self.connections,
		UserInputService.InputEnded:Connect(function(input)
			local key = input.KeyCode
			if key == Enum.KeyCode.W or key == Enum.KeyCode.Up then
				self.keys.forward = false
			elseif key == Enum.KeyCode.S or key == Enum.KeyCode.Down then
				self.keys.back = false
			elseif key == Enum.KeyCode.A or key == Enum.KeyCode.Left then
				self.keys.left = false
			elseif key == Enum.KeyCode.D or key == Enum.KeyCode.Right then
				self.keys.right = false
			elseif
				key == Enum.KeyCode.Space
				or key == Enum.KeyCode.ButtonA
				or input.UserInputType == Enum.UserInputType.MouseButton2
			then
				self.jumpHeld = false
			elseif
				key == Enum.KeyCode.LeftShift
				or key == Enum.KeyCode.RightShift
				or key == Enum.KeyCode.ButtonX
				or input.UserInputType == Enum.UserInputType.MouseButton1
			then
				self.diveHeld = false
			end
		end)
	)

	table.insert(
		self.connections,
		UserInputService.InputChanged:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.Gamepad1 and input.KeyCode == Enum.KeyCode.Thumbstick1 then
				self.stick = Vector2.new(deadzone(input.Position.X), deadzone(input.Position.Y))
			end
		end)
	)
	table.insert(
		self.connections,
		UserInputService.GamepadDisconnected:Connect(function()
			self.stick = Vector2.zero
		end)
	)

	if UserInputService.TouchEnabled then
		self:createTouchControls()
	end
	return self
end

function Input:createTouchControls()
	local gui = Instance.new("ScreenGui")
	gui.Name = "FallGuysTouchControls"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 20
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	self.gui = gui

	local pad = Instance.new("Frame")
	pad.Name = "MovePad"
	pad.Active = true
	pad.AnchorPoint = Vector2.new(0, 1)
	pad.Position = UDim2.new(0, 26, 1, -30)
	pad.Size = UDim2.fromOffset(148, 148)
	pad.BackgroundColor3 = Color3.fromRGB(23, 29, 53)
	pad.BackgroundTransparency = 0.32
	pad.BorderSizePixel = 0
	pad.Parent = gui
	Instance.new("UICorner", pad).CornerRadius = UDim.new(1, 0)
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(255, 255, 255)
	stroke.Transparency = 0.55
	stroke.Thickness = 2
	stroke.Parent = pad

	local knob = Instance.new("Frame")
	knob.Name = "Thumb"
	knob.AnchorPoint = Vector2.new(0.5, 0.5)
	knob.Position = UDim2.fromScale(0.5, 0.5)
	knob.Size = UDim2.fromOffset(58, 58)
	knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	knob.BackgroundTransparency = 0.12
	knob.BorderSizePixel = 0
	knob.Parent = pad
	Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)

	local function placeTouch(input)
		local center = pad.AbsolutePosition + pad.AbsoluteSize / 2
		local delta = Vector2.new(input.Position.X, input.Position.Y) - center
		local radius = pad.AbsoluteSize.X * 0.34
		if delta.Magnitude > radius then
			delta = delta.Unit * radius
		end
		self.touchMove = Vector2.new(delta.X / radius, -delta.Y / radius)
		knob.Position = UDim2.new(0.5, delta.X, 0.5, delta.Y)
	end

	table.insert(
		self.connections,
		pad.InputBegan:Connect(function(input)
			if
				input.UserInputType == Enum.UserInputType.Touch
				or input.UserInputType == Enum.UserInputType.MouseButton1
			then
				self.padInput = input
				placeTouch(input)
			end
		end)
	)
	table.insert(
		self.connections,
		UserInputService.InputChanged:Connect(function(input)
			if self.padInput and input == self.padInput then
				placeTouch(input)
			end
		end)
	)
	table.insert(
		self.connections,
		UserInputService.InputEnded:Connect(function(input)
			if input == self.padInput then
				self.padInput = nil
				self.touchMove = Vector2.zero
				knob.Position = UDim2.fromScale(0.5, 0.5)
			end
		end)
	)

	local function makeButton(label, right, bottom, color, callback)
		local button = Instance.new("TextButton")
		button.Name = label .. "Button"
		button.AnchorPoint = Vector2.new(1, 1)
		button.Position = UDim2.new(1, right, 1, bottom)
		button.Size = UDim2.fromOffset(78, 78)
		button.BackgroundColor3 = color
		button.BackgroundTransparency = 0.08
		button.Text = label
		button.TextColor3 = Color3.new(1, 1, 1)
		button.TextSize = 15
		button.Font = Enum.Font.GothamBold
		button.AutoButtonColor = true
		button.Parent = gui
		Instance.new("UICorner", button).CornerRadius = UDim.new(1, 0)
		local edge = Instance.new("UIStroke")
		edge.Color = Color3.new(1, 1, 1)
		edge.Transparency = 0.72
		edge.Thickness = 2
		edge.Parent = button
		button.Activated:Connect(callback)
		return button
	end

	self.buttons.jump = makeButton("JUMP", -28, -34, Color3.fromRGB(255, 177, 66), function()
		self.jumpTap = true
		self.jumpHeld = true
		task.defer(function()
			self.jumpHeld = false
		end)
	end)
	self.buttons.dive = makeButton("DIVE", -118, -96, Color3.fromRGB(80, 190, 255), function()
		self.diveTap = true
		self.diveHeld = true
		task.defer(function()
			self.diveHeld = false
		end)
	end)
end

function Input:read()
	local keys = self.keys
	local moveX = (keys.right and 1 or 0) - (keys.left and 1 or 0) + self.stick.X + self.touchMove.X
	local moveZ = (keys.back and 1 or 0) - (keys.forward and 1 or 0) - self.stick.Y - self.touchMove.Y
	local magnitude = math.sqrt(moveX * moveX + moveZ * moveZ)
	if magnitude > 1 then
		moveX, moveZ = moveX / magnitude, moveZ / magnitude
	end
	local result = {
		moveX = math.clamp(moveX, -1, 1),
		moveZ = math.clamp(moveZ, -1, 1),
		jump = self.jumpHeld or self.jumpTap,
		dive = self.diveHeld or self.diveTap,
		restart = self.restartTap,
		pause = self.pauseTap,
	}
	self.jumpTap, self.diveTap, self.restartTap, self.pauseTap = false, false, false, false
	return result
end

function Input:destroy()
	for _, connection in ipairs(self.connections) do
		connection:Disconnect()
	end
	table.clear(self.connections)
	if self.gui then
		self.gui:Destroy()
		self.gui = nil
	end
end

return Input
