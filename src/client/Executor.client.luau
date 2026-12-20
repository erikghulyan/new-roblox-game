--!strict

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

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
local abilityCue = remotes:WaitForChild("AbilityCue") :: RemoteEvent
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
local espCycleTimer = 0
local highlights: { [Player]: Highlight } = {}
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
		if next(highlights) ~= nil then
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
		if next(highlights) ~= nil then
			clearAllHighlights()
		end
		return
	end

	local localRoot = getLivingRoot(player)
	if not localRoot then
		if next(highlights) ~= nil then
			clearAllHighlights()
		end
		return
	end

	local maxRange = spec.range
	for _, target in Players:GetPlayers() do
		if target ~= player and target.Parent == Players then
			local targetRoot = getLivingRoot(target)
			if targetRoot and (targetRoot.Position - localRoot.Position).Magnitude <= maxRange then
				setHighlightForTarget(target, spec)
			else
				clearHighlight(target)
			end
		end
	end
end

local function watchPlayer(target: Player)
	connections[target] = {
		target.CharacterRemoving:Connect(function()
			if target == player then
				clearAllHighlights()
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

local activeAbilityHud, activeAbilityStroke = button(gui, "ActiveAbilityHUD", "")
activeAbilityHud.AnchorPoint = Vector2.new(0, 1)
activeAbilityHud.Position = UDim2.new(0, 18, 1, -118)
activeAbilityHud.Size = UDim2.fromOffset(220, 34)
activeAbilityHud.TextSize = 13
activeAbilityHud.TextTruncate = Enum.TextTruncate.AtEnd
activeAbilityHud.AutoButtonColor = false
activeAbilityHud.Visible = false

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
status.Size = UDim2.new(1, -28, 0, 30)
status.TextWrapped = true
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
	local shouldShow = phase == "Firefight" and active.spinbot == true
	activeAbilityHud.Visible = shouldShow
	if not shouldShow then
		return
	end

	local now = os.clock()
	local remActive = math.max(0, (activeEnds.spinbot or 0) - now)
	local remCd = math.max(0, (cooldownEnds.spinbot or 0) - now)

	if remActive > 0 then
		activeAbilityHud.Text = string.format("SPINBOT ACTIVE  %.1fs", remActive)
		activeAbilityHud.TextColor3 = currentTheme.accentColor
		activeAbilityStroke.Color = currentTheme.accentColor
		activeAbilityStroke.Transparency = 0
		activeAbilityHud.AutoButtonColor = false
	elseif remCd > 0 then
		activeAbilityHud.Text = string.format("SPINBOT CD  %.1fs", remCd)
		activeAbilityHud.TextColor3 = currentTheme.mutedColor
		activeAbilityStroke.Color = currentTheme.borderColor
		activeAbilityStroke.Transparency = 0.45
		activeAbilityHud.AutoButtonColor = false
	else
		activeAbilityHud.Text = string.format("[%s] SPINBOT READY", InputDevice.GetPrompt("Ability1"))
		activeAbilityHud.TextColor3 = currentTheme.accentColor
		activeAbilityStroke.Color = currentTheme.accentColor
		activeAbilityStroke.Transparency = 0.15
		activeAbilityHud.AutoButtonColor = not abilityBusy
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

	activeAbilityHud.BackgroundColor3 = theme.buttonColor
	activeAbilityHud.TextColor3 = theme.accentColor
	activeAbilityStroke.Color = theme.borderColor

	close.BackgroundColor3 = theme.buttonColor
	close.TextColor3 = theme.accentColor
	closeStroke.Color = theme.borderColor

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
		if snapshot.revision < revision then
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

local function tryActivateSpinbot()
	if abilityBusy or player:GetAttribute("AnyMenuOpen") == true or player:GetAttribute("KillcamActive") == true then
		return
	end
	if roundState:GetAttribute("Phase") ~= "Firefight" or active.spinbot ~= true then
		return
	end
	local now = os.clock()
	if (activeEnds.spinbot or 0) > now or (cooldownEnds.spinbot or 0) > now then
		return
	end
	abilityBusy = true
	updateAbilityHud()
	local ok, _, _, result = pcall(function()
		return activateScript:InvokeServer("spinbot")
	end)
	abilityBusy = false
	if ok and typeof(result) == "table" then
		applySnapshot(result)
	end
	updateAbilityHud()
end

abilityCue.OnClientEvent:Connect(function(cue: string)
	if cue == "spinbot" then
		AudioHelper.Play(cue)
	end
end)

toggle.Activated:Connect(togglePanel)
close.Activated:Connect(togglePanel)
activeAbilityHud.Activated:Connect(tryActivateSpinbot)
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
		return
	end
	if not processed and (input.KeyCode == Enum.KeyCode.Q or input.KeyCode == Enum.KeyCode.ButtonL2) then
		tryActivateSpinbot()
	end
end)

local disconnectDeviceChanged = InputDevice.OnDeviceChanged(function()
	updateToggleText()
	updateAbilityHud()
end)

local heartbeatConnection = RunService.Heartbeat:Connect(function(dt: number)
	updateEspPulse(dt)
	updateAbilityHud()
end)

gui.Destroying:Connect(function()
	heartbeatConnection:Disconnect()
	disconnectDeviceChanged()
	clearAllHighlights()
end)

local function updatePhase()
	local phase = roundState:GetAttribute("Phase")
	toggle.Visible = phase == "Prep"
	if phase ~= "Prep" then
		panel.Visible = false
	end
	if phase == "Prep" then
		status.Text = "> Awaiting injection..."
		table.clear(cooldownEnds)
		table.clear(activeEnds)
	elseif phase == "Intermission" then
		table.clear(cooldownEnds)
		table.clear(activeEnds)
	end
	if phase == "Firefight" then
		espCycleTimer = 0
	else
		clearAllHighlights()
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
