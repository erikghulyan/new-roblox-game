--!strict

local Debris = game:GetService("Debris")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local AudioHelper = require(ReplicatedStorage.Shared.AudioHelper)
local Config = require(ReplicatedStorage.Shared.Config)
local CosmeticsConfig = require(ReplicatedStorage.Shared.CosmeticsConfig)
local InputDevice = require(ReplicatedStorage.Shared.InputDevice)
local UITheme = require(ReplicatedStorage.Shared.UITheme)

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
	flagCount: number?,
	eligibleVoterCount: number?,
	requiredBanVotes: number?,
	defendantLeft: boolean?,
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
type OpponentGhost = {
	model: Model,
	body: Part,
	head: Part,
	highlight: Highlight,
}
local activeOpponentGhosts: { [number]: OpponentGhost } = {}
local ghostContainer: Folder? = nil
local activeReplayEffects: { [Instance]: boolean } = {}
local xrayEnabled = false
local manualSlowMoOverride: boolean? = nil
local manualXRayOverride: boolean? = nil
local currentReplayPassIndex = 1
local restartReplayRequested = false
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
	UITheme.ApplyCorner(parent, radius)
end

local function makeStroke(parent: GuiObject, color: Color3, thickness: number, transparency: number?): UIStroke
	return UITheme.ApplyStroke(parent, color, thickness, transparency)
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
flagHint.Size = UDim2.fromOffset(290, 34)
flagHint.BackgroundColor3 = UITheme.Colors.BgPrimary
flagHint.BackgroundTransparency = 0.2
flagHint.BorderSizePixel = 0
flagHint.Font = UITheme.Fonts.Heading
flagHint.Text = "[F] NO FLAGS LEFT"
flagHint.TextColor3 = UITheme.Colors.TextMuted
flagHint.TextSize = 13
flagHint.Visible = false
flagHint.Parent = gui
makeCorner(flagHint, UITheme.Radii.Sm)
makeStroke(flagHint, UITheme.Colors.Border, 1, 0.25)

-- Touch Flag Button (visible only on Touch devices during Firefight)
local touchFlagButton = Instance.new("TextButton")
touchFlagButton.Name = "TouchFlagButton"
touchFlagButton.AnchorPoint = Vector2.new(0, 1)
touchFlagButton.Position = UDim2.new(0, 18, 1, -66)
touchFlagButton.Size = UDim2.fromOffset(112, 44)
touchFlagButton.BackgroundColor3 = UITheme.Colors.BgPrimary
touchFlagButton.BackgroundTransparency = 0.12
touchFlagButton.BorderSizePixel = 0
touchFlagButton.Font = UITheme.Fonts.Heading
touchFlagButton.Text = "FLAG"
touchFlagButton.TextColor3 = UITheme.Colors.AccentRed
touchFlagButton.TextSize = 16
touchFlagButton.AutoButtonColor = true
touchFlagButton.Active = true
touchFlagButton.Visible = false
touchFlagButton.Parent = gui
makeCorner(touchFlagButton, UITheme.Radii.Md)
makeStroke(touchFlagButton, UITheme.Colors.AccentRed, 1.5, 0.2)

-- Toast Notification
local toastBanner = Instance.new("Frame")
toastBanner.Name = "ToastBanner"
toastBanner.AnchorPoint = Vector2.new(0.5, 1)
toastBanner.Position = UDim2.new(0.5, 0, 1, -28)
toastBanner.Size = UDim2.fromOffset(440, 38)
toastBanner.BackgroundColor3 = UITheme.Colors.BgSecondary
toastBanner.BackgroundTransparency = 0.1
toastBanner.BorderSizePixel = 0
toastBanner.Visible = false
toastBanner.Parent = gui
makeCorner(toastBanner, UITheme.Radii.Md)
local toastStroke = makeStroke(toastBanner, UITheme.Colors.AccentBlue, 1.5, 0.2)

local toastLabel = Instance.new("TextLabel")
toastLabel.Name = "ToastText"
toastLabel.Size = UDim2.new(1, -20, 1, 0)
toastLabel.Position = UDim2.fromOffset(10, 0)
toastLabel.BackgroundTransparency = 1
toastLabel.Font = UITheme.Fonts.Heading
toastLabel.TextColor3 = UITheme.Colors.TextPrimary
toastLabel.TextSize = 15
toastLabel.Text = ""
toastLabel.Parent = toastBanner

-- Quick-Flag Menu Panel
local flagMenuPanel = Instance.new("Frame")
flagMenuPanel.Name = "FlagMenuPanel"
flagMenuPanel.AnchorPoint = Vector2.new(0.5, 0.5)
flagMenuPanel.Position = UDim2.fromScale(0.5, 0.5)
flagMenuPanel.Size = UDim2.fromOffset(360, 396)
flagMenuPanel.BackgroundColor3 = UITheme.Colors.BgPrimary
flagMenuPanel.BackgroundTransparency = 0.06
flagMenuPanel.BorderSizePixel = 0
flagMenuPanel.Visible = false
flagMenuPanel.Parent = gui
makeCorner(flagMenuPanel, UITheme.Radii.Lg)
makeStroke(flagMenuPanel, UITheme.Colors.AccentRed, 2, 0.2)

local flagMenuTitle = Instance.new("TextLabel")
flagMenuTitle.Name = "Title"
flagMenuTitle.Position = UDim2.fromOffset(14, 10)
flagMenuTitle.Size = UDim2.new(1, -28, 0, 26)
flagMenuTitle.BackgroundTransparency = 1
flagMenuTitle.Font = UITheme.Fonts.Heading
flagMenuTitle.Text = "FLAG SUSPECT"
flagMenuTitle.TextColor3 = UITheme.Colors.AccentRed
flagMenuTitle.TextSize = 20
flagMenuTitle.TextXAlignment = Enum.TextXAlignment.Left
flagMenuTitle.Parent = flagMenuPanel

local flagMenuSubtitle = Instance.new("TextLabel")
flagMenuSubtitle.Name = "Subtitle"
flagMenuSubtitle.Position = UDim2.fromOffset(14, 36)
flagMenuSubtitle.Size = UDim2.new(1, -28, 0, 18)
flagMenuSubtitle.BackgroundTransparency = 1
flagMenuSubtitle.Font = UITheme.Fonts.Regular
flagMenuSubtitle.Text = "Flags left: 0  |  [1]-[9] or click  |  [F]/[Esc] close"
flagMenuSubtitle.TextColor3 = UITheme.Colors.TextSecondary
flagMenuSubtitle.TextSize = 12
flagMenuSubtitle.TextXAlignment = Enum.TextXAlignment.Left
flagMenuSubtitle.Parent = flagMenuPanel

