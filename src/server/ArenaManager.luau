--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local MapConfig = require(ReplicatedStorage.Shared.MapConfig)
local ArenaLayouts = require(script.Parent.ArenaLayouts)
local ParticipationManager = require(script.Parent.ParticipationManager)
local GameModeManager = require(script.Parent.GameModeManager)
local ModeConfig = require(ReplicatedStorage.Shared.ModeConfig)

local ArenaManager = {}

local started = false
local soloRotationIndex = 0
local rng = Random.new()
local lastUsedAt: { [number]: number } = {}
local protectedUntil: { [Player]: number } = {}
local protectionTokens: { [Player]: number } = {}
local protectionHighlights: { [Player]: Highlight } = {}
local activeMap = MapConfig.Maps[1]

local ARENA_CENTER_LOOK = Vector3.new(0, 3.5, 0)

type SpawnSpec = {
	name: string,
	position: Vector3,
}

type PartSpec = {
	name: string,
	size: Vector3,
	position: Vector3,
	color: Color3,
	material: Enum.Material,
}

type OpponentInfo = {
	rootPos: Vector3,
	eyePos: Vector3,
	isOpponent: boolean,
}

local SPAWN_SPECS: { SpawnSpec } = {
	{ name = "Spawn_1", position = Vector3.new(-26, 3.5, -68) },
	{ name = "Spawn_2", position = Vector3.new(26, 3.5, -68) },
	{ name = "Spawn_3", position = Vector3.new(-26, 3.5, 68) },
	{ name = "Spawn_4", position = Vector3.new(26, 3.5, 68) },
	{ name = "Spawn_5", position = Vector3.new(-68, 3.5, -26) },
	{ name = "Spawn_6", position = Vector3.new(-68, 3.5, 26) },
	{ name = "Spawn_7", position = Vector3.new(68, 3.5, -26) },
	{ name = "Spawn_8", position = Vector3.new(68, 3.5, 26) },
	{ name = "Spawn_9", position = Vector3.new(-68, 3.5, -68) },
	{ name = "Spawn_10", position = Vector3.new(68, 3.5, 68) },
}

local WALL_COLOR = Color3.fromRGB(54, 60, 72)
local PILLAR_COLOR = Color3.fromRGB(68, 76, 90)
local COVER_COLOR = Color3.fromRGB(84, 92, 108)
local BAFFLE_COLOR = Color3.fromRGB(62, 70, 84)
local DIVIDER_COLOR = Color3.fromRGB(58, 65, 78)
local CRATE_PRIMARY_COLOR = Color3.fromRGB(116, 90, 62)
local CRATE_SECONDARY_COLOR = Color3.fromRGB(98, 76, 52)
local CRATE_TOP_COLOR = Color3.fromRGB(130, 102, 70)

local PERIMETER_SPECS: { PartSpec } = {
	{
		name = "WallNorth",
		size = Vector3.new(168, 20, 4),
		position = Vector3.new(0, 10, -82),
		color = WALL_COLOR,
		material = Enum.Material.Concrete,
	},
	{
		name = "WallSouth",
		size = Vector3.new(168, 20, 4),
		position = Vector3.new(0, 10, 82),
		color = WALL_COLOR,
		material = Enum.Material.Concrete,
	},
	{
		name = "WallWest",
		size = Vector3.new(4, 20, 160),
		position = Vector3.new(-82, 10, 0),
		color = WALL_COLOR,
		material = Enum.Material.Concrete,
	},
	{
		name = "WallEast",
		size = Vector3.new(4, 20, 160),
		position = Vector3.new(82, 10, 0),
		color = WALL_COLOR,
		material = Enum.Material.Concrete,
	},
}

