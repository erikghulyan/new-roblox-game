--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UITheme = require(ReplicatedStorage.Shared.UITheme)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local roundState = ReplicatedStorage:WaitForChild("RoundState")
local matchRemotes = ReplicatedStorage:WaitForChild("MatchRemotes")
local matchSummaryEvent = matchRemotes:WaitForChild("MatchSummaryEvent") :: RemoteEvent

type AwardEntry = {
	userId: number,
	name: string,
	value: number,
}

type StandingEntry = {
	userId: number,
	name: string,
	kills: number,
	deaths: number,
	timesBanned: number,
	coins: number,
}

type AwardCardWidgets = {
	frame: Frame,
	stroke: UIStroke,
	nameLabel: TextLabel,
	statLabel: TextLabel,
	accent: Color3,
}

local function formatCoins(amount: number): string
	local rounded = math.max(0, math.floor(amount))
	local raw = tostring(rounded)
	local reversed = string.reverse(raw):gsub("(%d%d%d)", "%1,"):gsub(",$", "")
	return string.reverse(reversed)
end

local Colors = UITheme.Colors
local Fonts = UITheme.Fonts
local Radii = UITheme.Radii

local gui = Instance.new("ScreenGui")
gui.Name = "MatchSummaryHUD"
gui.ResetOnSpawn = false
gui.DisplayOrder = 16
gui.Enabled = false

local panel = Instance.new("Frame")
panel.Name = "MatchSummaryPanel"
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.Size = UDim2.new(0.92, 0, 0, 440)
panel.BackgroundColor3 = Colors.BgPrimary
panel.BackgroundTransparency = 0.04
panel.BorderSizePixel = 0
panel.Parent = gui

local panelScale = Instance.new("UIScale")
panelScale.Parent = panel

local function resizePanel()
	local viewport = gui.AbsoluteSize
	if viewport.X <= 0 or viewport.Y <= 0 then
		return
	end
	local scale = math.min(1, viewport.Y * 0.94 / 440)
	panelScale.Scale = scale
	panel.Size = UDim2.fromOffset(math.min(640, viewport.X * 0.92 / scale), 440)
end

UITheme.ApplyCorner(panel, Radii.Lg)
UITheme.ApplyStroke(panel, Colors.Border, 1.5)

local function makeLabel(
	parent: Instance,
	name: string,
	text: string,
	font: Enum.Font,
	size: number,
	color: Color3,
	alignX: Enum.TextXAlignment?
): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.Text = text
	label.BackgroundTransparency = 1
	label.Font = font
	label.TextSize = size
	label.TextColor3 = color
	label.TextXAlignment = if alignX ~= nil then alignX else Enum.TextXAlignment.Left
	label.Parent = parent
	return label
end

local titleLabel =
	makeLabel(panel, "Title", "MATCH 1 COMPLETE", Fonts.Heading, 22, Colors.TextPrimary, Enum.TextXAlignment.Center)
titleLabel.Position = UDim2.fromOffset(16, 14)
titleLabel.Size = UDim2.new(1, -32, 0, 26)
titleLabel.TextScaled = true
local titleSize = Instance.new("UITextSizeConstraint")
titleSize.MinTextSize = 12
titleSize.MaxTextSize = 22
titleSize.Parent = titleLabel

local earningsLabel = makeLabel(
	panel,
	"Earnings",
	"BANKED TO LOBBY: +0 LOBBY COINS",
	Fonts.Heading,
	13,
	Colors.AccentGreen,
	Enum.TextXAlignment.Center
)
earningsLabel.Position = UDim2.fromOffset(16, 42)
earningsLabel.Size = UDim2.new(1, -32, 0, 18)

local awardsContainer = Instance.new("Frame")
awardsContainer.Name = "Awards"
awardsContainer.Position = UDim2.fromOffset(16, 72)
awardsContainer.Size = UDim2.new(1, -32, 0, 104)
awardsContainer.BackgroundTransparency = 1
awardsContainer.Parent = panel

