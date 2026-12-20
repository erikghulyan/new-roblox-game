--!strict

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local InputDevice = require(ReplicatedStorage.Shared.InputDevice)
local UITheme = require(ReplicatedStorage.Shared.UITheme)

local Colors = UITheme.Colors
local Fonts = UITheme.Fonts
local Radii = UITheme.Radii

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local playerScripts = player:WaitForChild("PlayerScripts")
local roundState = ReplicatedStorage:WaitForChild("RoundState")

local onboardingRemotes = ReplicatedStorage:WaitForChild("OnboardingRemotes")
local completeTutorial = onboardingRemotes:WaitForChild("CompleteTutorial") :: RemoteEvent
local setPracticeMode = onboardingRemotes:WaitForChild("SetPracticeMode") :: RemoteFunction
local togglePracticeRedirect = onboardingRemotes:WaitForChild("TogglePracticeRedirect") :: RemoteFunction

type TutorialStep = {
	title: string,
	accent: Color3,
	body: string,
	hint: string,
}

local STEPS: { TutorialStep } = {
	{
		title = "1 / 4  •  COMBAT & RELOAD",
		accent = Colors.AccentBlue,
		body = "Crisp FPS gunplay (<b>LMB</b> / <b>RT</b> fire, <b>R</b> / <b>X</b> reload). Weapons bought in Prep persist through respawns for the full round.",
		hint = "TIP: Try the Practice Range in Settings [O] during Intermission or Prep.",
	},
	{
		title = "2 / 4  •  PENDING VS CONFIRMED COINS",
		accent = Colors.AccentGold,
		body = "Each confirmed player kill awards <b>25 Pending Coins</b> (locked until round end). Starter Credit (100 Coins) is match-only and spent first; only earned Match Coins bank to Lobby Coins.",
		hint = "Pending Coins cannot be spent until the round settles.",
	},
	{
		title = "3 / 4  •  FLAGGING & TRIBUNAL",
		accent = Colors.AccentOrange,
		body = "Press <b>[F]</b> / <b>[DPadDown]</b> (up to 2 unique flags/round) to flag suspicious play. Most-flagged eligible suspect goes to the Admin Courtroom for a strict-majority pad vote (<b>[✓] LEGIT</b> vs <b>[X] BAN</b>).",
		hint = "You can flag suspects from the killcam or live during Firefight.",
	},
	{
		title = "4 / 4  •  VERDICT SETTLEMENT",
		accent = Colors.AccentGreen,
		body = "Cheater voted BAN (<b>[X] EXPOSED</b>): forfeits <b>100%</b> of current Pending Coins. Legit player voted BAN (<b>[★] SKILL ISSUE</b>): keeps earnings + <b>2.0x</b> bonus! Players return to normal play next round.",
		hint = "Confirmed Match Coins and Lobby Coins are never at risk.",
	},
}

local function isSafeTutorialPhase(): boolean
	local phase = roundState:GetAttribute("Phase")
	return phase == "Intermission" or phase == "Prep"
end

-- Check other menus before clearing AnyMenuOpen so we never stomp another panel's lock.
local OTHER_MENUS: { { guiName: string, panelName: string } } = {
	{ guiName = "BuyMenu", panelName = "BuyMenuPanel" },
	{ guiName = "CosmeticShop", panelName = "CosmeticShopPanel" },
	{ guiName = "FakeExecutor", panelName = "ExecutorPanel" },
	{ guiName = "SettingsMenu", panelName = "SettingsPanel" },
}

local function isAnyOtherMenuOpen(): boolean
	for _, spec in OTHER_MENUS do
		local otherGui = playerGui:FindFirstChild(spec.guiName)
		local otherPanel = if otherGui then otherGui:FindFirstChild(spec.panelName) else nil
		if otherPanel and otherPanel:IsA("GuiObject") and otherPanel.Visible then
			return true
		end
	end
	return false
end

-- ============================================================
-- 1) TutorialHUD (compact, skippable 4-step modal)
-- ============================================================
local tutorialGui = Instance.new("ScreenGui")
tutorialGui.Name = "TutorialHUD"
tutorialGui.ResetOnSpawn = false
tutorialGui.DisplayOrder = 19

