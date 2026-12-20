--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.CheatsConfig)
local ArenaManager = require(script.Parent.ArenaManager)
local ParticipationManager = require(script.Parent.ParticipationManager)
local GameModeManager = require(script.Parent.GameModeManager)

local CombatAbilities = {}
local trails: { [Part]: boolean } = {}

local function clearTrail(trail: Part)
	trails[trail] = nil
	trail:Destroy()
end

function CombatAbilities.Clear()
	for trail in trails do
		clearTrail(trail)
	end
end

function CombatAbilities.BurstDash(
	character: Model,
	root: BasePart,
	humanoid: Humanoid,
	intensity: Config.CheatIntensity
): boolean
	if humanoid.FloorMaterial == Enum.Material.Air then
		return false
	end
	local look = root.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 0.01 then
		return false
	end
	local direction = flat.Unit
	local origin = root.Position
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	params.RespectCanCollide = true
	local size = Vector3.new(3.2, 4.2, 3.2)
	local hull = CFrame.new(origin + Vector3.new(0, 0.2, 0))
	local distance = Config.BurstDashByIntensity[intensity]
	local obstacle = Workspace:Blockcast(hull, size, direction * distance, params)
	if obstacle then
		distance = math.max(0, obstacle.Distance - 0.5)
	end
	if distance < 2 then
		return false
	end
	local destination = origin + direction * distance
	local arena = ArenaManager.EnsureArena()
	local bounds, arenaSize = arena:GetBoundingBox()
	local localDestination = bounds:PointToObjectSpace(destination)
	if math.abs(localDestination.X) > arenaSize.X / 2 - 3 or math.abs(localDestination.Z) > arenaSize.Z / 2 - 3 then
		return false
	end
	local ground = Workspace:Raycast(destination + Vector3.new(0, 2, 0), Vector3.new(0, -8, 0), params)
	if not ground or ground.Normal.Y < 0.7 or math.abs(ground.Position.Y - (origin.Y - 3)) > 2.5 then
		return false
	end
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	overlap.FilterDescendantsInstances = { character }
	overlap.RespectCanCollide = true
	if #Workspace:GetPartBoundsInBox(hull + direction * distance, size, overlap) > 0 then
		return false
	end

	character:PivotTo(character:GetPivot() + direction * distance)
	root.AssemblyLinearVelocity = Vector3.zero
	local trail = Instance.new("Part")
	trail.Name = "BurstDashTrail"
	trail.Size = Vector3.new(0.25, 0.25, distance)
	trail.CFrame = CFrame.lookAt((origin + destination) / 2, destination)
	trail.Material = Enum.Material.Neon
	trail.Color = Color3.fromRGB(109, 227, 255)
	trail.Transparency = if intensity == "blatant" then 0.05 else 0.35
	trail.Anchored = true
	trail.CanCollide = false
	trail.CanTouch = false
	trail.CanQuery = false
	trail.CastShadow = false
	trails[trail] = true
	trail.Parent = Workspace
	task.delay(0.2, function()
		if trails[trail] then
			clearTrail(trail)
		end
	end)
	return true
end

function CombatAbilities.FlashPulse(player: Player, character: Model, root: BasePart, remote: RemoteEvent)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	params.RespectCanCollide = true
	local origin = root.Position
	for _, target in Players:GetPlayers() do
		if
			target == player
			or not ParticipationManager.IsEligible(target)
			or ArenaManager.IsSpawnProtected(target)
			or not GameModeManager.AreOpponents(player, target)
		then
			continue
		end
		local targetCharacter = target.Character
		local targetHumanoid = if targetCharacter then targetCharacter:FindFirstChildOfClass("Humanoid") else nil
		local targetRoot = if targetCharacter then targetCharacter:FindFirstChild("HumanoidRootPart") else nil
		if not targetHumanoid or targetHumanoid.Health <= 0 or not targetRoot or not targetRoot:IsA("BasePart") then
			continue
		end
		local offset = targetRoot.Position - origin
		if offset.Magnitude <= Config.FlashPulseRange then
			local hit = Workspace:Raycast(origin, offset, params)
			if not hit or (targetCharacter and hit.Instance:IsDescendantOf(targetCharacter)) then
				remote:FireClient(target, Config.FlashPulseDuration)
			end
		end
	end
end

return CombatAbilities
