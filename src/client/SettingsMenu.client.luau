--!strict

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local AudioHelper = require(ReplicatedStorage.Shared.AudioHelper)
local InputDevice = require(ReplicatedStorage.Shared.InputDevice)
local UITheme = require(ReplicatedStorage.Shared.UITheme)

local Colors = UITheme.Colors
local Fonts = UITheme.Fonts
local Radii = UITheme.Radii

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local playerScripts = player:WaitForChild("PlayerScripts")
local roundState = ReplicatedStorage:WaitForChild("RoundState")

local DEFAULT_SENSITIVITY = 1.0
local MIN_SENSITIVITY = 0.2
local MAX_SENSITIVITY = 2.0
local STEP_SENSITIVITY = 0.1

local DEFAULT_FOV = 75
local MIN_FOV = 70
local MAX_FOV = 100
local STEP_FOV = 5

local DEFAULT_SFX_PERCENT = 80
local MIN_SFX_PERCENT = 0
local MAX_SFX_PERCENT = 100
local STEP_SFX_PERCENT = 10

local DEFAULT_REDUCED_MOTION = false

local currentSensitivity = DEFAULT_SENSITIVITY
local currentFov = DEFAULT_FOV
local currentSfxPercent = DEFAULT_SFX_PERCENT
local currentReducedMotion = DEFAULT_REDUCED_MOTION

local function isSettingsPhase(): boolean
	local phase = roundState:GetAttribute("Phase")
	return phase == "Intermission" or phase == "Prep"
end

local function roundTenths(value: number): number
	return math.round(value * 10) / 10
end

local function applySensitivity(value: number)
	currentSensitivity = math.clamp(roundTenths(value), MIN_SENSITIVITY, MAX_SENSITIVITY)
	UserInputService.MouseDeltaSensitivity = currentSensitivity
	player:SetAttribute("SettingMouseSensitivity", currentSensitivity)
end

local function applyFov(value: number)
	currentFov = math.clamp(math.round(value), MIN_FOV, MAX_FOV)
	player:SetAttribute("SettingCameraFov", currentFov)
	local camera = Workspace.CurrentCamera
	if camera then
		camera.FieldOfView = currentFov
	end
end

local function applySfxVolume(percent: number)
	currentSfxPercent = math.clamp(math.round(percent), MIN_SFX_PERCENT, MAX_SFX_PERCENT)
	player:SetAttribute("SettingSfxVolume", currentSfxPercent / 100)
end

local function applyReducedMotion(enabled: boolean)
	currentReducedMotion = enabled == true
	player:SetAttribute("SettingReducedMotion", currentReducedMotion)
end

-- Apply defaults immediately on startup so other scripts can read them right away.
applySensitivity(DEFAULT_SENSITIVITY)
applyFov(DEFAULT_FOV)
applySfxVolume(DEFAULT_SFX_PERCENT)
applyReducedMotion(DEFAULT_REDUCED_MOTION)

Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
	local camera = Workspace.CurrentCamera
	if camera then
		camera.FieldOfView = currentFov
	end
end)

local gui = Instance.new("ScreenGui")
gui.Name = "SettingsMenu"
gui.ResetOnSpawn = false
gui.DisplayOrder = 13

local toggleButton = Instance.new("TextButton")
toggleButton.Name = "ToggleSettings"
toggleButton.Text = "[O] SETTINGS"
toggleButton.AnchorPoint = Vector2.new(0, 0)
toggleButton.Position = UDim2.fromOffset(12, 179)
toggleButton.Size = UDim2.fromOffset(150, 34)
toggleButton.BackgroundColor3 = Colors.BgPrimary
toggleButton.BackgroundTransparency = 0.08
toggleButton.BorderSizePixel = 0
toggleButton.Font = Fonts.Heading
toggleButton.TextSize = 13
toggleButton.TextColor3 = Colors.TextPrimary
toggleButton.Modal = true
toggleButton.Visible = false
toggleButton.Parent = gui
UITheme.ApplyCorner(toggleButton, Radii.Sm)
UITheme.ApplyStroke(toggleButton, Colors.Border, 1, 0)

