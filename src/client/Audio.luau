-- Central sound routing for music and short gameplay cues.
local SoundService = game:GetService("SoundService")

local Audio = {}
Audio.__index = Audio

-- Supply approved Roblox audio asset IDs here when the project has uploaded audio.
-- Keeping IDs in one table makes it easy to swap cues without changing gameplay.
local SOUND_IDS = {
	music = "rbxasset://sounds/electronicpingshort.wav",
	jump = "rbxasset://sounds/action_jump.mp3",
	dive = "rbxasset://sounds/action_jump.mp3",
	land = "rbxasset://sounds/uuhhh.mp3",
	hit = "rbxasset://sounds/uuhhh.mp3",
	checkpoint = "rbxasset://sounds/electronicpingshort.wav",
	finish = "rbxasset://sounds/victory.wav",
	fall = "rbxasset://sounds/uuhhh.mp3",
	wipeout = "rbxasset://sounds/victory.wav",
	restart = "rbxasset://sounds/button.wav",
	pause = "rbxasset://sounds/button.wav",
	resume = "rbxasset://sounds/button.wav",
}

local CUE_SETTINGS = {
	jump = { volume = 0.34, speed = 1.08 },
	dive = { volume = 0.38, speed = 0.92 },
	hit = { volume = 0.32, speed = 0.98 },
	checkpoint = { volume = 0.48, speed = 1.12 },
	finish = { volume = 0.58, speed = 1 },
	fall = { volume = 0.42, speed = 0.84 },
	land = { volume = 0.4, speed = 0.9 },
	wipeout = { volume = 0.55, speed = 0.85 },
	restart = { volume = 0.32, speed = 1 },
	pause = { volume = 0.24, speed = 0.94 },
	resume = { volume = 0.24, speed = 1.08 },
}

function Audio.new()
	local self = setmetatable({ sounds = {}, destroyed = false }, Audio)
	local group = Instance.new("SoundGroup")
	group.Name = "FallGuysAudio"
	group.Volume = 0.8
	group.Parent = SoundService
	self.group = group
	for name, assetId in pairs(SOUND_IDS) do
		if assetId ~= "" then
			local sound = Instance.new("Sound")
			sound.Name = name
			sound.SoundId = assetId
			sound.SoundGroup = group
			local settings = CUE_SETTINGS[name]
			sound.Volume = settings and settings.volume or 0.22
			sound.PlaybackSpeed = settings and settings.speed or 1
			if name == "music" then
				sound.Looped = true
				sound.Volume = 0.16
			end
			sound.Parent = group
			self.sounds[name] = sound
		end
	end
	local music = self.sounds.music
	if music then
		music:Play()
	end
	return self
end

function Audio:play(name)
	if self.destroyed then
		return
	end
	local sound = self.sounds[name]
	if sound then
		if sound.IsPlaying then
			sound.TimePosition = 0
		end
		sound:Play()
	end
end

function Audio:setState(status)
	local music = self.sounds.music
	if not music then
		return
	end
	local volume = 0.16
	if status == "paused" then
		volume = 0.06
	elseif status == "dead" then
		volume = 0.08
	elseif status == "won" then
		volume = 0.04
	end
	music.Volume = volume
end

function Audio:destroy()
	if self.destroyed then
		return
	end
	self.destroyed = true
	for _, sound in pairs(self.sounds) do
		sound:Destroy()
	end
	table.clear(self.sounds)
	if self.group then
		self.group:Destroy()
		self.group = nil
	end
end

return Audio