local panel = Instance.new("Frame")
panel.Name = "TutorialPanel"
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.52)
panel.Size = UDim2.new(0.92, 0, 0, 276)
panel.BackgroundColor3 = Colors.BgPrimary
panel.BackgroundTransparency = 0.03
panel.BorderSizePixel = 0
panel.Visible = false
panel.Parent = tutorialGui
UITheme.ApplyCorner(panel, Radii.Lg)
local panelStroke = UITheme.ApplyStroke(panel, Colors.AccentBlue, 1.5, 0.1)

local panelConstraint = Instance.new("UISizeConstraint")
panelConstraint.MaxSize = Vector2.new(500, 290)
panelConstraint.Parent = panel

local topBar = Instance.new("Frame")
topBar.Name = "AccentBar"
topBar.Position = UDim2.fromOffset(0, 0)
topBar.Size = UDim2.new(1, 0, 0, 4)
topBar.BackgroundColor3 = Colors.AccentBlue
topBar.BorderSizePixel = 0
topBar.Parent = panel
UITheme.ApplyCorner(topBar, 2)

local titleLabel = UITheme.CreateLabel({
	parent = panel,
	name = "StepTitle",
	text = STEPS[1].title,
	font = Fonts.Heading,
	textSize = 18,
	color = Colors.AccentBlue,
	position = UDim2.fromOffset(18, 16),
	size = UDim2.new(1, -108, 0, 26),
})
titleLabel.TextTruncate = Enum.TextTruncate.AtEnd

local skipButton = Instance.new("TextButton")
skipButton.Name = "SkipButton"
skipButton.Text = "SKIP"
skipButton.AnchorPoint = Vector2.new(1, 0)
skipButton.Position = UDim2.new(1, -16, 0, 14)
skipButton.Size = UDim2.fromOffset(72, 28)
skipButton.BackgroundColor3 = Colors.ButtonDefault
skipButton.BorderSizePixel = 0
skipButton.Font = Fonts.Heading
skipButton.TextSize = 12
skipButton.TextColor3 = Colors.TextSecondary
skipButton.Modal = true
skipButton.Parent = panel
UITheme.ApplyCorner(skipButton, Radii.Sm)
UITheme.ApplyStroke(skipButton, Colors.Border, 1, 0)

local divider = Instance.new("Frame")
divider.Name = "Divider"
divider.Position = UDim2.fromOffset(16, 50)
divider.Size = UDim2.new(1, -32, 0, 1)
divider.BackgroundColor3 = Colors.Border
divider.BackgroundTransparency = 0.35
divider.BorderSizePixel = 0
divider.Parent = panel

local bodyBox = Instance.new("Frame")
bodyBox.Name = "BodyBox"
bodyBox.Position = UDim2.fromOffset(16, 62)
bodyBox.Size = UDim2.new(1, -32, 0, 118)
bodyBox.BackgroundColor3 = Colors.BgElevated
bodyBox.BorderSizePixel = 0
bodyBox.Parent = panel
UITheme.ApplyCorner(bodyBox, Radii.Md)
UITheme.ApplyStroke(bodyBox, Colors.Border, 1, 0.25)

local bodyLabel = UITheme.CreateLabel({
	parent = bodyBox,
	name = "BodyText",
	text = STEPS[1].body,
	font = Fonts.Body,
	textSize = 14,
	color = Colors.TextPrimary,
	xAlign = Enum.TextXAlignment.Left,
	yAlign = Enum.TextYAlignment.Top,
	position = UDim2.fromOffset(14, 12),
	size = UDim2.new(1, -28, 1, -40),
})
bodyLabel.RichText = true
bodyLabel.TextWrapped = true

local hintLabel = UITheme.CreateLabel({
	parent = bodyBox,
	name = "HintText",
	text = STEPS[1].hint,
	font = Fonts.Regular,
	textSize = 11,
	color = Colors.TextMuted,
	xAlign = Enum.TextXAlignment.Left,
	yAlign = Enum.TextYAlignment.Bottom,
	position = UDim2.fromOffset(14, 86),
	size = UDim2.new(1, -28, 0, 22),
})
hintLabel.TextWrapped = true

