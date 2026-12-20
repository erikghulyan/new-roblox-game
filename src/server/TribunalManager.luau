--!strict

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local CosmeticsConfig = require(ReplicatedStorage.Shared.CosmeticsConfig)
local ArenaManager = require(script.Parent.ArenaManager)
local CheatManager = require(script.Parent.CheatManager)
local CosmeticManager = require(script.Parent.CosmeticManager)
local MatchStats = require(script.Parent.MatchStats)
local PointsManager = require(script.Parent.PointsManager)
local ReplayRecorder = require(script.Parent.ReplayRecorder)

type BanEffectStyle = CosmeticsConfig.BanEffectStyle
type BanHammerStyle = CosmeticsConfig.BanHammerStyle
type BanPunishment = Config.BanPunishment
type PadVote = Config.PadVote
type SerializedClip = Config.SerializedClip
type TribunalOutcome = Config.TribunalOutcome
type TribunalStage = Config.TribunalStage

type MovementStats = {
	walkSpeed: number,
	jumpPower: number,
	jumpHeight: number,
}

type CourtroomRefs = {
	model: Model,
	podium: BasePart,
	backdropText: TextLabel,
	legitPad: BasePart,
	banPad: BasePart,
	voterSpawnCenter: Vector3,
}

export type TribunalEventPayload = {
	stage: TribunalStage,
	accusedUserId: number,
	accusedName: string,
	duration: number,
	clip: SerializedClip?,
	outcome: TribunalOutcome?,
	votedBan: boolean?,
	wasCheating: boolean?,
	banVotes: number?,
	legitVotes: number?,
	banEffectId: string?,
}

local DEFAULT_WALK_SPEED = 16
local DEFAULT_JUMP_POWER = 50
local DEFAULT_JUMP_HEIGHT = 7.2

local TribunalManager = {}
local started = false

local roundStateRef: Folder? = nil
local playKillcamRemote: RemoteEvent? = nil
local tribunalEventRemote: RemoteEvent? = nil
local tomatoProjectileRemote: RemoteEvent? = nil
local tomatoSplatRemote: RemoteEvent? = nil

local loadingCharacters: { [Player]: boolean } = {}
local respawnTokens: { [Player]: number } = {}
local characterAddedConnections: { [Player]: RBXScriptConnection } = {}
local diedConnections: { [Player]: RBXScriptConnection } = {}
local lockedDefendantStats: { [Player]: MovementStats } = {}
local podiumHighlights: { [Player]: Highlight } = {}

local flagsBySuspect: { [number]: { [number]: boolean } } = {}
local flagCounts: { [number]: number } = {}
local lastFlaggedAt: { [number]: number } = {}
local lastKillerByVictim: { [Player]: number } = {}
local pendingPunishments: { [number]: BanPunishment } = {}
local activePunishments: { [number]: BanPunishment } = {}
local pendingBuiltDifferent: { [number]: boolean } = {}
local activeBuiltDifferent: { [number]: boolean } = {}
local lastTomatoAt: { [Player]: number } = {}
local punishmentCounter = 0
local currentAccusedUserId: number? = nil
local verdictEffectToken = 0
local activeBanHammer: Model? = nil
local activeBanBillboard: BillboardGui? = nil

local function isStudioSolo(): boolean
	return RunService:IsStudio() and #Players:GetPlayers() == 1
end

local function isFinitePositiveInteger(value: unknown): boolean
	if typeof(value) ~= "number" then
		return false
	end
	return math.abs(value) < math.huge and value == value and value > 0 and value % 1 == 0
end

local function isFiniteNumber(n: number): boolean
	return n == n and math.abs(n) < math.huge
end

local function isFiniteVector3(value: unknown): boolean
	if typeof(value) ~= "Vector3" then
		return false
	end
	return isFiniteNumber(value.X) and isFiniteNumber(value.Y) and isFiniteNumber(value.Z)
end

local function nextPunishment(): BanPunishment
	punishmentCounter += 1
	return if punishmentCounter % 2 == 1 then "banCage" else "exposedNerf"
end