local function updateToggleText()
	if InputDevice.GetDevice() == "Touch" then
		toggleButton.Text = "SETTINGS"
	else
		toggleButton.Text = string.format("[%s] SETTINGS", InputDevice.GetPrompt("Settings"))
	end
end
updateToggleText()

local panel = Instance.new("Frame")
panel.Name = "SettingsPanel"
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.52)
panel.Size = UDim2.new(0.9, 0, 0, 436)
panel.BackgroundColor3 = Colors.BgPrimary
panel.BackgroundTransparency = 0.04
panel.BorderSizePixel = 0
panel.Visible = false
panel.Parent = gui
UITheme.ApplyCorner(panel, Radii.Md)
UITheme.ApplyStroke(panel, Colors.Border, 1, 0)

local sizeConstraint = Instance.new("UISizeConstraint")
sizeConstraint.MaxSize = Vector2.new(440, 436)
sizeConstraint.Parent = panel

UITheme.CreateLabel({
	parent = panel,
	name = "Title",
	text = "SETTINGS",
	font = Fonts.Heading,
	textSize = 20,
	color = Colors.TextPrimary,
	position = UDim2.fromOffset(14, 10),
	size = UDim2.new(1, -60, 0, 24),
})

UITheme.CreateLabel({
	parent = panel,
	name = "Subtitle",
	text = "AIM, CAMERA, AUDIO & ACCESSIBILITY",
	font = Fonts.Body,
	textSize = 11,
	color = Colors.TextMuted,
	position = UDim2.fromOffset(14, 34),
	size = UDim2.new(1, -60, 0, 18),
})

local closeButton = Instance.new("TextButton")
closeButton.Name = "Close"
closeButton.Text = "X"
closeButton.Position = UDim2.new(1, -42, 0, 12)
closeButton.Size = UDim2.fromOffset(28, 28)
closeButton.BackgroundColor3 = Colors.ButtonDefault
closeButton.BorderSizePixel = 0
closeButton.Font = Fonts.Heading
closeButton.TextSize = 14
closeButton.TextColor3 = Colors.TextPrimary
closeButton.Modal = true
closeButton.Parent = panel
UITheme.ApplyCorner(closeButton, Radii.Sm)
UITheme.ApplyStroke(closeButton, Colors.Border, 1, 0)

local divider = Instance.new("Frame")
divider.Name = "HeaderDivider"
divider.Position = UDim2.fromOffset(12, 58)
divider.Size = UDim2.new(1, -24, 0, 1)
divider.BackgroundColor3 = Colors.Border
divider.BackgroundTransparency = 0.35
divider.BorderSizePixel = 0
divider.Parent = panel

type StepperSpec = {
	name: string,
	title: string,
	description: string,
	minValue: number,
	maxValue: number,
	step: number,
	getValue: () -> number,
	setValue: (number) -> (),
	formatValue: (number) -> string,
	accentColor: Color3,
	playPreview: boolean,
}

type StepperWidgets = {
	spec: StepperSpec,
	valueLabel: TextLabel,
	fillBar: Frame,
	minusButton: TextButton,
	minusStroke: UIStroke,
	plusButton: TextButton,
	plusStroke: UIStroke,
}

local statusLabel = UITheme.CreateLabel({
	parent = panel,
	name = "Status",
	text = "Changes apply immediately.",
	font = Fonts.Body,
	textSize = 12,
	color = Colors.TextMuted,
	position = UDim2.fromOffset(14, 386),
	size = UDim2.new(1, -184, 0, 28),
})
statusLabel.TextTruncate = Enum.TextTruncate.AtEnd

local function setStatus(text: string, color: Color3)
	statusLabel.Text = text
	statusLabel.TextColor3 = color
end

local stepperWidgets: { StepperWidgets } = {}