local dotsContainer = Instance.new("Frame")
dotsContainer.Name = "StepDots"
dotsContainer.AnchorPoint = Vector2.new(0.5, 0)
dotsContainer.Position = UDim2.new(0.5, 0, 0, 194)
dotsContainer.Size = UDim2.fromOffset(80, 10)
dotsContainer.BackgroundTransparency = 1
dotsContainer.Parent = panel

local dotsLayout = Instance.new("UIListLayout")
dotsLayout.FillDirection = Enum.FillDirection.Horizontal
dotsLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
dotsLayout.VerticalAlignment = Enum.VerticalAlignment.Center
dotsLayout.Padding = UDim.new(0, 8)
dotsLayout.Parent = dotsContainer

local stepDots: { Frame } = {}
for i = 1, #STEPS do
	local dot = Instance.new("Frame")
	dot.Name = "Dot_" .. tostring(i)
	dot.LayoutOrder = i
	dot.Size = UDim2.fromOffset(10, 10)
	dot.BackgroundColor3 = Colors.Border
	dot.BorderSizePixel = 0
	dot.Parent = dotsContainer
	UITheme.ApplyCorner(dot, 5)
	table.insert(stepDots, dot)
end

local backButton = Instance.new("TextButton")
backButton.Name = "BackButton"
backButton.Text = "BACK"
backButton.AnchorPoint = Vector2.new(0, 1)
backButton.Position = UDim2.new(0, 16, 1, -16)
backButton.Size = UDim2.fromOffset(112, 38)
backButton.BackgroundColor3 = Colors.ButtonDefault
backButton.BorderSizePixel = 0
backButton.Font = Fonts.Heading
backButton.TextSize = 13
backButton.TextColor3 = Colors.TextPrimary
backButton.Modal = true
backButton.Parent = panel
UITheme.ApplyCorner(backButton, Radii.Sm)
local backStroke = UITheme.ApplyStroke(backButton, Colors.BorderHighlight, 1, 0)

local nextButton = Instance.new("TextButton")
nextButton.Name = "NextButton"
nextButton.Text = "NEXT"
nextButton.AnchorPoint = Vector2.new(1, 1)
nextButton.Position = UDim2.new(1, -16, 1, -16)
nextButton.Size = UDim2.fromOffset(136, 38)
nextButton.BackgroundColor3 = Colors.AccentBlue
nextButton.BorderSizePixel = 0
nextButton.Font = Fonts.Heading
nextButton.TextSize = 13
nextButton.TextColor3 = Colors.BgPrimary
nextButton.Modal = true
nextButton.Parent = panel
UITheme.ApplyCorner(nextButton, Radii.Sm)

local openContext = Instance.new("InputContext")
openContext.Name = "TutorialOpenContext"
openContext.Priority = 2350
openContext.Sink = true
openContext.Enabled = false
openContext.Parent = playerScripts

local closeAction = Instance.new("InputAction")
closeAction.Name = "CloseTutorial"
closeAction.Type = Enum.InputActionType.Bool
closeAction.Parent = openContext
InputDevice.BindGamepad(closeAction, Enum.KeyCode.ButtonB)

local escBinding = Instance.new("InputBinding")
escBinding.KeyCode = Enum.KeyCode.Escape
escBinding.Parent = closeAction

local currentStep = 1
local hasAutoOpened = false
local tutorialOpenedByUs = false

local function renderStep()
	local step = STEPS[currentStep]
	titleLabel.Text = step.title
	titleLabel.TextColor3 = step.accent
	bodyLabel.Text = step.body
	hintLabel.Text = step.hint
	topBar.BackgroundColor3 = step.accent
	panelStroke.Color = step.accent

	for i, dot in stepDots do
		if i == currentStep then
			dot.BackgroundColor3 = step.accent
			dot.Size = UDim2.fromOffset(22, 8)
		else
			dot.BackgroundColor3 = Colors.Border
			dot.Size = UDim2.fromOffset(8, 8)
		end
	end

	local atFirst = currentStep <= 1
	backButton.Active = not atFirst
	backButton.AutoButtonColor = not atFirst
	backButton.BackgroundColor3 = if atFirst then Colors.ButtonDisabled else Colors.ButtonDefault
	backButton.TextColor3 = if atFirst then Colors.TextMuted else Colors.TextPrimary
	backStroke.Color = if atFirst then Colors.Border else Colors.BorderHighlight

	if currentStep >= #STEPS then
		nextButton.Text = "DONE"
		nextButton.BackgroundColor3 = Colors.AccentGreen
	else
		nextButton.Text = "NEXT"
		nextButton.BackgroundColor3 = Colors.AccentBlue
	end