local function createPart(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material
	part.Anchored = true
	part.CanCollide = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function addPadLabel(pad: BasePart, text: string)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "PadGui"
	gui.Face = Enum.NormalId.Top
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(512, 512)
	gui.Parent = pad

	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.Text = text
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.25
	label.TextScaled = true
	label.Parent = gui
end

local function ensureBackdropLabel(backdrop: BasePart): TextLabel
	local existingGui = backdrop:FindFirstChild("BackdropGui")
	if existingGui and existingGui:IsA("SurfaceGui") then
		local existingLabel = existingGui:FindFirstChild("ScreenText")
		if existingLabel and existingLabel:IsA("TextLabel") then
			return existingLabel
		end
	end

	local gui = Instance.new("SurfaceGui")
	gui.Name = "BackdropGui"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(960, 480)
	gui.LightInfluence = 0
	gui.Parent = backdrop

	local frame = Instance.new("Frame")
	frame.Name = "Background"
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = Color3.fromRGB(14, 18, 28)
	frame.BorderSizePixel = 0
	frame.Parent = gui

	local label = Instance.new("TextLabel")
	label.Name = "ScreenText"
	label.Size = UDim2.fromScale(0.92, 0.86)
	label.Position = UDim2.fromScale(0.04, 0.07)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.Text = "TRIBUNAL COURTROOM"
	label.TextColor3 = Color3.fromRGB(240, 245, 255)
	label.TextStrokeTransparency = 0.4
	label.TextWrapped = true
	label.TextScaled = true
	label.Parent = frame

	return label
end

local function ensureCourtroom(): CourtroomRefs
	local origin = Config.CourtroomOrigin
	local voterSpawnCenter = origin + Vector3.new(0, 4, 18)
	local existing = Workspace:FindFirstChild("AdminCourtroom")

	if existing and existing:IsA("Model") then
		local podium = existing:FindFirstChild("DefendantPodium")
		local backdrop = existing:FindFirstChild("ReplayBackdrop")
		local legitPad = existing:FindFirstChild("LegitPad")
		local banPad = existing:FindFirstChild("BanPad")
		if
			podium
			and podium:IsA("BasePart")
			and backdrop
			and backdrop:IsA("BasePart")
			and legitPad
			and legitPad:IsA("BasePart")
			and banPad
			and banPad:IsA("BasePart")
		then
			return {
				model = existing,
				podium = podium,
				backdropText = ensureBackdropLabel(backdrop),
				legitPad = legitPad,
				banPad = banPad,
				voterSpawnCenter = voterSpawnCenter,
			}
		end
		existing:Destroy()
	end

	local model = Instance.new("Model")
	model.Name = "AdminCourtroom"

	local wallColor = Color3.fromRGB(32, 37, 48)
	local floorColor = Color3.fromRGB(45, 50, 62)

	local floor =
		createPart(model, "Floor", Vector3.new(64, 2, 64), CFrame.new(origin), floorColor, Enum.Material.SmoothPlastic)
	model.PrimaryPart = floor

	createPart(
		model,
		"WallNorth",
		Vector3.new(68, 24, 2),
		CFrame.new(origin + Vector3.new(0, 13, -33)),
		wallColor,
		Enum.Material.SmoothPlastic
	)
	createPart(
		model,
		"WallSouth",
		Vector3.new(68, 24, 2),
		CFrame.new(origin + Vector3.new(0, 13, 33)),
		wallColor,
		Enum.Material.SmoothPlastic
	)
	createPart(
		model,
		"WallWest",
		Vector3.new(2, 24, 64),
		CFrame.new(origin + Vector3.new(-33, 13, 0)),
		wallColor,
		Enum.Material.SmoothPlastic
	)
	createPart(
		model,
		"WallEast",
		Vector3.new(2, 24, 64),
		CFrame.new(origin + Vector3.new(33, 13, 0)),
		wallColor,
		Enum.Material.SmoothPlastic
	)

	local roof = createPart(
		model,
		"Roof",
		Vector3.new(68, 1, 68),
		CFrame.new(origin + Vector3.new(0, 25.5, 0)),
		Color3.fromRGB(16, 20, 28),
		Enum.Material.SmoothPlastic
	)
	roof.Transparency = 0.45

	local light = Instance.new("PointLight")
	light.Name = "CourtroomLight"
	light.Range = 60
	light.Brightness = 2
	light.Color = Color3.fromRGB(235, 242, 255)
	light.Parent = roof

	local podiumPos = origin + Vector3.new(0, 2, -18)
	local podium = createPart(
		model,
		"DefendantPodium",
		Vector3.new(8, 2, 8),
		CFrame.lookAt(podiumPos, podiumPos + Vector3.new(0, 0, 1)),
		Color3.fromRGB(78, 84, 98),
		Enum.Material.SmoothPlastic
	)

	local backdropPos = origin + Vector3.new(0, 10, -26)
	local backdrop = createPart(
		model,
		"ReplayBackdrop",
		Vector3.new(24, 12, 1),
		CFrame.lookAt(backdropPos, backdropPos + Vector3.new(0, 0, 1)),
		Color3.fromRGB(20, 24, 34),
		Enum.Material.SmoothPlastic
	)
	local backdropText = ensureBackdropLabel(backdrop)

	local legitPad = createPart(
		model,
		"LegitPad",
		Vector3.new(16, 0.5, 16),
		CFrame.new(origin + Vector3.new(-16, 1.25, 4)),
		Color3.fromRGB(46, 204, 113),
		Enum.Material.Neon
	)
	addPadLabel(legitPad, "LEGIT")

	local banPad = createPart(
		model,
		"BanPad",
		Vector3.new(16, 0.5, 16),
		CFrame.new(origin + Vector3.new(16, 1.25, 4)),
		Color3.fromRGB(231, 76, 60),
		Enum.Material.Neon
	)
	addPadLabel(banPad, "BAN")

	model.Parent = Workspace

	return {
		model = model,
		podium = podium,
		backdropText = backdropText,
		legitPad = legitPad,
		banPad = banPad,
		voterSpawnCenter = voterSpawnCenter,
	}
end

local function ensureBanCage(): Model
	local existing = Workspace:FindFirstChild("BanCage")
	if existing and existing:IsA("Model") then
		return existing
	end
	if existing then
		existing:Destroy()
	end

	local origin = Config.BanCageOrigin
	local model = Instance.new("Model")
	model.Name = "BanCage"

	local glassColor = Color3.fromRGB(220, 90, 95)
	local frameColor = Color3.fromRGB(255, 45, 65)
	local floorColor = Color3.fromRGB(48, 28, 34)

	local function createGlassPart(name: string, size: Vector3, cframe: CFrame): Part
		local part = createPart(model, name, size, cframe, glassColor, Enum.Material.Glass)
		part.Transparency = 0.72
		return part
	end

	local floor =
		createPart(model, "Floor", Vector3.new(16, 1, 16), CFrame.new(origin), floorColor, Enum.Material.SmoothPlastic)
	model.PrimaryPart = floor

	createGlassPart("WallNorth", Vector3.new(16, 12, 0.5), CFrame.new(origin + Vector3.new(0, 6.5, -7.75)))
	createGlassPart("WallSouth", Vector3.new(16, 12, 0.5), CFrame.new(origin + Vector3.new(0, 6.5, 7.75)))
	createGlassPart("WallWest", Vector3.new(0.5, 12, 16), CFrame.new(origin + Vector3.new(-7.75, 6.5, 0)))
	createGlassPart("WallEast", Vector3.new(0.5, 12, 16), CFrame.new(origin + Vector3.new(7.75, 6.5, 0)))
	createGlassPart("RoofGlass", Vector3.new(16, 0.5, 16), CFrame.new(origin + Vector3.new(0, 12.75, 0)))

	local cornerOffsets = {
		Vector3.new(-8, 6.5, -8),
		Vector3.new(8, 6.5, -8),
		Vector3.new(-8, 6.5, 8),
		Vector3.new(8, 6.5, 8),
	}
	for index, offset in cornerOffsets do
		createPart(
			model,
			"CornerPillar" .. tostring(index),
			Vector3.new(0.7, 13.4, 0.7),
			CFrame.new(origin + offset),
			frameColor,
			Enum.Material.Neon
		)
	end

	createPart(
		model,
		"TopTrimNorth",
		Vector3.new(16.7, 0.55, 0.55),
		CFrame.new(origin + Vector3.new(0, 13, -8)),
		frameColor,
		Enum.Material.Neon
	)
	createPart(
		model,
		"TopTrimSouth",
		Vector3.new(16.7, 0.55, 0.55),
		CFrame.new(origin + Vector3.new(0, 13, 8)),
		frameColor,
		Enum.Material.Neon
	)
	createPart(
		model,
		"TopTrimWest",
		Vector3.new(0.55, 0.55, 16.7),
		CFrame.new(origin + Vector3.new(-8, 13, 0)),
		frameColor,
		Enum.Material.Neon
	)
	createPart(
		model,
		"TopTrimEast",
		Vector3.new(0.55, 0.55, 16.7),
		CFrame.new(origin + Vector3.new(8, 13, 0)),
		frameColor,
		Enum.Material.Neon
	)

	createPart(
		model,
		"BottomTrimNorth",
		Vector3.new(16.7, 0.55, 0.55),
		CFrame.new(origin + Vector3.new(0, 0.25, -8)),
		frameColor,
		Enum.Material.Neon
	)
	createPart(
		model,
		"BottomTrimSouth",
		Vector3.new(16.7, 0.55, 0.55),
		CFrame.new(origin + Vector3.new(0, 0.25, 8)),
		frameColor,
		Enum.Material.Neon
	)
	createPart(
		model,
		"BottomTrimWest",
		Vector3.new(0.55, 0.55, 16.7),
		CFrame.new(origin + Vector3.new(-8, 0.25, 0)),
		frameColor,
		Enum.Material.Neon
	)
	createPart(
		model,
		"BottomTrimEast",
		Vector3.new(0.55, 0.55, 16.7),
		CFrame.new(origin + Vector3.new(8, 0.25, 0)),
		frameColor,
		Enum.Material.Neon
	)

	local roofBar = createPart(
		model,
		"RoofSignBar",
		Vector3.new(16.7, 0.6, 0.6),
		CFrame.new(origin + Vector3.new(0, 13, 0)),
		frameColor,
		Enum.Material.Neon
	)

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "BanCageSign"
	billboard.Adornee = roofBar
	billboard.Size = UDim2.fromOffset(220, 48)
	billboard.StudsOffset = Vector3.new(0, 2.2, 0)
	billboard.AlwaysOnTop = false
	billboard.MaxDistance = 180

	local label = Instance.new("TextLabel")
	label.Name = "SignLabel"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.Text = "BAN CAGE"
	label.TextColor3 = Color3.fromRGB(255, 60, 70)
	label.TextStrokeColor3 = Color3.new(0, 0, 0)
	label.TextStrokeTransparency = 0.2
	label.TextScaled = true
	label.Parent = billboard

	billboard.Parent = roofBar
	model.Parent = Workspace
	return model
end

local function clearCharacterPunishmentVisuals(character: Model)
	for _, visualName in { "ExposedVest", "ExposedVestBillboard", "BuiltDifferentTag" } do
		local found = character:FindFirstChild(visualName, true)
		while found do
			found:Destroy()
			found = character:FindFirstChild(visualName, true)
		end
	end
end

local function applyCharacterPunishmentVisuals(player: Player, character: Model)
	clearCharacterPunishmentVisuals(character)

	local punishment = activePunishments[player.UserId]
	if punishment == "exposedNerf" then
		local torso = character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
		if torso and torso:IsA("BasePart") then
			local vest = Instance.new("Part")
			vest.Name = "ExposedVest"
			vest.Size = torso.Size + Vector3.new(0.35, 0.25, 0.35)
			vest.Color = Color3.fromRGB(255, 85, 25)
			vest.Material = Enum.Material.Neon
			vest.Transparency = 0.15
			vest.Massless = true
			vest.CanCollide = false
			vest.CanTouch = false
			vest.CanQuery = false
			vest.TopSurface = Enum.SurfaceType.Smooth
			vest.BottomSurface = Enum.SurfaceType.Smooth
			vest.CFrame = torso.CFrame
			vest.Parent = character

			local weld = Instance.new("WeldConstraint")
			weld.Name = "ExposedVestWeld"
			weld.Part0 = torso
			weld.Part1 = vest
			weld.Parent = vest
		end

		local head = character:FindFirstChild("Head")
		local anchor = if head and head:IsA("BasePart")
			then head
			elseif torso and torso:IsA("BasePart") then torso
			else nil
		if anchor then
			local billboard = Instance.new("BillboardGui")
			billboard.Name = "ExposedVestBillboard"
			billboard.Adornee = anchor
			billboard.Size = UDim2.fromOffset(180, 36)
			billboard.StudsOffset = Vector3.new(0, 2.8, 0)
			billboard.AlwaysOnTop = false
			billboard.MaxDistance = 140

			local label = Instance.new("TextLabel")
			label.Name = "ExposedText"
			label.Size = UDim2.fromScale(1, 1)
			label.BackgroundTransparency = 1
			label.Font = Enum.Font.GothamBold
			label.Text = "EXPOSED"
			label.TextColor3 = Color3.fromRGB(255, 90, 30)
			label.TextStrokeColor3 = Color3.new(0, 0, 0)
			label.TextStrokeTransparency = 0.2
			label.TextScaled = true
			label.Parent = billboard

			billboard.Parent = anchor
		end
	end

	if activeBuiltDifferent[player.UserId] == true then
		local head = character:FindFirstChild("Head")
		if head and head:IsA("BasePart") then
			local billboard = Instance.new("BillboardGui")
			billboard.Name = "BuiltDifferentTag"
			billboard.Adornee = head
			billboard.Size = UDim2.fromOffset(220, 38)
			billboard.StudsOffset = Vector3.new(0, 2.8, 0)
			billboard.AlwaysOnTop = false
			billboard.MaxDistance = 140

			local label = Instance.new("TextLabel")
			label.Name = "BuiltDifferentText"
			label.Size = UDim2.fromScale(1, 1)
			label.BackgroundTransparency = 1
			label.Font = Enum.Font.GothamBold
			label.Text = "★ BUILT DIFFERENT ★"
			label.TextColor3 = Color3.fromRGB(255, 215, 75)
			label.TextStrokeColor3 = Color3.fromRGB(80, 50, 0)
			label.TextStrokeTransparency = 0.15
			label.TextScaled = true
			label.Parent = billboard

			billboard.Parent = head
		end
	end
end

local function syncPlayerPunishmentAttributes(player: Player)
	player:SetAttribute("ActivePunishment", activePunishments[player.UserId] or "")
	player:SetAttribute("BuiltDifferent", activeBuiltDifferent[player.UserId] == true)
end

local function teleportCharacter(character: Model, targetCFrame: CFrame)
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
	end
	character:PivotTo(targetCFrame)
end

local function clearVerdictEffects()
	verdictEffectToken += 1
	if activeBanHammer then
		activeBanHammer:Destroy()
		activeBanHammer = nil
	end
	if activeBanBillboard then
		activeBanBillboard:Destroy()
		activeBanBillboard = nil
	end
end

local function pickCosmeticExecutioner(lastVotes: { [Player]: PadVote }, accusedPlayer: Player): Player?
	local nonAccusedVoter: Player? = nil
	local soloAccusedVoter: Player? = nil

	for _, connectedPlayer in Players:GetPlayers() do
		if connectedPlayer.Parent ~= Players then
			continue
		end
		if lastVotes[connectedPlayer] == "BAN" then
			if connectedPlayer ~= accusedPlayer then
				nonAccusedVoter = connectedPlayer
				break
			else
				soloAccusedVoter = connectedPlayer
			end
		end
	end

	if nonAccusedVoter then
		return nonAccusedVoter
	end
	if soloAccusedVoter then
		return soloAccusedVoter
	end
	if accusedPlayer.Parent == Players then
		return accusedPlayer
	end
	return nil
end

local function spawnBanVerdictVisuals(podium: BasePart, hammerStyle: BanHammerStyle, effectStyle: BanEffectStyle)
	clearVerdictEffects()
	local token = verdictEffectToken
	local scale = math.max(0.5, hammerStyle.scale)

	local hammerModel = Instance.new("Model")
	hammerModel.Name = "TribunalBanHammer"

	local head = Instance.new("Part")
	head.Name = "Head"
	head.Size = Vector3.new(4.4, 2.4, 2.4) * scale
	head.Color = hammerStyle.headColor
	head.Material = hammerStyle.headMaterial
	head.Anchored = true
	head.CanCollide = false
	head.CanTouch = false
	head.CanQuery = false
	head.TopSurface = Enum.SurfaceType.Smooth
	head.BottomSurface = Enum.SurfaceType.Smooth
	head.CFrame = CFrame.new(0, 0, 0)
	head.Parent = hammerModel

	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.7, 6.4, 0.7) * scale
	handle.Color = hammerStyle.handleColor
	handle.Material = hammerStyle.handleMaterial
	handle.Anchored = true
	handle.CanCollide = false
	handle.CanTouch = false
	handle.CanQuery = false
	handle.TopSurface = Enum.SurfaceType.Smooth
	handle.BottomSurface = Enum.SurfaceType.Smooth
	handle.CFrame = CFrame.new(0, 4.4 * scale, 0)
	handle.Parent = hammerModel

	local accentBand = Instance.new("Part")
	accentBand.Name = "AccentBand"
	accentBand.Size = Vector3.new(1.1, 2.55, 2.55) * scale
	accentBand.Color = hammerStyle.trimColor
	accentBand.Material = hammerStyle.trimMaterial
	accentBand.Anchored = true
	accentBand.CanCollide = false
	accentBand.CanTouch = false
	accentBand.CanQuery = false
	accentBand.TopSurface = Enum.SurfaceType.Smooth
	accentBand.BottomSurface = Enum.SurfaceType.Smooth
	accentBand.CFrame = CFrame.new(0, 0, 0)
	accentBand.Parent = hammerModel

	hammerModel.PrimaryPart = head

	local podiumTop = podium.Position + Vector3.new(0, podium.Size.Y * 0.5, 0)
	local startCF = CFrame.new(podiumTop + Vector3.new(0, 12, -2)) * CFrame.Angles(math.rad(-55), 0, 0)
	local endCF = CFrame.new(podiumTop + Vector3.new(0, 1.2 * scale + 0.15, 0))

	hammerModel:PivotTo(startCF)
	hammerModel.Parent = Workspace
	activeBanHammer = hammerModel
	Debris:AddItem(hammerModel, Config.TribunalVerdictDuration + 0.5)

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "TribunalBanBillboard"
	billboard.Adornee = podium
	billboard.Size = UDim2.fromOffset(260, 72)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, 9.5, 0)
	billboard.AlwaysOnTop = true

	local bannerLabel = Instance.new("TextLabel")
	bannerLabel.Name = "BannedText"
	bannerLabel.Size = UDim2.fromScale(1, 1)
	bannerLabel.BackgroundTransparency = 1
	bannerLabel.Font = Enum.Font.GothamBold
	bannerLabel.Text = "BANNED!"
	bannerLabel.TextColor3 = effectStyle.primaryColor
	bannerLabel.TextStrokeColor3 = Color3.new(0, 0, 0)
	bannerLabel.TextStrokeTransparency = 0.15
	bannerLabel.TextScaled = true
	bannerLabel.Parent = billboard

	billboard.Parent = podium
	activeBanBillboard = billboard
	Debris:AddItem(billboard, Config.TribunalVerdictDuration + 0.5)

	task.spawn(function()
		local slamDuration = 0.35
		local startedAt = time()
		while verdictEffectToken == token and activeBanHammer == hammerModel and hammerModel.Parent ~= nil do
			local alpha = math.clamp((time() - startedAt) / slamDuration, 0, 1)
			local eased = alpha * alpha * alpha
			hammerModel:PivotTo(startCF:Lerp(endCF, eased))
			if alpha >= 1 then
				break
			end
			task.wait()
		end
	end)