local function refreshSteppers()
	for _, entry in stepperWidgets do
		local spec = entry.spec
		local val = spec.getValue()
		entry.valueLabel.Text = spec.formatValue(val)

		local span = math.max(spec.maxValue - spec.minValue, 0.0001)
		local ratio = math.clamp((val - spec.minValue) / span, 0, 1)
		entry.fillBar.Size = UDim2.fromScale(ratio, 1)

		local atMin = val <= spec.minValue + 0.0001
		local atMax = val >= spec.maxValue - 0.0001

		entry.minusButton.BackgroundColor3 = if atMin then Colors.ButtonDisabled else Colors.ButtonDefault
		entry.minusButton.TextColor3 = if atMin then Colors.TextMuted else Colors.TextPrimary
		entry.minusStroke.Color = if atMin then Colors.Border else Colors.BorderHighlight
		entry.minusButton.AutoButtonColor = not atMin

		entry.plusButton.BackgroundColor3 = if atMax then Colors.ButtonDisabled else Colors.ButtonDefault
		entry.plusButton.TextColor3 = if atMax then Colors.TextMuted else Colors.TextPrimary
		entry.plusStroke.Color = if atMax then Colors.Border else Colors.BorderHighlight
		entry.plusButton.AutoButtonColor = not atMax
	end
end

local function createStepperRow(index: number, spec: StepperSpec)
	local row = Instance.new("Frame")
	row.Name = spec.name .. "Row"
	row.Position = UDim2.fromOffset(12, 70 + (index - 1) * 66)
	row.Size = UDim2.new(1, -24, 0, 58)
	row.BackgroundColor3 = if index % 2 == 1 then Colors.BgRow else Colors.BgRowAlt
	row.BorderSizePixel = 0
	row.Parent = panel
	UITheme.ApplyCorner(row, Radii.Sm)
	UITheme.ApplyStroke(row, Colors.Border, 1, 0)

	UITheme.CreateLabel({
		parent = row,
		name = "Label",
		text = spec.title,
		font = Fonts.Heading,
		textSize = 14,
		color = Colors.TextPrimary,
		position = UDim2.fromOffset(12, 8),
		size = UDim2.new(1, -184, 0, 20),
	})

	local descLabel = UITheme.CreateLabel({
		parent = row,
		name = "Description",
		text = spec.description,
		font = Fonts.Regular,
		textSize = 11,
		color = Colors.TextMuted,
		position = UDim2.fromOffset(12, 27),
		size = UDim2.new(1, -184, 0, 16),
	})
	descLabel.TextTruncate = Enum.TextTruncate.AtEnd

	local track = Instance.new("Frame")
	track.Name = "ProgressTrack"
	track.Position = UDim2.fromOffset(12, 47)
	track.Size = UDim2.new(1, -184, 0, 4)
	track.BackgroundColor3 = Colors.BgPrimary
	track.BorderSizePixel = 0
	track.Parent = row
	UITheme.ApplyCorner(track, 2)

	local fillBar = Instance.new("Frame")
	fillBar.Name = "ProgressFill"
	fillBar.Size = UDim2.fromScale(0, 1)
	fillBar.BackgroundColor3 = spec.accentColor
	fillBar.BorderSizePixel = 0
	fillBar.Parent = track
	UITheme.ApplyCorner(fillBar, 2)

	local controls = Instance.new("Frame")
	controls.Name = "StepperControls"
	controls.AnchorPoint = Vector2.new(1, 0.5)
	controls.Position = UDim2.new(1, -12, 0.5, 0)
	controls.Size = UDim2.fromOffset(152, 34)
	controls.BackgroundTransparency = 1
	controls.Parent = row

	local minusButton = Instance.new("TextButton")
	minusButton.Name = "MinusButton"
	minusButton.Text = "-"
	minusButton.Position = UDim2.fromOffset(0, 0)
	minusButton.Size = UDim2.fromOffset(34, 34)
	minusButton.BackgroundColor3 = Colors.ButtonDefault
	minusButton.BorderSizePixel = 0
	minusButton.Font = Fonts.Heading
	minusButton.TextSize = 18
	minusButton.TextColor3 = Colors.TextPrimary
	minusButton.Modal = true
	minusButton.Parent = controls
	UITheme.ApplyCorner(minusButton, Radii.Sm)
	local minusStroke = UITheme.ApplyStroke(minusButton, Colors.BorderHighlight, 1, 0)

	local valueBox = Instance.new("Frame")
	valueBox.Name = "ValueBox"
	valueBox.Position = UDim2.fromOffset(40, 0)
	valueBox.Size = UDim2.fromOffset(72, 34)
	valueBox.BackgroundColor3 = Colors.BgSecondary
	valueBox.BorderSizePixel = 0
	valueBox.Parent = controls
	UITheme.ApplyCorner(valueBox, Radii.Sm)
	UITheme.ApplyStroke(valueBox, Colors.Border, 1, 0)

	local valueLabel = UITheme.CreateLabel({
		parent = valueBox,
		name = "ValueLabel",
		text = spec.formatValue(spec.getValue()),
		font = Fonts.Mono,
		textSize = 15,
		color = spec.accentColor,
		xAlign = Enum.TextXAlignment.Center,
		size = UDim2.fromScale(1, 1),
	})

	local plusButton = Instance.new("TextButton")
	plusButton.Name = "PlusButton"
	plusButton.Text = "+"
	plusButton.Position = UDim2.fromOffset(118, 0)
	plusButton.Size = UDim2.fromOffset(34, 34)
	plusButton.BackgroundColor3 = Colors.ButtonDefault
	plusButton.BorderSizePixel = 0
	plusButton.Font = Fonts.Heading
	plusButton.TextSize = 18
	plusButton.TextColor3 = Colors.TextPrimary
	plusButton.Modal = true
	plusButton.Parent = controls
	UITheme.ApplyCorner(plusButton, Radii.Sm)
	local plusStroke = UITheme.ApplyStroke(plusButton, Colors.BorderHighlight, 1, 0)

	local function adjust(delta: number)
		local previous = spec.getValue()
		local nextVal = math.clamp(previous + delta, spec.minValue, spec.maxValue)
		spec.setValue(nextVal)
		local applied = spec.getValue()
		refreshSteppers()
		if math.abs(applied - previous) > 0.0001 then
			setStatus(string.format("%s set to %s.", spec.title, spec.formatValue(applied)), Colors.AccentGreen)
			if spec.playPreview then
				AudioHelper.Play("buy")
			end
		end
	end

	minusButton.Activated:Connect(function()
		adjust(-spec.step)
	end)

	plusButton.Activated:Connect(function()
		adjust(spec.step)
	end)

	table.insert(stepperWidgets, {
		spec = spec,
		valueLabel = valueLabel,
		fillBar = fillBar,
		minusButton = minusButton,
		minusStroke = minusStroke,
		plusButton = plusButton,
		plusStroke = plusStroke,
	})
