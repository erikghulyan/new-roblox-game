--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.CheatsConfig)
local ArenaManager = require(script.Parent.ArenaManager)
local ParticipationManager = require(script.Parent.ParticipationManager)
local GameModeManager = require(script.Parent.GameModeManager)

type Decoy = { model: Model, position: Vector3 }
type Jam = { endsAt: number, highlight: Highlight }

local InformationAbilities = {}
local decoys: { [number]: Decoy } = {}
local jams: { [Player]: Jam } = {}

local function livingRoot(player: Player): BasePart?
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function opponent(shooter: Player, target: Player): boolean
	return ParticipationManager.IsEligible(target) and GameModeManager.AreOpponents(shooter, target)
end

function InformationAbilities.PlayCue(remote: RemoteEvent, position: Vector3, cue: string, range: number)
	for _, listener in Players:GetPlayers() do
		local root = livingRoot(listener)
		if root and (root.Position - position).Magnitude <= range then
			remote:FireClient(listener, cue)
		end
	end
end

function InformationAbilities.IsJammed(player: Player): boolean
	local jam = jams[player]
	return jam ~= nil and time() < jam.endsAt
end

function InformationAbilities.GhostPing(player: Player, origin: Vector3, range: number): { Vector3 }
	local positions: { Vector3 } = {}
	for _, target in Players:GetPlayers() do
		local root = livingRoot(target)
		if opponent(player, target) and root and not InformationAbilities.IsJammed(target) then
			local position = root.Position
			if (position - origin).Magnitude <= range then
				table.insert(positions, position)
			end
		end
	end
	-- Decoys are intentionally indistinguishable from real scan points.
	for userId, decoy in decoys do
		if userId ~= player.UserId and decoy.model.Parent and (decoy.position - origin).Magnitude <= range then
			local owner = Players:GetPlayerByUserId(userId)
			if owner and opponent(player, owner) then
				table.insert(positions, decoy.position)
			end
		end
	end
	return positions
end

local function findDecoyPosition(character: Model, root: BasePart): Vector3?
	local arena = ArenaManager.EnsureArena()
	local bounds, size = arena:GetBoundingBox()
	local look = root.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 0.01 then
		return nil
	end
	local direction = flat.Unit
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.FilterDescendantsInstances = { character }
	rayParams.RespectCanCollide = true
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	overlap.FilterDescendantsInstances = { character }
	overlap.RespectCanCollide = true

	for _, distance in { 12, 8, 5 } do
		local candidate = root.Position + direction * math.min(distance, Config.FalseSignalMaxDistance)
		local localPosition = bounds:PointToObjectSpace(candidate)
		if math.abs(localPosition.X) > size.X / 2 - 3 or math.abs(localPosition.Z) > size.Z / 2 - 3 then
			continue
		end
		if Workspace:Raycast(root.Position, candidate - root.Position, rayParams) then
			continue
		end
		local floor = Workspace:Raycast(candidate + Vector3.new(0, 3, 0), Vector3.new(0, -10, 0), rayParams)
		if not floor or floor.Normal.Y < 0.7 or math.abs(floor.Position.Y - (root.Position.Y - 3)) > 4 then
			continue
		end
		local position = floor.Position + Vector3.new(0, 3, 0)
		if (position - root.Position).Magnitude > Config.FalseSignalMaxDistance then
			continue
		end
		if #Workspace:GetPartBoundsInBox(CFrame.new(position), Vector3.new(3.5, 4.5, 1.6), overlap) == 0 then
			return position
		end
	end
	return nil
end

local function clearDecoy(userId: number)
	local decoy = decoys[userId]
	if decoy then
		decoys[userId] = nil
		decoy.model:Destroy()
	end
end

function InformationAbilities.FalseSignal(
	player: Player,
	character: Model,
	root: BasePart,
	intensity: Config.CheatIntensity,
	cue: RemoteEvent
): Vector3?
	local position = findDecoyPosition(character, root)
	if not position then
		return nil
	end
	clearDecoy(player.UserId)
	local model = Instance.new("Model")
	model.Name = "SignalDecoy"
	model:SetAttribute("DecoyTeam", GameModeManager.GetSide(player))
	local layout = CFrame.new(position) * CFrame.Angles(0, math.rad(root.Orientation.Y), 0)
	local function part(name: string, size: Vector3, offset: Vector3, color: Color3)
		local limb = Instance.new("Part")
		limb.Name = name
		limb.Size = size
		limb.CFrame = layout * CFrame.new(offset)
		limb.Color = color
		limb.Material = Enum.Material.SmoothPlastic
		limb.Transparency = if intensity == "blatant" then 0.25 else 0.1
		limb.Anchored = true
		limb.CanCollide = false
		limb.CanTouch = false
		limb.CanQuery = false
		limb.CastShadow = false
		limb.Parent = model
	end
	local body = Color3.fromRGB(80, 100, 125)
	part("Torso", Vector3.new(2, 2, 1), Vector3.zero, body)
	part("Head", Vector3.new(1.65, 1, 1), Vector3.new(0, 1.5, 0), Color3.fromRGB(182, 166, 149))
	part("LeftArm", Vector3.new(0.8, 2, 0.8), Vector3.new(-1.4, 0, 0), body)
	part("RightArm", Vector3.new(0.8, 2, 0.8), Vector3.new(1.4, 0, 0), body)
	part("LeftLeg", Vector3.new(0.9, 2, 0.8), Vector3.new(-0.5, -2, 0), body)
	part("RightLeg", Vector3.new(0.9, 2, 0.8), Vector3.new(0.5, -2, 0), body)
	local record: Decoy = { model = model, position = position }
	decoys[player.UserId] = record
	model.Parent = Workspace
	InformationAbilities.PlayCue(cue, position, "falseSignal", 35)
	task.delay(1, function()
		if decoys[player.UserId] == record then
			InformationAbilities.PlayCue(cue, position, "falseSignal", 35)
		end
	end)
	task.delay(Config.FalseSignalDuration, function()
		if decoys[player.UserId] == record then
			clearDecoy(player.UserId)
		end
	end)
	return position
end

local function clearJam(player: Player)
	local jam = jams[player]
	if jam then
		jams[player] = nil
		jam.highlight:Destroy()
	end
	if player.Parent == Players then
		player:SetAttribute("TraceJamActive", false)
	end
end

function InformationAbilities.TraceJam(player: Player, character: Model)
	clearJam(player)
	local highlight = Instance.new("Highlight")
	highlight.Name = "TraceJamDistortion"
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.FillTransparency = 0.85
	highlight.OutlineTransparency = 0.2
	highlight.FillColor = Color3.fromRGB(69, 230, 255)
	highlight.OutlineColor = highlight.FillColor
	highlight.Adornee = character
	highlight.Parent = character
	local record: Jam = { endsAt = time() + Config.TraceJamDuration, highlight = highlight }
	jams[player] = record
	player:SetAttribute("TraceJamActive", true)
	task.delay(Config.TraceJamDuration, function()
		if jams[player] == record then
			clearJam(player)
		end
	end)
end

function InformationAbilities.ClearPlayer(player: Player)
	clearDecoy(player.UserId)
	clearJam(player)
end

function InformationAbilities.ClearAll()
	for userId in decoys do
		clearDecoy(userId)
	end
	for player in jams do
		clearJam(player)
	end
end

return InformationAbilities