end

local function clearPodiumHighlight(player: Player)
	local highlight = podiumHighlights[player]
	if highlight then
		highlight:Destroy()
		podiumHighlights[player] = nil
	end
end

local function getPlayerPoints(player: Player): number
	local leaderstats = player:FindFirstChild("leaderstats")
	local points = if leaderstats then leaderstats:FindFirstChild("Points") else nil
	if points and points:IsA("IntValue") then
		return points.Value
	end
	return 0
end

local function spawnCharacterAsync(player: Player)
	if loadingCharacters[player] or player.Parent ~= Players then
		return
	end
	loadingCharacters[player] = true
	task.spawn(function()
		if player.Parent == Players then
			pcall(function()
				player:LoadCharacter()
			end)
		end
		loadingCharacters[player] = nil
	end)
end

local function clearRoundTracking()
	table.clear(flagsBySuspect)
	table.clear(flagCounts)
	table.clear(lastFlaggedAt)
	table.clear(lastKillerByVictim)
end

local function placeDefendantOnPodium(player: Player, character: Model, courtroom: CourtroomRefs)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then
		return
	end
	local podiumTop = courtroom.podium.Position + Vector3.new(0, courtroom.podium.Size.Y * 0.5 + 3, 0)
	teleportCharacter(character, CFrame.lookAt(podiumTop, podiumTop + Vector3.new(0, 0, 1)))
	if not isStudioSolo() then
		if not lockedDefendantStats[player] then
			lockedDefendantStats[player] = {
				walkSpeed = humanoid.WalkSpeed,
				jumpPower = humanoid.JumpPower,
				jumpHeight = humanoid.JumpHeight,
			}
		end
		humanoid.WalkSpeed = 0
		humanoid.JumpPower = 0
		humanoid.JumpHeight = 0
	end
