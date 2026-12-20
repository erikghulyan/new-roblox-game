--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local CheatsConfig = require(ReplicatedStorage.Shared.CheatsConfig)
local CosmeticsConfig = require(ReplicatedStorage.Shared.CosmeticsConfig)
type Snapshot = CheatsConfig.Snapshot
type ExecutorTheme = CosmeticsConfig.ExecutorTheme

type RowRefs = {
	rowFrame: Frame,
	title: TextLabel,
	price: TextLabel,
	description: TextLabel,
	inject: TextButton,
	injectStroke: UIStroke,
}

local player = Players.LocalPlayer
local roundState = ReplicatedStorage:WaitForChild("RoundState")
local remotes = ReplicatedStorage:WaitForChild("CheatRemotes")
local purchase = remotes:WaitForChild("PurchaseCheat") :: RemoteFunction
local getActive = remotes:WaitForChild("GetActiveCheats") :: RemoteFunction
local changed = remotes:WaitForChild("ActiveCheatsChanged") :: RemoteEvent
local points = player:WaitForChild("leaderstats"):WaitForChild("Points") :: IntValue

local currentTheme: ExecutorTheme = CosmeticsConfig.ExecutorThemesById[CosmeticsConfig.DefaultIds.executorTheme]
local active: { [string]: boolean } = {}
local revision = -1
local busy = false
local highlights: { [Player]: Highlight } = {}
local connections: { [Player]: { RBXScriptConnection } } = {}

local function clearHighlight(target: Player)
	local highlight = highlights[target]
	if highlight then
		highlight:Destroy()
		highlights[target] = nil
	end
end

local function refreshHighlight(target: Player)
	clearHighlight(target)
	local character = target.Character
	if target ~= player and target.Parent == Players and character then
		if active.esp and roundState:GetAttribute("Phase") == "Firefight" then
			local highlight = Instance.new("Highlight")
			highlight.Name = "LocalESP"
			highlight.Adornee = character
			highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
			highlight.FillColor = Color3.fromRGB(255, 43, 66)
			highlight.OutlineColor = Color3.fromRGB(255, 95, 95)
			highlight.FillTransparency = 0.55
			highlight.OutlineTransparency = 0
			highlight.Parent = character
			highlights[target] = highlight
		end
	end
end

local function refreshESP()
	for target in highlights do
		clearHighlight(target)
	end
	for _, target in Players:GetPlayers() do
		refreshHighlight(target)
	end
end

local function watchPlayer(target: Player)
	connections[target] = {
		target.CharacterAdded:Connect(function()
			if target == player then
				refreshESP()
			else
				refreshHighlight(target)
			end
		end),
		target.CharacterRemoving:Connect(function()
			if target == player then
				for other in highlights do
					clearHighlight(other)
				end
			else
				clearHighlight(target)
			end
		end),
	}
	refreshHighlight(target)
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

local toggle, toggleStroke = button(gui, "ToggleExecutor", "[ EXECUTOR ]")
toggle.AnchorPoint = Vector2.new(0, 0)
toggle.Position = UDim2.fromOffset(12, 95)
toggle.Size = UDim2.fromOffset(150, 34)

local panel = Instance.new("Frame")
panel.Name = "ExecutorPanel"
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.55)
panel.Size = UDim2.new(0.94, 0, 0, 340)
panel.BackgroundColor3 = currentTheme.panelColor
panel.BorderSizePixel = 0
panel.Visible = false
panel.Parent = gui
local constraint = Instance.new("UISizeConstraint")
constraint.MaxSize = Vector2.new(480, 340)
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

local balance = label(panel, "Balance", "", 16, currentTheme.accentColor)
balance.Position = UDim2.fromOffset(14, 39)
balance.Size = UDim2.new(1, -28, 0, 22)

local status = label(panel, "Status", "> Awaiting injection...", 14, currentTheme.accentColor)
status.Position = UDim2.new(0, 14, 1, -40)
status.Size = UDim2.new(1, -28, 0, 30)
status.TextWrapped = true
local rows: { [string]: RowRefs } = {}

