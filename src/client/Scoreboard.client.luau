--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local InputDevice = require(ReplicatedStorage.Shared.InputDevice)
local UITheme = require(ReplicatedStorage.Shared.UITheme)
local CosmeticsConfig = require(ReplicatedStorage.Shared.CosmeticsConfig)
local Colors = UITheme.Colors
local Fonts = UITheme.Fonts
local Radii = UITheme.Radii

type ScoreEntry = {
	player: Player,
	userId: number,
	name: string,
	kills: number,
	deaths: number,
	coins: number,
	bans: number,
}

type ColumnDef = {
	name: string,
	header: string,
	xScale: number,
	wScale: number,
	align: Enum.TextXAlignment,
}

type PlayerWatch = {
	connections: { RBXScriptConnection },
	leaderstatsChildConn: RBXScriptConnection?,
	leaderstatsChildRemovedConn: RBXScriptConnection?,
	coinsValueConn: RBXScriptConnection?,
	currentLeaderstats: Instance?,
	currentCoins: Instance?,
}

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui")
local playerScripts = localPlayer:WaitForChild("PlayerScripts")

local COLUMNS: { ColumnDef } = {
	{ name = "Player", header = "PLAYER", xScale = 0.00, wScale = 0.44, align = Enum.TextXAlignment.Left },
	{ name = "Kills", header = "KILLS", xScale = 0.44, wScale = 0.13, align = Enum.TextXAlignment.Center },
	{ name = "Deaths", header = "DEATHS", xScale = 0.57, wScale = 0.13, align = Enum.TextXAlignment.Center },
	{ name = "Coins", header = "COINS", xScale = 0.70, wScale = 0.17, align = Enum.TextXAlignment.Center },
	{ name = "Bans", header = "BANS", xScale = 0.87, wScale = 0.13, align = Enum.TextXAlignment.Center },
}

local ROW_HEIGHT = 34
local ROW_PADDING = 4

local function readFiniteInt(value: unknown, defaultValue: number): number
	if typeof(value) == "number" and value == value and math.abs(value) < math.huge then
		return math.max(0, math.floor(value))
	end
	return defaultValue
end

local function formatCoins(amount: number): string
	local rounded = math.max(0, math.floor(amount))
	local raw = tostring(rounded)
	local reversed = string.reverse(raw):gsub("(%d%d%d)", "%1,"):gsub(",$", "")
	return string.reverse(reversed)
end

local function readPlayerCoins(player: Player): number
	local leaderstats = player:FindFirstChild("leaderstats")
	if not leaderstats then
		return 0
	end
	local coins = leaderstats:FindFirstChild("Coins")
	if coins and (coins:IsA("IntValue") or coins:IsA("NumberValue")) then
		return readFiniteInt(coins.Value, 0)
	end
	return 0
end

local function getRoundStateInfo(): (number, number, string)
	local roundState = ReplicatedStorage:FindFirstChild("RoundState")
	if not roundState then
		return 1, 5, "Intermission"
	end
	local roundNumber = readFiniteInt(roundState:GetAttribute("RoundNumber"), 1)
	local roundsPerMatch = math.max(1, readFiniteInt(roundState:GetAttribute("RoundsPerMatch"), 5))
	local rawPhase = roundState:GetAttribute("Phase")
	local phase = if typeof(rawPhase) == "string" and #rawPhase > 0 then rawPhase else "Intermission"
	return roundNumber, roundsPerMatch, phase
end

-- Build ScreenGui
local gui = Instance.new("ScreenGui")
gui.Name = "ScoreboardHUD"
gui.ResetOnSpawn = false
gui.DisplayOrder = 18
gui.Enabled = false

local backdrop = Instance.new("Frame")
backdrop.Name = "Backdrop"
backdrop.Size = UDim2.fromScale(1, 1)
backdrop.BackgroundColor3 = Colors.BgPrimary
backdrop.BackgroundTransparency = 0.65
backdrop.BorderSizePixel = 0
backdrop.Active = false
backdrop.Parent = gui

local panel = Instance.new("Frame")
panel.Name = "ScoreboardPanel"
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.48)
panel.Size = UDim2.new(0.88, 0, 0, 420)
panel.BackgroundColor3 = Colors.BgPrimary
panel.BackgroundTransparency = 0.04
panel.BorderSizePixel = 0
panel.Parent = backdrop

local panelConstraints = Instance.new("UISizeConstraint")
panelConstraints.MinSize = Vector2.new(380, 220)
panelConstraints.MaxSize = Vector2.new(720, 490)
panelConstraints.Parent = panel

