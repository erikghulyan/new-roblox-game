--!strict

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local AudioHelper = require(ReplicatedStorage.Shared.AudioHelper)
local CheatsConfig = require(ReplicatedStorage.Shared.CheatsConfig)
local CosmeticsConfig = require(ReplicatedStorage.Shared.CosmeticsConfig)
local InputDevice = require(ReplicatedStorage.Shared.InputDevice)
type Snapshot = CheatsConfig.Snapshot
type CheatIntensity = CheatsConfig.CheatIntensity
type ExecutorTheme = CosmeticsConfig.ExecutorTheme

type RowRefs = {
	rowFrame: Frame,
	title: TextLabel,
	price: TextLabel,
	description: TextLabel,
	intensityBtn: TextButton,
	intensityStroke: UIStroke,
	inject: TextButton,
	injectStroke: UIStroke,
}

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local roundState = ReplicatedStorage:WaitForChild("RoundState")
local remotes = ReplicatedStorage:WaitForChild("CheatRemotes")
local purchase = remotes:WaitForChild("PurchaseCheat") :: RemoteFunction
local setIntensity = remotes:WaitForChild("SetCheatIntensity") :: RemoteFunction
local activateScript = remotes:WaitForChild("ActivateScript") :: RemoteFunction
local selectUtility = remotes:WaitForChild("SelectUtility") :: RemoteFunction
local abilityCue = remotes:WaitForChild("AbilityCue") :: RemoteEvent
local pingReveal = remotes:WaitForChild("GhostPingReveal") :: RemoteEvent
local flashPulse = remotes:WaitForChild("FlashPulseHit") :: RemoteEvent
local getActive = remotes:WaitForChild("GetActiveCheats") :: RemoteFunction
local changed = remotes:WaitForChild("ActiveCheatsChanged") :: RemoteEvent
local coins = player:WaitForChild("leaderstats"):WaitForChild("Coins") :: IntValue

local function getPendingCoins(): number
	local value = player:GetAttribute("PendingCoins")
	if typeof(value) == "number" and value == value and math.abs(value) < math.huge then
		return math.max(0, math.floor(value))
	end
	return 0
end

local function getStarterCredit(): number
	local value = player:GetAttribute("StarterCredit")
	if typeof(value) == "number" and value == value and math.abs(value) < math.huge then
		return math.max(0, math.floor(value))
	end
	return 0
end

local function formatCoins(amount: number): string
	local rounded = math.max(0, math.floor(amount))
	local raw = tostring(rounded)
	local reversed = string.reverse(raw):gsub("(%d%d%d)", "%1,"):gsub(",$", "")
	return string.reverse(reversed)
end

local function getFiniteNumber(value: unknown): number?
	if typeof(value) == "number" and value == value and math.abs(value) < math.huge then
		return value
	end
	return nil
end

local currentTheme: ExecutorTheme = CosmeticsConfig.ExecutorThemesById[CosmeticsConfig.DefaultIds.executorTheme]
local active: { [string]: boolean } = {}
local intensities: { [string]: CheatIntensity } = {}
local cooldownEnds: { [string]: number } = {}
local activeEnds: { [string]: number } = {}
local maxSlots = CheatsConfig.MaxScriptsPerRound
local activeCount = 0
local undetectedStreak = 0
local streakMultiplier = 1.0
local revision = -1
local busy = false
local abilityBusy = false
local utilityCharges = CheatsConfig.TraceJamCharges
local utilityId = "traceJam"
local charges: { [string]: number } = {}
local abilityFeedback: { [string]: { text: string, expiresAt: number } } = {}
local espCycleTimer = 0
local highlights: { [Player]: Highlight } = {}
local decoyHighlights: { [Model]: Highlight } = {}
local decoyModels: { [Model]: boolean } = {}
local pingMarkers: { Part } = {}
local pingGeneration = 0
local connections: { [Player]: { RBXScriptConnection } } = {}

local function getIntensity(cheatId: string): CheatIntensity
	local value = intensities[cheatId]
	if value == "blatant" then
		return "blatant"
	end
	return "closet"
end

local function clearHighlight(target: Player)
	local highlight = highlights[target]
	if highlight then
		highlight:Destroy()
		highlights[target] = nil
	end
end

local function clearAllHighlights()
	for target in highlights do
		clearHighlight(target)
	end
	for model, highlight in decoyHighlights do
		highlight:Destroy()
		decoyHighlights[model] = nil
	end
end

local function clearPingMarkers()
	pingGeneration += 1
	for _, marker in pingMarkers do
		marker:Destroy()
	end
	table.clear(pingMarkers)
end

local function watchDecoy(instance: Instance)
	if instance:IsA("Model") and instance.Name == "SignalDecoy" then
		decoyModels[instance] = true
	end
end

Workspace.ChildAdded:Connect(watchDecoy)
Workspace.ChildRemoved:Connect(function(instance)
	if instance:IsA("Model") and decoyModels[instance] then
		decoyModels[instance] = nil
		local highlight = decoyHighlights[instance]
		if highlight then
			highlight:Destroy()
			decoyHighlights[instance] = nil
		end
	end
end)
for _, instance in Workspace:GetChildren() do
	watchDecoy(instance)
end