end

createStepperRow(1, {
	name = "MouseSensitivity",
	title = "MOUSE SENSITIVITY",
	description = "0.2 - 2.0  |  Step 0.1",
	minValue = MIN_SENSITIVITY,
	maxValue = MAX_SENSITIVITY,
	step = STEP_SENSITIVITY,
	getValue = function()
		return currentSensitivity
	end,
	setValue = applySensitivity,
	formatValue = function(v: number)
		return string.format("%.1f", v)
	end,
	accentColor = Colors.AccentBlue,
	playPreview = false,
})

createStepperRow(2, {
	name = "CameraFov",
	title = "CAMERA FOV",
	description = "70 - 100  |  Step 5",
	minValue = MIN_FOV,
	maxValue = MAX_FOV,
	step = STEP_FOV,
	getValue = function()
		return currentFov
	end,
	setValue = applyFov,
	formatValue = function(v: number)
		return string.format("%d°", v)
	end,
	accentColor = Colors.AccentGold,
	playPreview = false,
})

createStepperRow(3, {
	name = "SfxVolume",
	title = "SFX VOLUME",
	description = "0% - 100%  |  Step 10%",
	minValue = MIN_SFX_PERCENT,
	maxValue = MAX_SFX_PERCENT,
	step = STEP_SFX_PERCENT,
	getValue = function()
		return currentSfxPercent
	end,
	setValue = applySfxVolume,
	formatValue = function(v: number)
		return string.format("%d%%", v)
	end,
	accentColor = Colors.AccentGreen,
	playPreview = true,
})