UITheme.ApplyCorner(panel, Radii.Lg)
UITheme.ApplyStroke(panel, Colors.BorderHighlight, 1.5, 0.15)

local topAccent = Instance.new("Frame")
topAccent.Name = "TopAccent"
topAccent.Position = UDim2.fromOffset(14, 0)
topAccent.Size = UDim2.new(1, -28, 0, 2)
topAccent.BackgroundColor3 = Colors.AccentGold
topAccent.BorderSizePixel = 0
topAccent.Parent = panel

local headerFrame = Instance.new("Frame")
headerFrame.Name = "Header"
headerFrame.Position = UDim2.fromOffset(20, 14)
headerFrame.Size = UDim2.new(1, -40, 0, 50)
headerFrame.BackgroundTransparency = 1
headerFrame.Parent = panel

local titleLabel = UITheme.CreateLabel({
	parent = headerFrame,
	name = "Title",
	text = "HACKUSATION  —  SCOREBOARD",
	font = Fonts.Heading,
	textSize = 22,
	color = Colors.TextPrimary,
	xAlign = Enum.TextXAlignment.Left,
	yAlign = Enum.TextYAlignment.Center,
	position = UDim2.fromOffset(0, 0),
	size = UDim2.new(1, -110, 0, 28),
})
titleLabel.TextTruncate = Enum.TextTruncate.AtEnd

local subtitleLabel = UITheme.CreateLabel({
	parent = headerFrame,
	name = "Subtitle",
	text = "ROUND 1 / 5  •  INTERMISSION",
	font = Fonts.Body,
	textSize = 13,
	color = Colors.AccentGold,
	xAlign = Enum.TextXAlignment.Left,
	yAlign = Enum.TextYAlignment.Center,
	position = UDim2.fromOffset(0, 28),
	size = UDim2.new(1, -110, 0, 20),
})
subtitleLabel.TextTruncate = Enum.TextTruncate.AtEnd

local playerCountLabel = UITheme.CreateLabel({
	parent = headerFrame,
	name = "PlayerCount",
	text = "0 PLAYERS",
	font = Fonts.Body,
	textSize = 12,
	color = Colors.TextMuted,
	xAlign = Enum.TextXAlignment.Right,
	yAlign = Enum.TextYAlignment.Center,
	position = UDim2.new(1, -110, 0, 4),
	size = UDim2.fromOffset(110, 22),
})

local hintLabel = UITheme.CreateLabel({
	parent = headerFrame,
	name = "Hint",
	text = "HOLD [TAB]",
	font = Fonts.Mono,
	textSize = 11,
	color = Colors.TextMuted,
	xAlign = Enum.TextXAlignment.Right,
	yAlign = Enum.TextYAlignment.Center,
	position = UDim2.new(1, -110, 0, 28),
	size = UDim2.fromOffset(110, 20),
})
hintLabel.TextTransparency = 0.2

local headerDivider = Instance.new("Frame")
headerDivider.Name = "Divider"
headerDivider.Position = UDim2.fromOffset(20, 68)
headerDivider.Size = UDim2.new(1, -40, 0, 1)
headerDivider.BackgroundColor3 = Colors.Border
headerDivider.BorderSizePixel = 0
headerDivider.Parent = panel

local colHeaderRow = Instance.new("Frame")
colHeaderRow.Name = "ColumnHeaders"
colHeaderRow.Position = UDim2.fromOffset(20, 76)
colHeaderRow.Size = UDim2.new(1, -46, 0, 26)
colHeaderRow.BackgroundColor3 = Colors.BgElevated
colHeaderRow.BorderSizePixel = 0
colHeaderRow.Parent = panel
UITheme.ApplyCorner(colHeaderRow, Radii.Sm)

local colHeaderPadding = Instance.new("UIPadding")
colHeaderPadding.PaddingLeft = UDim.new(0, 12)
colHeaderPadding.PaddingRight = UDim.new(0, 12)
colHeaderPadding.Parent = colHeaderRow

for _, col in COLUMNS do
	UITheme.CreateLabel({
		parent = colHeaderRow,
		name = col.name .. "Header",
		text = col.header,
		font = Fonts.Heading,
		textSize = 11,
		color = Colors.TextMuted,
		xAlign = col.align,
		yAlign = Enum.TextYAlignment.Center,
		position = UDim2.fromScale(col.xScale, 0),
		size = UDim2.fromScale(col.wScale, 1),
	})