local flagEmptyLabel = Instance.new("TextLabel")
flagEmptyLabel.Name = "EmptyMessage"
flagEmptyLabel.Position = UDim2.fromOffset(14, 70)
flagEmptyLabel.Size = UDim2.new(1, -28, 0, 34)
flagEmptyLabel.BackgroundTransparency = 1
flagEmptyLabel.Font = UITheme.Fonts.Regular
flagEmptyLabel.Text = "No other players connected."
flagEmptyLabel.TextColor3 = UITheme.Colors.TextMuted
flagEmptyLabel.TextSize = 14
flagEmptyLabel.Visible = false
flagEmptyLabel.Parent = flagMenuPanel

local slotButtons: { TextButton } = {}
for i = 1, 9 do
	local rowBtn = Instance.new("TextButton")
	rowBtn.Name = "Slot" .. tostring(i)
	rowBtn.Position = UDim2.fromOffset(14, 62 + (i - 1) * 32)
	rowBtn.Size = UDim2.new(1, -28, 0, 28)
	rowBtn.BackgroundColor3 = UITheme.Colors.BgRow
	rowBtn.BorderSizePixel = 0
	rowBtn.Font = UITheme.Fonts.Heading
	rowBtn.TextColor3 = UITheme.Colors.TextPrimary
	rowBtn.TextSize = 14
	rowBtn.TextXAlignment = Enum.TextXAlignment.Left
	rowBtn.Modal = true
	rowBtn.Visible = false
	rowBtn.Parent = flagMenuPanel
	makeCorner(rowBtn, UITheme.Radii.Sm)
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
closeMenuButton.BackgroundColor3 = UITheme.Colors.ButtonDefault
closeMenuButton.BorderSizePixel = 0
closeMenuButton.Font = UITheme.Fonts.Heading
closeMenuButton.Text = "CLOSE [ESC]"
closeMenuButton.TextColor3 = UITheme.Colors.TextPrimary
closeMenuButton.TextSize = 14
closeMenuButton.Modal = true
closeMenuButton.Parent = flagMenuPanel
makeCorner(closeMenuButton, UITheme.Radii.Sm)

-- Tribunal Banner & Verdict Panel
local tribunalBanner = Instance.new("Frame")
tribunalBanner.Name = "TribunalBanner"
tribunalBanner.AnchorPoint = Vector2.new(0.5, 0)
tribunalBanner.Position = UDim2.new(0.5, 0, 0, 98)
tribunalBanner.Size = UDim2.fromOffset(640, 92)
tribunalBanner.BackgroundColor3 = UITheme.Colors.BgPrimary
tribunalBanner.BackgroundTransparency = 0.08
tribunalBanner.BorderSizePixel = 0
tribunalBanner.Visible = false
tribunalBanner.Parent = gui
makeCorner(tribunalBanner, UITheme.Radii.Lg)
local tribunalStroke = makeStroke(tribunalBanner, UITheme.Colors.AccentGold, 2, 0.15)

local tribunalTitleLabel = Instance.new("TextLabel")
tribunalTitleLabel.Name = "Title"
tribunalTitleLabel.Position = UDim2.fromOffset(16, 8)
tribunalTitleLabel.Size = UDim2.new(1, -32, 0, 34)
tribunalTitleLabel.BackgroundTransparency = 1
tribunalTitleLabel.Font = UITheme.Fonts.Heading
tribunalTitleLabel.TextColor3 = UITheme.Colors.TextPrimary
tribunalTitleLabel.TextSize = 21
tribunalTitleLabel.TextTruncate = Enum.TextTruncate.AtEnd
tribunalTitleLabel.Text = ""
tribunalTitleLabel.Parent = tribunalBanner

local tribunalSubLabel = Instance.new("TextLabel")
tribunalSubLabel.Name = "Subtitle"
tribunalSubLabel.Position = UDim2.fromOffset(16, 46)
tribunalSubLabel.Size = UDim2.new(1, -32, 0, 36)
tribunalSubLabel.BackgroundTransparency = 1
tribunalSubLabel.Font = UITheme.Fonts.Heading
tribunalSubLabel.TextColor3 = UITheme.Colors.TextSecondary
tribunalSubLabel.TextSize = 17
tribunalSubLabel.Text = ""
tribunalSubLabel.Parent = tribunalBanner

-- Neutral Forensic Telemetry Strip (visible during both Killcam and Tribunal Replay)
local telemetryStrip = Instance.new("Frame")
telemetryStrip.Name = "TelemetryStrip"
telemetryStrip.AnchorPoint = Vector2.new(0.5, 0)
telemetryStrip.Position = UDim2.new(0.5, 0, 0, 196)
telemetryStrip.Size = UDim2.new(0.94, 0, 0, 64)
telemetryStrip.BackgroundColor3 = UITheme.Colors.BgPrimary
telemetryStrip.BackgroundTransparency = 0.08
telemetryStrip.BorderSizePixel = 0
telemetryStrip.Visible = false
telemetryStrip.Parent = gui
makeCorner(telemetryStrip, UITheme.Radii.Md)
makeStroke(telemetryStrip, UITheme.Colors.Border, 1.5, 0.25)
local telemetryConstraint = Instance.new("UISizeConstraint")
telemetryConstraint.MaxSize = Vector2.new(552, 64)
telemetryConstraint.Parent = telemetryStrip

local telemetryLabel = Instance.new("TextLabel")
telemetryLabel.Name = "TelemetryLabel"
telemetryLabel.Position = UDim2.fromOffset(12, 4)
telemetryLabel.Size = UDim2.new(1, -24, 0, 18)
telemetryLabel.BackgroundTransparency = 1
telemetryLabel.Font = UITheme.Fonts.Mono
telemetryLabel.TextColor3 = UITheme.Colors.TextPrimary
telemetryLabel.TextSize = 13
telemetryLabel.TextXAlignment = Enum.TextXAlignment.Center
telemetryLabel.Text = "SPEED: 0.0 st/s  |  AIR: NO  |  SHOT DELTA: 0.0°"
telemetryLabel.Parent = telemetryStrip

local scrubTrack = Instance.new("Frame")
scrubTrack.Name = "ScrubTrack"
scrubTrack.Position = UDim2.fromOffset(12, 29)
scrubTrack.Size = UDim2.new(1, -112, 0, 8)
scrubTrack.BackgroundColor3 = UITheme.Colors.BgElevated
scrubTrack.BorderSizePixel = 0
scrubTrack.ClipsDescendants = true
scrubTrack.Parent = telemetryStrip
makeCorner(scrubTrack, 4)
makeStroke(scrubTrack, UITheme.Colors.Border, 1, 0.35)