end

local function onCharacterAdded(player: Player, character: Model)
	loadingCharacters[player] = nil
	clearPodiumHighlight(player)

	local existingDied = diedConnections[player]
	if existingDied then
		existingDied:Disconnect()
		diedConnections[player] = nil
	end

	local humanoid = character:WaitForChild("Humanoid", 5)
	if not humanoid or not humanoid:IsA("Humanoid") or player.Character ~= character or player.Parent ~= Players then
		return
	end

	diedConnections[player] = humanoid.Died:Connect(function()
		local token = (respawnTokens[player] or 0) + 1
		respawnTokens[player] = token

		local currentState = roundStateRef
		local phase = if currentState then currentState:GetAttribute("Phase") else nil
		if phase == "Tribunal" then
			return
		end

		local delaySeconds = if phase == "Firefight" then Config.RespawnDelay else Config.NonCombatRespawnDelay
		task.delay(delaySeconds, function()
			if respawnTokens[player] ~= token or player.Parent ~= Players then
				return
			end
			local latestState = roundStateRef
			if latestState and latestState:GetAttribute("Phase") == "Tribunal" then
				return
			end
			local currentCharacter = player.Character
			local currentHumanoid = if currentCharacter then currentCharacter:FindFirstChildOfClass("Humanoid") else nil
			if not currentCharacter or not currentHumanoid or currentHumanoid.Health <= 0 then
				spawnCharacterAsync(player)
			end
		end)
	end)

	local root = character:WaitForChild("HumanoidRootPart", 5)
	if not root or not root:IsA("BasePart") or player.Character ~= character or player.Parent ~= Players then
		return
	end

	local roundState = roundStateRef
	local phase = if roundState then roundState:GetAttribute("Phase") else nil
	if phase == "Tribunal" then
		local courtroom = ensureCourtroom()
		if player.UserId == currentAccusedUserId then
			placeDefendantOnPodium(player, character, courtroom)
		else
			local spawnCFrame =
				CFrame.lookAt(courtroom.voterSpawnCenter, courtroom.voterSpawnCenter + Vector3.new(0, 0, -1))
			teleportCharacter(character, spawnCFrame)
		end
	elseif phase == "Firefight" and activePunishments[player.UserId] == "banCage" then
		ensureBanCage()
		teleportCharacter(character, CFrame.new(Config.BanCageOrigin + Vector3.new(0, 3.5, 0)))
	else
		teleportCharacter(character, ArenaManager.GetBestSpawnCFrame(player))
	end

	applyCharacterPunishmentVisuals(player, character)