local function createAwardCard(index: number, title: string, accent: Color3): AwardCardWidgets
	local card = Instance.new("Frame")
	card.Name = "AwardCard" .. tostring(index)
	card.Position = UDim2.new((index - 1) / 3, (index - 1) * 3, 0, 0)
	card.Size = UDim2.new(1 / 3, -6, 1, 0)
	card.BackgroundColor3 = Colors.BgRow
	card.BorderSizePixel = 0
	card.Parent = awardsContainer

	UITheme.ApplyCorner(card, Radii.Md)
	local stroke = UITheme.ApplyStroke(card, Colors.Border, 1)

	local bar = Instance.new("Frame")
	bar.Name = "AccentBar"
	bar.Position = UDim2.fromOffset(0, 0)
	bar.Size = UDim2.new(1, 0, 0, 4)
	bar.BackgroundColor3 = accent
	bar.BorderSizePixel = 0
	bar.Parent = card

	UITheme.ApplyCorner(bar, 4)

	local cardTitle = makeLabel(card, "AwardTitle", title, Fonts.Heading, 11, accent, Enum.TextXAlignment.Center)
	cardTitle.Position = UDim2.fromOffset(8, 14)
	cardTitle.Size = UDim2.new(1, -16, 0, 18)

	local nameLabel =
		makeLabel(card, "WinnerName", "NONE", Fonts.Heading, 15, Colors.TextMuted, Enum.TextXAlignment.Center)
	nameLabel.Position = UDim2.fromOffset(8, 40)
	nameLabel.Size = UDim2.new(1, -16, 0, 24)
	nameLabel.TextTruncate = Enum.TextTruncate.AtEnd

	local statLabel = makeLabel(card, "Stat", "--", Fonts.Body, 12, Colors.TextMuted, Enum.TextXAlignment.Center)
	statLabel.Position = UDim2.fromOffset(8, 68)
	statLabel.Size = UDim2.new(1, -16, 0, 20)

	return {
		frame = card,
		stroke = stroke,
		nameLabel = nameLabel,
		statLabel = statLabel,
		accent = accent,
	}
end

local topFraggerCard = createAwardCard(1, "TOP FRAGGER", Colors.AccentGold)
local gaslighterCard = createAwardCard(2, "MASTER GASLIGHTER", Colors.AccentPurple)
local detectiveCard = createAwardCard(3, "TOP DETECTIVE", Colors.AccentBlue)

local standingsHeader = Instance.new("Frame")
standingsHeader.Name = "StandingsHeader"
standingsHeader.Position = UDim2.fromOffset(16, 188)
standingsHeader.Size = UDim2.new(1, -32, 0, 26)
standingsHeader.BackgroundColor3 = Colors.BgElevated
standingsHeader.BorderSizePixel = 0
standingsHeader.Parent = panel

UITheme.ApplyCorner(standingsHeader, Radii.Sm)

type ColumnDef = {
	name: string,
	xScale: number,
	wScale: number,
	align: Enum.TextXAlignment,
}

local columns: { ColumnDef } = {
	{ name = "RANK", xScale = 0.02, wScale = 0.10, align = Enum.TextXAlignment.Center },
	{ name = "PLAYER", xScale = 0.13, wScale = 0.35, align = Enum.TextXAlignment.Left },
	{ name = "KILLS", xScale = 0.49, wScale = 0.12, align = Enum.TextXAlignment.Center },
	{ name = "DEATHS", xScale = 0.62, wScale = 0.12, align = Enum.TextXAlignment.Center },
	{ name = "BANS", xScale = 0.75, wScale = 0.10, align = Enum.TextXAlignment.Center },
	{ name = "COINS", xScale = 0.86, wScale = 0.12, align = Enum.TextXAlignment.Right },
}

for _, col in columns do
	local colLabel = makeLabel(standingsHeader, col.name, col.name, Fonts.Heading, 11, Colors.TextMuted, col.align)
	colLabel.Position = UDim2.fromScale(col.xScale, 0)
	colLabel.Size = UDim2.fromScale(col.wScale, 1)
end

