--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)

type SerializedFrame = Config.SerializedFrame
type SerializedShot = Config.SerializedShot
type SerializedClip = Config.SerializedClip

type RawFrame = {
	t: number,
	rootCFrame: CFrame,
	headPos: Vector3,
	lookVector: Vector3,
}

type RawShot = {
	t: number,
	muzzle: Vector3,
	impact: Vector3,
}

type RecentAim = {
	dir: Vector3,
	expiresAt: number,
}

local ReplayRecorder = {}
local started = false
local roundStateRef: Instance? = nil
local frameBuffers: { [Player]: { RawFrame } } = {}
local shotBuffers: { [Player]: { RawShot } } = {}
local recentAims: { [Player]: RecentAim } = {}
local latestClips: { [number]: SerializedClip } = {}
local characterConnections: { [Player]: RBXScriptConnection } = {}

local function clearLiveBuffers(player: Player)
	frameBuffers[player] = nil
	shotBuffers[player] = nil
	recentAims[player] = nil
end

local function samplePlayerFrame(player: Player, now: number)
	if player.Parent ~= Players then
		return
	end
	local character = player.Character
	if not character then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end
	local head = character:FindFirstChild("Head")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not head or not head:IsA("BasePart") or not root or not root:IsA("BasePart") then
		return
	end

	local lookVector = head.CFrame.LookVector
	local aim = recentAims[player]
	if aim then
		if now <= aim.expiresAt then
			lookVector = aim.dir
		else
			recentAims[player] = nil
		end
	end

	local buf = frameBuffers[player]
	if not buf then
		buf = {}
		frameBuffers[player] = buf
	end

	if #buf > 0 and now <= buf[#buf].t then
		local last = buf[#buf]
		last.rootCFrame = root.CFrame
		last.headPos = head.Position
		last.lookVector = lookVector
	else
		table.insert(buf, {
			t = now,
			rootCFrame = root.CFrame,
			headPos = head.Position,
			lookVector = lookVector,
		})
	end

	while #buf > Config.KillcamMaxFrames or (#buf > 1 and now - buf[1].t > Config.KillcamDuration) do
		table.remove(buf, 1)
	end
end

function ReplayRecorder.RecordShot(player: Player, aimDirection: Vector3, muzzle: Vector3, impact: Vector3)
	local now = time()
	local dir = if aimDirection.Magnitude > 1e-4 then aimDirection.Unit else Vector3.new(0, 0, -1)
	recentAims[player] = {
		dir = dir,
		expiresAt = now + 0.25,
	}

	local shots = shotBuffers[player]
	if not shots then
		shots = {}
		shotBuffers[player] = shots
	end
	table.insert(shots, {
		t = now,
		muzzle = muzzle,
		impact = impact,
	})
	while #shots > 0 and now - shots[1].t > Config.KillcamDuration + 0.5 do
		table.remove(shots, 1)
	end
end

function ReplayRecorder.CaptureClip(player: Player): SerializedClip?
	local roundState = roundStateRef or ReplicatedStorage:FindFirstChild("RoundState")
	if roundState and roundState:GetAttribute("Phase") == "Firefight" then
		samplePlayerFrame(player, time())
	end

	local buf = frameBuffers[player]
	if not buf or #buf == 0 then
		return nil
	end

	local endTime = buf[#buf].t
	local minStartTime = endTime - Config.KillcamDuration
	local firstIndex = #buf + 1
	local count = 0
	for i = #buf, 1, -1 do
		if buf[i].t < minStartTime then
			break
		end
		firstIndex = i
		count += 1
		if count >= Config.KillcamMaxFrames then
			break
		end
	end

	if count == 0 then
		return nil
	end

	local startTime = buf[firstIndex].t
	local frames: { SerializedFrame } = table.create(count)
	for i = firstIndex, #buf do
		local frame = buf[i]
		table.insert(frames, {
			dt = frame.t - startTime,
			rootCFrame = frame.rootCFrame,
			headPos = frame.headPos,
			lookVector = frame.lookVector,
		})
	end

	local shots: { SerializedShot } = {}
	local rawShots = shotBuffers[player]
	if rawShots then
		for _, shot in rawShots do
			if shot.t >= startTime and shot.t <= endTime then
				table.insert(shots, {
					dt = shot.t - startTime,
					muzzle = shot.muzzle,
					impact = shot.impact,
				})
			end
		end
	end

	local clip: SerializedClip = {
		suspectUserId = player.UserId,
		suspectName = player.Name,
		duration = math.max(0, endTime - startTime),
		frames = frames,
		shots = shots,
	}
	latestClips[player.UserId] = clip
	return clip
end

function ReplayRecorder.PinSuspectClip(userId: number)
	if latestClips[userId] ~= nil then
		return
	end
	local player = Players:GetPlayerByUserId(userId)
	if player then
		ReplayRecorder.CaptureClip(player)
	end
end

function ReplayRecorder.GetSuspectClip(userId: number): SerializedClip?
	local existing = latestClips[userId]
	if existing then
		return existing
	end
	local player = Players:GetPlayerByUserId(userId)
	if player then
		return ReplayRecorder.CaptureClip(player)
	end
	return nil
end

function ReplayRecorder.HasClip(userId: number): boolean
	if latestClips[userId] ~= nil then
		return true
	end
	local player = Players:GetPlayerByUserId(userId)
	if player then
		local buf = frameBuffers[player]
		return buf ~= nil and #buf >= 1
	end
	return false
end

function ReplayRecorder.Start()
	if started then
		return
	end
	started = true

	local roundState = ReplicatedStorage:WaitForChild("RoundState")
	roundStateRef = roundState
	local sampleInterval = 1 / Config.KillcamSampleHz
	local accumulator = 0

	local function setupPlayer(player: Player)
		characterConnections[player] = player.CharacterAdded:Connect(function()
			clearLiveBuffers(player)
		end)
	end

	Players.PlayerAdded:Connect(setupPlayer)
	Players.PlayerRemoving:Connect(function(player)
		local connection = characterConnections[player]
		if connection then
			connection:Disconnect()
			characterConnections[player] = nil
		end
		clearLiveBuffers(player)
	end)
	for _, player in Players:GetPlayers() do
		setupPlayer(player)
	end

	roundState:GetAttributeChangedSignal("Phase"):Connect(function()
		local phase = roundState:GetAttribute("Phase")
		if phase == "Intermission" or phase == "Prep" then
			table.clear(frameBuffers)
			table.clear(shotBuffers)
			table.clear(recentAims)
			table.clear(latestClips)
			accumulator = 0
		end
	end)

	RunService.Heartbeat:Connect(function(dt: number)
		if roundState:GetAttribute("Phase") ~= "Firefight" then
			accumulator = 0
			return
		end

		accumulator += dt
		if accumulator < sampleInterval then
			return
		end
		accumulator %= sampleInterval

		local now = time()
		for _, player in Players:GetPlayers() do
			samplePlayerFrame(player, now)
		end
	end)
end

return ReplayRecorder
