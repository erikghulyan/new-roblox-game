--!strict

local Players = game:GetService("Players")
local GameModeManager = require(script.Parent.GameModeManager)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local ArenaManager = require(script.Parent.ArenaManager)
local DataManager = require(script.Parent.DataManager)

local RANGE_ORIGIN = Vector3.new(0, 200, 1400)
local SPAWN_OFFSET = Vector3.new(0, 3.5, 18)
local TARGET_RESPAWN_DELAY = 1.2

local PracticeManager = {}
local started = false
local inPractice: { [Player]: boolean } = {}
local redirectDemo: { [Player]: boolean } = {}
local targets: { Model } = {}
local targetTokens: { [number]: number } = {}
local rangeRef: Model? = nil

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material
	part.Anchored = true
	part.CanCollide = canCollide
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function spawnTargetAt(parent: Model, index: number, basePos: Vector3)
	local token = (targetTokens[index] or 0) + 1
	targetTokens[index] = token

	local existing = parent:FindFirstChild("PracticeTarget_" .. tostring(index))
	if existing then
		existing:Destroy()
	end

	local model = Instance.new("Model")
	model.Name = "PracticeTarget_" .. tostring(index)

	local bodyColor = Color3.fromRGB(64, 128, 172)
	local headColor = Color3.fromRGB(244, 198, 118)
	local torso = makePart(
		model,
		"Torso",
		Vector3.new(2, 2.2, 1),
		CFrame.new(basePos + Vector3.new(0, 3.1, 0)),
		bodyColor,
		Enum.Material.SmoothPlastic,
		false
	)
	makePart(
		model,
		"Head",
		Vector3.new(1.5, 1.5, 1.5),
		CFrame.new(basePos + Vector3.new(0, 4.95, 0)),
		headColor,
		Enum.Material.SmoothPlastic,
		false
	)
	makePart(
		model,
		"Left Leg",
		Vector3.new(0.9, 2, 0.9),
		CFrame.new(basePos + Vector3.new(-0.5, 1, 0)),
		bodyColor,
		Enum.Material.SmoothPlastic,
		false
	)
	makePart(
		model,
		"Right Leg",
		Vector3.new(0.9, 2, 0.9),
		CFrame.new(basePos + Vector3.new(0.5, 1, 0)),
		bodyColor,
		Enum.Material.SmoothPlastic,
		false
	)
	local root = makePart(
		model,
		"HumanoidRootPart",
		Vector3.new(2, 2, 1),
		torso.CFrame,
		bodyColor,
		Enum.Material.SmoothPlastic,
		false
	)
	root.Transparency = 1
	root.CanQuery = false
	model.PrimaryPart = root

	local humanoid = Instance.new("Humanoid")
	humanoid.RequiresNeck = false
	humanoid.BreakJointsOnDeath = false
	humanoid.DisplayName = "PRACTICE " .. tostring(index)
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOn
	humanoid.Parent = model

	targets[index] = model
	model.Parent = parent

	humanoid.Died:Connect(function()
		task.delay(TARGET_RESPAWN_DELAY, function()
			if targetTokens[index] == token and parent.Parent ~= nil then
				spawnTargetAt(parent, index, basePos)
			end
		end)
	end)
end

local function ensurePracticeRange(): Model
	local existing = Workspace:FindFirstChild("PracticeRange")
	if existing and existing:IsA("Model") then
		rangeRef = existing
		return existing
	elseif existing then
		existing:Destroy()
	end

	local model = Instance.new("Model")
	model.Name = "PracticeRange"

	local floor = makePart(
		model,
		"Floor",
		Vector3.new(56, 2, 56),
		CFrame.new(RANGE_ORIGIN),
		Color3.fromRGB(34, 40, 52),
		Enum.Material.Slate,
		true
	)
	model.PrimaryPart = floor

	local wallColor = Color3.fromRGB(48, 56, 70)
	makePart(
		model,
		"WallNorth",
		Vector3.new(60, 18, 2),
		CFrame.new(RANGE_ORIGIN + Vector3.new(0, 10, -29)),
		wallColor,
		Enum.Material.Concrete,
		true
	)
	makePart(
		model,
		"WallSouth",
		Vector3.new(60, 18, 2),
		CFrame.new(RANGE_ORIGIN + Vector3.new(0, 10, 29)),
		wallColor,
		Enum.Material.Concrete,
		true
	)
	makePart(
		model,
		"WallWest",
		Vector3.new(2, 18, 56),
		CFrame.new(RANGE_ORIGIN + Vector3.new(-29, 10, 0)),
		wallColor,
		Enum.Material.Concrete,
		true
	)
	makePart(
		model,
		"WallEast",
		Vector3.new(2, 18, 56),
		CFrame.new(RANGE_ORIGIN + Vector3.new(29, 10, 0)),
		wallColor,
		Enum.Material.Concrete,
		true
	)

	local signWall = makePart(
		model,
		"RangeSign",
		Vector3.new(24, 4, 0.5),
		CFrame.lookAt(RANGE_ORIGIN + Vector3.new(0, 11, -27.5), RANGE_ORIGIN + Vector3.new(0, 11, 0)),
		Color3.fromRGB(18, 22, 30),
		Enum.Material.SmoothPlastic,
		false
	)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "SignGui"
	gui.Face = Enum.NormalId.Front
	gui.CanvasSize = Vector2.new(800, 160)
	gui.LightInfluence = 0
	gui.Parent = signWall
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.Text = "PRACTICE RANGE  •  NO COINS / NO PVP"
	label.TextColor3 = Color3.fromRGB(86, 194, 255)
	label.TextScaled = true
	label.Parent = gui

	local light = Instance.new("PointLight")
	light.Range = 55
	light.Brightness = 2
	light.Color = Color3.fromRGB(235, 244, 255)
	light.Parent = signWall

	local positions: { Vector3 } = {
		RANGE_ORIGIN + Vector3.new(-12, 1, -10),
		RANGE_ORIGIN + Vector3.new(0, 1, -18),
		RANGE_ORIGIN + Vector3.new(12, 1, -10),
	}
	for index, pos in positions do
		spawnTargetAt(model, index, pos)
	end

	model.Parent = Workspace
	rangeRef = model
	return model