end

local function closeTutorial(markCompleted: boolean)
	if not panel.Visible and not markCompleted then
		return
	end
	panel.Visible = false
	openContext.Enabled = false
	if tutorialOpenedByUs then
		tutorialOpenedByUs = false
		if not isAnyOtherMenuOpen() then
			player:SetAttribute("AnyMenuOpen", false)
		end
	end
	local selected = GuiService.SelectedObject
	if selected and selected:IsDescendantOf(panel) then
		GuiService.SelectedObject = nil
	end
	if markCompleted then
		completeTutorial:FireServer()
	end
end

local function openTutorial(resetToFirst: boolean)
	if resetToFirst then
		currentStep = 1
	end
	renderStep()
	panel.Visible = true
	openContext.Enabled = true
	tutorialOpenedByUs = true
	player:SetAttribute("AnyMenuOpen", true)
	if InputDevice.GetDevice() == "Gamepad" then
		GuiService.SelectedObject = nextButton
	end
end

skipButton.Activated:Connect(function()
	closeTutorial(true)
end)

backButton.Activated:Connect(function()
	if currentStep > 1 then
		currentStep -= 1
		renderStep()
	end
end)

nextButton.Activated:Connect(function()
	if currentStep < #STEPS then
		currentStep += 1
		renderStep()
	else
		closeTutorial(true)
	end
end)

closeAction.Pressed:Connect(function()
	if UserInputService:GetFocusedTextBox() == nil and panel.Visible then
		closeTutorial(true)
	end
end)

local function tryAutoOpen()
	if hasAutoOpened or panel.Visible then
		return
	end
	if not isSafeTutorialPhase() then
		return
	end
	if player:GetAttribute("TutorialCompleted") == false then
		hasAutoOpened = true
		openTutorial(true)
	end
end

player:GetAttributeChangedSignal("TutorialCompleted"):Connect(tryAutoOpen)
player:GetAttributeChangedSignal("OpenTutorialRequest"):Connect(function()
	local req = player:GetAttribute("OpenTutorialRequest")
	if typeof(req) == "number" and req > 0 then
		openTutorial(true)
	end
end)

roundState:GetAttributeChangedSignal("Phase"):Connect(function()
	if not isSafeTutorialPhase() then
		if panel.Visible then
			closeTutorial(false)
		end
	else
		tryAutoOpen()
	end
end)

-- ============================================================
-- 2) PracticeHUD (compact top-center bar below WalletPanel)
-- ============================================================
local practiceGui = Instance.new("ScreenGui")
practiceGui.Name = "PracticeHUD"
practiceGui.ResetOnSpawn = false
practiceGui.DisplayOrder = 14
practiceGui.Enabled = false

local practiceBar = Instance.new("Frame")
practiceBar.Name = "PracticeBar"
practiceBar.AnchorPoint = Vector2.new(0.5, 0)
practiceBar.Position = UDim2.new(0.5, 0, 0, 158)
practiceBar.Size = UDim2.fromOffset(520, 38)
practiceBar.BackgroundColor3 = Colors.BgPrimary
practiceBar.BackgroundTransparency = 0.08
practiceBar.BorderSizePixel = 0
practiceBar.Parent = practiceGui
UITheme.ApplyCorner(practiceBar, Radii.Md)
UITheme.ApplyStroke(practiceBar, Colors.AccentBlue, 1, 0.2)

local barConstraint = Instance.new("UISizeConstraint")
barConstraint.MaxSize = Vector2.new(540, 42)
barConstraint.Parent = practiceBar

local practicePadding = Instance.new("UIPadding")
practicePadding.PaddingLeft = UDim.new(0, 10)
practicePadding.PaddingRight = UDim.new(0, 10)
practicePadding.Parent = practiceBar