end

local rowsScroll = Instance.new("ScrollingFrame")
rowsScroll.Name = "Rows"
rowsScroll.Position = UDim2.fromOffset(20, 108)
rowsScroll.Size = UDim2.new(1, -40, 1, -124)
rowsScroll.BackgroundTransparency = 1
rowsScroll.BorderSizePixel = 0
rowsScroll.ScrollBarThickness = 4
rowsScroll.ScrollBarImageColor3 = Colors.BorderHighlight
rowsScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
rowsScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
rowsScroll.Parent = panel

local rowsLayout = Instance.new("UIListLayout")
rowsLayout.Name = "RowLayout"
rowsLayout.SortOrder = Enum.SortOrder.LayoutOrder
rowsLayout.Padding = UDim.new(0, ROW_PADDING)
rowsLayout.Parent = rowsScroll

local rowsContainerPadding = Instance.new("UIPadding")
rowsContainerPadding.PaddingRight = UDim.new(0, 6)
rowsContainerPadding.PaddingTop = UDim.new(0, 2)
rowsContainerPadding.PaddingBottom = UDim.new(0, 2)
rowsContainerPadding.Parent = rowsScroll

local function clearRows()
	for _, child in rowsScroll:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function updateSubtitle()
	local roundNumber, roundsPerMatch, phase = getRoundStateInfo()
	local roundState = ReplicatedStorage:FindFirstChild("RoundState")
	subtitleLabel.Text = string.format("ROUND %d / %d  •  %s", roundNumber, roundsPerMatch, string.upper(phase))
	if roundState and roundState:GetAttribute("GameMode") == "Team5v5" then
		subtitleLabel.Text = string.format(
			"ROUND %d/%d | RED %d - BLUE %d | %s",
			roundNumber,
			roundsPerMatch,
			readFiniteInt(roundState:GetAttribute("RedKills"), 0),
			readFiniteInt(roundState:GetAttribute("BlueKills"), 0),
			string.upper(phase)
		)
	end
end

local function renderScoreboard()
	updateSubtitle()
	clearRows()
	local roundState = ReplicatedStorage:FindFirstChild("RoundState")

	local entries: { ScoreEntry } = {}
	for _, player in Players:GetPlayers() do
		local equippedTitle = player:GetAttribute(CosmeticsConfig.AttributeNames.title)
		local title = if typeof(equippedTitle) == "string"
			then CosmeticsConfig.ItemsByCategoryAndId.title[equippedTitle]
			else nil
		local side = player:GetAttribute("MatchTeam")
		local prefix = if roundState
				and roundState:GetAttribute("GameMode") == "Team5v5"
				and typeof(side) == "string"
			then "[" .. string.upper(side) .. "] "
			else ""
		table.insert(entries, {
			player = player,
			userId = player.UserId,
			name = prefix .. player.Name .. (if title and title.id ~= CosmeticsConfig.DefaultIds.title
				then " | " .. title.displayName
				else ""),
			kills = readFiniteInt(player:GetAttribute("MatchKills"), 0),
			deaths = readFiniteInt(player:GetAttribute("MatchDeaths"), 0),
			coins = readPlayerCoins(player),
			bans = readFiniteInt(player:GetAttribute("TimesBanned"), 0),
		})
	end

	table.sort(entries, function(a: ScoreEntry, b: ScoreEntry): boolean
		if a.kills ~= b.kills then
			return a.kills > b.kills
		end
		if a.coins ~= b.coins then
			return a.coins > b.coins
		end
		return a.name < b.name
	end)

	playerCountLabel.Text = if #entries == 1 then "1 PLAYER" else string.format("%d PLAYERS", #entries)

	for index, entry in entries do
		local isLocal = entry.userId == localPlayer.UserId

		local row = Instance.new("Frame")
		row.Name = "Row_" .. tostring(entry.userId)
		row.LayoutOrder = index
		row.Size = UDim2.new(1, 0, 0, ROW_HEIGHT)
		row.BackgroundColor3 = if isLocal
			then Colors.BgElevated
			elseif index % 2 == 0 then Colors.BgRowAlt
			else Colors.BgRow
		row.BorderSizePixel = 0
		row.Parent = rowsScroll

		UITheme.ApplyCorner(row, Radii.Sm)
		if isLocal then
			UITheme.ApplyStroke(row, Colors.AccentGold, 1.25, 0.2)
		else
			UITheme.ApplyStroke(row, Colors.Border, 1, 0.65)
		end

		local rowPadding = Instance.new("UIPadding")
		rowPadding.PaddingLeft = UDim.new(0, 12)
		rowPadding.PaddingRight = UDim.new(0, 12)
		rowPadding.Parent = row

		local values: { string } = {
			entry.name,
			tostring(entry.kills),
			tostring(entry.deaths),
			formatCoins(entry.coins),
			tostring(entry.bans),
		}

		for colIndex, col in COLUMNS do
			local textColor = Colors.TextPrimary
			local font = Fonts.Body
			if colIndex == 1 or colIndex == 2 then
				font = Fonts.Heading
				textColor = if isLocal then Colors.AccentGold else Colors.TextPrimary
			elseif colIndex == 3 then
				textColor = Colors.TextSecondary
			elseif colIndex == 4 then
				font = Fonts.Heading
				textColor = Colors.AccentGreen
			elseif colIndex == 5 then
				textColor = if entry.bans > 0 then Colors.AccentRed else Colors.TextMuted
			end

			local cell = UITheme.CreateLabel({
				parent = row,
				name = col.name,
				text = values[colIndex],
				font = font,
				textSize = 13,
				color = textColor,
				xAlign = col.align,
				yAlign = Enum.TextYAlignment.Center,
				position = UDim2.fromScale(col.xScale, 0),
				size = UDim2.fromScale(col.wScale, 1),
			})
			cell.TextTruncate = Enum.TextTruncate.AtEnd
		end
	end