local scrubFill = Instance.new("Frame")
scrubFill.Name = "ScrubFill"
scrubFill.Size = UDim2.fromScale(0, 1)
scrubFill.BackgroundColor3 = UITheme.Colors.AccentBlue
scrubFill.BorderSizePixel = 0
scrubFill.Parent = scrubTrack
makeCorner(scrubFill, 4)

local scrubTimeLabel = Instance.new("TextLabel")
scrubTimeLabel.Name = "ScrubTimeLabel"
scrubTimeLabel.AnchorPoint = Vector2.new(1, 0.5)
scrubTimeLabel.Position = UDim2.new(1, -12, 0, 33)
scrubTimeLabel.Size = UDim2.fromOffset(82, 16)
scrubTimeLabel.BackgroundTransparency = 1
scrubTimeLabel.Font = UITheme.Fonts.Mono
scrubTimeLabel.TextColor3 = UITheme.Colors.TextSecondary
scrubTimeLabel.TextSize = 12
scrubTimeLabel.TextXAlignment = Enum.TextXAlignment.Right
scrubTimeLabel.Text = "0.0s / 0.0s"
scrubTimeLabel.Parent = telemetryStrip

local counterplayTip = Instance.new("TextLabel")
counterplayTip.Name = "CounterplayTip"
counterplayTip.Position = UDim2.fromOffset(12, 44)
counterplayTip.Size = UDim2.new(1, -24, 0, 16)
counterplayTip.BackgroundTransparency = 1
counterplayTip.Font = UITheme.Fonts.Mono
counterplayTip.TextColor3 = UITheme.Colors.TextSecondary
counterplayTip.TextSize = 11
counterplayTip.TextTruncate = Enum.TextTruncate.AtEnd
counterplayTip.Text = "Check pre-aim, speed and shot deviation. Use cover and vary routes."
counterplayTip.Parent = telemetryStrip

-- Replay Controls Bar (visible only during Tribunal stage == "Replay")
local replayControls = Instance.new("Frame")
replayControls.Name = "ReplayControls"
replayControls.AnchorPoint = Vector2.new(0.5, 0)
replayControls.Position = UDim2.new(0.5, 0, 0, 268)
replayControls.Size = UDim2.fromOffset(552, 40)
replayControls.BackgroundColor3 = UITheme.Colors.BgPrimary
replayControls.BackgroundTransparency = 0.1
replayControls.BorderSizePixel = 0
replayControls.Visible = false
replayControls.Parent = gui
makeCorner(replayControls, UITheme.Radii.Md)
makeStroke(replayControls, UITheme.Colors.Border, 1.5, 0.25)

local replayControlsLayout = Instance.new("UIListLayout")
replayControlsLayout.FillDirection = Enum.FillDirection.Horizontal
replayControlsLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
replayControlsLayout.VerticalAlignment = Enum.VerticalAlignment.Center
replayControlsLayout.Padding = UDim.new(0, 10)
replayControlsLayout.Parent = replayControls

local slowMoButton = Instance.new("TextButton")
slowMoButton.Name = "SlowMoButton"
slowMoButton.Size = UDim2.fromOffset(180, 28)
slowMoButton.BackgroundColor3 = UITheme.Colors.ButtonDefault
slowMoButton.BorderSizePixel = 0
slowMoButton.Font = UITheme.Fonts.Heading
slowMoButton.Text = "[1] SLOW-MO 0.5x"
slowMoButton.TextColor3 = UITheme.Colors.TextSecondary
slowMoButton.TextSize = 13
slowMoButton.AutoButtonColor = true
slowMoButton.Parent = replayControls
makeCorner(slowMoButton, UITheme.Radii.Sm)
local slowMoStroke = makeStroke(slowMoButton, UITheme.Colors.Border, 1.5, 0.3)

local xrayButton = Instance.new("TextButton")
xrayButton.Name = "XRayButton"
xrayButton.Size = UDim2.fromOffset(162, 28)
xrayButton.BackgroundColor3 = UITheme.Colors.ButtonDefault
xrayButton.BorderSizePixel = 0
xrayButton.Font = UITheme.Fonts.Heading
xrayButton.Text = "[2] X-RAY"
xrayButton.TextColor3 = UITheme.Colors.TextSecondary
xrayButton.TextSize = 13
xrayButton.AutoButtonColor = true
xrayButton.Parent = replayControls
makeCorner(xrayButton, UITheme.Radii.Sm)
local xrayStroke = makeStroke(xrayButton, UITheme.Colors.Border, 1.5, 0.3)

local restartButton = Instance.new("TextButton")
restartButton.Name = "RestartButton"
restartButton.Size = UDim2.fromOffset(162, 28)
restartButton.BackgroundColor3 = UITheme.Colors.ButtonDefault
restartButton.BorderSizePixel = 0
restartButton.Font = UITheme.Fonts.Heading
restartButton.Text = "[3] RESTART"
restartButton.TextColor3 = UITheme.Colors.TextSecondary
restartButton.TextSize = 13
restartButton.AutoButtonColor = true
restartButton.Parent = replayControls
makeCorner(restartButton, UITheme.Radii.Sm)
makeStroke(restartButton, UITheme.Colors.Border, 1.5, 0.3)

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
local replayRestartAction = createKeyAction(replayInputContext, "RestartClip", Enum.KeyCode.Three)

InputDevice.BindGamepad(flagAction, Enum.KeyCode.DPadDown)
InputDevice.BindGamepad(closeMenuAction, Enum.KeyCode.ButtonB)
InputDevice.BindGamepad(replaySlowMoAction, Enum.KeyCode.ButtonX)
InputDevice.BindGamepad(replayXRayAction, Enum.KeyCode.ButtonY)
InputDevice.BindGamepad(replayRestartAction, Enum.KeyCode.ButtonR1)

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

local function readNonNegInt(value: unknown, fallback: number): number
	if typeof(value) ~= "number" or value ~= value or math.abs(value) == math.huge then
		return fallback
	end
	return math.max(0, math.floor(value))
end

local function getRemainingFlags(): number
	return readNonNegInt(player:GetAttribute("RemainingFlags"), 0)
end

local function updateKillcamBannerText(remainingOverride: number?)
	if not killcamActive or activeKillcamSuspectUserId == nil then
		return
	end
	if flaggedThisRound[activeKillcamSuspectUserId] == true then
		killcamLabel.Text = "KILLCAM: " .. activeKillcamSuspectName .. " — FLAGGED ✓"
		return
	end
	local remaining = if remainingOverride ~= nil then remainingOverride else getRemainingFlags()
	if remaining > 0 then
		local device = InputDevice.GetDevice()
		local flagPrompt = InputDevice.GetPrompt("Flag")
		if device == "Touch" then
			killcamLabel.Text =
				string.format("KILLCAM: %s — Tap %s (%d left)", activeKillcamSuspectName, flagPrompt, remaining)
		else
			killcamLabel.Text = string.format(
				"KILLCAM: %s — Press [%s] to FLAG (%d left)",
				activeKillcamSuspectName,
				flagPrompt,
				remaining
			)
		end
	else
		killcamLabel.Text = "KILLCAM: " .. activeKillcamSuspectName .. " — No flags left"
	end