local function getLivingRoot(target: Player): BasePart?
	local character = target.Character
	if not character then
		return nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function setHighlightForTarget(target: Player, spec: CheatsConfig.EspSpec)
	local character = target.Character
	if not character then
		clearHighlight(target)
		return
	end
	local existing = highlights[target]
	if existing and existing.Parent == character and existing.Adornee == character then
		existing.FillTransparency = spec.fillTransparency
		existing.OutlineTransparency = spec.outlineTransparency
		return
	end
	clearHighlight(target)
	local highlight = Instance.new("Highlight")
	highlight.Name = "LocalESP"
	highlight.Adornee = character
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.FillColor = Color3.fromRGB(255, 43, 66)
	highlight.OutlineColor = Color3.fromRGB(255, 95, 95)
	highlight.FillTransparency = spec.fillTransparency
	highlight.OutlineTransparency = spec.outlineTransparency
	highlight.Parent = character
	highlights[target] = highlight
end

local function updateEspPulse(dt: number)
	if
		roundState:GetAttribute("Phase") ~= "Firefight"
		or active.esp ~= true
		or player:GetAttribute("KillcamActive") == true
	then
		if next(highlights) ~= nil or next(decoyHighlights) ~= nil then
			clearAllHighlights()
		end
		espCycleTimer = 0
		return
	end

	local interval = CheatsConfig.EspPulseInterval
	if interval <= 0 then
		clearAllHighlights()
		return
	end

	local spec = CheatsConfig.EspByIntensity[getIntensity("esp")] or CheatsConfig.EspByIntensity.closet
	local clampedDt = math.clamp(dt, 0, 0.5)
	espCycleTimer = (espCycleTimer + clampedDt) % interval

	if espCycleTimer >= spec.pulseDuration then
		if next(highlights) ~= nil or next(decoyHighlights) ~= nil then
			clearAllHighlights()
		end
		return
	end

	local localRoot = getLivingRoot(player)
	if not localRoot then
		if next(highlights) ~= nil or next(decoyHighlights) ~= nil then
			clearAllHighlights()
		end
		return
	end

	local maxRange = spec.range
	for _, target in Players:GetPlayers() do
		if target ~= player and target.Parent == Players and target:GetAttribute("WaitingForRound") ~= true then
			local targetRoot = getLivingRoot(target)
			local opponent = roundState:GetAttribute("GameMode") ~= "Team5v5"
				or player:GetAttribute("MatchTeam") ~= target:GetAttribute("MatchTeam")
			if
				opponent
				and target:GetAttribute("TraceJamActive") ~= true
				and targetRoot
				and (targetRoot.Position - localRoot.Position).Magnitude <= maxRange
			then
				setHighlightForTarget(target, spec)
			else
				clearHighlight(target)
			end
		end
	end
	for model in decoyModels do
		local torso = model:FindFirstChild("Torso")
		local highlight = decoyHighlights[model]
		local opponent = roundState:GetAttribute("GameMode") ~= "Team5v5"
			or model:GetAttribute("DecoyTeam") ~= player:GetAttribute("MatchTeam")
		if
			opponent
			and torso
			and torso:IsA("BasePart")
			and (torso.Position - localRoot.Position).Magnitude <= maxRange
		then
			if not highlight then
				highlight = Instance.new("Highlight")
				highlight.Name = "LocalESP"
				highlight.Adornee = model
				highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
				highlight.FillColor = Color3.fromRGB(255, 43, 66)
				highlight.OutlineColor = Color3.fromRGB(255, 95, 95)
				highlight.Parent = model
				decoyHighlights[model] = highlight
			end
			highlight.FillTransparency = spec.fillTransparency
			highlight.OutlineTransparency = spec.outlineTransparency
		elseif highlight then
			highlight:Destroy()
			decoyHighlights[model] = nil
		end
	end
end

local function watchPlayer(target: Player)
	connections[target] = {
		target.CharacterRemoving:Connect(function()
			if target == player then
				clearAllHighlights()
				clearPingMarkers()
			else
				clearHighlight(target)
			end
		end),
	}
end

Players.PlayerAdded:Connect(watchPlayer)
Players.PlayerRemoving:Connect(function(target)
	clearHighlight(target)
	local signals = connections[target]
	if signals then
		for _, connection in signals do
			connection:Disconnect()
		end
		connections[target] = nil
	end
end)
for _, target in Players:GetPlayers() do
	watchPlayer(target)
end

local gui = Instance.new("ScreenGui")
gui.Name = "FakeExecutor"
gui.ResetOnSpawn = false
gui.DisplayOrder = 10

local flashOverlay = Instance.new("Frame")
flashOverlay.Name = "FlashPulseOverlay"
flashOverlay.Size = UDim2.fromScale(1, 1)
flashOverlay.BackgroundColor3 = Color3.fromRGB(185, 216, 255)
flashOverlay.BackgroundTransparency = 0.77
flashOverlay.BorderSizePixel = 0
flashOverlay.Visible = false
flashOverlay.Parent = gui
local flashToken = 0

local function label(parent: Instance, name: string, value: string, size: number, color: Color3): TextLabel
	local item = Instance.new("TextLabel")
	item.Name = name
	item.Text = value
	item.BackgroundTransparency = 1
	item.TextColor3 = color
	item.TextSize = size
	item.Font = Enum.Font.Code
	item.TextXAlignment = Enum.TextXAlignment.Left
	item.Parent = parent
	return item