local COVER_SPECS: { PartSpec } = {
	-- Mid Pillars (4 symmetric tall pillars framing center without blocking (0, 0, 0))
	{
		name = "MidPillarNW",
		size = Vector3.new(10, 12, 10),
		position = Vector3.new(-16, 6, -16),
		color = PILLAR_COLOR,
		material = Enum.Material.Concrete,
	},
	{
		name = "MidPillarNE",
		size = Vector3.new(10, 12, 10),
		position = Vector3.new(16, 6, -16),
		color = PILLAR_COLOR,
		material = Enum.Material.Concrete,
	},
	{
		name = "MidPillarSW",
		size = Vector3.new(10, 12, 10),
		position = Vector3.new(-16, 6, 16),
		color = PILLAR_COLOR,
		material = Enum.Material.Concrete,
	},
	{
		name = "MidPillarSE",
		size = Vector3.new(10, 12, 10),
		position = Vector3.new(16, 6, 16),
		color = PILLAR_COLOR,
		material = Enum.Material.Concrete,
	},
	-- Two Low Cover Lanes (chest-high peek cover across mid lanes, Height = 4)
	{
		name = "LowCoverNorth",
		size = Vector3.new(18, 4, 3),
		position = Vector3.new(0, 2, -28),
		color = COVER_COLOR,
		material = Enum.Material.SmoothPlastic,
	},
	{
		name = "LowCoverSouth",
		size = Vector3.new(18, 4, 3),
		position = Vector3.new(0, 2, 28),
		color = COVER_COLOR,
		material = Enum.Material.SmoothPlastic,
	},
	-- Two Side-Lane Pillars (Height = 11)
	{
		name = "SidePillarWest",
		size = Vector3.new(8, 11, 14),
		position = Vector3.new(-34, 5.5, 0),
		color = PILLAR_COLOR,
		material = Enum.Material.Concrete,
	},
	{
		name = "SidePillarEast",
		size = Vector3.new(8, 11, 14),
		position = Vector3.new(34, 5.5, 0),
		color = PILLAR_COLOR,
		material = Enum.Material.Concrete,
	},
	-- Perimeter Spawn Baffles (Height = 8, >14 studs clear in front of each spawn)
	{
		name = "SpawnBaffleN1",
		size = Vector3.new(12, 8, 4),
		position = Vector3.new(-26, 4, -48),
		color = BAFFLE_COLOR,
		material = Enum.Material.Concrete,
	},
	{
		name = "SpawnBaffleN2",
		size = Vector3.new(12, 8, 4),
		position = Vector3.new(26, 4, -48),
		color = BAFFLE_COLOR,
		material = Enum.Material.Concrete,
	},
	{
		name = "SpawnBaffleS1",
		size = Vector3.new(12, 8, 4),
		position = Vector3.new(-26, 4, 48),
		color = BAFFLE_COLOR,
		material = Enum.Material.Concrete,
	},
	{
		name = "SpawnBaffleS2",
		size = Vector3.new(12, 8, 4),
		position = Vector3.new(26, 4, 48),
		color = BAFFLE_COLOR,
		material = Enum.Material.Concrete,
	},
	{
		name = "SpawnBaffleW1",
		size = Vector3.new(4, 8, 12),
		position = Vector3.new(-48, 4, -26),
		color = BAFFLE_COLOR,
		material = Enum.Material.Concrete,
	},
	{
		name = "SpawnBaffleW2",
		size = Vector3.new(4, 8, 12),
		position = Vector3.new(-48, 4, 26),
		color = BAFFLE_COLOR,
		material = Enum.Material.Concrete,
	},
	{
		name = "SpawnBaffleE1",
		size = Vector3.new(4, 8, 12),
		position = Vector3.new(48, 4, -26),
		color = BAFFLE_COLOR,
		material = Enum.Material.Concrete,
	},
	{
		name = "SpawnBaffleE2",
		size = Vector3.new(4, 8, 12),
		position = Vector3.new(48, 4, 26),
		color = BAFFLE_COLOR,
		material = Enum.Material.Concrete,
	},
	-- Adjacent-Spawn Dividers (Height = 8)
	{
		name = "WallDividerN",
		size = Vector3.new(6, 8, 14),
		position = Vector3.new(0, 4, -68),
		color = DIVIDER_COLOR,
		material = Enum.Material.Concrete,
	},
	{
		name = "WallDividerS",
		size = Vector3.new(6, 8, 14),
		position = Vector3.new(0, 4, 68),
		color = DIVIDER_COLOR,
		material = Enum.Material.Concrete,
	},
	{
		name = "WallDividerW",
		size = Vector3.new(14, 8, 6),
		position = Vector3.new(-68, 4, 0),
		color = DIVIDER_COLOR,
		material = Enum.Material.Concrete,
	},
	{
		name = "WallDividerE",
		size = Vector3.new(14, 8, 6),
		position = Vector3.new(68, 4, 0),
		color = DIVIDER_COLOR,
		material = Enum.Material.Concrete,
	},
	-- Flanking Crates (4 diagonal corner clusters around (+/-48, 0, +/-48))
	-- NW Cluster
	{
		name = "CrateNW_Base",
		size = Vector3.new(8, 4.5, 8),
		position = Vector3.new(-48, 2.25, -48),
		color = CRATE_PRIMARY_COLOR,
		material = Enum.Material.WoodPlanks,
	},
	{
		name = "CrateNW_Top",
		size = Vector3.new(4.5, 2.5, 4.5),
		position = Vector3.new(-48, 5.75, -48),
		color = CRATE_TOP_COLOR,
		material = Enum.Material.WoodPlanks,
	},
	{
		name = "CrateNW_Side",
		size = Vector3.new(6, 4.5, 6),
		position = Vector3.new(-56, 2.25, -44),
		color = CRATE_SECONDARY_COLOR,
		material = Enum.Material.WoodPlanks,
	},
	-- NE Cluster
	{
		name = "CrateNE_Base",
		size = Vector3.new(8, 4.5, 8),
		position = Vector3.new(48, 2.25, -48),
		color = CRATE_PRIMARY_COLOR,
		material = Enum.Material.WoodPlanks,
	},
	{
		name = "CrateNE_Top",
		size = Vector3.new(4.5, 2.5, 4.5),
		position = Vector3.new(48, 5.75, -48),
		color = CRATE_TOP_COLOR,
		material = Enum.Material.WoodPlanks,
	},
	{
		name = "CrateNE_Side",
		size = Vector3.new(6, 4.5, 6),
		position = Vector3.new(56, 2.25, -44),
		color = CRATE_SECONDARY_COLOR,
		material = Enum.Material.WoodPlanks,
	},
	-- SW Cluster
	{
		name = "CrateSW_Base",
		size = Vector3.new(8, 4.5, 8),
		position = Vector3.new(-48, 2.25, 48),
		color = CRATE_PRIMARY_COLOR,
		material = Enum.Material.WoodPlanks,
	},
	{
		name = "CrateSW_Top",
		size = Vector3.new(4.5, 2.5, 4.5),
		position = Vector3.new(-48, 5.75, 48),
		color = CRATE_TOP_COLOR,
		material = Enum.Material.WoodPlanks,
	},
	{
		name = "CrateSW_Side",
		size = Vector3.new(6, 4.5, 6),
		position = Vector3.new(-56, 2.25, 44),
		color = CRATE_SECONDARY_COLOR,
		material = Enum.Material.WoodPlanks,
	},
	-- SE Cluster
	{
		name = "CrateSE_Base",
		size = Vector3.new(8, 4.5, 8),
		position = Vector3.new(48, 2.25, 48),
		color = CRATE_PRIMARY_COLOR,
		material = Enum.Material.WoodPlanks,
	},
	{
		name = "CrateSE_Top",
		size = Vector3.new(4.5, 2.5, 4.5),
		position = Vector3.new(48, 5.75, 48),
		color = CRATE_TOP_COLOR,
		material = Enum.Material.WoodPlanks,
	},
	{
		name = "CrateSE_Side",
		size = Vector3.new(6, 4.5, 6),
		position = Vector3.new(56, 2.25, 44),
		color = CRATE_SECONDARY_COLOR,
		material = Enum.Material.WoodPlanks,
	},
}