local reducedMotionRow = Instance.new("Frame")
reducedMotionRow.Name = "ReducedMotionRow"
reducedMotionRow.Position = UDim2.fromOffset(12, 70 + 3 * 66)
reducedMotionRow.Size = UDim2.new(1, -24, 0, 58)
reducedMotionRow.BackgroundColor3 = Colors.BgRowAlt
reducedMotionRow.BorderSizePixel = 0
reducedMotionRow.Parent = panel
UITheme.ApplyCorner(reducedMotionRow, Radii.Sm)
UITheme.ApplyStroke(reducedMotionRow, Colors.Border, 1, 0)

UITheme.CreateLabel({
	parent = reducedMotionRow,
	name = "Label",
	text = "REDUCED MOTION / FLASH",
	font = Fonts.Heading,
	textSize = 14,
	color = Colors.TextPrimary,
	position = UDim2.fromOffset(12, 10),
	size = UDim2.new(1, -184, 0, 20),
})

local reducedMotionDesc = UITheme.CreateLabel({
	parent = reducedMotionRow,
	name = "Description",
	text = "Minimizes hit flashes & screen shake",
	font = Fonts.Regular,
	textSize = 11,
	color = Colors.TextMuted,
	position = UDim2.fromOffset(12, 30),
	size = UDim2.new(1, -184, 0, 16),
})
reducedMotionDesc.TextTruncate = Enum.TextTruncate.AtEnd

local reducedMotionButton = Instance.new("TextButton")
reducedMotionButton.Name = "ToggleReducedMotion"
reducedMotionButton.AnchorPoint = Vector2.new(1, 0.5)
reducedMotionButton.Position = UDim2.new(1, -12, 0.5, 0)
reducedMotionButton.Size = UDim2.fromOffset(152, 34)
reducedMotionButton.BorderSizePixel = 0
reducedMotionButton.Font = Fonts.Heading
reducedMotionButton.TextSize = 13
reducedMotionButton.Modal = true
reducedMotionButton.Parent = reducedMotionRow
UITheme.ApplyCorner(reducedMotionButton, Radii.Sm)
local reducedMotionStroke = UITheme.ApplyStroke(reducedMotionButton, Colors.BorderHighlight, 1, 0)

local function refreshReducedMotionToggle()
	if currentReducedMotion then
		reducedMotionButton.Text = "ON"
		reducedMotionButton.BackgroundColor3 = Colors.ButtonEquipped
		reducedMotionButton.TextColor3 = Colors.AccentGreen
		reducedMotionStroke.Color = Colors.AccentGreen
	else
		reducedMotionButton.Text = "OFF"
		reducedMotionButton.BackgroundColor3 = Colors.ButtonDefault
		reducedMotionButton.TextColor3 = Colors.TextSecondary
		reducedMotionStroke.Color = Colors.BorderHighlight
	end
end

reducedMotionButton.Activated:Connect(function()
	applyReducedMotion(not currentReducedMotion)
	refreshReducedMotionToggle()
	if currentReducedMotion then
		setStatus("Reduced motion / flash ON.", Colors.AccentGreen)
	else
		setStatus("Reduced motion / flash OFF.", Colors.TextMuted)
	end
	AudioHelper.Play("buy")
end)

local utilityBar = Instance.new("Frame")
utilityBar.Name = "UtilityBar"
utilityBar.Position = UDim2.fromOffset(12, 336)
utilityBar.Size = UDim2.new(1, -24, 0, 34)
utilityBar.BackgroundTransparency = 1
utilityBar.Parent = panel