local practiceLayout = Instance.new("UIListLayout")
practiceLayout.FillDirection = Enum.FillDirection.Horizontal
practiceLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
practiceLayout.VerticalAlignment = Enum.VerticalAlignment.Center
practiceLayout.Padding = UDim.new(0, 8)
practiceLayout.SortOrder = Enum.SortOrder.LayoutOrder
practiceLayout.Parent = practiceBar

local practiceTitle = UITheme.CreateLabel({
	parent = practiceBar,
	name = "PracticeLabel",
	text = "PRACTICE RANGE  •  NO COINS / NO PVP",
	font = Fonts.Heading,
	textSize = 11,
	color = Colors.AccentBlue,
	xAlign = Enum.TextXAlignment.Left,
	size = UDim2.fromOffset(230, 26),
})
practiceTitle.LayoutOrder = 1
practiceTitle.TextTruncate = Enum.TextTruncate.AtEnd

local redirectButton = Instance.new("TextButton")
redirectButton.Name = "RedirectDemoButton"
redirectButton.LayoutOrder = 2
redirectButton.Text = "REDIRECT DEMO: OFF"
redirectButton.Size = UDim2.fromOffset(152, 26)
redirectButton.BackgroundColor3 = Colors.ButtonDefault
redirectButton.BorderSizePixel = 0
redirectButton.Font = Fonts.Heading
redirectButton.TextSize = 11
redirectButton.TextColor3 = Colors.TextSecondary
redirectButton.Parent = practiceBar
UITheme.ApplyCorner(redirectButton, Radii.Sm)
local redirectStroke = UITheme.ApplyStroke(redirectButton, Colors.BorderHighlight, 1, 0.15)

local exitPracticeButton = Instance.new("TextButton")
exitPracticeButton.Name = "ExitPracticeButton"
exitPracticeButton.LayoutOrder = 3
exitPracticeButton.Text = "EXIT PRACTICE"
exitPracticeButton.Size = UDim2.fromOffset(102, 26)
exitPracticeButton.BackgroundColor3 = Color3.fromRGB(58, 24, 30)
exitPracticeButton.BorderSizePixel = 0
exitPracticeButton.Font = Fonts.Heading
exitPracticeButton.TextSize = 11
exitPracticeButton.TextColor3 = Colors.AccentRed
exitPracticeButton.Parent = practiceBar
UITheme.ApplyCorner(exitPracticeButton, Radii.Sm)
UITheme.ApplyStroke(exitPracticeButton, Colors.AccentRed, 1, 0.25)

local redirectBusy = false
local exitBusy = false

local function updatePracticeHUD()
	local inPractice = player:GetAttribute("InPractice") == true
	local redirectOn = player:GetAttribute("PracticeRedirectDemo") == true
	practiceGui.Enabled = inPractice

	if redirectOn then
		redirectButton.Text = "REDIRECT DEMO: ON"
		redirectButton.BackgroundColor3 = Colors.ButtonEquipped
		redirectButton.TextColor3 = Colors.AccentGreen
		redirectStroke.Color = Colors.AccentGreen
	else
		redirectButton.Text = "REDIRECT DEMO: OFF"
		redirectButton.BackgroundColor3 = Colors.ButtonDefault
		redirectButton.TextColor3 = Colors.TextSecondary
		redirectStroke.Color = Colors.BorderHighlight
	end
end

redirectButton.Activated:Connect(function()
	if redirectBusy or player:GetAttribute("InPractice") ~= true then
		return
	end
	redirectBusy = true
	local desired = player:GetAttribute("PracticeRedirectDemo") ~= true
	local ok = pcall(function()
		togglePracticeRedirect:InvokeServer(desired)
	end)
	redirectBusy = false
	if ok then
		updatePracticeHUD()
	end
end)

exitPracticeButton.Activated:Connect(function()
	if exitBusy or player:GetAttribute("InPractice") ~= true then
		return
	end
	exitBusy = true
	pcall(function()
		setPracticeMode:InvokeServer(false)
	end)
	exitBusy = false
	updatePracticeHUD()
end)

player:GetAttributeChangedSignal("InPractice"):Connect(updatePracticeHUD)
player:GetAttributeChangedSignal("PracticeRedirectDemo"):Connect(updatePracticeHUD)

renderStep()
updatePracticeHUD()
tutorialGui.Parent = playerGui
practiceGui.Parent = playerGui
tryAutoOpen()