end

local function setupPlayer(player: Player)
	respawnTokens[player] = respawnTokens[player] or 0
	syncPlayerPunishmentAttributes(player)
	characterAddedConnections[player] = player.CharacterAdded:Connect(function(character)
		onCharacterAdded(player, character)
	end)
	if player.Character then
		task.spawn(onCharacterAdded, player, player.Character)
	else
		spawnCharacterAsync(player)
	end
end

local function isOnPad(position: Vector3, pad: BasePart): boolean
	local halfX = pad.Size.X * 0.5
	local halfZ = pad.Size.Z * 0.5
	local padTopY = pad.Position.Y + pad.Size.Y * 0.5
	return math.abs(position.X - pad.Position.X) <= halfX
		and math.abs(position.Z - pad.Position.Z) <= halfZ
		and position.Y >= padTopY - 2
		and position.Y <= padTopY + 14
end

local function waitCountdown(roundState: Folder, duration: number, onTick: (() -> ())?)
	local deadline = time() + duration
	local remaining = duration
	roundState:SetAttribute("RemainingTime", remaining)
	while remaining > 0 do
		if onTick then
			onTick()
		end
		local waitTime = math.min(0.1, math.max(0.01, deadline - time()))
		task.wait(waitTime)
		local nextRemaining = math.max(0, math.ceil(deadline - time()))
		if nextRemaining ~= remaining then
			remaining = nextRemaining
			roundState:SetAttribute("RemainingTime", remaining)
		end
	end
	if onTick then
		onTick()
	end
end

function TribunalManager.GetActivePunishment(player: Player): BanPunishment?
	return activePunishments[player.UserId]
end

function TribunalManager.OnPlayerEliminated(killer: Player, victim: Player)
	if killer.Parent ~= Players or victim.Parent ~= Players then
		return
	end
	lastKillerByVictim[victim] = killer.UserId
	local clip = ReplayRecorder.CaptureClip(killer)
	if clip and playKillcamRemote and victim.Parent == Players then
		playKillcamRemote:FireClient(victim, clip)
	end
end

function TribunalManager.FlagSuspect(flagger: Player, targetUserId: number): (boolean, string)
	if flagger.Parent ~= Players then
		return false, "Player unavailable."
	end
	if not isFinitePositiveInteger(targetUserId) then
		return false, "Invalid suspect."
	end
	local roundState = roundStateRef
	if not roundState or roundState:GetAttribute("Phase") ~= "Firefight" then
		return false, "Flagging is only open during Firefight."
	end

	if targetUserId == flagger.UserId and not isStudioSolo() then
		return false, "You cannot flag yourself."
	end

	local targetPlayer = Players:GetPlayerByUserId(targetUserId)
	if not targetPlayer or targetPlayer.Parent ~= Players then
		return false, "Suspect is no longer connected."
	end

	local suspectFlags = flagsBySuspect[targetUserId]
	if suspectFlags and suspectFlags[flagger.UserId] then
		return false, "You already flagged " .. targetPlayer.Name .. "."
	end

	if not suspectFlags then
		suspectFlags = {}
		flagsBySuspect[targetUserId] = suspectFlags
	end
	suspectFlags[flagger.UserId] = true
	flagCounts[targetUserId] = (flagCounts[targetUserId] or 0) + 1
	lastFlaggedAt[targetUserId] = time()
	ReplayRecorder.PinSuspectClip(targetUserId)

	return true, "Flagged " .. targetPlayer.Name .. "."
end

function TribunalManager.ShouldRunTribunal(): boolean
	for userId, count in flagCounts do
		if count >= 1 and Players:GetPlayerByUserId(userId) ~= nil then
			return true
		end
	end
	return false
end