local replayTutorialButton = Instance.new("TextButton")
replayTutorialButton.Name = "ReplayTutorial"
replayTutorialButton.Text = "REPLAY TUTORIAL"
replayTutorialButton.Position = UDim2.fromOffset(0, 0)
replayTutorialButton.Size = UDim2.new(0.5, -4, 1, 0)
replayTutorialButton.BackgroundColor3 = Colors.ButtonDefault
replayTutorialButton.BorderSizePixel = 0
replayTutorialButton.Font = Fonts.Heading
replayTutorialButton.TextSize = 12
replayTutorialButton.TextColor3 = Colors.AccentBlue
replayTutorialButton.Modal = true
replayTutorialButton.Parent = utilityBar
UITheme.ApplyCorner(replayTutorialButton, Radii.Sm)
UITheme.ApplyStroke(replayTutorialButton, Colors.AccentBlue, 1, 0.25)

local practiceButton = Instance.new("TextButton")
practiceButton.Name = "TogglePractice"
practiceButton.Text = "ENTER PRACTICE"
practiceButton.AnchorPoint = Vector2.new(1, 0)
practiceButton.Position = UDim2.fromScale(1, 0)
practiceButton.Size = UDim2.new(0.5, -4, 1, 0)
practiceButton.BackgroundColor3 = Colors.ButtonDefault
practiceButton.BorderSizePixel = 0
practiceButton.Font = Fonts.Heading
practiceButton.TextSize = 12
practiceButton.TextColor3 = Colors.AccentGreen
practiceButton.Modal = true
practiceButton.Parent = utilityBar
UITheme.ApplyCorner(practiceButton, Radii.Sm)
local practiceButtonStroke = UITheme.ApplyStroke(practiceButton, Colors.AccentGreen, 1, 0.25)

local function refreshPracticeButton()
	local inPractice = player:GetAttribute("InPractice") == true
	if inPractice then
		practiceButton.Text = "EXIT PRACTICE"
		practiceButton.TextColor3 = Colors.AccentRed
		practiceButtonStroke.Color = Colors.AccentRed
	else
		practiceButton.Text = "ENTER PRACTICE"
		practiceButton.TextColor3 = Colors.AccentGreen
		practiceButtonStroke.Color = Colors.AccentGreen
	end
end

local resetButton = Instance.new("TextButton")
resetButton.Name = "ResetDefaults"
resetButton.Text = "RESET DEFAULTS"
resetButton.AnchorPoint = Vector2.new(1, 0)
resetButton.Position = UDim2.new(1, -12, 0, 383)
resetButton.Size = UDim2.fromOffset(152, 34)
resetButton.BackgroundColor3 = Colors.ButtonDefault
resetButton.BorderSizePixel = 0
resetButton.Font = Fonts.Heading
resetButton.TextSize = 12
resetButton.TextColor3 = Colors.AccentGold
resetButton.Modal = true
resetButton.Parent = panel
UITheme.ApplyCorner(resetButton, Radii.Sm)
UITheme.ApplyStroke(resetButton, Colors.AccentGold, 1, 0.25)

local setPracticeRemote: RemoteFunction? = nil
task.spawn(function()
	local folder = ReplicatedStorage:WaitForChild("OnboardingRemotes", 15)
	if folder then
		local remote = folder:WaitForChild("SetPracticeMode", 10)
		if remote and remote:IsA("RemoteFunction") then
			setPracticeRemote = remote
		end
	end
end)

replayTutorialButton.Activated:Connect(function()
	panel.Visible = false
	local currentReq = tonumber(player:GetAttribute("OpenTutorialRequest")) or 0
	player:SetAttribute("OpenTutorialRequest", currentReq + 1)
end)

local practiceBusy = false
practiceButton.Activated:Connect(function()
	if practiceBusy then
		return
	end
	local inPractice = player:GetAttribute("InPractice") == true
	panel.Visible = false
	local remote = setPracticeRemote
	if not remote then
		local folder = ReplicatedStorage:FindFirstChild("OnboardingRemotes")
		local found = if folder then folder:FindFirstChild("SetPracticeMode") else nil
		if found and found:IsA("RemoteFunction") then
			remote = found
			setPracticeRemote = found
		end
	end
	if not remote then
		return
	end
	practiceBusy = true
	pcall(function()
		remote:InvokeServer(not inPractice)
	end)
	practiceBusy = false
end)

