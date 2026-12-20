--!strict

local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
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
local tomatoProjectileRemote = tribunalRemotes:WaitForChild("TomatoProjectile") :: RemoteEvent
local tomatoSplatRemote = tribunalRemotes:WaitForChild("TomatoSplat") :: RemoteEvent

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
local tomatoSplatToken = 0
local activeTomatoBlur: BlurEffect? = nil
local activeTomatoBlurTween: Tween? = nil
local activeTomatoOverlayTween: Tween? = nil
local activeXRayHighlights: { [Instance]: Highlight } = {}
local xrayEnabled = false
local manualSlowMoOverride: boolean? = nil
local manualXRayOverride: boolean? = nil
local currentReplayPassIndex = 1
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

local tomatoSplatOverlay = Instance.new("Frame")
tomatoSplatOverlay.Name = "TomatoSplatOverlay"
tomatoSplatOverlay.Size = UDim2.fromScale(1, 1)
tomatoSplatOverlay.BackgroundColor3 = Color3.fromRGB(200, 32, 24)
tomatoSplatOverlay.BackgroundTransparency = 1
tomatoSplatOverlay.BorderSizePixel = 0
tomatoSplatOverlay.ZIndex = 0
tomatoSplatOverlay.Visible = false
tomatoSplatOverlay.Parent = gui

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

-- Replay Controls Bar (visible only during Tribunal stage == "Replay")
local replayControls = Instance.new("Frame")
replayControls.Name = "ReplayControls"
replayControls.AnchorPoint = Vector2.new(0.5, 0)
replayControls.Position = UDim2.new(0.5, 0, 0, 198)
replayControls.Size = UDim2.fromOffset(396, 40)
replayControls.BackgroundColor3 = Color3.fromRGB(16, 20, 26)
replayControls.BackgroundTransparency = 0.1
replayControls.BorderSizePixel = 0
replayControls.Visible = false
replayControls.Parent = gui
makeCorner(replayControls, 8)
makeStroke(replayControls, Color3.fromRGB(76, 92, 114), 1.5, 0.25)

local replayControlsLayout = Instance.new("UIListLayout")
replayControlsLayout.FillDirection = Enum.FillDirection.Horizontal
replayControlsLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
replayControlsLayout.VerticalAlignment = Enum.VerticalAlignment.Center
replayControlsLayout.Padding = UDim.new(0, 10)
replayControlsLayout.Parent = replayControls

local slowMoButton = Instance.new("TextButton")
slowMoButton.Name = "SlowMoButton"
slowMoButton.Size = UDim2.fromOffset(186, 28)
slowMoButton.BackgroundColor3 = Color3.fromRGB(30, 36, 46)
slowMoButton.BorderSizePixel = 0
slowMoButton.Font = Enum.Font.GothamBold
slowMoButton.Text = "[1] SLOW-MO 0.5x"
slowMoButton.TextColor3 = Color3.fromRGB(220, 230, 242)
slowMoButton.TextSize = 13
slowMoButton.AutoButtonColor = true
slowMoButton.Parent = replayControls
makeCorner(slowMoButton, 6)
local slowMoStroke = makeStroke(slowMoButton, Color3.fromRGB(90, 108, 132), 1.5, 0.3)

local xrayButton = Instance.new("TextButton")
xrayButton.Name = "XRayButton"
xrayButton.Size = UDim2.fromOffset(172, 28)
xrayButton.BackgroundColor3 = Color3.fromRGB(30, 36, 46)
xrayButton.BorderSizePixel = 0
xrayButton.Font = Enum.Font.GothamBold
xrayButton.Text = "[2] X-RAY"
xrayButton.TextColor3 = Color3.fromRGB(220, 230, 242)
xrayButton.TextSize = 13
xrayButton.AutoButtonColor = true
xrayButton.Parent = replayControls
makeCorner(xrayButton, 6)
local xrayStroke = makeStroke(xrayButton, Color3.fromRGB(90, 108, 132), 1.5, 0.3)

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

