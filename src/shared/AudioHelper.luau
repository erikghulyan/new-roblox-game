--!strict

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

export type SoundPresetKey =
	"shot_pistol"
	| "shot_smg"
	| "shot_rifle"
	| "shot_sniper"
	| "headshot"
	| "buy"
	| "inject"
	| "spinbot"
	| "ghostPing"
	| "falseSignal"
	| "traceJam"
	| "burstDash"
	| "stabilizer"
	| "flashPulse"
	| "ban_slam"

type PresetSpec = {
	playbackSpeed: number,
	volume: number,
}

-- Verified built-in Roblox audio asset (zero ContentId load warnings in Studio).
local VERIFIED_ASSET_ID = "rbxasset://sounds/volume_slider.ogg"
local DEFAULT_SFX_VOLUME = 0.8

local PRESETS: { [string]: PresetSpec } = table.freeze({
	shot_pistol = table.freeze({ playbackSpeed = 0.95, volume = 0.45 }),
	shot_smg = table.freeze({ playbackSpeed = 1.28, volume = 0.32 }),
	shot_rifle = table.freeze({ playbackSpeed = 0.78, volume = 0.52 }),
	shot_sniper = table.freeze({ playbackSpeed = 0.46, volume = 0.75 }),
	headshot = table.freeze({ playbackSpeed = 1.75, volume = 0.85 }),
	buy = table.freeze({ playbackSpeed = 1.45, volume = 0.45 }),
	inject = table.freeze({ playbackSpeed = 1.95, volume = 0.42 }),
	spinbot = table.freeze({ playbackSpeed = 0.72, volume = 0.8 }),
	ghostPing = table.freeze({ playbackSpeed = 1.3, volume = 0.55 }),
	falseSignal = table.freeze({ playbackSpeed = 0.9, volume = 0.5 }),
	traceJam = table.freeze({ playbackSpeed = 1.65, volume = 0.6 }),
	burstDash = table.freeze({ playbackSpeed = 1.5, volume = 0.7 }),
	stabilizer = table.freeze({ playbackSpeed = 2.2, volume = 0.4 }),
	flashPulse = table.freeze({ playbackSpeed = 1.1, volume = 0.65 }),
	ban_slam = table.freeze({ playbackSpeed = 0.36, volume = 0.95 }),
})

local AudioHelper = {}
local initialized = false
local audioOutput: AudioDeviceOutput? = nil
local playersByPreset: { [string]: AudioPlayer } = {}

local function getVolumeScale(): number
	local localPlayer = Players.LocalPlayer
	if not localPlayer then
		return DEFAULT_SFX_VOLUME
	end
	local raw = localPlayer:GetAttribute("SettingSfxVolume")
	if typeof(raw) == "number" and raw == raw and math.abs(raw) < math.huge then
		return math.clamp(raw, 0, 1)
	end
	return DEFAULT_SFX_VOLUME
end

local function ensureInitialized()
	if initialized or not RunService:IsClient() then
		return
	end
	local localPlayer = Players.LocalPlayer
	if not localPlayer then
		return
	end
	initialized = true

	local container = localPlayer:FindFirstChild("SfxAudioContainer")
	if not container then
		container = Instance.new("Folder")
		container.Name = "SfxAudioContainer"
		container.Parent = localPlayer
	end

	local existingOutput = container:FindFirstChild("SfxDeviceOutput")
	local output: AudioDeviceOutput
	if existingOutput and existingOutput:IsA("AudioDeviceOutput") then
		output = existingOutput
	else
		output = Instance.new("AudioDeviceOutput")
		output.Name = "SfxDeviceOutput"
		output.Player = localPlayer
		output.Parent = container
	end
	audioOutput = output

	local toPreload: { Instance } = {}
	for key, spec in PRESETS do
		local playerName = "Sfx_" .. key
		local existing = container:FindFirstChild(playerName)
		local audioPlayer: AudioPlayer
		if existing and existing:IsA("AudioPlayer") then
			audioPlayer = existing
		else
			audioPlayer = Instance.new("AudioPlayer")
			audioPlayer.Name = playerName
			audioPlayer.Asset = VERIFIED_ASSET_ID
			audioPlayer.PlaybackSpeed = spec.playbackSpeed
			audioPlayer.Volume = spec.volume
			audioPlayer.Looping = false
			audioPlayer.Parent = container

			local wire = Instance.new("Wire")
			wire.Name = "Wire_" .. key
			wire.SourceInstance = audioPlayer
			wire.TargetInstance = output
			wire.Parent = container
		end
		playersByPreset[key] = audioPlayer
		table.insert(toPreload, audioPlayer)
	end

	task.spawn(function()
		pcall(ContentProvider.PreloadAsync, ContentProvider, toPreload)
	end)
end

function AudioHelper.Play(presetKey: string)
	if not RunService:IsClient() then
		return
	end
	local spec = PRESETS[presetKey]
	if not spec then
		return
	end
	ensureInitialized()
	local audioPlayer = playersByPreset[presetKey]
	if not audioPlayer or not audioOutput then
		return
	end
	local finalVolume = spec.volume * getVolumeScale()
	if finalVolume <= 0.001 then
		return
	end
	if not audioPlayer.IsReady then
		return
	end
	audioPlayer.PlaybackSpeed = spec.playbackSpeed
	audioPlayer.Volume = finalVolume
	audioPlayer.TimePosition = 0
	audioPlayer:Play()
end

function AudioHelper.Preload()
	ensureInitialized()
end

return table.freeze({
	Play = AudioHelper.Play,
	Preload = AudioHelper.Preload,
	DefaultVolume = DEFAULT_SFX_VOLUME,
})