player:GetAttributeChangedSignal("InPractice"):Connect(refreshPracticeButton)

resetButton.Activated:Connect(function()
	applySensitivity(DEFAULT_SENSITIVITY)
	applyFov(DEFAULT_FOV)
	applySfxVolume(DEFAULT_SFX_PERCENT)
	applyReducedMotion(DEFAULT_REDUCED_MOTION)
	refreshSteppers()
	refreshReducedMotionToggle()
	setStatus("Defaults restored.", Colors.AccentGold)
	AudioHelper.Play("buy")
end)

local function createAction(parent: InputContext, name: string, keyCode: Enum.KeyCode): InputAction
	local inputAction = Instance.new("InputAction")
	inputAction.Name = name
	inputAction.Type = Enum.InputActionType.Bool
	inputAction.Parent = parent

	local binding = Instance.new("InputBinding")
	binding.KeyCode = keyCode
	binding.Parent = inputAction

	return inputAction
end

local toggleContext = Instance.new("InputContext")
toggleContext.Name = "SettingsToggleContext"
toggleContext.Priority = 2070
toggleContext.Sink = false
toggleContext.Enabled = false
toggleContext.Parent = playerScripts

local toggleAction = createAction(toggleContext, "ToggleSettings", Enum.KeyCode.O)
InputDevice.BindGamepad(toggleAction, Enum.KeyCode.DPadUp)

local openContext = Instance.new("InputContext")
openContext.Name = "SettingsOpenContext"
openContext.Priority = 2270
openContext.Sink = true
openContext.Enabled = false
openContext.Parent = playerScripts

local closeAction = createAction(openContext, "CloseSettings", Enum.KeyCode.Escape)
InputDevice.BindGamepad(closeAction, Enum.KeyCode.ButtonB)

type OtherPanelSpec = {
	guiName: string,
	panelName: string,
}

local OTHER_PANELS: { OtherPanelSpec } = {
	{ guiName = "BuyMenu", panelName = "BuyMenuPanel" },
	{ guiName = "CosmeticShop", panelName = "CosmeticShopPanel" },
	{ guiName = "FakeExecutor", panelName = "ExecutorPanel" },
}

type PanelWatch = {
	visibleConn: RBXScriptConnection?,
	childConn: RBXScriptConnection?,
}

local panelWatches: { [string]: PanelWatch } = {}

local function syncAnyMenuOpen()
	local anyVisible = panel.Visible
	if not anyVisible then
		for _, spec in OTHER_PANELS do
			local otherGui = playerGui:FindFirstChild(spec.guiName)
			local otherPanel = if otherGui then otherGui:FindFirstChild(spec.panelName) else nil
			if otherPanel and otherPanel:IsA("GuiObject") and otherPanel.Visible then
				anyVisible = true
				break
			end
		end
	end
	player:SetAttribute("AnyMenuOpen", anyVisible)
end

local function watchOtherPanel(guiName: string, otherPanel: Instance)
	if not otherPanel:IsA("GuiObject") then
		return
	end
	local watch = panelWatches[guiName]
	if not watch then
		watch = { visibleConn = nil, childConn = nil }
		panelWatches[guiName] = watch
	end
	if watch.visibleConn then
		watch.visibleConn:Disconnect()
		watch.visibleConn = nil
	end
	if otherPanel.Visible and panel.Visible then
		panel.Visible = false
	end
	watch.visibleConn = otherPanel:GetPropertyChangedSignal("Visible"):Connect(function()
		if otherPanel.Visible and panel.Visible then
			panel.Visible = false
		end
		syncAnyMenuOpen()
	end)
	syncAnyMenuOpen()
end