end

local function button(parent: Instance, name: string, value: string): (TextButton, UIStroke)
	local item = Instance.new("TextButton")
	item.Name = name
	item.Text = value
	item.BackgroundColor3 = currentTheme.buttonColor
	item.TextColor3 = currentTheme.accentColor
	item.TextSize = 15
	item.Font = Enum.Font.Code
	item.BorderSizePixel = 0
	item.Parent = parent
	local stroke = Instance.new("UIStroke")
	stroke.Color = currentTheme.borderColor
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = item
	return item, stroke
end

local toggle, toggleStroke = button(gui, "ToggleExecutor", "[RSHIFT] EXECUTOR")
toggle.AnchorPoint = Vector2.new(0, 0)
toggle.Position = UDim2.fromOffset(12, 95)
toggle.Size = UDim2.fromOffset(150, 34)
toggle.TextSize = 13

local function updateToggleText()
	if InputDevice.GetDevice() == "Touch" then
		toggle.Text = "EXECUTOR"
	else
		toggle.Text = string.format("[%s] EXECUTOR", InputDevice.GetPrompt("Executor"))
	end
end
updateToggleText()

local abilityBar = Instance.new("Frame")
abilityBar.Name = "AbilityBar"
abilityBar.AnchorPoint = Vector2.new(0.5, 1)
abilityBar.Position = UDim2.new(0.5, 0, 1, -8)
abilityBar.Size = UDim2.new(0.45, 0, 0, 34)
abilityBar.BackgroundTransparency = 1
abilityBar.Parent = gui
local barConstraint = Instance.new("UISizeConstraint")
barConstraint.MaxSize = Vector2.new(480, 34)
barConstraint.Parent = abilityBar
local barLayout = Instance.new("UIListLayout")
barLayout.FillDirection = Enum.FillDirection.Horizontal
barLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
barLayout.SortOrder = Enum.SortOrder.LayoutOrder
barLayout.Padding = UDim.new(0, 5)
barLayout.Parent = abilityBar
local abilityButtons: { { button: TextButton, stroke: UIStroke, id: string?, prompt: string } } = {}
for index, prompt in { "Ability1", "Ability2", "Utility" } do
	local item, stroke = button(abilityBar, prompt, "")
	item.LayoutOrder = index
	item.TextSize = 12
	item.TextWrapped = true
	item.Visible = false
	table.insert(abilityButtons, { button = item, stroke = stroke, id = nil, prompt = prompt })
end

local panel = Instance.new("Frame")
panel.Name = "ExecutorPanel"
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.Size = UDim2.fromScale(0.94, 0.94)
panel.BackgroundColor3 = currentTheme.panelColor
panel.BorderSizePixel = 0
panel.Visible = false
panel.Parent = gui
local constraint = Instance.new("UISizeConstraint")
constraint.MaxSize = Vector2.new(520, 420)
constraint.Parent = panel
local panelStroke = Instance.new("UIStroke")
panelStroke.Color = currentTheme.accentColor
panelStroke.Transparency = 0.45
panelStroke.Parent = panel

local heading = label(panel, "Title", "> TEMPTATION_EXEC", 21, currentTheme.accentColor)
heading.Position = UDim2.fromOffset(14, 8)
heading.Size = UDim2.new(1, -65, 0, 28)
local close, closeStroke = button(panel, "Close", "X")
close.Position = UDim2.new(1, -40, 0, 10)
close.Size = UDim2.fromOffset(28, 26)
close.Modal = true

local balance = label(panel, "Balance", "", 14, currentTheme.accentColor)
balance.Position = UDim2.fromOffset(14, 39)
balance.Size = UDim2.new(1, -28, 0, 22)
balance.TextTruncate = Enum.TextTruncate.AtEnd

local streakLabel = label(panel, "Streak", "STREAK: 0 ROUNDS (1.0x)", 13, currentTheme.mutedColor)
streakLabel.Position = UDim2.fromOffset(14, 61)
streakLabel.Size = UDim2.new(0.64, -18, 0, 20)
streakLabel.TextTruncate = Enum.TextTruncate.AtEnd

local slotsLabel =
	label(panel, "Slots", string.format("SLOTS: 0 / %d", CheatsConfig.MaxScriptsPerRound), 13, currentTheme.mutedColor)
slotsLabel.Position = UDim2.new(0.64, 0, 0, 61)
slotsLabel.Size = UDim2.new(0.36, -14, 0, 20)
slotsLabel.TextXAlignment = Enum.TextXAlignment.Right
slotsLabel.TextTruncate = Enum.TextTruncate.AtEnd

local scriptList = Instance.new("ScrollingFrame")
scriptList.Name = "ScriptList"
scriptList.Position = UDim2.fromOffset(12, 88)
scriptList.Size = UDim2.new(1, -24, 1, -134)
scriptList.CanvasSize = UDim2.fromOffset(0, 0)
scriptList.AutomaticCanvasSize = Enum.AutomaticSize.Y
scriptList.ScrollBarThickness = 5
scriptList.ScrollBarImageColor3 = currentTheme.accentColor
scriptList.BackgroundTransparency = 1
scriptList.BorderSizePixel = 0
scriptList.Parent = panel
local listLayout = Instance.new("UIListLayout")
listLayout.Padding = UDim.new(0, 6)
listLayout.SortOrder = Enum.SortOrder.LayoutOrder
listLayout.Parent = scriptList