end

function PracticeManager.GetSpawnCFrame(): CFrame
	local pos = RANGE_ORIGIN + SPAWN_OFFSET
	return CFrame.lookAt(pos, pos + Vector3.new(0, 0, -1))
end

function PracticeManager.IsInPractice(player: Player): boolean
	return inPractice[player] == true
end

function PracticeManager.IsRedirectDemoEnabled(player: Player): boolean
	return inPractice[player] == true and redirectDemo[player] == true
end

function PracticeManager.GetPracticeTargets(): { Model }
	local alive: { Model } = {}
	for _, target in targets do
		if target and target.Parent ~= nil then
			local hum = target:FindFirstChildOfClass("Humanoid")
			if hum and hum.Health > 0 then
				table.insert(alive, target)
			end
		end
	end
	return alive
end

local function teleportPlayer(player: Player, targetCF: CFrame)
	local char = player.Character
	local root = if char then char:FindFirstChild("HumanoidRootPart") else nil
	if char and root and root:IsA("BasePart") then
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
		char:PivotTo(targetCF)
	end
end

local function exitPractice(player: Player, returnToArena: boolean)
	if not inPractice[player] then
		return
	end
	inPractice[player] = nil
	redirectDemo[player] = nil
	if player.Parent == Players then
		player:SetAttribute("InPractice", false)
		player:SetAttribute("PracticeRedirectDemo", false)
		if returnToArena then
			teleportPlayer(player, ArenaManager.GetBestSpawnCFrame(player))
		end
	end
end

function PracticeManager.Start()
	if started then
		return
	end
	started = true

	ensurePracticeRange()

	local remoteFolder = Instance.new("Folder")
	remoteFolder.Name = "OnboardingRemotes"

	local completeTutorial = Instance.new("RemoteEvent")
	completeTutorial.Name = "CompleteTutorial"
	completeTutorial.Parent = remoteFolder

	local setPracticeMode = Instance.new("RemoteFunction")
	setPracticeMode.Name = "SetPracticeMode"
	setPracticeMode.Parent = remoteFolder

	local toggleRedirect = Instance.new("RemoteFunction")
	toggleRedirect.Name = "TogglePracticeRedirect"
	toggleRedirect.Parent = remoteFolder

	local roundState = ReplicatedStorage:WaitForChild("RoundState")

	completeTutorial.OnServerEvent:Connect(function(player: Player)
		if player.Parent ~= Players then
			return
		end
		DataManager.SetTutorialCompleted(player, true)
	end)

	setPracticeMode.OnServerInvoke = function(player: Player, enter: unknown): (boolean, string)
		if player.Parent ~= Players or typeof(enter) ~= "boolean" then
			return false, "Invalid request."
		end
		if not enter then
			exitPractice(player, true)
			return true, "Returned to lobby."
		end
		local phase = roundState:GetAttribute("Phase")
		if not GameModeManager.CanParticipate(player) then
			return false, "Waiting for a team slot next match."
		end
		if phase ~= "Intermission" and phase ~= "Prep" then
			return false, "Practice is only available during Intermission or Prep."
		end
		ensurePracticeRange()
		inPractice[player] = true
		redirectDemo[player] = false
		player:SetAttribute("InPractice", true)
		player:SetAttribute("PracticeRedirectDemo", false)
		teleportPlayer(player, PracticeManager.GetSpawnCFrame())
		return true, "Entered Practice Range."
	end

	toggleRedirect.OnServerInvoke = function(player: Player, enabled: unknown): (boolean, boolean)
		if player.Parent ~= Players or typeof(enabled) ~= "boolean" or not inPractice[player] then
			return false, false
		end
		redirectDemo[player] = enabled
		player:SetAttribute("PracticeRedirectDemo", enabled)
		return true, enabled
	end

	roundState:GetAttributeChangedSignal("Phase"):Connect(function()
		local phase = roundState:GetAttribute("Phase")
		if phase ~= "Intermission" and phase ~= "Prep" then
			local list: { Player } = {}
			for player in inPractice do
				table.insert(list, player)
			end
			for _, player in list do
				exitPractice(player, phase == "Firefight")
			end
		end
	end)

	local function setupPlayer(player: Player)
		player:SetAttribute("InPractice", false)
		player:SetAttribute("PracticeRedirectDemo", false)
	end

	Players.PlayerAdded:Connect(setupPlayer)
	Players.PlayerRemoving:Connect(function(player: Player)
		inPractice[player] = nil
		redirectDemo[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		setupPlayer(player)
	end

	remoteFolder.Parent = ReplicatedStorage
	local _ = rangeRef
end

return PracticeManager