local function hookOtherGui(spec: OtherPanelSpec, otherGui: Instance)
	local watch = panelWatches[spec.guiName]
	if not watch then
		watch = { visibleConn = nil, childConn = nil }
		panelWatches[spec.guiName] = watch
	end
	if watch.childConn then
		watch.childConn:Disconnect()
		watch.childConn = nil
	end
	local existingPanel = otherGui:FindFirstChild(spec.panelName)
	if existingPanel then
		watchOtherPanel(spec.guiName, existingPanel)
	end
	watch.childConn = otherGui.ChildAdded:Connect(function(child: Instance)
		if child.Name == spec.panelName then
			watchOtherPanel(spec.guiName, child)
		end
	end)
end

local function closeOtherPanels()
	for _, spec in OTHER_PANELS do
		local otherGui = playerGui:FindFirstChild(spec.guiName)
		local otherPanel = if otherGui then otherGui:FindFirstChild(spec.panelName) else nil
		if otherPanel and otherPanel:IsA("GuiObject") and otherPanel.Visible then
			otherPanel.Visible = false
		end
	end
end

for _, spec in OTHER_PANELS do
	local existingGui = playerGui:FindFirstChild(spec.guiName)
	if existingGui then
		hookOtherGui(spec, existingGui)
	end
end

local guiAddedConn = playerGui.ChildAdded:Connect(function(child: Instance)
	for _, spec in OTHER_PANELS do
		if child.Name == spec.guiName then
			hookOtherGui(spec, child)
		end
	end
end)

local guiRemovedConn = playerGui.ChildRemoved:Connect(function(child: Instance)
	local watch = panelWatches[child.Name]
	if watch then
		if watch.visibleConn then
			watch.visibleConn:Disconnect()
			watch.visibleConn = nil
		end
		if watch.childConn then
			watch.childConn:Disconnect()
			watch.childConn = nil
		end
		syncAnyMenuOpen()
	end
end)

local disconnectDeviceChanged = InputDevice.OnDeviceChanged(function()
	updateToggleText()
end)

gui.Destroying:Connect(function()
	disconnectDeviceChanged()
	guiAddedConn:Disconnect()
	guiRemovedConn:Disconnect()
	for _, watch in panelWatches do
		if watch.visibleConn then
			watch.visibleConn:Disconnect()
		end
		if watch.childConn then
			watch.childConn:Disconnect()
		end
	end
	table.clear(panelWatches)
end)

local function setPanelOpen(isOpen: boolean)
	if isOpen and not isSettingsPhase() then
		panel.Visible = false
		return
	end
	panel.Visible = isOpen
end

toggleButton.Activated:Connect(function()
	setPanelOpen(not panel.Visible)
end)

closeButton.Activated:Connect(function()
	setPanelOpen(false)
end)

toggleAction.Pressed:Connect(function()
	if UserInputService:GetFocusedTextBox() == nil and isSettingsPhase() then
		setPanelOpen(not panel.Visible)
	end
end)

closeAction.Pressed:Connect(function()
	if UserInputService:GetFocusedTextBox() == nil and panel.Visible then
		setPanelOpen(false)
	end
end)

panel:GetPropertyChangedSignal("Visible"):Connect(function()
	local allowed = isSettingsPhase()
	if panel.Visible and not allowed then
		panel.Visible = false
		return
	end
	if panel.Visible then
		closeOtherPanels()
		refreshPracticeButton()
		if InputDevice.GetDevice() == "Gamepad" then
			GuiService.SelectedObject = closeButton
		end
	else
		local selected = GuiService.SelectedObject
		if selected and selected:IsDescendantOf(panel) then
			GuiService.SelectedObject = nil
		end
	end
	openContext.Enabled = panel.Visible and allowed
	syncAnyMenuOpen()
end)

local function updatePhase()
	local allowed = isSettingsPhase()
	toggleButton.Visible = allowed
	toggleContext.Enabled = allowed
	if allowed then
		setStatus("Changes apply immediately.", Colors.TextMuted)
	else
		panel.Visible = false
		openContext.Enabled = false
	end
	syncAnyMenuOpen()
end

roundState:GetAttributeChangedSignal("Phase"):Connect(updatePhase)

refreshSteppers()
refreshReducedMotionToggle()
refreshPracticeButton()
updatePhase()
gui.Parent = playerGui
