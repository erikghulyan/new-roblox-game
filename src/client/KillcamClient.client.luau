--!strict

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local CosmeticsConfig = require(ReplicatedStorage.Shared.CosmeticsConfig)

type SerializedClip = Config.SerializedClip
type SerializedFrame = Config.SerializedFrame
type SerializedShot = Config.SerializedShot
type TribunalStage = Config.TribunalStage
type TribunalOutcome = Config.TribunalOutcome

type TribunalPayload = {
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

local player = Players.LocalPlayer
player:SetAttribute("KillcamActive", false)
player:SetAttribute("FlagMenuOpen", false)
player:SetAttribute("TribunalReplayActive", false)

local playerGui = player:WaitForChild("PlayerGui")
local playerScripts = player:WaitForChild("PlayerScripts")
local roundState = ReplicatedStorage:WaitForChild("RoundState")
local tribunalRemotes = ReplicatedStorage:WaitForChild("TribunalRemotes")
local flagSuspectRemote = tribunalRemotes:WaitForChild("FlagSuspect") :: RemoteFunction
local playKillcamRemote = tribunalRemotes:WaitForChild("PlayKillcam") :: RemoteEvent
local tribunalEventRemote = tribunalRemotes:WaitForChild("TribunalEvent") :: RemoteEvent

local killcamActive = false
local flagMenuOpen = false
local activeKillcamSuspectUserId: number? = nil
local activeKillcamSuspectName = ""
local playbackGeneration = 0
local toastGeneration = 0
local flagInFlight = false
local flaggedThisRound: { [number]: boolean } = {}
local slotTargets: { [number]: Player } = {}
local currentTribunalStage: string = ""
local currentAccusedUserId: number? = nil
local currentAccusedName = ""
local banFlashToken = 0
local fxRng = Random.new()

-- HUD Construction
local gui = Instance.new("ScreenGui")
gui.Name = "TribunalHUD"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.ScreenInsets = Enum.ScreenInsets.None
gui.DisplayOrder = 15

local banFlashFrame = Instance.new("Frame")
banFlashFrame.Name = "BanFlashOverlay"
banFlashFrame.Size = UDim2.fromScale(1, 1)
banFlashFrame.BackgroundColor3 = Color3.fromRGB(255, 65, 75)
banFlashFrame.BackgroundTransparency = 1
banFlashFrame.BorderSizePixel = 0
banFlashFrame.ZIndex = 0
banFlashFrame.Visible = false
banFlashFrame.Parent = gui

local banFlashStroke = Instance.new("UIStroke")
banFlashStroke.Color = Color3.fromRGB(255, 110, 115)
banFlashStroke.Thickness = 18
banFlashStroke.Transparency = 1
banFlashStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
banFlashStroke.Parent = banFlashFrame

local function makeCorner(parent: GuiObject, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
end

local function makeStroke(parent: GuiObject, color: Color3, thickness: number, transparency: number?)
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.Transparency = transparency or 0
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = parent
	return stroke
end

-- Killcam Banner
local killcamBanner = Instance.new("Frame")
killcamBanner.Name = "KillcamBanner"
killcamBanner.AnchorPoint = Vector2.new(0.5, 0)
killcamBanner.Position = UDim2.new(0.5, 0, 0, 100)
killcamBanner.Size = UDim2.fromOffset(560, 52)
killcamBanner.BackgroundColor3 = Color3.fromRGB(28, 12, 16)
killcamBanner.BackgroundTransparency = 0.1
killcamBanner.BorderSizePixel = 0
killcamBanner.Visible = false
killcamBanner.Parent = gui
makeCorner(killcamBanner, 8)
makeStroke(killcamBanner, Color3.fromRGB(235, 76, 86), 2, 0.15)

local killcamLabel = Instance.new("TextLabel")
killcamLabel.Name = "KillcamText"
killcamLabel.Size = UDim2.new(1, -24, 1, 0)
killcamLabel.Position = UDim2.fromOffset(12, 0)
killcamLabel.BackgroundTransparency = 1
killcamLabel.Font = Enum.Font.GothamBold
killcamLabel.TextColor3 = Color3.fromRGB(255, 232, 232)
killcamLabel.TextSize = 18
killcamLabel.Text = ""
killcamLabel.Parent = killcamBanner

-- Firefight Flag Hint Pill
local flagHint = Instance.new("TextLabel")
flagHint.Name = "FlagHint"
flagHint.AnchorPoint = Vector2.new(0, 1)
flagHint.Position = UDim2.new(0, 18, 1, -24)
flagHint.Size = UDim2.fromOffset(192, 34)
flagHint.BackgroundColor3 = Color3.fromRGB(18, 21, 27)
flagHint.BackgroundTransparency = 0.2
flagHint.BorderSizePixel = 0
flagHint.Font = Enum.Font.GothamBold
flagHint.Text = "[F] FLAG SUSPECT"
flagHint.TextColor3 = Color3.fromRGB(228, 234, 242)
flagHint.TextSize = 13
flagHint.Visible = false
flagHint.Parent = gui
makeCorner(flagHint, 6)
makeStroke(flagHint, Color3.fromRGB(70, 82, 98), 1, 0.3)

-- Toast Notification
local toastBanner = Instance.new("Frame")
toastBanner.Name = "ToastBanner"
toastBanner.AnchorPoint = Vector2.new(0.5, 1)
toastBanner.Position = UDim2.new(0.5, 0, 1, -28)
toastBanner.Size = UDim2.fromOffset(440, 38)
toastBanner.BackgroundColor3 = Color3.fromRGB(18, 24, 32)
toastBanner.BackgroundTransparency = 0.1
toastBanner.BorderSizePixel = 0
toastBanner.Visible = false
toastBanner.Parent = gui
makeCorner(toastBanner, 8)
local toastStroke = makeStroke(toastBanner, Color3.fromRGB(100, 190, 255), 1.5, 0.2)

local toastLabel = Instance.new("TextLabel")
toastLabel.Name = "ToastText"
toastLabel.Size = UDim2.new(1, -20, 1, 0)
toastLabel.Position = UDim2.fromOffset(10, 0)
toastLabel.BackgroundTransparency = 1
toastLabel.Font = Enum.Font.GothamBold
toastLabel.TextColor3 = Color3.fromRGB(240, 245, 250)
toastLabel.TextSize = 15
toastLabel.Text = ""
toastLabel.Parent = toastBanner

-- Quick-Flag Menu Panel
local flagMenuPanel = Instance.new("Frame")
flagMenuPanel.Name = "FlagMenuPanel"
flagMenuPanel.AnchorPoint = Vector2.new(0.5, 0.5)
flagMenuPanel.Position = UDim2.fromScale(0.5, 0.5)
flagMenuPanel.Size = UDim2.fromOffset(340, 396)
flagMenuPanel.BackgroundColor3 = Color3.fromRGB(18, 21, 27)
flagMenuPanel.BackgroundTransparency = 0.06
flagMenuPanel.BorderSizePixel = 0
flagMenuPanel.Visible = false
flagMenuPanel.Parent = gui
makeCorner(flagMenuPanel, 10)
makeStroke(flagMenuPanel, Color3.fromRGB(235, 92, 92), 2, 0.2)

local flagMenuTitle = Instance.new("TextLabel")
flagMenuTitle.Name = "Title"
flagMenuTitle.Position = UDim2.fromOffset(14, 10)
flagMenuTitle.Size = UDim2.new(1, -28, 0, 26)
flagMenuTitle.BackgroundTransparency = 1
flagMenuTitle.Font = Enum.Font.GothamBold
flagMenuTitle.Text = "FLAG SUSPECT"
flagMenuTitle.TextColor3 = Color3.fromRGB(255, 118, 118)
flagMenuTitle.TextSize = 20
flagMenuTitle.TextXAlignment = Enum.TextXAlignment.Left
flagMenuTitle.Parent = flagMenuPanel

local flagMenuSubtitle = Instance.new("TextLabel")
flagMenuSubtitle.Name = "Subtitle"
flagMenuSubtitle.Position = UDim2.fromOffset(14, 36)
flagMenuSubtitle.Size = UDim2.new(1, -28, 0, 18)
flagMenuSubtitle.BackgroundTransparency = 1
flagMenuSubtitle.Font = Enum.Font.Gotham
flagMenuSubtitle.Text = "Press [1]-[9] or click player  |  [F] / [Esc] close"
flagMenuSubtitle.TextColor3 = Color3.fromRGB(170, 182, 196)
flagMenuSubtitle.TextSize = 12
flagMenuSubtitle.TextXAlignment = Enum.TextXAlignment.Left
flagMenuSubtitle.Parent = flagMenuPanel

local flagEmptyLabel = Instance.new("TextLabel")
flagEmptyLabel.Name = "EmptyMessage"
flagEmptyLabel.Position = UDim2.fromOffset(14, 70)
flagEmptyLabel.Size = UDim2.new(1, -28, 0, 34)
flagEmptyLabel.BackgroundTransparency = 1
flagEmptyLabel.Font = Enum.Font.Gotham
flagEmptyLabel.Text = "No other players connected."
flagEmptyLabel.TextColor3 = Color3.fromRGB(165, 175, 188)
flagEmptyLabel.TextSize = 14
flagEmptyLabel.Visible = false
flagEmptyLabel.Parent = flagMenuPanel

local slotButtons: { TextButton } = {}
for i = 1, 9 do
	local rowBtn = Instance.new("TextButton")
	rowBtn.Name = "Slot" .. tostring(i)
	rowBtn.Position = UDim2.fromOffset(14, 62 + (i - 1) * 32)
	rowBtn.Size = UDim2.new(1, -28, 0, 28)
	rowBtn.BackgroundColor3 = Color3.fromRGB(28, 33, 42)
	rowBtn.BorderSizePixel = 0
	rowBtn.Font = Enum.Font.GothamBold
	rowBtn.TextColor3 = Color3.fromRGB(238, 242, 248)
	rowBtn.TextSize = 14
	rowBtn.TextXAlignment = Enum.TextXAlignment.Left
	rowBtn.Modal = true
	rowBtn.Visible = false
	rowBtn.Parent = flagMenuPanel
	makeCorner(rowBtn, 6)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 10)
	pad.Parent = rowBtn
	slotButtons[i] = rowBtn
end

local closeMenuButton = Instance.new("TextButton")
closeMenuButton.Name = "CloseButton"
closeMenuButton.AnchorPoint = Vector2.new(0.5, 1)
closeMenuButton.Position = UDim2.new(0.5, 0, 1, -12)
closeMenuButton.Size = UDim2.new(1, -28, 0, 30)
closeMenuButton.BackgroundColor3 = Color3.fromRGB(45, 51, 62)
closeMenuButton.BorderSizePixel = 0
closeMenuButton.Font = Enum.Font.GothamBold
closeMenuButton.Text = "CLOSE [ESC]"
closeMenuButton.TextColor3 = Color3.fromRGB(235, 240, 247)
closeMenuButton.TextSize = 14
closeMenuButton.Modal = true
closeMenuButton.Parent = flagMenuPanel
makeCorner(closeMenuButton, 6)

-- Tribunal Banner & Verdict Panel
local tribunalBanner = Instance.new("Frame")
tribunalBanner.Name = "TribunalBanner"
tribunalBanner.AnchorPoint = Vector2.new(0.5, 0)
tribunalBanner.Position = UDim2.new(0.5, 0, 0, 98)
tribunalBanner.Size = UDim2.fromOffset(600, 92)
tribunalBanner.BackgroundColor3 = Color3.fromRGB(18, 21, 27)
tribunalBanner.BackgroundTransparency = 0.08
tribunalBanner.BorderSizePixel = 0
tribunalBanner.Visible = false
tribunalBanner.Parent = gui
makeCorner(tribunalBanner, 10)
local tribunalStroke = makeStroke(tribunalBanner, Color3.fromRGB(240, 188, 92), 2, 0.15)

local tribunalTitleLabel = Instance.new("TextLabel")
tribunalTitleLabel.Name = "Title"
tribunalTitleLabel.Position = UDim2.fromOffset(16, 8)
tribunalTitleLabel.Size = UDim2.new(1, -32, 0, 34)
tribunalTitleLabel.BackgroundTransparency = 1
tribunalTitleLabel.Font = Enum.Font.GothamBold
tribunalTitleLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
tribunalTitleLabel.TextSize = 21
tribunalTitleLabel.Text = ""
tribunalTitleLabel.Parent = tribunalBanner

local tribunalSubLabel = Instance.new("TextLabel")
tribunalSubLabel.Name = "Subtitle"
tribunalSubLabel.Position = UDim2.fromOffset(16, 46)
tribunalSubLabel.Size = UDim2.new(1, -32, 0, 36)
tribunalSubLabel.BackgroundTransparency = 1
tribunalSubLabel.Font = Enum.Font.GothamBold
tribunalSubLabel.TextColor3 = Color3.fromRGB(215, 224, 236)
tribunalSubLabel.TextSize = 17
tribunalSubLabel.Text = ""
tribunalSubLabel.Parent = tribunalBanner

gui.Parent = playerGui

-- InputContext / InputAction / InputBinding
local tribunalContext = Instance.new("InputContext")
tribunalContext.Name = "TribunalInputs"
tribunalContext.Priority = 2100
tribunalContext.Sink = false
tribunalContext.Enabled = false
tribunalContext.Parent = playerScripts

local menuContext = Instance.new("InputContext")
menuContext.Name = "FlagMenuInputs"
menuContext.Priority = 2200
menuContext.Sink = true
menuContext.Enabled = false
menuContext.Parent = playerScripts

local function createKeyAction(parentContext: InputContext, name: string, keyCode: Enum.KeyCode): InputAction
	local inputAction = Instance.new("InputAction")
	inputAction.Name = name
	inputAction.Type = Enum.InputActionType.Bool
	inputAction.Parent = parentContext
	local binding = Instance.new("InputBinding")
	binding.KeyCode = keyCode
	binding.Parent = inputAction
	return inputAction
end

local flagAction = createKeyAction(tribunalContext, "FlagSuspect", Enum.KeyCode.F)
local confirmFlagAction = createKeyAction(menuContext, "ConfirmFlag", Enum.KeyCode.F)
local closeMenuAction = createKeyAction(menuContext, "CloseMenu", Enum.KeyCode.Escape)

local slotKeyCodes: { Enum.KeyCode } = {
	Enum.KeyCode.One,
	Enum.KeyCode.Two,
	Enum.KeyCode.Three,
	Enum.KeyCode.Four,
	Enum.KeyCode.Five,
	Enum.KeyCode.Six,
	Enum.KeyCode.Seven,
	Enum.KeyCode.Eight,
	Enum.KeyCode.Nine,
}
local slotActions: { InputAction } = {}
for i, keyCode in slotKeyCodes do
	slotActions[i] = createKeyAction(menuContext, "Slot" .. tostring(i), keyCode)
end

-- Helpers
local function isSoloStudio(): boolean
	return RunService:IsStudio() and #Players:GetPlayers() == 1
end

local function showToast(message: string, isPositive: boolean)
	toastGeneration += 1
	local generation = toastGeneration
	toastLabel.Text = message
	toastStroke.Color = if isPositive then Color3.fromRGB(108, 232, 148) else Color3.fromRGB(240, 102, 102)
	toastBanner.Visible = true
	task.delay(2.5, function()
		if toastGeneration == generation then
			toastBanner.Visible = false
		end
	end)
end

local function restoreCustomCamera()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	camera.CameraType = Enum.CameraType.Custom
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if humanoid then
		camera.CameraSubject = humanoid
	end
end

local function refreshFlagMenuList()
	table.clear(slotTargets)
	local candidates: { Player } = {}
	for _, other in Players:GetPlayers() do
		if other ~= player then
			table.insert(candidates, other)
		end
	end
	table.sort(candidates, function(a: Player, b: Player): boolean
		return a.Name < b.Name
	end)

	local shownCount = math.min(#candidates, 9)
	flagEmptyLabel.Visible = shownCount == 0
	for i = 1, 9 do
		local btn = slotButtons[i]
		local target = if i <= shownCount then candidates[i] else nil
		if target then
			slotTargets[i] = target
			local alreadyFlagged = flaggedThisRound[target.UserId] == true
			btn.Text = if alreadyFlagged
				then string.format("[%d] %s  [FLAGGED]", i, target.Name)
				else string.format("[%d] %s", i, target.Name)
			btn.BackgroundColor3 = if alreadyFlagged then Color3.fromRGB(58, 30, 34) else Color3.fromRGB(28, 33, 42)
			btn.TextColor3 = if alreadyFlagged then Color3.fromRGB(255, 165, 165) else Color3.fromRGB(238, 242, 248)
			btn.Visible = true
		else
			btn.Visible = false
		end
	end
end

local function setFlagMenuOpen(open: boolean)
	if open and (roundState:GetAttribute("Phase") ~= "Firefight" or killcamActive) then
		open = false
	end
	flagMenuOpen = open
	player:SetAttribute("FlagMenuOpen", open)
	menuContext.Enabled = open
	flagMenuPanel.Visible = open
	if open then
		refreshFlagMenuList()
	end
end

local function submitFlag(targetUserId: number, targetName: string)
	if flagInFlight then
		return
	end
	if roundState:GetAttribute("Phase") ~= "Firefight" then
		return
	end
	flagInFlight = true
	task.spawn(function()
		local ok, accepted, message = pcall(function(): (boolean, string)
			return flagSuspectRemote:InvokeServer(targetUserId)
		end)
		flagInFlight = false
		if not ok then
			showToast("Flag failed: connection error.", false)
			return
		end
		if accepted then
			flaggedThisRound[targetUserId] = true
			if killcamActive and activeKillcamSuspectUserId == targetUserId then
				killcamLabel.Text = "KILLCAM: " .. activeKillcamSuspectName .. " — FLAGGED ✓"
			end
			showToast(
				if typeof(message) == "string" and message ~= "" then message else ("Flagged " .. targetName),
				true
			)
		else
			local errText = if typeof(message) == "string" and message ~= "" then message else "Unable to flag."
			if killcamActive and activeKillcamSuspectUserId == targetUserId then
				killcamLabel.Text = "KILLCAM: " .. activeKillcamSuspectName .. " — " .. errText
			end
			showToast(errText, false)
		end
		if flagMenuOpen then
			refreshFlagMenuList()
		end
	end)
end

local function safeVector3Finite(vec: Vector3): boolean
	return vec.X == vec.X
		and vec.Y == vec.Y
		and vec.Z == vec.Z
		and math.abs(vec.X) < math.huge
		and math.abs(vec.Y) < math.huge
		and math.abs(vec.Z) < math.huge
end

local function safeLookVector(vec: Vector3): Vector3
	if not safeVector3Finite(vec) or vec.Magnitude < 1e-4 then
		return Vector3.new(0, 0, -1)
	end
	return vec.Unit
end

local function spawnClipTracer(shot: SerializedShot)
	if not safeVector3Finite(shot.muzzle) or not safeVector3Finite(shot.impact) then
		return
	end
	local delta = shot.impact - shot.muzzle
	local length = delta.Magnitude
	if length < 0.05 then
		return
	end
	local tracer = Instance.new("Part")
	tracer.Name = "ReplayBulletTracer"
	tracer.Anchored = true
	tracer.CanCollide = false
	tracer.CanTouch = false
	tracer.CanQuery = false
	tracer.CastShadow = false
	tracer.Material = Enum.Material.Neon
	tracer.Color = Color3.fromRGB(255, 196, 86)
	tracer.Size = Vector3.new(0.08, 0.08, length)
	tracer.CFrame = CFrame.lookAt((shot.muzzle + shot.impact) / 2, shot.impact)
	tracer.Parent = Workspace
	Debris:AddItem(tracer, 0.22)
end

local function isClipModeValid(mode: "Killcam" | "Tribunal", generation: number): boolean
	if playbackGeneration ~= generation then
		return false
	end
	local phase = roundState:GetAttribute("Phase")
	if mode == "Killcam" then
		return phase == "Firefight"
	end
	return phase ~= "Intermission" and phase ~= "Prep"
end

local function createFxPart(
	name: string,
	shape: Enum.PartType,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	transparency: number,
	lifetime: number
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = shape
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material
	part.Transparency = transparency
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Parent = Workspace
	Debris:AddItem(part, lifetime)
	return part
end

local function playBanEffect(effectStyle: CosmeticsConfig.BanEffectStyle)
	local courtroom = Workspace:FindFirstChild("AdminCourtroom")
	local podium = if courtroom then courtroom:FindFirstChild("DefendantPodium") else nil
	if not podium or not podium:IsA("BasePart") then
		return
	end

	local origin = podium.Position + Vector3.new(0, 4, 0)
	local effectKind = effectStyle.effectKind

	if effectKind == "flash" then
		local coreSphere = createFxPart(
			"BanFlashSphere",
			Enum.PartType.Ball,
			Vector3.new(1.5, 1.5, 1.5),
			CFrame.new(origin),
			effectStyle.primaryColor,
			Enum.Material.Neon,
			0.1,
			2.5
		)
		local innerSphere = createFxPart(
			"BanFlashInner",
			Enum.PartType.Ball,
			Vector3.new(1, 1, 1),
			CFrame.new(origin),
			effectStyle.secondaryColor,
			Enum.Material.Neon,
			0.05,
			2.5
		)
		TweenService:Create(
			coreSphere,
			TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = Vector3.new(22, 22, 22), Transparency = 1 }
		):Play()
		TweenService:Create(
			innerSphere,
			TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = Vector3.new(14, 14, 14), Transparency = 1 }
		):Play()

		banFlashToken += 1
		local token = banFlashToken
		banFlashFrame.BackgroundColor3 = effectStyle.primaryColor
		banFlashFrame.BackgroundTransparency = 0.65
		banFlashStroke.Color = effectStyle.secondaryColor
		banFlashStroke.Transparency = 0.2
		banFlashFrame.Visible = true

		local overlayTween = TweenService:Create(
			banFlashFrame,
			TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ BackgroundTransparency = 1 }
		)
		TweenService:Create(
			banFlashStroke,
			TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Transparency = 1 }
		):Play()
		overlayTween.Completed:Connect(function()
			if banFlashToken == token then
				banFlashFrame.Visible = false
				banFlashFrame.BackgroundTransparency = 1
				banFlashStroke.Transparency = 1
			end
		end)
		overlayTween:Play()
	elseif effectKind == "confetti" then
		local palette: { Color3 } = {
			effectStyle.primaryColor,
			effectStyle.secondaryColor,
			Color3.fromRGB(255, 225, 70),
			Color3.fromRGB(95, 255, 145),
			Color3.fromRGB(165, 110, 255),
		}
		for i = 1, 24 do
			local angle = (i / 24) * math.pi * 2 + fxRng:NextNumber(-0.2, 0.2)
			local radialSpeed = fxRng:NextNumber(8, 17)
			local verticalOffset = fxRng:NextNumber(4, 11)
			local startCF = CFrame.new(origin)
				* CFrame.Angles(fxRng:NextNumber(0, 6.28), fxRng:NextNumber(0, 6.28), fxRng:NextNumber(0, 6.28))
			local endPos = origin
				+ Vector3.new(
					math.cos(angle) * radialSpeed,
					verticalOffset - fxRng:NextNumber(2, 6),
					math.sin(angle) * radialSpeed
				)
			local endCF = CFrame.new(endPos)
				* CFrame.Angles(fxRng:NextNumber(0, 6.28), fxRng:NextNumber(0, 6.28), fxRng:NextNumber(0, 6.28))
			local color = palette[((i - 1) % #palette) + 1]
			local piece = createFxPart(
				"BanConfetti",
				Enum.PartType.Block,
				Vector3.new(0.45, 0.12, 0.7),
				startCF,
				color,
				Enum.Material.Neon,
				0,
				2.5
			)
			TweenService:Create(
				piece,
				TweenInfo.new(fxRng:NextNumber(1.0, 1.5), Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ CFrame = endCF, Transparency = 1 }
			):Play()
		end
	elseif effectKind == "shockwave" then
		local ring = createFxPart(
			"BanShockwaveRing",
			Enum.PartType.Cylinder,
			Vector3.new(0.45, 3, 3),
			CFrame.new(origin - Vector3.new(0, 3.2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
			effectStyle.primaryColor,
			Enum.Material.Neon,
			0.1,
			2.5
		)
		local beam = createFxPart(
			"BanShockwaveBeam",
			Enum.PartType.Cylinder,
			Vector3.new(2, 3.5, 3.5),
			CFrame.new(origin) * CFrame.Angles(0, 0, math.rad(90)),
			effectStyle.secondaryColor,
			Enum.Material.Neon,
			0.15,
			2.5
		)
		TweenService:Create(
			ring,
			TweenInfo.new(0.75, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out),
			{ Size = Vector3.new(0.2, 34, 34), Transparency = 1 }
		):Play()
		TweenService:Create(beam, TweenInfo.new(0.85, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = Vector3.new(36, 1.2, 1.2),
			CFrame = CFrame.new(origin + Vector3.new(0, 14, 0)) * CFrame.Angles(0, 0, math.rad(90)),
			Transparency = 1,
		}):Play()
	elseif effectKind == "implosion" then
		banFlashToken += 1
		local token = banFlashToken
		local voidSphere = createFxPart(
			"BanVoidImplosion",
			Enum.PartType.Ball,
			Vector3.new(12, 12, 12),
			CFrame.new(origin),
			effectStyle.secondaryColor,
			Enum.Material.Neon,
			0.25,
			2.5
		)
		local shrinkTween = TweenService:Create(
			voidSphere,
			TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.In),
			{ Size = Vector3.new(0.6, 0.6, 0.6), Transparency = 0 }
		)
		shrinkTween.Completed:Connect(function()
			if banFlashToken ~= token or roundState:GetAttribute("Phase") ~= "Tribunal" then
				return
			end
			TweenService:Create(
				voidSphere,
				TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Size = Vector3.new(16, 16, 16), Transparency = 1, Color = effectStyle.primaryColor }
			):Play()
			for i = 1, 16 do
				local theta = (i / 16) * math.pi * 2
				local phi = fxRng:NextNumber(-0.45, 0.65)
				local dir =
					Vector3.new(math.cos(theta) * math.cos(phi), math.sin(phi), math.sin(theta) * math.cos(phi)).Unit
				local shardCF = CFrame.lookAt(origin, origin + dir)
				local shard = createFxPart(
					"BanVoidShard",
					Enum.PartType.Block,
					Vector3.new(0.35, 0.35, 1.8),
					shardCF,
					effectStyle.primaryColor,
					Enum.Material.Neon,
					0,
					2.5
				)
				local destPos = origin + dir * fxRng:NextNumber(11, 18)
				TweenService:Create(shard, TweenInfo.new(0.65, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
					CFrame = CFrame.lookAt(destPos, destPos + dir),
					Size = Vector3.new(0.15, 0.15, 3.2),
					Transparency = 1,
				}):Play()
			end
		end)
		shrinkTween:Play()
	end
end

local function playClip(clip: SerializedClip, mode: "Killcam" | "Tribunal", generation: number)
	local frames = clip.frames
	if #frames == 0 then
		if mode == "Killcam" then
			restoreCustomCamera()
		end
		return
	end

	local rawDuration = clip.duration
	local safeDuration = if typeof(rawDuration) == "number"
			and rawDuration > 0
			and rawDuration == rawDuration
			and math.abs(rawDuration) < math.huge
		then rawDuration
		else 0

	local shots = clip.shots or {}
	local spawnedShots: { [number]: boolean } = {}

	if #frames == 1 or safeDuration <= 0 then
		local onlyFrame = frames[1]
		local pos = if safeVector3Finite(onlyFrame.headPos) then onlyFrame.headPos else Vector3.new(0, 5, 0)
		local look = safeLookVector(onlyFrame.lookVector)
		local camera = Workspace.CurrentCamera
		if camera then
			camera.CameraType = Enum.CameraType.Scriptable
			camera.CFrame = CFrame.lookAt(pos, pos + look)
		end
		for i, shot in shots do
			if not spawnedShots[i] and shot.dt <= safeDuration then
				spawnedShots[i] = true
				spawnClipTracer(shot)
			end
		end
		if safeDuration > 0 then
			local startTime = os.clock()
			while isClipModeValid(mode, generation) and (os.clock() - startTime) < safeDuration do
				local activeCam = Workspace.CurrentCamera
				if activeCam then
					activeCam.CameraType = Enum.CameraType.Scriptable
					activeCam.CFrame = CFrame.lookAt(pos, pos + look)
				end
				RunService.RenderStepped:Wait()
			end
		end
		return
	end

	local startTime = os.clock()
	local frameIdx = 1
	while isClipModeValid(mode, generation) do
		local rawElapsed = os.clock() - startTime
		local finished = rawElapsed >= safeDuration
		local elapsed = if finished then safeDuration else rawElapsed

		while frameIdx < #frames and frames[frameIdx + 1].dt <= elapsed do
			frameIdx += 1
		end

		local f1 = frames[frameIdx]
		local f2 = frames[math.min(frameIdx + 1, #frames)]
		local pos: Vector3
		local look: Vector3
		if frameIdx >= #frames or elapsed <= f1.dt then
			pos = if safeVector3Finite(f1.headPos) then f1.headPos else Vector3.new(0, 5, 0)
			look = safeLookVector(f1.lookVector)
		else
			local span = f2.dt - f1.dt
			local alpha = if span > 1e-6 then math.clamp((elapsed - f1.dt) / span, 0, 1) else 0
			local p1 = if safeVector3Finite(f1.headPos) then f1.headPos else Vector3.new(0, 5, 0)
			local p2 = if safeVector3Finite(f2.headPos) then f2.headPos else p1
			pos = p1:Lerp(p2, alpha)
			local l1 = safeLookVector(f1.lookVector)
			local l2 = safeLookVector(f2.lookVector)
			look = safeLookVector(l1:Lerp(l2, alpha))
		end

		local camera = Workspace.CurrentCamera
		if camera then
			camera.CameraType = Enum.CameraType.Scriptable
			camera.CFrame = CFrame.lookAt(pos, pos + look)
		end

		for i, shot in shots do
			if not spawnedShots[i] and shot.dt <= elapsed then
				spawnedShots[i] = true
				spawnClipTracer(shot)
			end
		end

		if finished then
			break
		end

		RunService.RenderStepped:Wait()
	end
end

local function updateTribunalVotesText()
	if currentTribunalStage ~= "Voting" then
		return
	end
	local phase = roundState:GetAttribute("Phase")
	if phase == "Intermission" or phase == "Prep" then
		return
	end
	local banRaw = roundState:GetAttribute("BanVotes")
	local legitRaw = roundState:GetAttribute("LegitVotes")
	local banVotes = if typeof(banRaw) == "number" then banRaw else 0
	local legitVotes = if typeof(legitRaw) == "number" then legitRaw else 0
	tribunalSubLabel.Text = string.format("BAN: %d   |   LEGIT: %d", banVotes, legitVotes)
end

-- Input Handlers
flagAction.Pressed:Connect(function()
	if UserInputService:GetFocusedTextBox() then
		return
	end
	if roundState:GetAttribute("Phase") ~= "Firefight" then
		return
	end
	if killcamActive and activeKillcamSuspectUserId then
		submitFlag(activeKillcamSuspectUserId, activeKillcamSuspectName)
	elseif isSoloStudio() then
		submitFlag(player.UserId, player.Name)
	else
		setFlagMenuOpen(not flagMenuOpen)
	end
end)

confirmFlagAction.Pressed:Connect(function()
	if not flagMenuOpen or UserInputService:GetFocusedTextBox() then
		return
	end
	setFlagMenuOpen(false)
end)

closeMenuAction.Pressed:Connect(function()
	if not flagMenuOpen or UserInputService:GetFocusedTextBox() then
		return
	end
	setFlagMenuOpen(false)
end)

closeMenuButton.Activated:Connect(function()
	setFlagMenuOpen(false)
end)

for i, slotAction in slotActions do
	slotAction.Pressed:Connect(function()
		if not flagMenuOpen or UserInputService:GetFocusedTextBox() then
			return
		end
		local target = slotTargets[i]
		if target and target.Parent == Players then
			submitFlag(target.UserId, target.Name)
			setFlagMenuOpen(false)
		end
	end)

	slotButtons[i].Activated:Connect(function()
		if not flagMenuOpen then
			return
		end
		local target = slotTargets[i]
		if target and target.Parent == Players then
			submitFlag(target.UserId, target.Name)
			setFlagMenuOpen(false)
		end
	end)
end

-- Remote Handlers
playKillcamRemote.OnClientEvent:Connect(function(clip: SerializedClip)
	if roundState:GetAttribute("Phase") ~= "Firefight" then
		return
	end
	if typeof(clip) ~= "table" or typeof(clip.frames) ~= "table" then
		return
	end

	setFlagMenuOpen(false)
	playbackGeneration += 1
	local generation = playbackGeneration

	killcamActive = true
	activeKillcamSuspectUserId = clip.suspectUserId
	activeKillcamSuspectName = clip.suspectName
	player:SetAttribute("KillcamActive", true)

	local alreadyFlagged = flaggedThisRound[clip.suspectUserId] == true
	killcamLabel.Text = if alreadyFlagged
		then "KILLCAM: " .. clip.suspectName .. " — FLAGGED ✓"
		else "KILLCAM: " .. clip.suspectName .. " — Press [F] to FLAG SUSPECT"
	killcamBanner.Visible = true

	playClip(clip, "Killcam", generation)

	if playbackGeneration == generation then
		killcamActive = false
		activeKillcamSuspectUserId = nil
		activeKillcamSuspectName = ""
		killcamBanner.Visible = false
		player:SetAttribute("KillcamActive", false)
		restoreCustomCamera()
	end
end)

tribunalEventRemote.OnClientEvent:Connect(function(payload: TribunalPayload)
	if typeof(payload) ~= "table" then
		return
	end

	-- Abort any running killcam immediately
	playbackGeneration += 1
	local generation = playbackGeneration
	killcamActive = false
	activeKillcamSuspectUserId = nil
	activeKillcamSuspectName = ""
	killcamBanner.Visible = false
	player:SetAttribute("KillcamActive", false)
	setFlagMenuOpen(false)

	currentTribunalStage = payload.stage
	currentAccusedUserId = payload.accusedUserId
	currentAccusedName = payload.accusedName

	if payload.stage == "Replay" then
		tribunalStroke.Color = Color3.fromRGB(240, 188, 92)
		tribunalTitleLabel.TextColor3 = Color3.fromRGB(255, 240, 204)
		tribunalTitleLabel.Text = "TRIBUNAL: Reviewing " .. payload.accusedName .. "'s Clip"
		tribunalSubLabel.Text = "Watch closely — decide LEGIT or BAN"
		tribunalBanner.Visible = true

		player:SetAttribute("TribunalReplayActive", true)
		if payload.clip and typeof(payload.clip) == "table" and typeof(payload.clip.frames) == "table" then
			playClip(payload.clip, "Tribunal", generation)
		end
		if playbackGeneration == generation then
			player:SetAttribute("TribunalReplayActive", false)
		end
	elseif payload.stage == "Voting" then
		player:SetAttribute("TribunalReplayActive", false)
		restoreCustomCamera()

		local onTrial = (currentAccusedUserId == player.UserId) and not isSoloStudio()
		tribunalStroke.Color = Color3.fromRGB(115, 196, 255)
		tribunalTitleLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
		tribunalTitleLabel.Text = if onTrial
			then "ON TRIAL: Await Verdict (" .. currentAccusedName .. ")"
			else "VOTE: Step on LEGIT (Green) or BAN (Red)!"
		tribunalBanner.Visible = true
		updateTribunalVotesText()
	elseif payload.stage == "Verdict" then
		player:SetAttribute("TribunalReplayActive", false)
		restoreCustomCamera()

		local outcome = payload.outcome or "LEGIT"
		local wasCheating = payload.wasCheating == true
		local banVotes = if typeof(payload.banVotes) == "number" then payload.banVotes else 0
		local legitVotes = if typeof(payload.legitVotes) == "number" then payload.legitVotes else 0

		if outcome == "EXPOSED" then
			tribunalStroke.Color = Color3.fromRGB(245, 72, 82)
			tribunalTitleLabel.TextColor3 = Color3.fromRGB(255, 108, 118)
		elseif outcome == "SKILL ISSUE" then
			tribunalStroke.Color = Color3.fromRGB(255, 168, 68)
			tribunalTitleLabel.TextColor3 = Color3.fromRGB(255, 194, 112)
		elseif outcome == "UNDETECTED" then
			tribunalStroke.Color = Color3.fromRGB(214, 92, 245)
			tribunalTitleLabel.TextColor3 = Color3.fromRGB(234, 148, 255)
		else
			tribunalStroke.Color = Color3.fromRGB(92, 232, 138)
			tribunalTitleLabel.TextColor3 = Color3.fromRGB(132, 248, 168)
		end

		local truthText = if wasCheating then "WAS CHEATING" else "WAS LEGIT"
		tribunalTitleLabel.Text = string.format("VERDICT: %s (%s — %s)", outcome, currentAccusedName, truthText)
		tribunalSubLabel.Text = string.format("Final Votes — BAN: %d  |  LEGIT: %d", banVotes, legitVotes)
		tribunalBanner.Visible = true

		if payload.votedBan == true then
			local effectId = if typeof(payload.banEffectId) == "string"
				then payload.banEffectId
				else CosmeticsConfig.DefaultIds.banEffect
			local effectStyle = CosmeticsConfig.BanEffectsById[effectId]
				or CosmeticsConfig.BanEffectsById[CosmeticsConfig.DefaultIds.banEffect]
			if effectStyle then
				playBanEffect(effectStyle)
			end
		end
	end
end)

-- Lifecycle & Attribute Sync
local function updatePhase()
	local phase = roundState:GetAttribute("Phase")
	local inFirefight = (phase == "Firefight")
	local inTribunal = (phase == "Tribunal")

	tribunalContext.Enabled = inFirefight
	flagHint.Visible = inFirefight and not killcamActive

	if not inFirefight then
		setFlagMenuOpen(false)
		if killcamActive then
			playbackGeneration += 1
			killcamActive = false
			activeKillcamSuspectUserId = nil
			activeKillcamSuspectName = ""
			killcamBanner.Visible = false
			player:SetAttribute("KillcamActive", false)
		end
	end

	if not inTribunal then
		banFlashToken += 1
		banFlashFrame.Visible = false
		banFlashFrame.BackgroundTransparency = 1
		banFlashStroke.Transparency = 1
		currentTribunalStage = ""
		currentAccusedUserId = nil
		currentAccusedName = ""
		tribunalBanner.Visible = false
		if player:GetAttribute("TribunalReplayActive") == true then
			playbackGeneration += 1
			player:SetAttribute("TribunalReplayActive", false)
		end
		if not inFirefight then
			playbackGeneration += 1
			player:SetAttribute("KillcamActive", false)
			player:SetAttribute("FlagMenuOpen", false)
			player:SetAttribute("TribunalReplayActive", false)
			restoreCustomCamera()
		end
	end

	if phase == "Intermission" then
		table.clear(flaggedThisRound)
		activeKillcamSuspectUserId = nil
		activeKillcamSuspectName = ""
	end
end

player:GetAttributeChangedSignal("KillcamActive"):Connect(function()
	local active = player:GetAttribute("KillcamActive") == true
	flagHint.Visible = (roundState:GetAttribute("Phase") == "Firefight") and not active
end)

roundState:GetAttributeChangedSignal("Phase"):Connect(updatePhase)
roundState:GetAttributeChangedSignal("BanVotes"):Connect(updateTribunalVotesText)
roundState:GetAttributeChangedSignal("LegitVotes"):Connect(updateTribunalVotesText)

Players.PlayerAdded:Connect(function()
	if flagMenuOpen then
		refreshFlagMenuList()
	end
end)
Players.PlayerRemoving:Connect(function()
	if flagMenuOpen then
		refreshFlagMenuList()
	end
end)

local function watchCharacter(character: Model)
	local humanoid = character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", 5)
	if humanoid and humanoid:IsA("Humanoid") then
		humanoid.Died:Connect(function()
			setFlagMenuOpen(false)
		end)
	end
end

player.CharacterAdded:Connect(watchCharacter)
player.CharacterRemoving:Connect(function()
	setFlagMenuOpen(false)
end)
if player.Character then
	watchCharacter(player.Character)
end

updatePhase()