local function createStructuralPart(parent: Instance, spec: PartSpec): Part
	local part = Instance.new("Part")
	part.Name = spec.name
	part.Size = spec.size
	part.CFrame = CFrame.new(spec.position)
	part.Color = spec.color
	part.Material = spec.material
	part.Anchored = true
	part.CanCollide = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function isValidArena(existing: Instance): boolean
	if not existing:IsA("Model") or existing:GetAttribute("MapId") ~= activeMap.id then
		return false
	end

	local perimeter = existing:FindFirstChild("Perimeter")
	local spawns = existing:FindFirstChild("Spawns")
	if not perimeter or not perimeter:IsA("Folder") or not spawns or not spawns:IsA("Folder") then
		return false
	end

	local layout = ArenaLayouts[activeMap.id]
	local spawnSpecs = if layout then layout.spawns else SPAWN_SPECS
	for index = 1, #spawnSpecs do
		local marker = spawns:FindFirstChild("Spawn_" .. tostring(index))
		if not marker or not marker:IsA("BasePart") then
			return false
		end
	end

	return true
end

function ArenaManager.EnsureArena(): Model
	local existing = Workspace:FindFirstChild("FFAArena")
	if existing then
		if isValidArena(existing) then
			return existing :: Model
		end
	end

	local arena = Instance.new("Model")
	arena.Name = "FFAArena"
	arena:SetAttribute("MapId", activeMap.id)
	arena:SetAttribute("MapName", activeMap.displayName)
	local layout = ArenaLayouts[activeMap.id]
	local spawnSpecs = if layout then layout.spawns else SPAWN_SPECS
	local coverSpecs = if layout then layout.parts else COVER_SPECS

	local perimeter = Instance.new("Folder")
	perimeter.Name = "Perimeter"
	perimeter.Parent = arena
	for _, spec in PERIMETER_SPECS do
		local part = createStructuralPart(perimeter, spec)
		if layout then
			part.Color = layout.perimeterColor
		end
	end

	for _, spec in coverSpecs do
		createStructuralPart(arena, spec)
	end

	local spawns = Instance.new("Folder")
	spawns.Name = "Spawns"
	spawns.Parent = arena

	for _, spawnSpec in spawnSpecs do
		local marker = Instance.new("Part")
		marker.Name = spawnSpec.name
		marker.Size = Vector3.new(2, 0.2, 2)
		marker.CFrame = CFrame.lookAt(spawnSpec.position, ARENA_CENTER_LOOK)
		marker.Anchored = true
		marker.CanCollide = false
		marker.CanTouch = false
		marker.CanQuery = false
		marker.Transparency = 1
		marker.TopSurface = Enum.SurfaceType.Smooth
		marker.BottomSurface = Enum.SurfaceType.Smooth
		marker.Parent = spawns
	end

	if existing then
		existing:Destroy()
	end
	arena.Parent = Workspace
	return arena