local replayInputContext = Instance.new("InputContext")
replayInputContext.Name = "TribunalReplayInputs"
replayInputContext.Priority = 2150
replayInputContext.Sink = false
replayInputContext.Enabled = false
replayInputContext.Parent = playerScripts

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
local replaySlowMoAction = createKeyAction(replayInputContext, "SlowMoToggle", Enum.KeyCode.One)
local replayXRayAction = createKeyAction(replayInputContext, "XRayToggle", Enum.KeyCode.Two)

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

local function getEffectiveSlowMo(): boolean
	if manualSlowMoOverride ~= nil then
		return manualSlowMoOverride
	end
	return currentReplayPassIndex == 2
end

local function getEffectiveXRay(): boolean
	if manualXRayOverride ~= nil then
		return manualXRayOverride
	end
	return currentReplayPassIndex == 3
end

local function createOrEnsureXRayHighlight(target: Instance)
	if not target:IsDescendantOf(Workspace) then
		return
	end
	local existing = activeXRayHighlights[target]
	if existing and existing.Parent ~= nil then
		return
	end
	local highlight = Instance.new("Highlight")
	highlight.Name = "TribunalXRayHighlight"
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.FillColor = Color3.fromRGB(0, 215, 255)
	highlight.OutlineColor = Color3.fromRGB(255, 255, 255)
	highlight.FillTransparency = 0.65
	highlight.OutlineTransparency = 0.05
	highlight.Adornee = target
	highlight.Parent = target
	activeXRayHighlights[target] = highlight
end

local function clearAllXRayHighlights()
	for target, highlight in activeXRayHighlights do
		if highlight and highlight.Parent ~= nil then
			highlight:Destroy()
		end
		activeXRayHighlights[target] = nil
	end
	table.clear(activeXRayHighlights)
end

local function setXRayEnabled(enabled: boolean)
	xrayEnabled = enabled
	if not enabled then
		clearAllXRayHighlights()
		return
	end

	-- Prune stale highlights whose target was removed
	for target, highlight in activeXRayHighlights do
		if not target:IsDescendantOf(Workspace) or highlight.Parent == nil then
			if highlight and highlight.Parent ~= nil then
				highlight:Destroy()
			end
			activeXRayHighlights[target] = nil
		end
	end

	for _, other in Players:GetPlayers() do
		local character = other.Character
		if character then
			createOrEnsureXRayHighlight(character)
		end
	end

	local dummy = Workspace:FindFirstChild("TrainingDummy")
	if dummy then
		createOrEnsureXRayHighlight(dummy)
	end
end

local function getPassLabel(passIndex: number): string
	if passIndex == 1 then
		return "PASS 1: 1.0x NORMAL"
	elseif passIndex == 2 then
		return "PASS 2: 0.5x SLOW-MO"
	else
		return "PASS 3: X-RAY WALLS"
	end
end

local function refreshReplayControlsUI()
	if currentTribunalStage ~= "Replay" then
		return
	end
	local slowMoActive = getEffectiveSlowMo()
	local xrayActive = getEffectiveXRay()

	if slowMoActive then
		slowMoButton.BackgroundColor3 = Color3.fromRGB(78, 56, 20)
		slowMoButton.TextColor3 = Color3.fromRGB(255, 218, 128)
		slowMoStroke.Color = Color3.fromRGB(255, 186, 74)
		slowMoStroke.Transparency = 0.05
	else
		slowMoButton.BackgroundColor3 = Color3.fromRGB(30, 36, 46)
		slowMoButton.TextColor3 = Color3.fromRGB(220, 230, 242)
		slowMoStroke.Color = Color3.fromRGB(90, 108, 132)
		slowMoStroke.Transparency = 0.3
	end

	if xrayActive then
		xrayButton.BackgroundColor3 = Color3.fromRGB(16, 62, 76)
		xrayButton.TextColor3 = Color3.fromRGB(130, 240, 255)
		xrayStroke.Color = Color3.fromRGB(0, 215, 255)
		xrayStroke.Transparency = 0.05
	else
		xrayButton.BackgroundColor3 = Color3.fromRGB(30, 36, 46)
		xrayButton.TextColor3 = Color3.fromRGB(220, 230, 242)
		xrayStroke.Color = Color3.fromRGB(90, 108, 132)
		xrayStroke.Transparency = 0.3
	end

	local label = getPassLabel(currentReplayPassIndex)
	local overrides: { string } = {}
	if manualSlowMoOverride ~= nil and manualSlowMoOverride ~= (currentReplayPassIndex == 2) then
		table.insert(overrides, if manualSlowMoOverride then "0.5x" else "1.0x")
	end
	if manualXRayOverride ~= nil and manualXRayOverride ~= (currentReplayPassIndex == 3) then
		table.insert(overrides, if manualXRayOverride then "X-RAY ON" else "X-RAY OFF")
	end
	if #overrides > 0 then
		tribunalSubLabel.Text = label .. "  •  " .. table.concat(overrides, " + ")
	else
		tribunalSubLabel.Text = label
	end