local status = label(panel, "Status", "> Awaiting injection...", 14, currentTheme.accentColor)
status.Position = UDim2.new(0, 14, 1, -40)
status.Size = UDim2.new(1, -185, 0, 30)
status.TextWrapped = true
local utilityButton, utilityStroke = button(panel, "UtilitySelection", "TRACE JAM")
utilityButton.AnchorPoint = Vector2.new(1, 1)
utilityButton.Position = UDim2.new(1, -12, 1, -9)
utilityButton.Size = UDim2.fromOffset(155, 30)
utilityButton.TextSize = 12
local rows: { [string]: RowRefs } = {}

local function updateRows()
	local pending = getPendingCoins()
	local starterCredit = getStarterCredit()
	local balanceParts = { string.format("BALANCE: %s COINS", formatCoins(coins.Value)) }
	if pending > 0 then
		table.insert(balanceParts, string.format("+%s PENDING (LOCKED)", formatCoins(pending)))
	end
	local balanceText = table.concat(balanceParts, "  |  ")
	if starterCredit > 0 then
		balanceText ..= string.format("  (%s starter, spent first)", formatCoins(starterCredit))
	end
	balance.Text = balanceText
	if undetectedStreak <= 0 then
		streakLabel.Text = "STREAK: 0 ROUNDS (1.0x)"
		streakLabel.TextColor3 = currentTheme.mutedColor
	else
		streakLabel.Text = string.format(
			"STREAK: %d %s (%.1fx SETTLEMENT)",
			undetectedStreak,
			if undetectedStreak == 1 then "ROUND" else "ROUNDS",
			streakMultiplier
		)
		streakLabel.TextColor3 = currentTheme.accentColor
	end
	slotsLabel.Text = string.format("SLOTS: %d / %d", activeCount, maxSlots)
	slotsLabel.TextColor3 = if activeCount >= maxSlots then currentTheme.accentColor else currentTheme.mutedColor
	local utility = CheatsConfig.Utilities[utilityId]
	utilityButton.Text = if utility then "UTILITY: " .. string.upper(utility.displayName) else "UTILITY"

	local phase = roundState:GetAttribute("Phase")
	for _, cheat in CheatsConfig.Scripts do
		local rowRefs = rows[cheat.id]
		if rowRefs then
			local mode = getIntensity(cheat.id)
			local isBlatant = mode == "blatant"
			local owned = active[cheat.id] == true
			local slotFull = not owned and activeCount >= maxSlots
			local canToggle = phase == "Prep" or (phase == "Firefight" and owned)

			rowRefs.description.Text = string.format(
				"%s\nTell: %s | Counter: %s",
				if isBlatant then cheat.blatantDescription else cheat.closetDescription,
				cheat.tell,
				cheat.counter
			)

			local intensityBtn = rowRefs.intensityBtn
			local intensityStroke = rowRefs.intensityStroke
			intensityBtn.Text = if isBlatant then "BLATANT" else "CLOSET"
			intensityBtn.TextColor3 = if isBlatant then currentTheme.accentColor else currentTheme.mutedColor
			intensityBtn.AutoButtonColor = canToggle and not busy
			intensityBtn.Active = canToggle and not busy
			intensityStroke.Color = if isBlatant then currentTheme.accentColor else currentTheme.mutedColor
			intensityStroke.Transparency = if isBlatant then 0 else 0.45

			local inject = rowRefs.inject
			if owned then
				inject.Text = "INJECTED"
				inject.TextColor3 = currentTheme.accentColor
				inject.AutoButtonColor = false
				inject.Active = false
				rowRefs.injectStroke.Transparency = 0
			elseif slotFull then
				inject.Text = "FULL"
				inject.TextColor3 = currentTheme.mutedColor
				inject.AutoButtonColor = false
				inject.Active = false
				rowRefs.injectStroke.Transparency = 0.55
			else
				inject.Text = "INJECT"
				inject.TextColor3 = if coins.Value >= cheat.cost
					then currentTheme.accentColor
					else currentTheme.mutedColor
				inject.AutoButtonColor = not busy
				inject.Active = not busy
				rowRefs.injectStroke.Transparency = if coins.Value >= cheat.cost then 0 else 0.4
			end
		end
	end
end