end

local function refreshRemainingFlagsUI(remainingOverride: number?, refreshKillcam: boolean?)
	local remaining = if remainingOverride ~= nil then remainingOverride else getRemainingFlags()
	local device = InputDevice.GetDevice()
	local flagPrompt = InputDevice.GetPrompt("Flag")
	local closePrompt = InputDevice.GetPrompt("Close")

	if remaining > 0 then
		if device == "Touch" then
			flagHint.Text = string.format("%s SUSPECT (%d LEFT)", flagPrompt, remaining)
		else
			flagHint.Text = string.format("[%s] FLAG SUSPECT (%d LEFT)", flagPrompt, remaining)
		end
		flagHint.TextColor3 = UITheme.Colors.TextPrimary
	else
		if device == "Touch" then
			flagHint.Text = "NO FLAGS LEFT"
		else
			flagHint.Text = string.format("[%s] NO FLAGS LEFT", flagPrompt)
		end
		flagHint.TextColor3 = UITheme.Colors.TextMuted
	end

	if device == "Touch" then
		flagMenuSubtitle.Text = string.format("Flags left: %d  |  Tap suspect  |  [%s]", remaining, closePrompt)
	elseif device == "Gamepad" then
		flagMenuSubtitle.Text =
			string.format("Flags left: %d  |  Select suspect  |  [%s]/[%s] close", remaining, flagPrompt, closePrompt)
	else
		flagMenuSubtitle.Text =
			string.format("Flags left: %d  |  [1]-[9] or click  |  [%s]/[%s] close", remaining, flagPrompt, closePrompt)
	end

	if refreshKillcam ~= false and killcamActive then
		updateKillcamBannerText(remaining)
	end
end

local function updateDevicePrompts()
	local device = InputDevice.GetDevice()
	local closePrompt = InputDevice.GetPrompt("Close")
	closeMenuButton.Text = if device == "Touch" then closePrompt else string.format("CLOSE [%s]", closePrompt)

	local slowMoPrompt = InputDevice.GetPrompt("SlowMo")
	local xrayPrompt = InputDevice.GetPrompt("XRay")
	local restartPrompt = InputDevice.GetPrompt("Restart")
	slowMoButton.Text = if device == "Touch"
		then string.format("SLOW-MO %s", slowMoPrompt)
		else string.format("[%s] SLOW-MO 0.5x", slowMoPrompt)
	xrayButton.Text = if device == "Touch" then xrayPrompt else string.format("[%s] X-RAY", xrayPrompt)
	restartButton.Text = if device == "Touch" then restartPrompt else string.format("[%s] RESTART", restartPrompt)

	touchFlagButton.Visible = (device == "Touch") and (roundState:GetAttribute("Phase") == "Firefight")
	refreshRemainingFlagsUI()
end

local function showToast(message: string, isPositive: boolean)
	toastGeneration += 1
	local generation = toastGeneration
	toastLabel.Text = message
	toastStroke.Color = if isPositive then UITheme.Colors.AccentGreen else UITheme.Colors.AccentRed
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

local function focusFlagMenuDefault()
	for i = 1, 9 do
		if slotButtons[i].Visible then
			GuiService.SelectedObject = slotButtons[i]
			return
		end
	end
	GuiService.SelectedObject = closeMenuButton
end

local function clearFlagMenuSelection()
	local selected = GuiService.SelectedObject
	if selected and selected:IsDescendantOf(flagMenuPanel) then
		GuiService.SelectedObject = nil
	end
end

local function refreshFlagMenuList()
	table.clear(slotTargets)
	local candidates: { Player } = {}
	for _, other in Players:GetPlayers() do
		if other ~= player and other:GetAttribute("WaitingForRound") ~= true then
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
			btn.BackgroundColor3 = if alreadyFlagged then Color3.fromRGB(58, 30, 34) else UITheme.Colors.BgRow
			btn.TextColor3 = if alreadyFlagged then Color3.fromRGB(255, 165, 165) else UITheme.Colors.TextPrimary
			btn.Visible = true
		else
			btn.Visible = false
		end
	end

	if flagMenuOpen and InputDevice.GetDevice() == "Gamepad" then
		local selected = GuiService.SelectedObject
		if
			not selected
			or not selected:IsDescendantOf(flagMenuPanel)
			or (selected:IsA("GuiObject") and not selected.Visible)
		then
			focusFlagMenuDefault()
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
		refreshRemainingFlagsUI(nil, false)
		refreshFlagMenuList()
		if InputDevice.GetDevice() == "Gamepad" then
			focusFlagMenuDefault()
		end
	else
		clearFlagMenuSelection()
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
		local ok, accepted, message, remaining = pcall(function(): (boolean, string, number?)
			return flagSuspectRemote:InvokeServer(targetUserId)
		end)
		flagInFlight = false
		if not ok then
			showToast("Flag failed: connection error.", false)
			return
		end
		local remainingOverride: number? = if typeof(remaining) == "number"
			then readNonNegInt(remaining, getRemainingFlags())
			else nil
		if accepted then
			flaggedThisRound[targetUserId] = true
			refreshRemainingFlagsUI(remainingOverride, true)
			showToast(
				if typeof(message) == "string" and message ~= "" then message else ("Flagged " .. targetName),
				true
			)
		else
			refreshRemainingFlagsUI(remainingOverride, false)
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

local function isFiniteNumber(value: unknown): boolean
	return typeof(value) == "number" and value == value and math.abs(value) < math.huge
end

local function readFiniteNumber(value: unknown, fallback: number): number
	if not isFiniteNumber(value) then
		return fallback
	end
	return value :: number
end

local function safeVector3Finite(vec: Vector3): boolean
	return vec.X == vec.X
		and vec.Y == vec.Y
		and vec.Z == vec.Z
		and math.abs(vec.X) < math.huge
		and math.abs(vec.Y) < math.huge
		and math.abs(vec.Z) < math.huge
end

local function readVector3(value: unknown): Vector3?
	if typeof(value) ~= "Vector3" or not safeVector3Finite(value) then
		return nil
	end
	return value
end

local function safeLookVector(vec: unknown): Vector3
	local validVec = readVector3(vec)
	if not validVec or validVec.Magnitude < 1e-4 then
		return Vector3.new(0, 0, -1)
	end
	return validVec.Unit
end