function TribunalManager.RunTribunal(roundState: Folder)
	clearVerdictEffects()

	local accusedPlayer: Player? = nil
	local bestCount = 0
	local bestFlagTime = -math.huge
	for userId, count in flagCounts do
		if count >= 1 then
			local candidate = Players:GetPlayerByUserId(userId)
			if candidate then
				local flaggedTime = lastFlaggedAt[userId] or 0
				if count > bestCount or (count == bestCount and flaggedTime > bestFlagTime) then
					accusedPlayer = candidate
					bestCount = count
					bestFlagTime = flaggedTime
				end
			end
		end
	end

	if not accusedPlayer then
		return
	end

	local accusedUserId = accusedPlayer.UserId
	local accusedName = accusedPlayer.Name
	currentAccusedUserId = accusedUserId

	for _, player in Players:GetPlayers() do
		respawnTokens[player] = (respawnTokens[player] or 0) + 1
	end
	CheatManager.RestoreAllMovement()

	local courtroom = ensureCourtroom()

	for _, player in Players:GetPlayers() do
		local character = player.Character
		local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
		if not character or not humanoid or humanoid.Health <= 0 then
			spawnCharacterAsync(player)
		end
	end

	local spawnDeadline = time() + 2
	while time() < spawnDeadline do
		local allReady = true
		for _, player in Players:GetPlayers() do
			local character = player.Character
			local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
			local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
			if not character or not root or not humanoid or humanoid.Health <= 0 then
				allReady = false
				break
			end
		end
		if allReady then
			break
		end
		task.wait(0.05)
	end

	for _, player in Players:GetPlayers() do
		clearPodiumHighlight(player)
		local character = player.Character
		local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
		if humanoid and humanoid.Health > 0 then
			humanoid.Health = humanoid.MaxHealth
		end
	end

	if accusedPlayer.Parent == Players and accusedPlayer.Character then
		placeDefendantOnPodium(accusedPlayer, accusedPlayer.Character, courtroom)
	end

	local voters: { Player } = {}
	for _, player in Players:GetPlayers() do
		if player ~= accusedPlayer then
			table.insert(voters, player)
		end
	end
	for index, voter in voters do
		local character = voter.Character
		local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
		if character and humanoid and humanoid.Health > 0 then
			local xOffset = if #voters == 1 then 0 else -18 + (index - 1) * (36 / (#voters - 1))
			local pos = courtroom.voterSpawnCenter + Vector3.new(xOffset, 0, 0)
			teleportCharacter(character, CFrame.lookAt(pos, pos + Vector3.new(0, 0, -1)))
		end
	end

	roundState:SetAttribute("BanVotes", 0)
	roundState:SetAttribute("LegitVotes", 0)
	roundState:SetAttribute("TribunalStage", "Replay")
	courtroom.backdropText.Text = string.format("TRIBUNAL COURTROOM\nREVIEWING: %s", accusedName)

	local clip = ReplayRecorder.GetSuspectClip(accusedUserId)
	if tribunalEventRemote then
		local replayPayload: TribunalEventPayload = {
			stage = "Replay",
			accusedUserId = accusedUserId,
			accusedName = accusedName,
			duration = Config.TribunalReplayDuration,
			clip = clip,
		}
		tribunalEventRemote:FireAllClients(replayPayload)
	end

	waitCountdown(roundState, Config.TribunalReplayDuration, nil)

	roundState:SetAttribute("TribunalStage", "Voting")
	if tribunalEventRemote then
		local votingPayload: TribunalEventPayload = {
			stage = "Voting",
			accusedUserId = accusedUserId,
			accusedName = accusedName,
			duration = Config.TribunalVoteDuration,
		}
		tribunalEventRemote:FireAllClients(votingPayload)
	end

	local lastVotes: { [Player]: PadVote } = {}
	local banVotes = 0
	local legitVotes = 0

	local function pollVotes()
		local nextVotes: { [Player]: PadVote } = {}
		local nextBan = 0
		local nextLegit = 0
		local soloStudio = isStudioSolo()

		for _, player in Players:GetPlayers() do
			if player.Parent ~= Players then
				continue
			end
			if player == accusedPlayer and not soloStudio then
				continue
			end
			local character = player.Character
			local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
			local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
			if not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then
				continue
			end

			local vote: PadVote = "NONE"
			if isOnPad(root.Position, courtroom.banPad) then
				vote = "BAN"
				nextBan += 1
			elseif isOnPad(root.Position, courtroom.legitPad) then
				vote = "LEGIT"
				nextLegit += 1
			end
			nextVotes[player] = vote
		end

		lastVotes = nextVotes
		if nextBan ~= banVotes then
			banVotes = nextBan
			roundState:SetAttribute("BanVotes", banVotes)
		end
		if nextLegit ~= legitVotes then
			legitVotes = nextLegit
			roundState:SetAttribute("LegitVotes", legitVotes)
		end
		courtroom.backdropText.Text =
			string.format("VOTE NOW: %s\nBAN: %d  |  LEGIT: %d", accusedName, banVotes, legitVotes)
	end

	waitCountdown(roundState, Config.TribunalVoteDuration, pollVotes)

	local votedBan = banVotes > legitVotes
	local wasCheating = CheatManager.WasCheating(accusedUserId)
	local outcome: TribunalOutcome
	if wasCheating and votedBan then
		outcome = "EXPOSED"
	elseif not wasCheating and votedBan then
		outcome = "SKILL ISSUE"
	elseif wasCheating and not votedBan then
		outcome = "UNDETECTED"
	else
		outcome = "LEGIT"
	end

	if outcome == "EXPOSED" then
		pendingPunishments[accusedUserId] = nextPunishment()
		if accusedPlayer.Parent == Players then
			MatchStats.RecordBanReceived(accusedPlayer)
			local currentPoints = getPlayerPoints(accusedPlayer)
			if currentPoints > 0 then
				PointsManager.DeductPoints(accusedPlayer, math.min(Config.TribunalExposedPenalty, currentPoints))
			end
		end
		for voter, vote in lastVotes do
			if voter.Parent == Players and vote == "BAN" then
				PointsManager.AddPoints(voter, Config.TribunalCorrectVoteReward)
				MatchStats.RecordCorrectBan(voter)
			end
		end
		local flaggers = flagsBySuspect[accusedUserId]
		if flaggers then
			for flaggerUserId in flaggers do
				local flagger = Players:GetPlayerByUserId(flaggerUserId)
				if flagger and flagger.Parent == Players then
					PointsManager.AddPoints(flagger, Config.TribunalFlagBonus)
				end
			end
		end
	elseif outcome == "SKILL ISSUE" then
		pendingBuiltDifferent[accusedUserId] = true
		if accusedPlayer.Parent == Players then
			PointsManager.AddPoints(accusedPlayer, Config.TribunalFalseBanReward)
			MatchStats.RecordFalseBanSurvived(accusedPlayer)
			MatchStats.RecordBanReceived(accusedPlayer)
		end
		for voter, vote in lastVotes do
			if voter.Parent == Players then
				if vote == "LEGIT" then
					PointsManager.AddPoints(voter, Config.TribunalCorrectVoteReward)
				elseif vote == "BAN" then
					local penalty = math.min(Config.TribunalCriedWolfPenalty, getPlayerPoints(voter))
					if penalty > 0 then
						PointsManager.DeductPoints(voter, penalty)
					end
				end
			end
		end
	elseif outcome == "UNDETECTED" then
		if accusedPlayer.Parent == Players then
			PointsManager.AddPoints(accusedPlayer, Config.TribunalUndetectedReward)
		end
	else
		if accusedPlayer.Parent == Players then
			PointsManager.AddPoints(accusedPlayer, Config.TribunalLegitVoteReward)
		end
		for voter, vote in lastVotes do
			if voter.Parent == Players and vote == "LEGIT" then
				PointsManager.AddPoints(voter, Config.TribunalLegitVoteReward)
			end
		end
	end

	CheatManager.OnRoundResolved(accusedUserId, outcome)

	if votedBan and accusedPlayer.Parent == Players and accusedPlayer.Character then
		local character = accusedPlayer.Character
		local highlight = Instance.new("Highlight")
		highlight.Name = "TribunalVerdictHighlight"
		highlight.FillColor = Color3.fromRGB(231, 76, 60)
		highlight.OutlineColor = Color3.new(1, 1, 1)
		highlight.FillTransparency = 0.3
		highlight.Parent = character
		podiumHighlights[accusedPlayer] = highlight

		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Health > 0 then
			humanoid.Health = 0
		end
	end

	local banEffectId: string? = nil
	if votedBan then
		local executioner = pickCosmeticExecutioner(lastVotes, accusedPlayer)
		local hammerStyle = CosmeticManager.GetBanHammerStyle(executioner)
		local effectStyle = CosmeticManager.GetBanEffectStyle(executioner)
		banEffectId = effectStyle.id
		spawnBanVerdictVisuals(courtroom.podium, hammerStyle, effectStyle)
	end

	roundState:SetAttribute("TribunalStage", "Verdict")
	courtroom.backdropText.Text = string.format(
		"VERDICT: %s\n%s (%s)\nBAN: %d  |  LEGIT: %d",
		outcome,
		accusedName,
		if wasCheating then "CHEATING" else "CLEAN",
		banVotes,
		legitVotes
	)

	if tribunalEventRemote then
		local verdictPayload: TribunalEventPayload = {
			stage = "Verdict",
			accusedUserId = accusedUserId,
			accusedName = accusedName,
			duration = Config.TribunalVerdictDuration,
			outcome = outcome,
			votedBan = votedBan,
			wasCheating = wasCheating,
			banVotes = banVotes,
			legitVotes = legitVotes,
			banEffectId = banEffectId,
		}
		tribunalEventRemote:FireAllClients(verdictPayload)
	end

	waitCountdown(roundState, Config.TribunalVerdictDuration, nil)

	currentAccusedUserId = nil
	roundState:SetAttribute("TribunalStage", "")
	roundState:SetAttribute("BanVotes", 0)
	roundState:SetAttribute("LegitVotes", 0)
	courtroom.backdropText.Text = "TRIBUNAL COURTROOM"