end

function ArenaManager.SelectMap(matchNumber: number): MapConfig.MapInfo
	local chosen = if GameModeManager.IsTeamMode()
		then MapConfig.ById[ModeConfig.TeamMapId]
		else MapConfig.Maps[((math.max(1, math.floor(matchNumber)) - 1) % #MapConfig.Maps) + 1]
	if chosen.id ~= activeMap.id then
		activeMap = chosen
		table.clear(lastUsedAt)
		soloRotationIndex = 0
	end
	ArenaManager.EnsureArena()
	return activeMap
end

function ArenaManager.GetSpawnCFrames(): { CFrame }
	local arena = ArenaManager.EnsureArena()
	local spawns = arena:FindFirstChild("Spawns")
	assert(spawns and spawns:IsA("Folder"), "FFAArena.Spawns must be a Folder")

	local layout = ArenaLayouts[activeMap.id]
	local count = if layout then #layout.spawns else #SPAWN_SPECS
	local result: { CFrame } = table.create(count)
	for index = 1, count do
		local marker = spawns:FindFirstChild("Spawn_" .. tostring(index))
		assert(marker and marker:IsA("BasePart"), "Missing FFAArena spawn marker")
		table.insert(result, marker.CFrame)
	end

	return result
end

function ArenaManager.GetBestSpawnCFrame(player: Player?): CFrame
	local spawnCFrames = ArenaManager.GetSpawnCFrames()
	local now = time()
	local side = if player then GameModeManager.GetSide(player) else nil
	local candidateIndices: { number } = {}
	for index, spawnCF in spawnCFrames do
		if not side or (side == "Red" and spawnCF.Position.X < 0) or (side == "Blue" and spawnCF.Position.X > 0) then
			table.insert(candidateIndices, index)
		end
	end
	assert(#candidateIndices > 0, "Map has no eligible spawn locations")

	local opponents: { OpponentInfo } = {}
	for _, other in Players:GetPlayers() do
		if other == player or other.Parent ~= Players or not ParticipationManager.IsEligible(other) then
			continue
		end
		local character = other.Character
		if not character then
			continue
		end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		local root = character:FindFirstChild("HumanoidRootPart")
		if not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then
			continue
		end
		local head = character:FindFirstChild("Head")
		local eyePos = if head and head:IsA("BasePart") then head.Position else root.Position + Vector3.new(0, 1.5, 0)
		table.insert(opponents, {
			rootPos = root.Position,
			eyePos = eyePos,
			isOpponent = player == nil or GameModeManager.AreOpponents(player, other),
		})
	end

	if #opponents == 0 then
		soloRotationIndex = (soloRotationIndex % #candidateIndices) + 1
		local index = candidateIndices[soloRotationIndex]
		lastUsedAt[index] = now
		return spawnCFrames[index]
	end

	local excludeList: { Instance } = {}
	for _, connectedPlayer in Players:GetPlayers() do
		if connectedPlayer.Character then
			table.insert(excludeList, connectedPlayer.Character)
		end
	end
	local trainingDummy = Workspace:FindFirstChild("TrainingDummy")
	if trainingDummy then
		table.insert(excludeList, trainingDummy)
	end

	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.FilterDescendantsInstances = excludeList
	rayParams.IgnoreWater = true

	local bestIndex = candidateIndices[1]
	local bestCFrame = spawnCFrames[bestIndex]
	local bestScore = -math.huge

	for _, index in candidateIndices do
		local spawnCF = spawnCFrames[index]
		local minDist = math.huge
		local losCount = 0
		local spawnEye = spawnCF.Position + Vector3.new(0, 1.5, 0)

		for _, opp in opponents do
			local dist = (spawnCF.Position - opp.rootPos).Magnitude
			if dist < minDist then
				minDist = dist
			end

			if not opp.isOpponent then
				continue
			end
			local rayDirection = spawnEye - opp.eyePos
			if rayDirection.Magnitude > 0.001 then
				local hit = Workspace:Raycast(opp.eyePos, rayDirection, rayParams)
				if hit == nil then
					losCount += 1
				end
			else
				losCount += 1
			end
		end

		local elapsed = now - (lastUsedAt[index] or -math.huge)
		local recentPenalty = if elapsed >= 0 and elapsed < Config.SpawnRecentPenaltySeconds
			then (1 - elapsed / Config.SpawnRecentPenaltySeconds) * Config.SpawnRecentPenaltyScore
			else 0
		local score = minDist - losCount * 1000 - recentPenalty + rng:NextNumber(0, 0.25)
		if score > bestScore then
			bestScore = score
			bestIndex = index
			bestCFrame = spawnCF
		end
	end

	lastUsedAt[bestIndex] = now
	return bestCFrame
end

function ArenaManager.ClearSpawnProtection(player: Player)
	protectionTokens[player] = (protectionTokens[player] or 0) + 1
	protectedUntil[player] = nil

	local existingHighlight = protectionHighlights[player]
	if existingHighlight then
		protectionHighlights[player] = nil
		existingHighlight:Destroy()
	end

	if player.Parent == Players then
		player:SetAttribute("SpawnProtected", false)
	end
end

function ArenaManager.IsSpawnProtected(player: Player): boolean
	local expiry = protectedUntil[player]
	if expiry == nil then
		return false
	end

	if time() >= expiry then
		ArenaManager.ClearSpawnProtection(player)
		return false
	end

	return true
end

function ArenaManager.GrantSpawnProtection(player: Player, duration: number?)
	if player.Parent ~= Players then
		return
	end

	local secs = if typeof(duration) == "number"
			and duration == duration
			and duration > 0
			and duration < math.huge
		then duration
		else Config.SpawnProtectionDuration

	local token = (protectionTokens[player] or 0) + 1
	protectionTokens[player] = token
	protectedUntil[player] = time() + secs
	player:SetAttribute("SpawnProtected", true)

	local existingHighlight = protectionHighlights[player]
	if existingHighlight then
		protectionHighlights[player] = nil
		existingHighlight:Destroy()
	end

	local character = player.Character
	if character then
		local stale = character:FindFirstChild("SpawnProtectionHighlight")
		if stale and stale:IsA("Highlight") then
			stale:Destroy()
		end

		local highlight = Instance.new("Highlight")
		highlight.Name = "SpawnProtectionHighlight"
		highlight.FillColor = Color3.fromRGB(90, 210, 255)
		highlight.OutlineColor = Color3.fromRGB(190, 240, 255)
		highlight.FillTransparency = 0.8
		highlight.OutlineTransparency = 0.25
		highlight.DepthMode = Enum.HighlightDepthMode.Occluded
		highlight.Adornee = character
		highlight.Parent = character
		protectionHighlights[player] = highlight
	end

	task.delay(secs, function()
		if protectionTokens[player] == token then
			ArenaManager.ClearSpawnProtection(player)
		end
	end)
end

function ArenaManager.ClearAllSpawnProtection()
	local toClear: { Player } = {}
	local seen: { [Player]: boolean } = {}

	for _, player in Players:GetPlayers() do
		seen[player] = true
		table.insert(toClear, player)
	end
	for player in protectedUntil do
		if not seen[player] then
			table.insert(toClear, player)
		end
	end

	for _, player in toClear do
		ArenaManager.ClearSpawnProtection(player)
	end
end

function ArenaManager.Start()
	if started then
		return
	end
	started = true
	ArenaManager.EnsureArena()

	for _, player in Players:GetPlayers() do
		if protectedUntil[player] == nil then
			player:SetAttribute("SpawnProtected", false)
		end
	end

	Players.PlayerAdded:Connect(function(player: Player)
		if protectedUntil[player] == nil then
			player:SetAttribute("SpawnProtected", false)
		end
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		ArenaManager.ClearSpawnProtection(player)
		protectionTokens[player] = nil
	end)
end

return ArenaManager