local function trackReplayEffect(part: Instance, lifetime: number)
	activeReplayEffects[part] = true
	task.delay(lifetime, function()
		activeReplayEffects[part] = nil
		if part.Parent ~= nil then
			part:Destroy()
		end
	end)
end

local function clearReplayEffects()
	for part in activeReplayEffects do
		if part.Parent ~= nil then
			part:Destroy()
		end
	end
	table.clear(activeReplayEffects)
end

local function updateTelemetryStrip(
	mode: "Killcam" | "Tribunal",
	speed: number,
	airborne: boolean,
	shotDelta: number,
	elapsed: number,
	duration: number
)
	telemetryStrip.Position = if mode == "Killcam" then UDim2.new(0.5, 0, 0, 158) else UDim2.new(0.5, 0, 0, 196)
	local safeSpeed = math.max(0, readFiniteNumber(speed, 0))
	local safeShotDelta = math.max(0, readFiniteNumber(shotDelta, 0))
	local safeDuration = math.max(0, readFiniteNumber(duration, 0))
	local safeElapsed = if safeDuration > 0 then math.clamp(readFiniteNumber(elapsed, 0), 0, safeDuration) else 0
	local ratio = if safeDuration > 0 then math.clamp(safeElapsed / safeDuration, 0, 1) else 1

	telemetryLabel.Text = string.format(
		"SPEED: %.1f st/s  |  AIR: %s  |  SHOT DELTA: %.1f°",
		safeSpeed,
		if airborne then "YES" else "NO",
		safeShotDelta
	)
	scrubFill.Size = UDim2.fromScale(ratio, 1)
	scrubTimeLabel.Text = string.format("%.1fs / %.1fs", safeElapsed, safeDuration)
	telemetryStrip.Visible = true
end

local function hideTelemetryStrip()
	telemetryStrip.Visible = false
	scrubFill.Size = UDim2.fromScale(0, 1)
	scrubTimeLabel.Text = "0.0s / 0.0s"
	telemetryLabel.Text = "SPEED: 0.0 st/s  |  AIR: NO  |  SHOT DELTA: 0.0°"
end

local function interpolateFrameData(
	f1: SerializedFrame,
	f2: SerializedFrame,
	alpha: number
): (Vector3, Vector3, number, boolean)
	local clampedAlpha = math.clamp(alpha, 0, 1)
	local p1 = readVector3((f1 :: any).headPos) or Vector3.new(0, 5, 0)
	local p2 = readVector3((f2 :: any).headPos) or p1
	local l1 = safeLookVector((f1 :: any).lookVector)
	local l2 = safeLookVector((f2 :: any).lookVector)
	local s1 = math.max(0, readFiniteNumber((f1 :: any).speed, 0))
	local s2 = math.max(0, readFiniteNumber((f2 :: any).speed, s1))
	local a1 = (f1 :: any).airborne == true
	local a2 = (f2 :: any).airborne == true
	local airborne = if clampedAlpha >= 0.5 then a2 else a1
	return p1:Lerp(p2, clampedAlpha), safeLookVector(l1:Lerp(l2, clampedAlpha)), s1 + (s2 - s1) * clampedAlpha, airborne
end