end

local function setReplayControlsActive(active: boolean)
	replayControls.Visible = active
	replayInputContext.Enabled = active
	if not active then
		manualSlowMoOverride = nil
		manualXRayOverride = nil
		currentReplayPassIndex = 1
		setXRayEnabled(false)
	else
		refreshReplayControlsUI()
	end
end

local function toggleSlowMoOverride()
	if currentTribunalStage ~= "Replay" then
		return
	end
	manualSlowMoOverride = not getEffectiveSlowMo()
	refreshReplayControlsUI()
end

local function toggleXRayOverride()
	if currentTribunalStage ~= "Replay" then
		return
	end
	local nextState = not getEffectiveXRay()
	manualXRayOverride = nextState
	setXRayEnabled(nextState)
	refreshReplayControlsUI()
end

local function spawnTomatoSplatBurst(impactPos: Vector3)
	for i = 1, 4 do
		local angle = (i / 4) * math.pi * 2 + fxRng:NextNumber(-0.35, 0.35)
		local radialDist = fxRng:NextNumber(1.1, 2.3)
		local heightOffset = fxRng:NextNumber(0.5, 1.5)
		local droplet = createFxPart(
			"TomatoSplatDroplet",
			Enum.PartType.Ball,
			Vector3.new(0.34, 0.34, 0.34),
			CFrame.new(impactPos),
			Color3.fromRGB(230, 42, 36),
			Enum.Material.Neon,
			0.05,
			0.55
		)
		local endPos = impactPos + Vector3.new(math.cos(angle) * radialDist, heightOffset, math.sin(angle) * radialDist)
		TweenService:Create(
			droplet,
			TweenInfo.new(0.38, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Position = endPos, Size = Vector3.new(0.12, 0.12, 0.12), Transparency = 1 }
		):Play()
	end
end