local function updateRows()
	balance.Text = string.format("BALANCE: %d PTS", points.Value)
	for _, cheat in CheatsConfig.Scripts do
		local rowRefs = rows[cheat.id]
		if rowRefs then
			local inject = rowRefs.inject
			local owned = active[cheat.id] == true
			inject.Text = if owned then "INJECTED" else "INJECT"
			inject.TextColor3 = if owned or points.Value >= cheat.cost
				then currentTheme.accentColor
				else currentTheme.mutedColor
			inject.AutoButtonColor = not owned and not busy
		end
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
	status.TextColor3 = theme.accentColor

	toggle.BackgroundColor3 = theme.buttonColor
	toggle.TextColor3 = theme.accentColor
	toggleStroke.Color = theme.borderColor

	close.BackgroundColor3 = theme.buttonColor
	close.TextColor3 = theme.accentColor
	closeStroke.Color = theme.borderColor

	for _, rowRefs in rows do
		rowRefs.rowFrame.BackgroundColor3 = theme.rowColor
		rowRefs.title.TextColor3 = theme.accentColor
		rowRefs.price.TextColor3 = theme.accentColor
		rowRefs.description.TextColor3 = theme.mutedColor
		rowRefs.inject.BackgroundColor3 = theme.buttonColor
		rowRefs.injectStroke.Color = theme.borderColor
	end

	updateRows()
end

local function applySnapshot(snapshot: Snapshot)
	if snapshot.revision < revision then
		return
	end
	revision = snapshot.revision
	active = snapshot.active
	updateRows()
	refreshESP()
end

for index, cheat in CheatsConfig.Scripts do
	local rowFrame = Instance.new("Frame")
	rowFrame.Name = cheat.id
	rowFrame.Position = UDim2.fromOffset(12, 68 + (index - 1) * 76)
	rowFrame.Size = UDim2.new(1, -24, 0, 69)
	rowFrame.BackgroundColor3 = currentTheme.rowColor
	rowFrame.BorderSizePixel = 0
	rowFrame.Parent = panel
	local title = label(rowFrame, "ScriptName", cheat.displayName, 16, currentTheme.accentColor)
	title.Position = UDim2.fromOffset(9, 4)
	title.Size = UDim2.new(1, -120, 0, 21)
	local price = label(rowFrame, "Cost", string.format("%d PTS", cheat.cost), 14, currentTheme.accentColor)
	price.Position = UDim2.fromOffset(9, 25)
	price.Size = UDim2.new(1, -120, 0, 17)
	local description = label(rowFrame, "Description", cheat.description, 12, currentTheme.mutedColor)
	description.Position = UDim2.fromOffset(9, 43)
	description.Size = UDim2.new(1, -115, 0, 22)
	description.TextWrapped = true
	local inject, injectStroke = button(rowFrame, "Inject", "INJECT")
	inject.Position = UDim2.new(1, -101, 0.5, -17)
	inject.Size = UDim2.fromOffset(92, 34)
	rows[cheat.id] = {
		rowFrame = rowFrame,
		title = title,
		price = price,
		description = description,
		inject = inject,
		injectStroke = injectStroke,
	}
	inject.Activated:Connect(function()
		if busy or active[cheat.id] or roundState:GetAttribute("Phase") ~= "Prep" then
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
			status.Text = (if accepted then "> OK: " else "> ERR: ") .. message
		else
			status.Text = "> ERR: Connection failed. Retry."
		end
		updateRows()
	end)
end

local function togglePanel()
	if roundState:GetAttribute("Phase") == "Prep" then
		panel.Visible = not panel.Visible
	end
end

toggle.Activated:Connect(togglePanel)
close.Activated:Connect(togglePanel)
UserInputService.InputBegan:Connect(function(input, processed)
	if not processed and input.KeyCode == Enum.KeyCode.RightShift then
		togglePanel()
	end
end)

local function updatePhase()
	local phase = roundState:GetAttribute("Phase")
	toggle.Visible = phase == "Prep"
	if phase ~= "Prep" then
		panel.Visible = false
	end
	if phase == "Prep" then
		status.Text = "> Awaiting injection..."
	end
	refreshESP()
end

changed.OnClientEvent:Connect(applySnapshot)
points:GetPropertyChangedSignal("Value"):Connect(updateRows)
roundState:GetAttributeChangedSignal("Phase"):Connect(updatePhase)
player:GetAttributeChangedSignal(CosmeticsConfig.AttributeNames.executorTheme):Connect(applyTheme)
applyTheme()
updatePhase()
gui.Parent = player:WaitForChild("PlayerGui")

local ok, result = pcall(function()
	return getActive:InvokeServer()
end)
if ok then
	applySnapshot(result)
end
