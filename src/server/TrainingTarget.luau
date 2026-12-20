--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.WeaponConfig)

local TrainingTarget = {}
local current: Model? = nil
local generation = 0

local function clear()
	generation += 1
	if current then
		current:Destroy()
		current = nil
	end
end

function TrainingTarget.GetTarget(): Model?
	return current
end

local function makePart(model: Model, name: string, size: Vector3, position: Vector3, color: Color3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Position = position
	part.Color = color
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.Parent = model
	return part
end

function TrainingTarget.Start(roundState: Instance)
	if not RunService:IsStudio() or not Config.StudioDummyEnabled then
		return
	end

	local function isSoloFirefight(): boolean
		return roundState:GetAttribute("Phase") == "Firefight" and #Players:GetPlayers() == 1
	end

	local function spawnTarget()
		if not isSoloFirefight() or current then
			return
		end
		local player = Players:GetPlayers()[1]
		local character = player.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if not root or not root:IsA("BasePart") then
			return
		end

		local look = root.CFrame.LookVector
		local forward = Vector3.new(look.X, 0, look.Z)
		if forward.Magnitude < 0.01 then
			forward = Vector3.new(0, 0, -1)
		end
		local targetPosition = root.Position + forward.Unit * 12
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { character :: Model }
		local ground = Workspace:Raycast(targetPosition + Vector3.new(0, 10, 0), Vector3.new(0, -50, 0), params)
		local floor = if ground then ground.Position.Y else root.Position.Y - 3
		local center = Vector3.new(targetPosition.X, floor, targetPosition.Z)

		local model = Instance.new("Model")
		model.Name = "TrainingDummy"
		local body = Color3.fromRGB(70, 115, 147)
		local headColor = Color3.fromRGB(239, 184, 105)
		local torso = makePart(model, "Torso", Vector3.new(2, 2, 1), center + Vector3.new(0, 3, 0), body)
		makePart(model, "Head", Vector3.new(2, 1, 1), center + Vector3.new(0, 4.5, 0), headColor)
		makePart(model, "Left Arm", Vector3.new(1, 2, 1), center + Vector3.new(-1.5, 3, 0), body)
		makePart(model, "Right Arm", Vector3.new(1, 2, 1), center + Vector3.new(1.5, 3, 0), body)
		makePart(model, "Left Leg", Vector3.new(1, 2, 1), center + Vector3.new(-0.5, 1, 0), body)
		makePart(model, "Right Leg", Vector3.new(1, 2, 1), center + Vector3.new(0.5, 1, 0), body)
		local dummyRoot = makePart(model, "HumanoidRootPart", Vector3.new(2, 2, 1), torso.Position, body)
		dummyRoot.Transparency = 1
		dummyRoot.CanQuery = false
		model.PrimaryPart = dummyRoot

		local humanoid = Instance.new("Humanoid")
		humanoid.RequiresNeck = false
		humanoid.BreakJointsOnDeath = false
		humanoid.DisplayName = "TRAINING TARGET"
		humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOn
		humanoid.Parent = model
		current = model
		model.Parent = Workspace

		local stamp = generation
		humanoid.Died:Connect(function()
			task.delay(1.5, function()
				if generation == stamp and current == model then
					clear()
				end
			end)
		end)
	end

	task.spawn(function()
		while true do
			if isSoloFirefight() then
				spawnTarget()
			elseif current then
				clear()
			end
			task.wait(0.25)
		end
	end)
end

return TrainingTarget