local standingsScroll = Instance.new("ScrollingFrame")
standingsScroll.Name = "StandingsList"
standingsScroll.Position = UDim2.fromOffset(16, 220)
standingsScroll.Size = UDim2.new(1, -32, 0, 204)
standingsScroll.BackgroundTransparency = 1
standingsScroll.BorderSizePixel = 0
standingsScroll.ScrollBarThickness = 4
standingsScroll.ScrollBarImageColor3 = Colors.Border
standingsScroll.CanvasSize = UDim2.fromOffset(0, 0)
standingsScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
standingsScroll.Parent = panel

local listLayout = Instance.new("UIListLayout")
listLayout.FillDirection = Enum.FillDirection.Vertical
listLayout.SortOrder = Enum.SortOrder.LayoutOrder
listLayout.Padding = UDim.new(0, 4)
listLayout.Parent = standingsScroll

local function isFiniteNumber(value: unknown): boolean
	return typeof(value) == "number" and value == value and math.abs(value) < math.huge
end

local function parseAward(raw: unknown): AwardEntry?
	if typeof(raw) ~= "table" then
		return nil
	end
	local tbl = raw :: { [string]: unknown }
	if typeof(tbl.name) ~= "string" or not isFiniteNumber(tbl.value) then
		return nil
	end
	local userId = if isFiniteNumber(tbl.userId) then math.floor(tbl.userId :: number) else 0
	return {
		userId = userId,
		name = tbl.name,
		value = math.max(0, math.floor(tbl.value :: number)),
	}
end

local function parseStandings(raw: unknown): { StandingEntry }
	local parsed: { StandingEntry } = {}
	if typeof(raw) ~= "table" then
		return parsed
	end
	for _, item in raw :: { unknown } do
		if typeof(item) ~= "table" then
			continue
		end
		local row = item :: { [string]: unknown }
		if typeof(row.name) ~= "string" then
			continue
		end
		table.insert(parsed, {
			userId = if isFiniteNumber(row.userId) then math.floor(row.userId :: number) else 0,
			name = row.name,
			kills = if isFiniteNumber(row.kills) then math.max(0, math.floor(row.kills :: number)) else 0,
			deaths = if isFiniteNumber(row.deaths) then math.max(0, math.floor(row.deaths :: number)) else 0,
			timesBanned = if isFiniteNumber(row.timesBanned)
				then math.max(0, math.floor(row.timesBanned :: number))
				else 0,
			coins = if isFiniteNumber(row.coins) then math.max(0, math.floor(row.coins :: number)) else 0,
		})
	end
	return parsed
end

local function applyAwardCard(card: AwardCardWidgets, award: AwardEntry?, singular: string, plural: string)
	if award == nil then
		card.stroke.Color = Colors.Border
		card.nameLabel.Text = "NONE"
		card.nameLabel.TextColor3 = Colors.TextMuted
		card.statLabel.Text = "--"
		card.statLabel.TextColor3 = Colors.TextMuted
		return
	end

	card.stroke.Color = card.accent
	card.nameLabel.Text = award.name
	card.nameLabel.TextColor3 = Colors.TextPrimary
	card.statLabel.Text = string.format("%d %s", award.value, if award.value == 1 then singular else plural)
	card.statLabel.TextColor3 = card.accent
end