end

local isOpen = false
local refreshQueued = false

local function requestRefresh()
	if not isOpen or refreshQueued then
		return
	end
	refreshQueued = true
	task.defer(function()
		refreshQueued = false
		if isOpen then
			renderScoreboard()
		end
	end)
end

local function setOpen(open: boolean)
	if isOpen == open then
		return
	end
	isOpen = open
	gui.Enabled = open
	if open then
		renderScoreboard()
	end
end

-- Per-player dynamic tracking (only safe public stats)
local playerWatches: { [Player]: PlayerWatch } = {}

local function disconnectCoins(watch: PlayerWatch)
	if watch.coinsValueConn then
		watch.coinsValueConn:Disconnect()
		watch.coinsValueConn = nil
	end
	watch.currentCoins = nil
end

local function disconnectLeaderstats(watch: PlayerWatch)
	disconnectCoins(watch)
	if watch.leaderstatsChildConn then
		watch.leaderstatsChildConn:Disconnect()
		watch.leaderstatsChildConn = nil
	end
	if watch.leaderstatsChildRemovedConn then
		watch.leaderstatsChildRemovedConn:Disconnect()
		watch.leaderstatsChildRemovedConn = nil
	end
	watch.currentLeaderstats = nil
end

local function bindCoins(watch: PlayerWatch, coinsInstance: Instance)
	if not (coinsInstance:IsA("IntValue") or coinsInstance:IsA("NumberValue")) then
		return
	end
	if watch.currentCoins == coinsInstance then
		return
	end
	disconnectCoins(watch)
	watch.currentCoins = coinsInstance
	watch.coinsValueConn = coinsInstance:GetPropertyChangedSignal("Value"):Connect(requestRefresh)
	requestRefresh()
end

local function bindLeaderstats(watch: PlayerWatch, leaderstats: Instance)
	if watch.currentLeaderstats == leaderstats then
		return
	end
	disconnectLeaderstats(watch)
	watch.currentLeaderstats = leaderstats

	local existingCoins = leaderstats:FindFirstChild("Coins")
	if existingCoins then
		bindCoins(watch, existingCoins)
	end

	watch.leaderstatsChildConn = leaderstats.ChildAdded:Connect(function(child: Instance)
		if child.Name == "Coins" then
			bindCoins(watch, child)
		end
	end)
	watch.leaderstatsChildRemovedConn = leaderstats.ChildRemoved:Connect(function(child: Instance)
		if child == watch.currentCoins then
			disconnectCoins(watch)
			requestRefresh()
		end
	end)
end

