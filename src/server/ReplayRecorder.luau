--!strict

local Players = game:GetService("Players")
local ParticipationManager = require(script.Parent.ParticipationManager)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

type SerializedOpponent = Config.SerializedOpponent
type SerializedFrame = Config.SerializedFrame
type SerializedShot = Config.SerializedShot
type SerializedClip = Config.SerializedClip

type RawFrame = {
	t: number,
	rootCFrame: CFrame,
	headPos: Vector3,
	lookVector: Vector3,
	speed: number,
	airborne: boolean,
	nearbyOpponents: { SerializedOpponent },
}

type RawShot = {
	t: number,
	muzzle: Vector3,
	impact: Vector3,
	aimDir: Vector3,
	actualDir: Vector3,
	hit: boolean,
	headshot: boolean,
	redirectedDeg: number,
}

type OpponentCandidate = {
	distance: number,
	data: SerializedOpponent,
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
local pinnedEliminationClips: { [number]: SerializedClip } = {}
local characterConnections: { [Player]: RBXScriptConnection } = {}

local function clearLiveBuffers(player: Player)
	frameBuffers[player] = nil
	shotBuffers[player] = nil
	recentAims[player] = nil
end

local function collectNearbyOpponents(player: Player, originPos: Vector3): { SerializedOpponent }
	local candidates: { OpponentCandidate } = {}
	local maxRange = Config.KillcamOpponentRange

	local function tryAddModel(userId: number, model: Model)
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		if not humanoid or humanoid.Health <= 0 then
			return
		end
		local root = model:FindFirstChild("HumanoidRootPart")
		if not root or not root:IsA("BasePart") then
			return
		end
		local pos = root.Position
		local distance = (pos - originPos).Magnitude
		if distance > maxRange then
			return
		end
		local head = model:FindFirstChild("Head")
		local headPos = if head and head:IsA("BasePart") then head.Position else pos + Vector3.new(0, 1.5, 0)
		table.insert(candidates, {
			distance = distance,
			data = {
				userId = userId,
				pos = pos,
				headPos = headPos,
			},
		})
	end

	for _, other in Players:GetPlayers() do
		if other ~= player and other.Parent == Players and ParticipationManager.IsEligible(other) then
			local character = other.Character
			if character then
				tryAddModel(other.UserId, character)
			end
		end
	end

	if RunService:IsStudio() and #Players:GetPlayers() == 1 then
		local dummy = Workspace:FindFirstChild("TrainingDummy")
		if dummy and dummy:IsA("Model") then
			tryAddModel(0, dummy)
		end
	end

	if #candidates > 1 then
		table.sort(candidates, function(a: OpponentCandidate, b: OpponentCandidate): boolean
			return a.distance < b.distance
		end)
	end

	local count = math.min(#candidates, Config.KillcamMaxOpponentsPerFrame)
	local result: { SerializedOpponent } = table.create(count)
	for i = 1, count do
		result[i] = candidates[i].data
	end
	return result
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

	local vel = root.AssemblyLinearVelocity
	local speed = Vector3.new(vel.X, 0, vel.Z).Magnitude
	local humState = humanoid:GetState()
	local airborne = humState == Enum.HumanoidStateType.Freefall
		or humState == Enum.HumanoidStateType.Jumping
		or humanoid.FloorMaterial == Enum.Material.Air
	local nearbyOpponents = collectNearbyOpponents(player, root.Position)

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
		last.speed = speed
		last.airborne = airborne
		last.nearbyOpponents = nearbyOpponents
	else
		table.insert(buf, {
			t = now,
			rootCFrame = root.CFrame,
			headPos = head.Position,
			lookVector = lookVector,
			speed = speed,
			airborne = airborne,
			nearbyOpponents = nearbyOpponents,
		})
	end

	while #buf > Config.KillcamMaxFrames or (#buf > 1 and now - buf[1].t > Config.KillcamDuration) do
		table.remove(buf, 1)
	end
end

function ReplayRecorder.RecordShot(
	player: Player,
	aimDirection: Vector3,
	muzzle: Vector3,
	impact: Vector3,
	hit: boolean?,
	headshot: boolean?
)
	local now = time()
	local aimDir = if aimDirection.Magnitude > 1e-4 then aimDirection.Unit else Vector3.new(0, 0, -1)
	local delta = impact - muzzle
	local actualDir = if delta.Magnitude > 1e-4 then delta.Unit else aimDir
	local redirectedDeg = math.deg(math.acos(math.clamp(aimDir:Dot(actualDir), -1, 1)))
	local didHit = hit == true
	local didHeadshot = headshot == true

	recentAims[player] = {
		dir = aimDir,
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
		aimDir = aimDir,
		actualDir = actualDir,
		hit = didHit,
		headshot = didHeadshot,
		redirectedDeg = redirectedDeg,
	})
	while #shots > Config.KillcamMaxShots or (#shots > 0 and now - shots[1].t > Config.KillcamDuration + 0.5) do
		table.remove(shots, 1)
	end
end

local function buildClip(player: Player, isElimination: boolean): SerializedClip?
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
			speed = frame.speed,
			airborne = frame.airborne,
			nearbyOpponents = table.clone(frame.nearbyOpponents),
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
					aimDir = shot.aimDir,
					actualDir = shot.actualDir,
					hit = shot.hit,
					headshot = shot.headshot,
					redirectedDeg = shot.redirectedDeg,
				})
			end
		end
	end

	local clip: SerializedClip = {
		suspectUserId = player.UserId,
		suspectName = player.Name,
		duration = math.max(0, endTime - startTime),
		isEliminationClip = isElimination,
		frames = frames,
		shots = shots,
	}
	latestClips[player.UserId] = clip
	if isElimination then
		pinnedEliminationClips[player.UserId] = clip
	end
	return clip
end

function ReplayRecorder.CaptureClip(player: Player): SerializedClip?
	return buildClip(player, false)
end

function ReplayRecorder.CaptureEliminationClip(player: Player): SerializedClip?
	return buildClip(player, true)
end

function ReplayRecorder.PinSuspectClip(userId: number)
	if pinnedEliminationClips[userId] ~= nil or latestClips[userId] ~= nil then
		return
	end
	local player = Players:GetPlayerByUserId(userId)
	if player then
		ReplayRecorder.CaptureClip(player)
	end
end

function ReplayRecorder.GetSuspectClip(userId: number): SerializedClip?
	local pinned = pinnedEliminationClips[userId]
	if pinned then
		return pinned
	end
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
	if pinnedEliminationClips[userId] ~= nil or latestClips[userId] ~= nil then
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
			table.clear(pinnedEliminationClips)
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
			if ParticipationManager.IsEligible(player) then
				samplePlayerFrame(player, now)
			end
		end
	end)
end

return ReplayRecorder