local function clearStandings()
	for _, child in standingsScroll:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function populateStandings(standings: { StandingEntry })
	clearStandings()
	for rank, entry in standings do
		local isLocal = entry.userId == player.UserId
		local row = Instance.new("Frame")
		row.Name = "StandingRow" .. tostring(rank)
		row.LayoutOrder = rank
		row.Size = UDim2.new(1, -6, 0, 30)
		row.BackgroundColor3 = if isLocal then Colors.TabActiveBg else Colors.BgRow
		row.BorderSizePixel = 0
		row.Parent = standingsScroll

		UITheme.ApplyCorner(row, Radii.Sm)

		if isLocal then
			UITheme.ApplyStroke(row, Colors.AccentGold, 1)
		end

		local values: { string } = {
			string.format("#%d", rank),
			entry.name,
			tostring(entry.kills),
			tostring(entry.deaths),
			tostring(entry.timesBanned),
			formatCoins(entry.coins),
		}

		for colIndex, col in columns do
			local textColor = Colors.TextPrimary
			if (colIndex == 1 and rank == 1) or (colIndex == 2 and isLocal) then
				textColor = Colors.AccentGold
			elseif colIndex == 6 then
				textColor = Colors.AccentGreen
			elseif colIndex == 4 then
				textColor = Colors.TextMuted
			end

			local cell = makeLabel(
				row,
				col.name,
				values[colIndex],
				if colIndex <= 2 or colIndex == 6 then Fonts.Heading else Fonts.Body,
				12,
				textColor,
				col.align
			)
			cell.Position = UDim2.fromScale(col.xScale, 0)
			cell.Size = UDim2.fromScale(col.wScale, 1)
			cell.TextTruncate = Enum.TextTruncate.AtEnd
		end
	end
end

local function applyPayload(payload: unknown)
	if typeof(payload) ~= "table" then
		return
	end
	local raw = payload :: { [string]: unknown }

	local matchNumberAttr = roundState:GetAttribute("MatchNumber")
	local matchNumber = if isFiniteNumber(raw.matchNumber)
		then math.max(1, math.floor(raw.matchNumber :: number))
		elseif isFiniteNumber(matchNumberAttr) then math.max(1, math.floor(matchNumberAttr :: number))
		else 1

	local banked = 0
	if typeof(raw.bankedByUserId) == "table" then
		local bankedMap = raw.bankedByUserId :: { [unknown]: unknown }
		local entry = bankedMap[tostring(player.UserId)]
		if isFiniteNumber(entry) then
			banked = math.max(0, math.floor(entry :: number))
		end
	end

	local mapName = if typeof(raw.mapName) == "string" then raw.mapName else roundState:GetAttribute("MapName")
	titleLabel.Text = if typeof(mapName) == "string"
		then string.format("MATCH %d COMPLETE | %s", matchNumber, mapName)
		else string.format("MATCH %d COMPLETE", matchNumber)
	earningsLabel.Text = string.format("BANKED TO LOBBY: +%d LOBBY COINS", banked)
	if typeof(raw.teamWinner) == "string" and isFiniteNumber(raw.redRounds) and isFiniteNumber(raw.blueRounds) then
		local result = if raw.teamWinner == "Tie" then "TEAM MATCH TIED" else string.upper(raw.teamWinner) .. " WINS"
		earningsLabel.Text = string.format(
			"%s %d-%d | BANKED +%d LOBBY COINS",
			result,
			raw.redRounds :: number,
			raw.blueRounds :: number,
			banked
		)
	end

	applyAwardCard(topFraggerCard, parseAward(raw.topFragger), "KILL", "KILLS")
	applyAwardCard(gaslighterCard, parseAward(raw.masterGaslighter), "ROUND", "ROUNDS")
	applyAwardCard(detectiveCard, parseAward(raw.topDetective), "BAN", "BANS")

	populateStandings(parseStandings(raw.standings))
end

local function updateVisibility()
	gui.Enabled = roundState:GetAttribute("Phase") == "MatchSummary"
end

matchSummaryEvent.OnClientEvent:Connect(function(payload: unknown)
	applyPayload(payload)
	gui.Enabled = true
end)

roundState:GetAttributeChangedSignal("Phase"):Connect(updateVisibility)
updateVisibility()
gui.Parent = playerGui
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(resizePanel)
resizePanel()
task.spawn(function()
	local getMatchSummary = matchRemotes:WaitForChild("GetMatchSummary") :: RemoteFunction
	if roundState:GetAttribute("Phase") ~= "MatchSummary" then
		return
	end
	local ok, payload = pcall(function()
		return getMatchSummary:InvokeServer()
	end)
	if ok and typeof(payload) == "table" and roundState:GetAttribute("Phase") == "MatchSummary" then
		applyPayload(payload)
	end
end)