local function updateAbilityHud()
	local phase = roundState:GetAttribute("Phase")
	local shouldShow = phase == "Firefight"
		and player:GetAttribute("WaitingForRound") ~= true
		and player:GetAttribute("KillcamActive") ~= true
	abilityBar.Visible = shouldShow
	local stabilizationActive = shouldShow
		and (activeEnds.stabilizer or 0) > os.clock()
		and (charges.stabilizer or 0) > 0
	player:SetAttribute(
		"LocalStabilizerScale",
		if stabilizationActive then CheatsConfig.StabilizerRecoilScale[getIntensity("stabilizer")] else 1
	)
	if not shouldShow then
		return
	end

	local equipped: { string } = {}
	for _, cheat in CheatsConfig.Scripts do
		if cheat.isActivatable and active[cheat.id] == true then
			table.insert(equipped, cheat.id)
		end
	end
	local count = math.min(#equipped, 2) + 1
	local viewport = gui.AbsoluteSize
	local compact = viewport.Y > 0 and viewport.Y < 380
	local narrow = viewport.X > 0 and viewport.X < 600
	local availableWidth = if compact then viewport.X * 0.32 elseif narrow then viewport.X * 0.88 else 450
	abilityBar.Size = UDim2.fromOffset(math.min(count * 150, availableWidth), 34)
	abilityBar.Position = UDim2.new(0.5, 0, 1, if compact then -55 elseif narrow then -120 else -8)
	local now = os.clock()
	for index, slot in abilityButtons do
		local isUtility = index == 3
		local id = if isUtility then utilityId else equipped[index]
		slot.id = id
		local item = slot.button
		item.Visible = id ~= nil
		if not id then
			continue
		end
		item.Size = UDim2.new(1 / count, -5, 1, 0)
		local spec = CheatsConfig.ById[id]
		local utilitySpec = CheatsConfig.Utilities[id]
		local name = if isUtility and utilitySpec
			then string.upper(utilitySpec.displayName)
			elseif id == "spinbot" then "SPINBOT"
			elseif spec then string.upper(spec.displayName)
			else id
		local remainingActive = math.max(0, (activeEnds[id] or 0) - now)
		local remainingCooldown = math.max(0, (cooldownEnds[id] or 0) - now)
		local remainingCharges = charges[id]
		local ready = remainingActive <= 0
			and remainingCooldown <= 0
			and (not isUtility or utilityCharges > 0)
			and (id ~= "burstDash" or (remainingCharges or 0) > 0)
			and not abilityBusy
		local feedback = abilityFeedback[id]
		local detail = if feedback and feedback.expiresAt > now
			then feedback.text
			elseif remainingActive > 0 then string.format(
				"ACTIVE %.1fs%s",
				remainingActive,
				if id == "stabilizer" then string.format(" / %d", remainingCharges or 0) else ""
			)
			elseif remainingCooldown > 0 then string.format("CD %.1fs", remainingCooldown)
			elseif isUtility and utilityCharges <= 0 then "USED"
			elseif id == "burstDash" then string.format("%d LEFT", remainingCharges or 0)
			else if isUtility then "1 READY" else "READY"
		item.Text = string.format("%s\n[%s] %s", name, InputDevice.GetPrompt(slot.prompt), detail)
		item.TextColor3 = if ready or remainingActive > 0 then currentTheme.accentColor else currentTheme.mutedColor
		slot.stroke.Color = if ready or remainingActive > 0 then currentTheme.accentColor else currentTheme.borderColor
		slot.stroke.Transparency = if ready then 0.15 elseif remainingActive > 0 then 0 else 0.45
		item.AutoButtonColor = ready
	end
end

local function applyTheme()
	local themeAttr = player:GetAttribute(CosmeticsConfig.AttributeNames.executorTheme)
	local themeId = if typeof(themeAttr) == "string" then themeAttr else CosmeticsConfig.DefaultIds.executorTheme
	local theme = CosmeticsConfig.ExecutorThemesById[themeId]
		or CosmeticsConfig.ExecutorThemesById[CosmeticsConfig.DefaultIds.executorTheme]
	currentTheme = theme

	panel.BackgroundColor3 = theme.panelColor
	panelStroke.Color = theme.accentColor
	heading.TextColor3 = theme.accentColor
	balance.TextColor3 = theme.accentColor
	streakLabel.TextColor3 = if undetectedStreak <= 0 then theme.mutedColor else theme.accentColor
	slotsLabel.TextColor3 = if activeCount >= maxSlots then theme.accentColor else theme.mutedColor
	scriptList.ScrollBarImageColor3 = theme.accentColor
	status.TextColor3 = theme.accentColor

	toggle.BackgroundColor3 = theme.buttonColor
	toggle.TextColor3 = theme.accentColor
	toggleStroke.Color = theme.borderColor

	for _, slot in abilityButtons do
		slot.button.BackgroundColor3 = theme.buttonColor
		slot.button.TextColor3 = theme.accentColor
		slot.stroke.Color = theme.borderColor
	end

	close.BackgroundColor3 = theme.buttonColor
	close.TextColor3 = theme.accentColor
	closeStroke.Color = theme.borderColor
	utilityButton.BackgroundColor3 = theme.buttonColor
	utilityButton.TextColor3 = theme.accentColor
	utilityStroke.Color = theme.borderColor

	for _, rowRefs in rows do
		rowRefs.rowFrame.BackgroundColor3 = theme.rowColor
		rowRefs.title.TextColor3 = theme.accentColor
		rowRefs.price.TextColor3 = theme.accentColor
		rowRefs.description.TextColor3 = theme.mutedColor
		rowRefs.intensityBtn.BackgroundColor3 = theme.buttonColor
		rowRefs.inject.BackgroundColor3 = theme.buttonColor
		rowRefs.injectStroke.Color = theme.borderColor
	end

	updateRows()
	updateAbilityHud()
end

local function applySnapshot(snapshot: Snapshot)
	if typeof(snapshot) ~= "table" then
		return
	end
	if typeof(snapshot.revision) == "number" then
		if snapshot.revision <= revision then
			return
		end
		revision = snapshot.revision
	end
	local wasEspActive = active.esp == true
	if typeof(snapshot.active) == "table" then
		active = snapshot.active
	end
	if typeof(snapshot.intensities) == "table" then
		intensities = snapshot.intensities
	end
	local nextMaxSlots = getFiniteNumber(snapshot.maxSlots)
	if nextMaxSlots and nextMaxSlots >= 1 then
		maxSlots = math.floor(nextMaxSlots)
	else
		maxSlots = CheatsConfig.MaxScriptsPerRound
	end
	local nextActiveCount = getFiniteNumber(snapshot.activeCount)
	if nextActiveCount and nextActiveCount >= 0 then
		activeCount = math.floor(nextActiveCount)
	else
		local counted = 0
		for _, isOwned in active do
			if isOwned == true then
				counted += 1
			end
		end
		activeCount = counted
	end
	if typeof(snapshot.undetectedStreak) == "number" then
		undetectedStreak = math.max(0, math.floor(snapshot.undetectedStreak))
	else
		undetectedStreak = 0
	end
	if typeof(snapshot.streakMultiplier) == "number" then
		streakMultiplier = snapshot.streakMultiplier
	else
		streakMultiplier = CheatsConfig.GetStreakMultiplier(undetectedStreak)
	end
	utilityId = if typeof(snapshot.utilityId) == "string" then snapshot.utilityId else "traceJam"
	utilityCharges = if typeof(snapshot.utilityCharges) == "number"
		then math.max(0, math.floor(snapshot.utilityCharges))
		else 0
	if typeof(snapshot.charges) == "table" then
		charges = snapshot.charges
		player:SetAttribute("LocalStabilizerShots", charges.stabilizer or 0)
	end
	local now = os.clock()
	if typeof(snapshot.cooldowns) == "table" then
		table.clear(cooldownEnds)
		for id, rawRem in snapshot.cooldowns do
			local rem = getFiniteNumber(rawRem)
			if typeof(id) == "string" and rem and rem > 0 then
				cooldownEnds[id] = now + rem
			end
		end
	end
	if typeof(snapshot.activeDurations) == "table" then
		table.clear(activeEnds)
		for id, rawRem in snapshot.activeDurations do
			local rem = getFiniteNumber(rawRem)
			if typeof(id) == "string" and rem and rem > 0 then
				activeEnds[id] = now + rem
			end
		end
	end
	if active.esp == true and not wasEspActive then
		espCycleTimer = 0
	elseif active.esp ~= true then
		clearAllHighlights()
	end
	updateRows()
	updateAbilityHud()
end

for index, cheat in CheatsConfig.Scripts do
	local rowFrame = Instance.new("Frame")
	rowFrame.Name = cheat.id
	rowFrame.LayoutOrder = index
	rowFrame.Size = UDim2.new(1, -8, 0, 84)
	rowFrame.BackgroundColor3 = currentTheme.rowColor
	rowFrame.BorderSizePixel = 0
	rowFrame.Parent = scriptList
	local title = label(rowFrame, "ScriptName", cheat.displayName, 15, currentTheme.accentColor)
	title.Position = UDim2.fromOffset(9, 4)
	title.Size = UDim2.new(1, -196, 0, 19)
	title.TextTruncate = Enum.TextTruncate.AtEnd
	local price = label(rowFrame, "Cost", string.format("%d COINS", cheat.cost), 12, currentTheme.accentColor)
	price.Position = UDim2.fromOffset(9, 23)
	price.Size = UDim2.new(1, -196, 0, 15)
	local description = label(
		rowFrame,
		"Description",
		string.format("%s\nTell: %s | Counter: %s", cheat.closetDescription, cheat.tell, cheat.counter),
		11,
		currentTheme.mutedColor
	)
	description.Position = UDim2.fromOffset(9, 41)
	description.Size = UDim2.new(1, -18, 0, 39)
	description.TextWrapped = true
	description.TextYAlignment = Enum.TextYAlignment.Top
	description.TextTruncate = Enum.TextTruncate.AtEnd

	local intensityBtn, intensityStroke = button(rowFrame, "IntensityToggle", "CLOSET")
	intensityBtn.TextSize = 13
	intensityBtn.Position = UDim2.new(1, -180, 0, 6)
	intensityBtn.Size = UDim2.fromOffset(78, 32)

	local inject, injectStroke = button(rowFrame, "Inject", "INJECT")
	inject.TextSize = 14
	inject.Position = UDim2.new(1, -96, 0, 6)
	inject.Size = UDim2.fromOffset(88, 32)

	rows[cheat.id] = {
		rowFrame = rowFrame,
		title = title,
		price = price,
		description = description,
		intensityBtn = intensityBtn,
		intensityStroke = intensityStroke,
		inject = inject,
		injectStroke = injectStroke,
	}

	intensityBtn.Activated:Connect(function()
		local phase = roundState:GetAttribute("Phase")
		local canToggle = phase == "Prep" or (phase == "Firefight" and active[cheat.id] == true)
		if busy or not canToggle then
			return
		end
		local current = getIntensity(cheat.id)
		local nextIntensity: CheatIntensity = if current == "blatant" then "closet" else "blatant"
		busy = true
		status.Text = string.format("> Switching %s to %s...", cheat.displayName, string.upper(nextIntensity))
		updateRows()
		local ok, accepted, message, result = pcall(function()
			return setIntensity:InvokeServer(cheat.id, nextIntensity)
		end)
		busy = false
		if ok then
			applySnapshot(result)
			status.Text = (if accepted then "> OK: " else "> ERR: ") .. tostring(message)
		else
			status.Text = "> ERR: Connection failed. Retry."
		end
		updateRows()
	end)

	inject.Activated:Connect(function()
		if busy or active[cheat.id] or activeCount >= maxSlots or roundState:GetAttribute("Phase") ~= "Prep" then
			return
		end
		busy = true
		status.Text = "> Injecting " .. cheat.displayName .. "..."
		updateRows()
		local ok, accepted, message, result = pcall(function()
			return purchase:InvokeServer(cheat.id)
		end)
		busy = false
		if ok then
			applySnapshot(result)
			if accepted == true then
				AudioHelper.Play("inject")
			end
			status.Text = (if accepted then "> OK: " else "> ERR: ") .. tostring(message)
		else
			status.Text = "> ERR: Connection failed. Retry."
		end
		updateRows()
	end)
end

local OTHER_MENUS: { { guiName: string, panelName: string } } = {
	{ guiName = "SettingsMenu", panelName = "SettingsPanel" },
	{ guiName = "BuyMenu", panelName = "BuyMenuPanel" },
	{ guiName = "CosmeticShop", panelName = "CosmeticShopPanel" },
}

local function syncAnyMenuOpen()
	local anyVisible = panel.Visible
	if not anyVisible then
		for _, spec in OTHER_MENUS do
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

local function togglePanel()
	if roundState:GetAttribute("Phase") == "Prep" then
		panel.Visible = not panel.Visible
	end
end

panel:GetPropertyChangedSignal("Visible"):Connect(function()
	if panel.Visible and roundState:GetAttribute("Phase") ~= "Prep" then
		panel.Visible = false
		return
	end
	if panel.Visible then
		if InputDevice.GetDevice() == "Gamepad" then
			local firstCheat = CheatsConfig.Scripts[1]
			local firstRow = if firstCheat then rows[firstCheat.id] else nil
			GuiService.SelectedObject = if firstRow then firstRow.inject else close
		end
	else
		local selected = GuiService.SelectedObject
		if selected and selected:IsDescendantOf(panel) then
			GuiService.SelectedObject = nil
		end
	end
	syncAnyMenuOpen()
end)

local function tryActivate(slotIndex: number)
	if
		abilityBusy
		or player:GetAttribute("AnyMenuOpen") == true
		or player:GetAttribute("KillcamActive") == true
		or UserInputService:GetFocusedTextBox()
	then
		return
	end
	local slot = abilityButtons[slotIndex]
	local id = slot.id
	if roundState:GetAttribute("Phase") ~= "Firefight" or not id then
		return
	end
	local now = os.clock()
	if
		(activeEnds[id] or 0) > now
		or (cooldownEnds[id] or 0) > now
		or (slotIndex == 3 and utilityCharges <= 0)
		or (id == "burstDash" and (charges.burstDash or 0) <= 0)
	then
		return
	end
	abilityBusy = true
	updateAbilityHud()
	local ok, accepted, message, result = pcall(function()
		return activateScript:InvokeServer(id)
	end)
	abilityBusy = false
	if ok and typeof(result) == "table" then
		applySnapshot(result)
	end
	updateAbilityHud()
	if ok and not accepted and typeof(message) == "string" then
		abilityFeedback[id] = { text = message, expiresAt = os.clock() + 1.8 }
		updateAbilityHud()
	elseif not ok then
		abilityFeedback[id] = { text = "CONNECTION FAILED", expiresAt = os.clock() + 1.8 }
		updateAbilityHud()
	end
end

abilityCue.OnClientEvent:Connect(function(cue: string)
	if
		cue == "spinbot"
		or cue == "ghostPing"
		or cue == "falseSignal"
		or cue == "traceJam"
		or cue == "burstDash"
		or cue == "stabilizer"
		or cue == "flashPulse"
	then
		AudioHelper.Play(cue)
	end
end)

flashPulse.OnClientEvent:Connect(function(duration: number)
	if roundState:GetAttribute("Phase") ~= "Firefight" or player:GetAttribute("KillcamActive") == true then
		return
	end
	flashToken += 1
	local token = flashToken
	flashOverlay.Visible = true
	local noticeDuration = math.clamp(duration, 0, CheatsConfig.FlashPulseDuration)
	task.delay(noticeDuration, function()
		if flashToken == token then
			flashOverlay.Visible = false
		end
	end)
end)

utilityButton.Activated:Connect(function()
	if busy or roundState:GetAttribute("Phase") ~= "Prep" then
		return
	end
	busy = true
	local desired = if utilityId == "traceJam" then "flashPulse" else "traceJam"
	local ok, accepted, message, result = pcall(function()
		return selectUtility:InvokeServer(desired)
	end)
	busy = false
	if ok and typeof(result) == "table" then
		applySnapshot(result)
		local spec = CheatsConfig.Utilities[utilityId]
		status.Text = if accepted and spec then "> " .. spec.description else "> " .. tostring(message)
	else
		status.Text = "> ERR: Connection failed. Retry."
	end
	updateRows()
end)

pingReveal.OnClientEvent:Connect(function(positions: { Vector3 }, duration: number, mode: string)
	if roundState:GetAttribute("Phase") ~= "Firefight" or not getLivingRoot(player) then
		return
	end
	clearPingMarkers()
	local generation = pingGeneration
	for _, position in positions do
		if typeof(position) ~= "Vector3" then
			continue
		end
		local marker = Instance.new("Part")
		marker.Name = "GhostPingMarker"
		marker.Size = Vector3.new(0.5, 0.5, 0.5)
		marker.Position = position
		marker.Anchored = true
		marker.Transparency = 1
		marker.CanCollide = false
		marker.CanTouch = false
		marker.CanQuery = false
		local billboard = Instance.new("BillboardGui")
		billboard.Name = "StalePosition"
		billboard.AlwaysOnTop = true
		billboard.Size = UDim2.fromOffset(if mode == "blatant" then 50 else 36, 28)
		billboard.StudsOffset = Vector3.new(0, 0.5, 0)
		billboard.Parent = marker
		local textLabel = label(billboard, "Ping", "PING", 12, Color3.fromRGB(100, 235, 255))
		textLabel.Size = UDim2.fromScale(1, 1)
		textLabel.TextXAlignment = Enum.TextXAlignment.Center
		textLabel.TextStrokeTransparency = 0.25
		marker.Parent = Workspace
		table.insert(pingMarkers, marker)
	end
	task.delay(math.clamp(duration, 0, 1), function()
		if generation == pingGeneration then
			clearPingMarkers()
		end
	end)
end)

toggle.Activated:Connect(togglePanel)
close.Activated:Connect(togglePanel)
for index, slot in abilityButtons do
	slot.button.Activated:Connect(function()
		tryActivate(index)
	end)
end
local context = Instance.new("InputContext")
context.Name = "AbilityInputs"
context.Priority = 2010
context.Sink = true
context.Enabled = false
context.Parent = player:WaitForChild("PlayerScripts")
local keyboardKeys = { Enum.KeyCode.Q, Enum.KeyCode.E, Enum.KeyCode.G }
local gamepadKeys = { Enum.KeyCode.ButtonL2, Enum.KeyCode.DPadRight, Enum.KeyCode.ButtonR1 }
for index, slot in abilityButtons do
	local action = Instance.new("InputAction")
	action.Name = slot.prompt
	action.Type = Enum.InputActionType.Bool
	action.Parent = context
	local binding = Instance.new("InputBinding")
	binding.KeyCode = keyboardKeys[index]
	binding.Parent = action
	InputDevice.BindGamepad(action, gamepadKeys[index])
	action.Pressed:Connect(function()
		tryActivate(index)
	end)
end
UserInputService.InputBegan:Connect(function(input, processed)
	if UserInputService:GetFocusedTextBox() ~= nil then
		return
	end
	if input.KeyCode == Enum.KeyCode.ButtonB then
		if panel.Visible then
			panel.Visible = false
		end
		return
	end
	if not processed and (input.KeyCode == Enum.KeyCode.RightShift or input.KeyCode == Enum.KeyCode.ButtonL1) then
		togglePanel()
	end
end)

local disconnectDeviceChanged = InputDevice.OnDeviceChanged(function()
	updateToggleText()
	updateAbilityHud()
end)

local heartbeatConnection = RunService.Heartbeat:Connect(function(dt: number)
	updateEspPulse(dt)
	context.Enabled = roundState:GetAttribute("Phase") == "Firefight"
		and player:GetAttribute("WaitingForRound") ~= true
		and player:GetAttribute("AnyMenuOpen") ~= true
		and player:GetAttribute("KillcamActive") ~= true
	updateAbilityHud()
end)

gui.Destroying:Connect(function()
	heartbeatConnection:Disconnect()
	disconnectDeviceChanged()
	clearAllHighlights()
	clearPingMarkers()
	context:Destroy()
end)

local function updatePhase()
	local phase = roundState:GetAttribute("Phase")
	toggle.Visible = phase == "Prep"
	if phase ~= "Prep" then
		panel.Visible = false
	end
	if phase == "Prep" then
		status.Text = "> Free utility: 1 use/round. Switch below."
		table.clear(cooldownEnds)
		table.clear(activeEnds)
		table.clear(abilityFeedback)
	elseif phase == "Intermission" then
		table.clear(cooldownEnds)
		table.clear(activeEnds)
	end
	if phase == "Firefight" then
		espCycleTimer = 0
	else
		clearAllHighlights()
		clearPingMarkers()
		flashToken += 1
		flashOverlay.Visible = false
		espCycleTimer = 0
	end
	updateRows()
	updateAbilityHud()
end

changed.OnClientEvent:Connect(applySnapshot)
coins:GetPropertyChangedSignal("Value"):Connect(updateRows)
player:GetAttributeChangedSignal("PendingCoins"):Connect(updateRows)
player:GetAttributeChangedSignal("StarterCredit"):Connect(updateRows)
roundState:GetAttributeChangedSignal("Phase"):Connect(updatePhase)
player:GetAttributeChangedSignal("WaitingForRound"):Connect(updatePhase)
player:GetAttributeChangedSignal(CosmeticsConfig.AttributeNames.executorTheme):Connect(applyTheme)
applyTheme()
updatePhase()
gui.Parent = playerGui

local ok, result = pcall(function()
	return getActive:InvokeServer()
end)
if ok then
	applySnapshot(result)
end