end

function TribunalManager.Start()
	if started then
		return
	end
	started = true

	Players.CharacterAutoLoads = false

	local roundState = ReplicatedStorage:WaitForChild("RoundState")
	assert(roundState:IsA("Folder"), "RoundState must be a Folder")
	roundStateRef = roundState
	roundState:SetAttribute("TribunalStage", "")
	roundState:SetAttribute("BanVotes", 0)
	roundState:SetAttribute("LegitVotes", 0)

	local remoteFolder = Instance.new("Folder")
	remoteFolder.Name = "TribunalRemotes"

	local flagSuspect = Instance.new("RemoteFunction")
	flagSuspect.Name = "FlagSuspect"
	flagSuspect.Parent = remoteFolder

	local playKillcam = Instance.new("RemoteEvent")
	playKillcam.Name = "PlayKillcam"
	playKillcam.Parent = remoteFolder
	playKillcamRemote = playKillcam

	local tribunalEvent = Instance.new("RemoteEvent")
	tribunalEvent.Name = "TribunalEvent"
	tribunalEvent.Parent = remoteFolder
	tribunalEventRemote = tribunalEvent

	local fireTomato = Instance.new("RemoteEvent")
	fireTomato.Name = "FireTomato"
	fireTomato.Parent = remoteFolder

	local tomatoProjectile = Instance.new("RemoteEvent")
	tomatoProjectile.Name = "TomatoProjectile"
	tomatoProjectile.Parent = remoteFolder
	tomatoProjectileRemote = tomatoProjectile

	local tomatoSplat = Instance.new("RemoteEvent")
	tomatoSplat.Name = "TomatoSplat"
	tomatoSplat.Parent = remoteFolder
	tomatoSplatRemote = tomatoSplat

	fireTomato.OnServerEvent:Connect(function(player: Player, reportedOrigin: unknown, reportedDirection: unknown)
		if player.Parent ~= Players then
			return
		end
		local currentState = roundStateRef
		if not currentState or currentState:GetAttribute("Phase") ~= "Firefight" then
			return
		end
		if activePunishments[player.UserId] ~= "banCage" then
			return
		end
		local character = player.Character
		if not character then
			return
		end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		local head = character:FindFirstChild("Head")
		if not humanoid or humanoid.Health <= 0 or not head or not head:IsA("BasePart") then
			return
		end
		if not isFiniteVector3(reportedOrigin) or not isFiniteVector3(reportedDirection) then
			return
		end
		local originVec = reportedOrigin :: Vector3
		local dirVec = reportedDirection :: Vector3
		if (originVec - head.Position).Magnitude > 6 then
			return
		end
		local dirMag = dirVec.Magnitude
		if dirMag < 0.99 or dirMag > 1.01 then
			return
		end
		local now = time()
		if now - (lastTomatoAt[player] or -math.huge) < Config.TomatoCooldown then
			return
		end
		lastTomatoAt[player] = now

		local direction = dirVec.Unit
		local origin = head.Position + direction * 1.2
		local velocity = direction * Config.TomatoSpeed
		local gravity = Vector3.new(0, -Config.TomatoGravity, 0)
		local maxFlight = Config.TomatoMaxFlightTime
		local dtStep = 0.05

		local rayParams = RaycastParams.new()
		rayParams.FilterType = Enum.RaycastFilterType.Exclude
		local filterInstances: { Instance } = { character }
		local banCage = Workspace:FindFirstChild("BanCage")
		if banCage then
			table.insert(filterInstances, banCage)
		end
		rayParams.FilterDescendantsInstances = filterInstances
		rayParams.IgnoreWater = true

		local impactPos = origin + velocity * maxFlight + 0.5 * gravity * maxFlight * maxFlight
		local flightTime = maxFlight
		local prevPos = origin
		local elapsed = 0
		while elapsed < maxFlight do
			local nextElapsed = math.min(maxFlight, elapsed + dtStep)
			local nextPos = origin + velocity * nextElapsed + 0.5 * gravity * nextElapsed * nextElapsed
			local segment = nextPos - prevPos
			local result = Workspace:Raycast(prevPos, segment, rayParams)
			if result then
				impactPos = result.Position
				local segLen = segment.Magnitude
				if segLen > 1e-4 then
					local frac = math.clamp((result.Position - prevPos).Magnitude / segLen, 0, 1)
					flightTime = elapsed + (nextElapsed - elapsed) * frac
				else
					flightTime = nextElapsed
				end
				break
			end
			prevPos = nextPos
			elapsed = nextElapsed
		end

		if tomatoProjectileRemote then
			tomatoProjectileRemote:FireAllClients(origin, velocity, impactPos, flightTime)
		end

		task.delay(flightTime, function()
			local latestState = roundStateRef
			if not latestState or latestState:GetAttribute("Phase") ~= "Firefight" then
				return
			end
			if not tomatoSplatRemote then
				return
			end
			for _, victim in Players:GetPlayers() do
				if victim == player or victim.Parent ~= Players then
					continue
				end
				local victimChar = victim.Character
				local victimHumanoid = if victimChar then victimChar:FindFirstChildOfClass("Humanoid") else nil
				local victimRoot = if victimChar then victimChar:FindFirstChild("HumanoidRootPart") else nil
				if victimHumanoid and victimHumanoid.Health > 0 and victimRoot and victimRoot:IsA("BasePart") then
					if (victimRoot.Position - impactPos).Magnitude <= Config.TomatoSplashRadius then
						tomatoSplatRemote:FireClient(victim)
					end
				end
			end
		end)
	end)

	flagSuspect.OnServerInvoke = function(flagger: Player, targetUserId: unknown): (boolean, string)
		if flagger.Parent ~= Players then
			return false, "Player unavailable."
		end
		if not isFinitePositiveInteger(targetUserId) then
			return false, "Invalid suspect."
		end
		return TribunalManager.FlagSuspect(flagger, targetUserId :: number)
	end

	remoteFolder.Parent = ReplicatedStorage

	ensureCourtroom()
	ensureBanCage()

	Players.PlayerAdded:Connect(setupPlayer)
	Players.PlayerRemoving:Connect(function(player)
		local charConn = characterAddedConnections[player]
		if charConn then
			charConn:Disconnect()
			characterAddedConnections[player] = nil
		end
		local diedConn = diedConnections[player]
		if diedConn then
			diedConn:Disconnect()
			diedConnections[player] = nil
		end
		clearPodiumHighlight(player)
		loadingCharacters[player] = nil
		respawnTokens[player] = nil
		lockedDefendantStats[player] = nil
		lastKillerByVictim[player] = nil
		lastTomatoAt[player] = nil
	end)

	for _, player in Players:GetPlayers() do
		setupPlayer(player)
	end

	roundState:GetAttributeChangedSignal("Phase"):Connect(function()
		local phase = roundState:GetAttribute("Phase")
		for _, player in Players:GetPlayers() do
			respawnTokens[player] = (respawnTokens[player] or 0) + 1
		end

		if phase == "Intermission" then
			clearVerdictEffects()
			currentAccusedUserId = nil
			clearRoundTracking()
			table.clear(activePunishments)
			table.clear(activeBuiltDifferent)
			table.clear(lastTomatoAt)
			roundState:SetAttribute("TribunalStage", "")
			roundState:SetAttribute("BanVotes", 0)
			roundState:SetAttribute("LegitVotes", 0)

			local players = Players:GetPlayers()
			for _, player in players do
				clearPodiumHighlight(player)
				lockedDefendantStats[player] = nil
				syncPlayerPunishmentAttributes(player)

				local character = player.Character
				if character then
					clearCharacterPunishmentVisuals(character)
				end
				local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
				if not character or not humanoid or humanoid.Health <= 0 then
					spawnCharacterAsync(player)
				else
					humanoid.WalkSpeed = DEFAULT_WALK_SPEED
					humanoid.JumpPower = DEFAULT_JUMP_POWER
					humanoid.JumpHeight = DEFAULT_JUMP_HEIGHT
					humanoid.Health = humanoid.MaxHealth
					teleportCharacter(character, ArenaManager.GetBestSpawnCFrame(player))
				end
			end
		elseif phase == "Prep" then
			clearRoundTracking()
			table.clear(activePunishments)
			for userId, punishment in pendingPunishments do
				activePunishments[userId] = punishment
			end
			table.clear(pendingPunishments)

			table.clear(activeBuiltDifferent)
			for userId, isBuiltDifferent in pendingBuiltDifferent do
				activeBuiltDifferent[userId] = isBuiltDifferent
			end
			table.clear(pendingBuiltDifferent)

			for _, player in Players:GetPlayers() do
				syncPlayerPunishmentAttributes(player)
				if player.Character then
					applyCharacterPunishmentVisuals(player, player.Character)
				end
			end
		elseif phase == "Firefight" then
			ensureBanCage()
			for _, player in Players:GetPlayers() do
				local character = player.Character
				if not character then
					continue
				end
				local humanoid = character:FindFirstChildOfClass("Humanoid")
				if activePunishments[player.UserId] == "banCage" and humanoid and humanoid.Health > 0 then
					teleportCharacter(character, CFrame.new(Config.BanCageOrigin + Vector3.new(0, 3.5, 0)))
				end
				applyCharacterPunishmentVisuals(player, character)
			end
		end
	end)
end

return TribunalManager