local function playTribunalReplayLoop(clip: SerializedClip, totalDuration: number, generation: number)
	local frames = clip.frames
	if #frames == 0 then
		return
	end

	local rawClipDuration = clip.duration
	local safeClipDuration = if typeof(rawClipDuration) == "number"
			and rawClipDuration > 0
			and rawClipDuration == rawClipDuration
			and math.abs(rawClipDuration) < math.huge
		then rawClipDuration
		else Config.KillcamDuration

	local shots = clip.shots or {}
	local spawnedShots: { [number]: boolean } = {}
	local loopNumber = 1
	currentReplayPassIndex = 1
	manualSlowMoOverride = nil
	manualXRayOverride = nil
	setReplayControlsActive(true)
	setXRayEnabled(getEffectiveXRay())
	refreshReplayControlsUI()

	local loopDeadline = os.clock() + totalDuration
	local lastClock = os.clock()
	local clipElapsed = 0
	local frameIdx = 1

	while isClipModeValid("Tribunal", generation) and currentTribunalStage == "Replay" do
		local now = os.clock()
		if now >= loopDeadline then
			break
		end
		local dt = math.clamp(now - lastClock, 0, 0.2)
		lastClock = now

		local speed = if getEffectiveSlowMo() then 0.5 else 1.0
		clipElapsed += dt * speed

		if clipElapsed >= safeClipDuration and #frames > 1 then
			loopNumber += 1
			currentReplayPassIndex = ((loopNumber - 1) % 3) + 1
			clipElapsed = 0
			frameIdx = 1
			table.clear(spawnedShots)
			setXRayEnabled(getEffectiveXRay())
			refreshReplayControlsUI()
		end

		local clampedElapsed = math.clamp(clipElapsed, 0, safeClipDuration)
		local pos: Vector3
		local look: Vector3

		if #frames == 1 then
			local onlyFrame = frames[1]
			pos = if safeVector3Finite(onlyFrame.headPos) then onlyFrame.headPos else Vector3.new(0, 5, 0)
			look = safeLookVector(onlyFrame.lookVector)
		else
			while frameIdx < #frames and frames[frameIdx + 1].dt <= clampedElapsed do
				frameIdx += 1
			end

			local f1 = frames[frameIdx]
			local f2 = frames[math.min(frameIdx + 1, #frames)]
			if frameIdx >= #frames or clampedElapsed <= f1.dt then
				pos = if safeVector3Finite(f1.headPos) then f1.headPos else Vector3.new(0, 5, 0)
				look = safeLookVector(f1.lookVector)
			else
				local span = f2.dt - f1.dt
				local alpha = if span > 1e-6 then math.clamp((clampedElapsed - f1.dt) / span, 0, 1) else 0
				local p1 = if safeVector3Finite(f1.headPos) then f1.headPos else Vector3.new(0, 5, 0)
				local p2 = if safeVector3Finite(f2.headPos) then f2.headPos else p1
				pos = p1:Lerp(p2, alpha)
				local l1 = safeLookVector(f1.lookVector)
				local l2 = safeLookVector(f2.lookVector)
				look = safeLookVector(l1:Lerp(l2, alpha))
			end
		end

		local camera = Workspace.CurrentCamera
		if camera then
			camera.CameraType = Enum.CameraType.Scriptable
			camera.CFrame = CFrame.lookAt(pos, pos + look)
		end

		for i, shot in shots do
			if not spawnedShots[i] and shot.dt <= clampedElapsed then
				spawnedShots[i] = true
				spawnClipTracer(shot)
			end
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

slowMoButton.Activated:Connect(toggleSlowMoOverride)
xrayButton.Activated:Connect(toggleXRayOverride)

replaySlowMoAction.Pressed:Connect(function()
	if UserInputService:GetFocusedTextBox() then
		return
	end
	toggleSlowMoOverride()
end)

replayXRayAction.Pressed:Connect(function()
	if UserInputService:GetFocusedTextBox() then
		return
	end
	toggleXRayOverride()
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
		tribunalSubLabel.Text = getPassLabel(1)
		tribunalBanner.Visible = true

		local rawDuration = payload.duration
		local totalDuration = if typeof(rawDuration) == "number"
				and rawDuration > 0
				and rawDuration == rawDuration
				and math.abs(rawDuration) < math.huge
			then rawDuration
			else Config.TribunalReplayDuration

		player:SetAttribute("TribunalReplayActive", true)
		if payload.clip and typeof(payload.clip) == "table" and typeof(payload.clip.frames) == "table" then
			playTribunalReplayLoop(payload.clip, totalDuration, generation)
		end
		if playbackGeneration == generation then
			setReplayControlsActive(false)
			player:SetAttribute("TribunalReplayActive", false)
		end
	elseif payload.stage == "Voting" then
		setReplayControlsActive(false)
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
		setReplayControlsActive(false)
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

tomatoProjectileRemote.OnClientEvent:Connect(
	function(origin: unknown, velocity: unknown, impactPos: unknown, flightTime: unknown)
		if
			typeof(origin) ~= "Vector3"
			or typeof(velocity) ~= "Vector3"
			or typeof(impactPos) ~= "Vector3"
			or typeof(flightTime) ~= "number"
		then
			return
		end
		if not safeVector3Finite(origin) or not safeVector3Finite(velocity) or not safeVector3Finite(impactPos) then
			return
		end
		if flightTime <= 0 or flightTime ~= flightTime or math.abs(flightTime) == math.huge then
			return
		end

		local clampedFlightTime = math.min(flightTime, Config.TomatoMaxFlightTime + 0.5)
		local tomato = Instance.new("Part")
		tomato.Name = "TomatoProjectileVisual"
		tomato.Shape = Enum.PartType.Ball
		tomato.Size = Vector3.new(0.85, 0.85, 0.85)
		tomato.Color = Color3.fromRGB(235, 45, 40)
		tomato.Material = Enum.Material.Neon
		tomato.Anchored = true
		tomato.CanCollide = false
		tomato.CanTouch = false
		tomato.CanQuery = false
		tomato.CastShadow = false
		tomato.Position = origin
		tomato.Parent = Workspace

		task.spawn(function()
			local startClock = os.clock()
			while tomato.Parent ~= nil do
				local t = os.clock() - startClock
				if t >= clampedFlightTime then
					break
				end
				tomato.Position = origin + velocity * t - 0.5 * Vector3.yAxis * Config.TomatoGravity * t * t
				RunService.RenderStepped:Wait()
			end
			if tomato.Parent ~= nil then
				tomato:Destroy()
			end
			spawnTomatoSplatBurst(impactPos)
		end)
	end
)

tomatoSplatRemote.OnClientEvent:Connect(function()
	tomatoSplatToken += 1
	local token = tomatoSplatToken

	if activeTomatoBlurTween then
		activeTomatoBlurTween:Cancel()
		activeTomatoBlurTween = nil
	end
	if activeTomatoOverlayTween then
		activeTomatoOverlayTween:Cancel()
		activeTomatoOverlayTween = nil
	end

	local blur: BlurEffect
	if activeTomatoBlur and activeTomatoBlur.Parent == Lighting then
		blur = activeTomatoBlur
	else
		local existing = Lighting:FindFirstChild("TomatoSplatBlur")
		if existing and existing:IsA("BlurEffect") then
			blur = existing
		else
			blur = Instance.new("BlurEffect")
			blur.Name = "TomatoSplatBlur"
			blur.Parent = Lighting
		end
		activeTomatoBlur = blur
	end
	blur.Size = 16

	local blurDuration = Config.TomatoBlurDuration
	local blurTween = TweenService:Create(
		blur,
		TweenInfo.new(blurDuration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = 0 }
	)
	activeTomatoBlurTween = blurTween
	blurTween.Completed:Connect(function()
		if tomatoSplatToken == token then
			activeTomatoBlurTween = nil
			if blur.Parent ~= nil then
				blur:Destroy()
			end
			if activeTomatoBlur == blur then
				activeTomatoBlur = nil
			end
		end
	end)
	blurTween:Play()

	tomatoSplatOverlay.BackgroundTransparency = 0.52
	tomatoSplatOverlay.Visible = true
	local overlayTween = TweenService:Create(
		tomatoSplatOverlay,
		TweenInfo.new(blurDuration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ BackgroundTransparency = 1 }
	)
	activeTomatoOverlayTween = overlayTween
	overlayTween.Completed:Connect(function()
		if tomatoSplatToken == token then
			activeTomatoOverlayTween = nil
			tomatoSplatOverlay.Visible = false
			tomatoSplatOverlay.BackgroundTransparency = 1
		end
	end)
	overlayTween:Play()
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
		setReplayControlsActive(false)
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
Players.PlayerRemoving:Connect(function(leavingPlayer: Player)
	local leavingChar = leavingPlayer.Character
	if leavingChar then
		local highlight = activeXRayHighlights[leavingChar]
		if highlight then
			if highlight.Parent ~= nil then
				highlight:Destroy()
			end
			activeXRayHighlights[leavingChar] = nil
		end
	end
	if xrayEnabled then
		for target, highlight in activeXRayHighlights do
			if not target:IsDescendantOf(Workspace) or highlight.Parent == nil then
				if highlight and highlight.Parent ~= nil then
					highlight:Destroy()
				end
				activeXRayHighlights[target] = nil
			end
		end
	end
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