local function watchPlayer(player: Player)
	if playerWatches[player] then
		return
	end

	local watch: PlayerWatch = {
		connections = {},
		leaderstatsChildConn = nil,
		leaderstatsChildRemovedConn = nil,
		coinsValueConn = nil,
		currentLeaderstats = nil,
		currentCoins = nil,
	}
	playerWatches[player] = watch

	table.insert(watch.connections, player:GetAttributeChangedSignal("MatchKills"):Connect(requestRefresh))
	table.insert(watch.connections, player:GetAttributeChangedSignal("MatchDeaths"):Connect(requestRefresh))
	table.insert(watch.connections, player:GetAttributeChangedSignal("TimesBanned"):Connect(requestRefresh))
	table.insert(watch.connections, player:GetAttributeChangedSignal("MatchTeam"):Connect(requestRefresh))
	table.insert(
		watch.connections,
		player:GetAttributeChangedSignal(CosmeticsConfig.AttributeNames.title):Connect(requestRefresh)
	)

	local existingLeaderstats = player:FindFirstChild("leaderstats")
	if existingLeaderstats then
		bindLeaderstats(watch, existingLeaderstats)
	end

	table.insert(
		watch.connections,
		player.ChildAdded:Connect(function(child: Instance)
			if child.Name == "leaderstats" then
				bindLeaderstats(watch, child)
			end
		end)
	)
	table.insert(
		watch.connections,
		player.ChildRemoved:Connect(function(child: Instance)
			if child == watch.currentLeaderstats then
				disconnectLeaderstats(watch)
				requestRefresh()
			end
		end)
	)
end

local function unwatchPlayer(player: Player)
	local watch = playerWatches[player]
	if not watch then
		return
	end
	disconnectLeaderstats(watch)
	for _, conn in watch.connections do
		conn:Disconnect()
	end
	table.clear(watch.connections)
	playerWatches[player] = nil
end

for _, player in Players:GetPlayers() do
	watchPlayer(player)
end

Players.PlayerAdded:Connect(function(player: Player)
	watchPlayer(player)
	requestRefresh()
end)

Players.PlayerRemoving:Connect(function(player: Player)
	unwatchPlayer(player)
	requestRefresh()
end)

-- Watch RoundState attributes without blocking initial setup
local roundStateConnections: { RBXScriptConnection } = {}
local function hookRoundState(roundState: Instance)
	for _, conn in roundStateConnections do
		conn:Disconnect()
	end
	table.clear(roundStateConnections)

	table.insert(roundStateConnections, roundState:GetAttributeChangedSignal("RoundNumber"):Connect(requestRefresh))
	table.insert(roundStateConnections, roundState:GetAttributeChangedSignal("RoundsPerMatch"):Connect(requestRefresh))
	table.insert(roundStateConnections, roundState:GetAttributeChangedSignal("Phase"):Connect(requestRefresh))
	for _, attribute in { "GameMode", "RedKills", "BlueKills", "RedRounds", "BlueRounds" } do
		table.insert(roundStateConnections, roundState:GetAttributeChangedSignal(attribute):Connect(requestRefresh))
	end
	requestRefresh()
end

local existingRoundState = ReplicatedStorage:FindFirstChild("RoundState")
if existingRoundState then
	hookRoundState(existingRoundState)
end
ReplicatedStorage.ChildAdded:Connect(function(child: Instance)
	if child.Name == "RoundState" then
		hookRoundState(child)
	end
end)

-- InputContext for holding Tab
local scoreboardContext = Instance.new("InputContext")
scoreboardContext.Name = "ScoreboardInputs"
scoreboardContext.Priority = 2300
scoreboardContext.Sink = false
scoreboardContext.Enabled = true
scoreboardContext.Parent = playerScripts

local toggleAction = Instance.new("InputAction")
toggleAction.Name = "ToggleScoreboard"
toggleAction.Type = Enum.InputActionType.Bool
toggleAction.Parent = scoreboardContext

local tabBinding = Instance.new("InputBinding")
tabBinding.KeyCode = Enum.KeyCode.Tab
tabBinding.Parent = toggleAction

InputDevice.BindGamepad(toggleAction, Enum.KeyCode.ButtonSelect)

local function updateHint()
	local device = InputDevice.GetDevice()
	local prompt = InputDevice.GetPrompt("Scoreboard")
	hintLabel.Text = if device == "Touch" then prompt else string.format("HOLD [%s]", prompt)
end

updateHint()
InputDevice.OnDeviceChanged(function()
	updateHint()
end)

toggleAction.Pressed:Connect(function()
	if UserInputService:GetFocusedTextBox() ~= nil then
		return
	end
	setOpen(true)
end)

toggleAction.Released:Connect(function()
	setOpen(false)
end)

UserInputService.WindowFocusReleased:Connect(function()
	setOpen(false)
end)

gui.Parent = playerGui
