local Config = {
	Physics = {
		Gravity = 32,
		JumpVelocity = 14,
		MoveSpeed = 10,
		DiveSpeed = 16,
		CharacterRadius = 0.75,
		MaxDelta = 0.05,
	},
	Camera = {
		Height = 34,
		OffsetZ = 24,
		FieldOfView = 55,
	},
	Colors = {
		Background = { 24, 28, 48 },
		Platform = { 80, 190, 255 },
		Hazard = { 255, 92, 122 },
		Checkpoint = { 102, 221, 151 },
		Finish = { 255, 209, 92 },
	},
}

return Config