local function spawnClipTracer(shot: SerializedShot)
	local muzzle = readVector3((shot :: any).muzzle)
	local impact = readVector3((shot :: any).impact)
	if not muzzle or not impact then
		return
	end
	local delta = impact - muzzle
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
	tracer.CFrame = CFrame.lookAt((muzzle + impact) / 2, impact)
	tracer.Parent = Workspace
	trackReplayEffect(tracer, 0.32)

	local redirectedDeg = (shot :: any).redirectedDeg
	local aimDir = readVector3((shot :: any).aimDir)
	if isFiniteNumber(redirectedDeg) and (redirectedDeg :: number) > 1.5 and aimDir and aimDir.Magnitude > 1e-4 then
		local aimEnd = muzzle + aimDir.Unit * length
		local aimLine = Instance.new("Part")
		aimLine.Name = "ReplayAimLine"
		aimLine.Anchored = true
		aimLine.CanCollide = false
		aimLine.CanTouch = false
		aimLine.CanQuery = false
		aimLine.CastShadow = false
		aimLine.Material = Enum.Material.Neon
		aimLine.Color = Color3.fromRGB(240, 248, 255)
		aimLine.Transparency = 0.5
		aimLine.Size = Vector3.new(0.05, 0.05, length)
		aimLine.CFrame = CFrame.lookAt((muzzle + aimEnd) / 2, aimEnd)
		aimLine.Parent = Workspace
		trackReplayEffect(aimLine, 0.32)
	end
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

		if player:GetAttribute("SettingReducedMotion") ~= true then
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
		end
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
	local safeDuration = if isFiniteNumber(rawDuration) and (rawDuration :: number) > 0 then rawDuration else 0

	local shots: { SerializedShot } = if typeof(clip.shots) == "table" then clip.shots else {}
	local spawnedShots: { [number]: boolean } = {}
	local lastShotDelta = 0
	local lastShotDt = -math.huge

	if #frames == 1 or safeDuration <= 0 then
		local onlyFrame = frames[1]
		local pos, look, speed, airborne = interpolateFrameData(onlyFrame, onlyFrame, 0)
		local camera = Workspace.CurrentCamera
		if camera then
			camera.CameraType = Enum.CameraType.Scriptable
			camera.CFrame = CFrame.lookAt(pos, pos + look)
		end
		for i, shot in shots do
			if typeof(shot) == "table" and not spawnedShots[i] then
				local shotDt = readFiniteNumber((shot :: any).dt, 0)
				if shotDt <= safeDuration then
					spawnedShots[i] = true
					if shotDt >= lastShotDt then
						lastShotDt = shotDt
						lastShotDelta = math.max(0, readFiniteNumber((shot :: any).redirectedDeg, 0))
					end
					spawnClipTracer(shot)
				end
			end
		end
		updateTelemetryStrip(mode, speed, airborne, lastShotDelta, safeDuration, safeDuration)
		if safeDuration > 0 then
			local startTime = os.clock()
			while isClipModeValid(mode, generation) and (os.clock() - startTime) < safeDuration do
				local elapsed = math.min(os.clock() - startTime, safeDuration)
				local activeCam = Workspace.CurrentCamera
				if activeCam then
					activeCam.CameraType = Enum.CameraType.Scriptable
					activeCam.CFrame = CFrame.lookAt(pos, pos + look)
				end
				updateTelemetryStrip(mode, speed, airborne, lastShotDelta, elapsed, safeDuration)
				RunService.RenderStepped:Wait()
			end
		end
		clearReplayEffects()
		return
	end

	local startTime = os.clock()
	local frameIdx = 1
	while isClipModeValid(mode, generation) do
		local rawElapsed = os.clock() - startTime
		local finished = rawElapsed >= safeDuration
		local elapsed = if finished then safeDuration else rawElapsed

		while frameIdx < #frames and readFiniteNumber((frames[frameIdx + 1] :: any).dt, math.huge) <= elapsed do
			frameIdx += 1
		end

		local f1 = frames[frameIdx]
		local f2 = frames[math.min(frameIdx + 1, #frames)]
		local f1Dt = readFiniteNumber((f1 :: any).dt, 0)
		local f2Dt = readFiniteNumber((f2 :: any).dt, f1Dt)
		local alpha = 0
		if frameIdx < #frames and elapsed > f1Dt then
			local span = f2Dt - f1Dt
			alpha = if span > 1e-6 then math.clamp((elapsed - f1Dt) / span, 0, 1) else 0
		end
		local pos, look, speed, airborne = interpolateFrameData(f1, f2, alpha)

		local camera = Workspace.CurrentCamera
		if camera then
			camera.CameraType = Enum.CameraType.Scriptable
			camera.CFrame = CFrame.lookAt(pos, pos + look)
		end

		for i, shot in shots do
			if typeof(shot) == "table" and not spawnedShots[i] then
				local shotDt = readFiniteNumber((shot :: any).dt, math.huge)
				if shotDt <= elapsed then
					spawnedShots[i] = true
					if shotDt >= lastShotDt then
						lastShotDt = shotDt
						lastShotDelta = math.max(0, readFiniteNumber((shot :: any).redirectedDeg, 0))
					end
					spawnClipTracer(shot)
				end
			end
		end

		updateTelemetryStrip(mode, speed, airborne, lastShotDelta, elapsed, safeDuration)

		if finished then
			break
		end

		RunService.RenderStepped:Wait()
	end
	clearReplayEffects()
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

local function getGhostContainer(): Folder
	if ghostContainer and ghostContainer.Parent == Workspace then
		return ghostContainer
	end
	local folder = Instance.new("Folder")
	folder.Name = "ReplayOpponentGhosts"
	folder.Parent = Workspace
	ghostContainer = folder
	return folder
end

local function makeGhostPart(parent: Instance, size: Vector3): Part
	local part = Instance.new("Part")
	part.Name = "ReplayOpponentGhost"
	part.Size = size
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = Color3.fromRGB(0, 215, 255)
	part.Transparency = 0.65
	part.Parent = parent
	return part
end

local function createOpponentGhost(): OpponentGhost
	local model = Instance.new("Model")
	model.Name = "ReplayOpponentGhost"
	local body = makeGhostPart(model, Vector3.new(2.2, 3.6, 1.4))
	body.Name = "Body"
	local head = makeGhostPart(model, Vector3.new(1.3, 1.3, 1.3))
	head.Name = "Head"
	local highlight = Instance.new("Highlight")
	highlight.Name = "ReplayOpponentGhostHighlight"
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.FillColor = Color3.fromRGB(0, 215, 255)
	highlight.OutlineColor = Color3.fromRGB(255, 255, 255)
	highlight.FillTransparency = 0.65
	highlight.OutlineTransparency = 0.1
	highlight.Adornee = model
	highlight.Parent = model
	model.Parent = getGhostContainer()
	return {
		model = model,
		body = body,
		head = head,
		highlight = highlight,
	}
end

local function clearOpponentGhosts()
	for userId, ghost in activeOpponentGhosts do
		if ghost.model.Parent ~= nil then
			ghost.model:Destroy()
		end
		activeOpponentGhosts[userId] = nil
	end
	table.clear(activeOpponentGhosts)
	if ghostContainer then
		if ghostContainer.Parent ~= nil then
			ghostContainer:Destroy()
		end
		ghostContainer = nil
	end
end

local function updateOpponentGhosts(f1: SerializedFrame, f2: SerializedFrame, alpha: number)
	if not xrayEnabled or currentTribunalStage ~= "Replay" then
		clearOpponentGhosts()
		return
	end

	local rawList1 = (f1 :: any).nearbyOpponents
	if typeof(rawList1) ~= "table" or #rawList1 == 0 then
		clearOpponentGhosts()
		return
	end

	local nextMap: { [number]: { pos: Vector3, headPos: Vector3 } } = {}
	local rawList2 = (f2 :: any).nearbyOpponents
	if typeof(rawList2) == "table" then
		for _, opp in rawList2 do
			if typeof(opp) == "table" then
				local uid = (opp :: any).userId
				local pos2 = readVector3((opp :: any).pos)
				local headPos2 = readVector3((opp :: any).headPos)
				if isFiniteNumber(uid) and pos2 and headPos2 then
					nextMap[uid :: number] = { pos = pos2, headPos = headPos2 }
				end
			end
		end
	end

	local clampedAlpha = math.clamp(alpha, 0, 1)
	local seenUserIds: { [number]: boolean } = {}
	for _, opp in rawList1 do
		if typeof(opp) == "table" then
			local uid = (opp :: any).userId
			local pos1 = readVector3((opp :: any).pos)
			local headPos1 = readVector3((opp :: any).headPos)
			if isFiniteNumber(uid) and pos1 and headPos1 then
				local userId = uid :: number
				if not seenUserIds[userId] then
					seenUserIds[userId] = true
					local target = nextMap[userId]
					local finalPos = if target then pos1:Lerp(target.pos, clampedAlpha) else pos1
					local finalHeadPos = if target then headPos1:Lerp(target.headPos, clampedAlpha) else headPos1

					local ghost = activeOpponentGhosts[userId]
					if not ghost or ghost.model.Parent == nil then
						ghost = createOpponentGhost()
						activeOpponentGhosts[userId] = ghost
					end
					ghost.body.CFrame = CFrame.new(finalPos - Vector3.new(0, 0.3, 0))
					ghost.head.CFrame = CFrame.new(finalHeadPos)
				end
			end
		end
	end

	for userId, ghost in activeOpponentGhosts do
		if not seenUserIds[userId] then
			if ghost.model.Parent ~= nil then
				ghost.model:Destroy()
			end
			activeOpponentGhosts[userId] = nil
		end
	end
end

local function setXRayEnabled(enabled: boolean)
	xrayEnabled = enabled
	if not enabled then
		clearOpponentGhosts()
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
		slowMoButton.BackgroundColor3 = UITheme.Colors.ButtonDefault
		slowMoButton.TextColor3 = UITheme.Colors.TextSecondary
		slowMoStroke.Color = UITheme.Colors.Border
		slowMoStroke.Transparency = 0.3
	end

	if xrayActive then
		xrayButton.BackgroundColor3 = Color3.fromRGB(16, 62, 76)
		xrayButton.TextColor3 = Color3.fromRGB(130, 240, 255)
		xrayStroke.Color = Color3.fromRGB(0, 215, 255)
		xrayStroke.Transparency = 0.05
	else
		xrayButton.BackgroundColor3 = UITheme.Colors.ButtonDefault
		xrayButton.TextColor3 = UITheme.Colors.TextSecondary
		xrayStroke.Color = UITheme.Colors.Border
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
		restartReplayRequested = false
		setXRayEnabled(false)
		clearReplayEffects()
		clearOpponentGhosts()
		if not killcamActive then
			hideTelemetryStrip()
		end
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

local function requestReplayRestart()
	if currentTribunalStage ~= "Replay" then
		return
	end
	restartReplayRequested = true
end

local function playTribunalReplayLoop(clip: SerializedClip, totalDuration: number, generation: number)
	local frames = clip.frames
	if #frames == 0 then
		return
	end

	local rawClipDuration = clip.duration
	local safeClipDuration = if isFiniteNumber(rawClipDuration) and (rawClipDuration :: number) > 0
		then rawClipDuration
		else Config.KillcamDuration

	local shots: { SerializedShot } = if typeof(clip.shots) == "table" then clip.shots else {}
	local spawnedShots: { [number]: boolean } = {}
	local lastShotDelta = 0
	local lastShotDt = -math.huge
	local loopNumber = 1
	currentReplayPassIndex = 1
	manualSlowMoOverride = nil
	manualXRayOverride = nil
	restartReplayRequested = false
	clearReplayEffects()
	clearOpponentGhosts()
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

		if restartReplayRequested then
			restartReplayRequested = false
			clipElapsed = 0
			frameIdx = 1
			lastShotDelta = 0
			lastShotDt = -math.huge
			table.clear(spawnedShots)
			clearReplayEffects()
			clearOpponentGhosts()
		else
			local playbackSpeed = if getEffectiveSlowMo() then 0.5 else 1.0
			clipElapsed += dt * playbackSpeed

			if clipElapsed >= safeClipDuration and #frames > 1 then
				loopNumber += 1
				currentReplayPassIndex = ((loopNumber - 1) % 3) + 1
				clipElapsed = 0
				frameIdx = 1
				lastShotDelta = 0
				lastShotDt = -math.huge
				table.clear(spawnedShots)
				clearReplayEffects()
				setXRayEnabled(getEffectiveXRay())
				refreshReplayControlsUI()
			end
		end

		local clampedElapsed = math.clamp(clipElapsed, 0, safeClipDuration)
		local f1: SerializedFrame
		local f2: SerializedFrame
		local alpha = 0

		if #frames == 1 then
			f1 = frames[1]
			f2 = frames[1]
		else
			while
				frameIdx < #frames
				and readFiniteNumber((frames[frameIdx + 1] :: any).dt, math.huge) <= clampedElapsed
			do
				frameIdx += 1
			end

			f1 = frames[frameIdx]
			f2 = frames[math.min(frameIdx + 1, #frames)]
			local f1Dt = readFiniteNumber((f1 :: any).dt, 0)
			local f2Dt = readFiniteNumber((f2 :: any).dt, f1Dt)
			if frameIdx < #frames and clampedElapsed > f1Dt then
				local span = f2Dt - f1Dt
				alpha = if span > 1e-6 then math.clamp((clampedElapsed - f1Dt) / span, 0, 1) else 0
			end
		end

		local pos, look, frameSpeed, airborne = interpolateFrameData(f1, f2, alpha)
		local camera = Workspace.CurrentCamera
		if camera then
			camera.CameraType = Enum.CameraType.Scriptable
			camera.CFrame = CFrame.lookAt(pos, pos + look)
		end

		for i, shot in shots do
			if typeof(shot) == "table" and not spawnedShots[i] then
				local shotDt = readFiniteNumber((shot :: any).dt, math.huge)
				if shotDt <= clampedElapsed then
					spawnedShots[i] = true
					if shotDt >= lastShotDt then
						lastShotDt = shotDt
						lastShotDelta = math.max(0, readFiniteNumber((shot :: any).redirectedDeg, 0))
					end
					spawnClipTracer(shot)
				end
			end
		end

		if getEffectiveXRay() then
			updateOpponentGhosts(f1, f2, alpha)
		else
			clearOpponentGhosts()
		end

		updateTelemetryStrip("Tribunal", frameSpeed, airborne, lastShotDelta, clampedElapsed, safeClipDuration)

		RunService.RenderStepped:Wait()
	end

	clearReplayEffects()
	clearOpponentGhosts()
end

local function updateTribunalVotesText()
	if currentTribunalStage ~= "Voting" then
		return
	end
	local phase = roundState:GetAttribute("Phase")
	if phase == "Intermission" or phase == "Prep" then
		return
	end
	local flagCount = readNonNegInt(roundState:GetAttribute("AccusedFlagCount"), 0)
	local voterCount = readNonNegInt(roundState:GetAttribute("EligibleVoterCount"), 0)
	local requiredBan = readNonNegInt(roundState:GetAttribute("RequiredBanVotes"), 0)
	local banVotes = readNonNegInt(roundState:GetAttribute("BanVotes"), 0)
	local legitVotes = readNonNegInt(roundState:GetAttribute("LegitVotes"), 0)
	tribunalSubLabel.Text = string.format(
		"Flags: %d  |  Voters: %d  |  BAN: %d/%d  |  LEGIT: %d",
		flagCount,
		voterCount,
		banVotes,
		requiredBan,
		legitVotes
	)
end

-- Input Handlers
local function triggerFlagInput()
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
end

flagAction.Pressed:Connect(function()
	if UserInputService:GetFocusedTextBox() then
		return
	end
	triggerFlagInput()
end)

touchFlagButton.Activated:Connect(function()
	triggerFlagInput()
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
restartButton.Activated:Connect(requestReplayRestart)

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

replayRestartAction.Pressed:Connect(function()
	if UserInputService:GetFocusedTextBox() then
		return
	end
	requestReplayRestart()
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

	updateKillcamBannerText()
	killcamBanner.Visible = true

	playClip(clip, "Killcam", generation)

	if playbackGeneration == generation then
		killcamActive = false
		activeKillcamSuspectUserId = nil
		activeKillcamSuspectName = ""
		killcamBanner.Visible = false
		hideTelemetryStrip()
		clearReplayEffects()
		player:SetAttribute("KillcamActive", false)
		restoreCustomCamera()
	end
end)

local function applyTribunalPayload(payload: TribunalPayload)
	if typeof(payload) ~= "table" or player:GetAttribute("WaitingForRound") == true then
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
	clearReplayEffects()
	clearOpponentGhosts()
	hideTelemetryStrip()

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
		local totalDuration = if isFiniteNumber(rawDuration) and rawDuration > 0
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

		if payload.defendantLeft == true then
			tribunalStroke.Color = UITheme.Colors.BorderHighlight
			tribunalTitleLabel.TextColor3 = UITheme.Colors.TextPrimary
			tribunalTitleLabel.Text = string.format("TRIBUNAL ENDED — %s disconnected", currentAccusedName)
			tribunalSubLabel.Text = "No BAN verdict issued. Round earnings settled safely."
			tribunalBanner.Visible = true
			return
		end

		local outcome = payload.outcome or "LEGIT"
		local wasCheating = payload.wasCheating == true
		local banVotes = if typeof(payload.banVotes) == "number"
			then readNonNegInt(payload.banVotes, 0)
			else readNonNegInt(roundState:GetAttribute("BanVotes"), 0)
		local legitVotes = if typeof(payload.legitVotes) == "number"
			then readNonNegInt(payload.legitVotes, 0)
			else readNonNegInt(roundState:GetAttribute("LegitVotes"), 0)
		local requiredBan = if typeof(payload.requiredBanVotes) == "number"
			then readNonNegInt(payload.requiredBanVotes, 0)
			else readNonNegInt(roundState:GetAttribute("RequiredBanVotes"), 0)

		local outcomeBadge: string
		if outcome == "EXPOSED" then
			outcomeBadge = "[X] EXPOSED"
			tribunalStroke.Color = Color3.fromRGB(245, 72, 82)
			tribunalTitleLabel.TextColor3 = Color3.fromRGB(255, 108, 118)
		elseif outcome == "SKILL ISSUE" then
			outcomeBadge = "[★] SKILL ISSUE"
			tribunalStroke.Color = Color3.fromRGB(255, 168, 68)
			tribunalTitleLabel.TextColor3 = Color3.fromRGB(255, 194, 112)
		elseif outcome == "UNDETECTED" then
			outcomeBadge = "[?] UNDETECTED"
			tribunalStroke.Color = Color3.fromRGB(214, 92, 245)
			tribunalTitleLabel.TextColor3 = Color3.fromRGB(234, 148, 255)
		else
			outcomeBadge = "[✓] LEGIT"
			tribunalStroke.Color = Color3.fromRGB(92, 232, 138)
			tribunalTitleLabel.TextColor3 = Color3.fromRGB(132, 248, 168)
		end

		local truthText = if wasCheating then "WAS CHEATING" else "WAS LEGIT"
		tribunalTitleLabel.Text = string.format("VERDICT: %s (%s — %s)", outcomeBadge, currentAccusedName, truthText)
		tribunalSubLabel.Text = string.format("Final — BAN: %d/%d  |  LEGIT: %d", banVotes, requiredBan, legitVotes)
		tribunalBanner.Visible = true

		if payload.votedBan == true then
			AudioHelper.Play("ban_slam")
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
end

tribunalEventRemote.OnClientEvent:Connect(applyTribunalPayload)

task.spawn(function()
	local getTribunalState = tribunalRemotes:WaitForChild("GetTribunalState") :: RemoteFunction
	if roundState:GetAttribute("Phase") ~= "Tribunal" then
		return
	end
	local ok, payload = pcall(function()
		return getTribunalState:InvokeServer()
	end)
	if
		ok
		and typeof(payload) == "table"
		and currentTribunalStage == ""
		and roundState:GetAttribute("Phase") == "Tribunal"
	then
		applyTribunalPayload(payload)
	end
end)

-- Lifecycle & Attribute Sync
local function updatePhase()
	local phase = roundState:GetAttribute("Phase")
	local eligible = player:GetAttribute("WaitingForRound") ~= true
	local inFirefight = phase == "Firefight" and eligible
	local inTribunal = phase == "Tribunal" and eligible

	tribunalContext.Enabled = inFirefight
	flagHint.Visible = inFirefight and not killcamActive
	touchFlagButton.Visible = (InputDevice.GetDevice() == "Touch") and inFirefight

	if not inFirefight then
		setFlagMenuOpen(false)
		if killcamActive then
			playbackGeneration += 1
			killcamActive = false
			activeKillcamSuspectUserId = nil
			activeKillcamSuspectName = ""
			killcamBanner.Visible = false
			hideTelemetryStrip()
			clearReplayEffects()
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
		clearReplayEffects()
		clearOpponentGhosts()
		if not inFirefight then
			hideTelemetryStrip()
		end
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
player:GetAttributeChangedSignal("RemainingFlags"):Connect(function()
	refreshRemainingFlagsUI()
end)

roundState:GetAttributeChangedSignal("Phase"):Connect(updatePhase)
player:GetAttributeChangedSignal("WaitingForRound"):Connect(updatePhase)
roundState:GetAttributeChangedSignal("AccusedFlagCount"):Connect(updateTribunalVotesText)
roundState:GetAttributeChangedSignal("EligibleVoterCount"):Connect(updateTribunalVotesText)
roundState:GetAttributeChangedSignal("RequiredBanVotes"):Connect(updateTribunalVotesText)
roundState:GetAttributeChangedSignal("BanVotes"):Connect(updateTribunalVotesText)
roundState:GetAttributeChangedSignal("LegitVotes"):Connect(updateTribunalVotesText)

Players.PlayerAdded:Connect(function()
	if flagMenuOpen then
		refreshFlagMenuList()
	end
end)
Players.PlayerRemoving:Connect(function(leavingPlayer: Player)
	if leavingPlayer == player then
		playbackGeneration += 1
		killcamActive = false
		currentTribunalStage = ""
		setFlagMenuOpen(false)
		setReplayControlsActive(false)
		clearReplayEffects()
		clearOpponentGhosts()
		hideTelemetryStrip()
		player:SetAttribute("KillcamActive", false)
		player:SetAttribute("TribunalReplayActive", false)
		restoreCustomCamera()
		return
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
			if currentTribunalStage == "Replay" then
				playbackGeneration += 1
				setReplayControlsActive(false)
				clearReplayEffects()
				clearOpponentGhosts()
				hideTelemetryStrip()
				player:SetAttribute("TribunalReplayActive", false)
				restoreCustomCamera()
			end
		end)
	end
end

player.CharacterAdded:Connect(watchCharacter)
player.CharacterRemoving:Connect(function()
	setFlagMenuOpen(false)
	if currentTribunalStage == "Replay" then
		playbackGeneration += 1
		setReplayControlsActive(false)
		clearReplayEffects()
		clearOpponentGhosts()
		hideTelemetryStrip()
		player:SetAttribute("TribunalReplayActive", false)
		restoreCustomCamera()
	end
end)
if player.Character then
	watchCharacter(player.Character)
end

InputDevice.OnDeviceChanged(function()
	updateDevicePrompts()
end)

updateDevicePrompts()
updatePhase()
