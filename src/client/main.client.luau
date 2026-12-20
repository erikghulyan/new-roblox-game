--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local UITheme = require(ReplicatedStorage.Shared.UITheme)

type RoundSettlementPayload = Config.RoundSettlementPayload

local Colors = UITheme.Colors
local Fonts = UITheme.Fonts
local Radii = UITheme.Radii

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local roundState = ReplicatedStorage:WaitForChild("RoundState")

local function formatCoins(amount: number): string
	local rounded = math.max(0, math.floor(amount))
	local raw = tostring(rounded)
	local reversed = string.reverse(raw):gsub("(%d%d%d)", "%1,"):gsub(",$", "")
	return string.reverse(reversed)
end

local function readFiniteInt(value: unknown, defaultValue: number): number
	if typeof(value) == "number" and value == value and math.abs(value) < math.huge then
		return math.max(0, math.floor(value))
	end
	return defaultValue
end

local function readFiniteNumber(value: unknown, defaultValue: number): number
	if typeof(value) == "number" and value == value and math.abs(value) < math.huge then
		return math.max(0, value)
	end
	return defaultValue
end

local gui = Instance.new("ScreenGui")
gui.Name = "RoundHUD"
gui.ResetOnSpawn = false

local panel = Instance.new("Frame")
panel.Name = "RoundPanel"
panel.AnchorPoint = Vector2.new(0.5, 0)
panel.Position = UDim2.new(0.5, 0, 0, 12)
panel.Size = UDim2.fromOffset(220, 94)
panel.BackgroundColor3 = Colors.BgPrimary
panel.BackgroundTransparency = 0.1
panel.BorderSizePixel = 0
panel.Parent = gui

UITheme.ApplyCorner(panel, Radii.Md)
UITheme.ApplyStroke(panel, Colors.Border, 1, 0.15)

local phaseLabel = Instance.new("TextLabel")
phaseLabel.Name = "Phase"
phaseLabel.Size = UDim2.new(1, 0, 0, 26)
phaseLabel.Position = UDim2.fromOffset(0, 4)
phaseLabel.BackgroundTransparency = 1
phaseLabel.Font = Fonts.Heading
phaseLabel.TextColor3 = Colors.AccentGold
phaseLabel.TextSize = 16
phaseLabel.Parent = panel

local timerLabel = Instance.new("TextLabel")
timerLabel.Name = "Countdown"
timerLabel.Size = UDim2.new(1, 0, 0, 38)
timerLabel.Position = UDim2.fromOffset(0, 28)
timerLabel.BackgroundTransparency = 1
timerLabel.Font = Fonts.Heading
timerLabel.TextColor3 = Colors.TextPrimary
timerLabel.TextSize = 30
timerLabel.Parent = panel

local roundLabel = Instance.new("TextLabel")
roundLabel.Name = "RoundNumber"
roundLabel.Size = UDim2.new(1, 0, 0, 20)
roundLabel.Position = UDim2.fromOffset(0, 68)
roundLabel.BackgroundTransparency = 1
roundLabel.Font = Fonts.Body
roundLabel.TextColor3 = Colors.TextSecondary
roundLabel.TextSize = 12
roundLabel.TextTruncate = Enum.TextTruncate.AtEnd
roundLabel.Parent = panel

local teamPanel = Instance.new("Frame")
teamPanel.Name = "TeamScorePanel"
teamPanel.AnchorPoint = Vector2.new(1, 0)
teamPanel.Position = UDim2.new(1, -12, 0, 12)
teamPanel.Size = UDim2.fromOffset(220, 60)
teamPanel.BackgroundColor3 = Colors.BgPrimary
teamPanel.BackgroundTransparency = 0.1
teamPanel.BorderSizePixel = 0
teamPanel.Visible = false
teamPanel.Parent = gui
UITheme.ApplyCorner(teamPanel, Radii.Md)
UITheme.ApplyStroke(teamPanel, Colors.Border)
local teamKills = UITheme.CreateLabel({
	parent = teamPanel,
	name = "Kills",
	text = "RED 0 | BLUE 0",
	font = Fonts.Heading,
	textSize = 16,
	color = Colors.TextPrimary,
	position = UDim2.fromOffset(4, 5),
	size = UDim2.new(1, -8, 0, 24),
	xAlign = Enum.TextXAlignment.Center,
})
teamKills.RichText = true
local teamRounds = UITheme.CreateLabel({
	parent = teamPanel,
	name = "Rounds",
	text = "ROUNDS 0 | 0",
	font = Fonts.Body,
	textSize = 12,
	color = Colors.TextSecondary,
	position = UDim2.fromOffset(4, 30),
	size = UDim2.new(1, -8, 0, 22),
	xAlign = Enum.TextXAlignment.Center,
})
local teamScale = Instance.new("UIScale")
teamScale.Parent = teamPanel

-- Wallet HUD pill right below RoundPanel
local walletPanel = Instance.new("Frame")
walletPanel.Name = "WalletPanel"
walletPanel.AnchorPoint = Vector2.new(0.5, 0)
walletPanel.Position = UDim2.new(0.5, 0, 0, 112)
walletPanel.Size = UDim2.fromOffset(260, 32)
walletPanel.BackgroundColor3 = Colors.BgPrimary
walletPanel.BackgroundTransparency = 0.1
walletPanel.BorderSizePixel = 0
walletPanel.Parent = gui

UITheme.ApplyCorner(walletPanel, Radii.Md)
UITheme.ApplyStroke(walletPanel, Colors.Border, 1, 0.15)

local walletLabel = Instance.new("TextLabel")
walletLabel.Name = "WalletText"
walletLabel.Size = UDim2.new(1, -16, 1, 0)
walletLabel.Position = UDim2.fromOffset(8, 0)
walletLabel.BackgroundTransparency = 1
walletLabel.Font = Fonts.Heading
walletLabel.TextColor3 = Colors.AccentGreen
walletLabel.TextSize = 13
walletLabel.RichText = true
walletLabel.TextXAlignment = Enum.TextXAlignment.Center
walletLabel.TextYAlignment = Enum.TextYAlignment.Center
walletLabel.TextTruncate = Enum.TextTruncate.AtEnd
walletLabel.Text = "0 Coins"
walletLabel.Parent = walletPanel

local walletStarterLabel = Instance.new("TextLabel")
walletStarterLabel.Name = "WalletStarterText"
walletStarterLabel.Size = UDim2.new(1, -16, 0, 14)
walletStarterLabel.Position = UDim2.fromOffset(8, 24)
walletStarterLabel.BackgroundTransparency = 1
walletStarterLabel.Font = Fonts.Body
walletStarterLabel.TextColor3 = Colors.TextMuted
walletStarterLabel.TextSize = 10
walletStarterLabel.TextXAlignment = Enum.TextXAlignment.Center
walletStarterLabel.TextYAlignment = Enum.TextYAlignment.Center
walletStarterLabel.TextTruncate = Enum.TextTruncate.AtEnd
walletStarterLabel.Visible = false
walletStarterLabel.Text = ""
walletStarterLabel.Parent = walletPanel

-- Round Settlement Banner (auto-hides after 5s)
local settlementBanner = Instance.new("Frame")
settlementBanner.Name = "SettlementBanner"
settlementBanner.AnchorPoint = Vector2.new(0.5, 0)
settlementBanner.Position = UDim2.new(0.5, 0, 0, 152)
settlementBanner.Size = UDim2.fromOffset(440, 56)
settlementBanner.BackgroundColor3 = Colors.BgPrimary
settlementBanner.BackgroundTransparency = 0.06
settlementBanner.BorderSizePixel = 0
settlementBanner.Visible = false
settlementBanner.Parent = gui

UITheme.ApplyCorner(settlementBanner, Radii.Md)
local settlementStroke = UITheme.ApplyStroke(settlementBanner, Colors.AccentGreen, 1.5, 0.05)

local settlementTitle = Instance.new("TextLabel")
settlementTitle.Name = "Title"
settlementTitle.Position = UDim2.fromOffset(12, 8)
settlementTitle.Size = UDim2.new(1, -24, 0, 22)
settlementTitle.BackgroundTransparency = 1
settlementTitle.Font = Fonts.Heading
settlementTitle.TextSize = 15
settlementTitle.TextColor3 = Colors.TextPrimary
settlementTitle.TextXAlignment = Enum.TextXAlignment.Center
settlementTitle.TextYAlignment = Enum.TextYAlignment.Center
settlementTitle.TextTruncate = Enum.TextTruncate.AtEnd
settlementTitle.Text = ""
settlementTitle.Parent = settlementBanner

local settlementSubtitle = Instance.new("TextLabel")
settlementSubtitle.Name = "Subtitle"
settlementSubtitle.Position = UDim2.fromOffset(12, 30)
settlementSubtitle.Size = UDim2.new(1, -24, 0, 18)
settlementSubtitle.BackgroundTransparency = 1
settlementSubtitle.Font = Fonts.Body
settlementSubtitle.TextSize = 12
settlementSubtitle.TextColor3 = Colors.TextSecondary
settlementSubtitle.TextXAlignment = Enum.TextXAlignment.Center
settlementSubtitle.TextYAlignment = Enum.TextYAlignment.Center
settlementSubtitle.TextTruncate = Enum.TextTruncate.AtEnd
settlementSubtitle.Text = ""
settlementSubtitle.Parent = settlementBanner

local roundScale = Instance.new("UIScale")
roundScale.Parent = panel
local walletScale = Instance.new("UIScale")
walletScale.Parent = walletPanel
local settlementScale = Instance.new("UIScale")
settlementScale.Parent = settlementBanner

local function updateCompactLayout()
	local height = gui.AbsoluteSize.Y
	local compact = height > 0 and height < 380
	local narrow = gui.AbsoluteSize.X > 0 and gui.AbsoluteSize.X < 550
	roundScale.Scale = if compact then 0.55 else 1
	walletScale.Scale = if compact then 0.65 else 1
	settlementScale.Scale = if compact then 0.7 else 1
	teamScale.Scale = if compact then 0.65 else 1
	teamPanel.AnchorPoint = if narrow then Vector2.new(0.5, 0) else Vector2.new(1, 0)
	teamPanel.Position = if narrow
		then UDim2.new(0.5, 0, 0, if compact then 60 else 156)
		else UDim2.new(1, -8, 0, if compact then 4 else 12)
	panel.Position = UDim2.new(0.5, 0, 0, if compact then 4 else 12)
	walletPanel.AnchorPoint = if compact then Vector2.zero else Vector2.new(0.5, 0)
	walletPanel.Position = if compact then UDim2.fromOffset(8, 4) else UDim2.new(0.5, 0, 0, 112)
	settlementBanner.Position =
		UDim2.new(0.5, 0, 0, if compact then 68 elseif walletStarterLabel.Visible then 162 else 152)
	if narrow and teamPanel.Visible then
		settlementBanner.Position = UDim2.new(0.5, 0, 0, if compact then 106 else 224)
	end
end

gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateCompactLayout)

local coinsValue: IntValue? = nil
local function updateWallet()
	local confirmed = if coinsValue then readFiniteInt(coinsValue.Value, 0) else 0
	local pending = readFiniteInt(player:GetAttribute("PendingCoins"), 0)
	local starterCredit = readFiniteInt(player:GetAttribute("StarterCredit"), 0)
	if pending > 0 then
		walletLabel.Text = string.format(
			'%s Coins  |  <font color="#FFCE56">+%s Pending</font>',
			formatCoins(confirmed),
			formatCoins(pending)
		)
	else
		walletLabel.Text = string.format("%s Coins", formatCoins(confirmed))
	end
	if player:GetAttribute("ProfileAvailable") == false then
		walletPanel.Size = UDim2.fromOffset(290, 42)
		walletLabel.Size = UDim2.new(1, -16, 0, 20)
		walletLabel.Position = UDim2.fromOffset(8, 4)
		walletStarterLabel.Text = "Profile unavailable - lobby rewards paused"
		walletStarterLabel.Visible = true
	elseif starterCredit > 0 then
		walletPanel.Size = UDim2.fromOffset(290, 42)
		walletLabel.Size = UDim2.new(1, -16, 0, 20)
		walletLabel.Position = UDim2.fromOffset(8, 4)
		walletStarterLabel.Text =
			string.format("%s starter credit (match-only, spent first)", formatCoins(starterCredit))
		walletStarterLabel.Visible = true
		settlementBanner.Position = UDim2.new(0.5, 0, 0, 162)
	else
		walletPanel.Size = UDim2.fromOffset(260, 32)
		walletLabel.Size = UDim2.new(1, -16, 1, 0)
		walletLabel.Position = UDim2.fromOffset(8, 0)
		walletStarterLabel.Text = ""
		walletStarterLabel.Visible = false
		settlementBanner.Position = UDim2.new(0.5, 0, 0, 152)
	end
	updateCompactLayout()
end

local settlementToken = 0
local function showSettlementBanner(rawPayload: unknown)
	if typeof(rawPayload) ~= "table" then
		return
	end
	local payload = rawPayload :: RoundSettlementPayload
	local reason = if typeof(payload.reason) == "string" then payload.reason else "LEGIT"
	local pendingBase = readFiniteInt(payload.pendingBase, 0)
	local settledAmount = readFiniteInt(payload.settledAmount, 0)
	local multiplier = readFiniteNumber(payload.multiplier, 1.0)
	local forfeited = payload.forfeited == true

	local accentColor = Colors.AccentGreen
	local titleText = ""
	local subtitleText = ""

	if reason == "EXPOSED" or forfeited then
		accentColor = Colors.AccentRed
		titleText = "ROUND SETTLED: +0 COINS (FORFEITED)"
		subtitleText = string.format("EXPOSED — %d Pending Coins lost", pendingBase)
	elseif reason == "FALSE_CONVICTION" then
		accentColor = Colors.AccentGold
		titleText = string.format("ROUND SETTLED: +%d COINS (%.1fx)", settledAmount, multiplier)
		subtitleText = string.format("SKILL ISSUE BONUS — %d Pending Coins", pendingBase)
	elseif reason == "UNDETECTED" then
		accentColor = Colors.AccentPurple
		titleText = string.format("ROUND SETTLED: +%d COINS (%.1fx)", settledAmount, multiplier)
		subtitleText = string.format("UNDETECTED STREAK — %d Pending Coins", pendingBase)
	else
		accentColor = Colors.AccentGreen
		titleText = string.format("ROUND SETTLED: +%d COINS", settledAmount)
		subtitleText = if reason == "ACQUITTED" then "ACQUITTED — Earnings protected" else "Round earnings secured"
	end

	settlementStroke.Color = accentColor
	settlementTitle.TextColor3 = accentColor
	settlementTitle.Text = titleText
	settlementSubtitle.Text = subtitleText
	settlementBanner.Visible = true

	settlementToken += 1
	local currentToken = settlementToken
	task.delay(5, function()
		if settlementToken == currentToken then
			settlementBanner.Visible = false
		end
	end)
end

local function updateHud()
	local phase = roundState:GetAttribute("Phase")
	local remaining = roundState:GetAttribute("RemainingTime")
	local rawRound = roundState:GetAttribute("RoundNumber")
	local rawTotal = roundState:GetAttribute("RoundsPerMatch")
	local roundNum = if typeof(rawRound) == "number" and rawRound >= 1 then math.floor(rawRound) else 1
	local roundsPerMatch = if typeof(rawTotal) == "number" and rawTotal >= 1 then math.floor(rawTotal) else 5

	if player:GetAttribute("WaitingForRound") == true then
		phaseLabel.Text = if player:GetAttribute("MatchTeam") == "Spectator"
			then "JOIN NEXT MATCH"
			else "JOIN NEXT ROUND"
		roundLabel.Text = "Waiting in lobby"
	elseif roundState:GetAttribute("WaitingForPlayers") == true then
		phaseLabel.Text = "WAITING"
		roundLabel.Text = "Waiting for players"
	elseif phase == "MatchSummary" then
		phaseLabel.Text = "MATCH COMPLETE"
		roundLabel.Text = "MATCH SUMMARY"
	else
		phaseLabel.Text = if typeof(phase) == "string" then phase else "Waiting"
		local mapName = roundState:GetAttribute("MapName")
		if player:GetAttribute("RejoinedRound") == true then
			roundLabel.Text = string.format("Reconnected | R%d/%d", roundNum, roundsPerMatch)
		elseif phase == "Intermission" and typeof(mapName) == "string" then
			roundLabel.Text = string.format("%s  |  R%d/%d", mapName, roundNum, roundsPerMatch)
		else
			roundLabel.Text = string.format("ROUND %d / %d", roundNum, roundsPerMatch)
		end
	end

	if typeof(remaining) == "number" then
		local seconds = math.max(0, math.floor(remaining))
		timerLabel.Text = string.format("%02d:%02d", math.floor(seconds / 60), seconds % 60)
	else
		timerLabel.Text = "--:--"
	end
	teamPanel.Visible = roundState:GetAttribute("GameMode") == "Team5v5"
	if teamPanel.Visible then
		local redKills = readFiniteInt(roundState:GetAttribute("RedKills"), 0)
		local blueKills = readFiniteInt(roundState:GetAttribute("BlueKills"), 0)
		local redRounds = readFiniteInt(roundState:GetAttribute("RedRounds"), 0)
		local blueRounds = readFiniteInt(roundState:GetAttribute("BlueRounds"), 0)
		local side = player:GetAttribute("MatchTeam")
		teamKills.Text = string.format(
			'<font color="#FF7777">RED %d</font> | <font color="#78B8FF">BLUE %d</font>',
			redKills,
			blueKills
		)
		local winner = if phase == "MatchSummary"
			then roundState:GetAttribute("TeamMatchWinner")
			else roundState:GetAttribute("TeamRoundWinner")
		local result = if winner == "Red" or winner == "Blue"
			then string.upper(winner) .. " WINS"
			elseif winner == "Tie" then "TIE"
			else "YOU: " .. string.upper(if typeof(side) == "string" then side else "WAIT")
		if (phase == "Intermission" or phase == "Prep") and winner ~= "None" then
			result = "LAST: " .. result
		end
		teamRounds.Text = string.format("ROUNDS %d-%d  |  %s", redRounds, blueRounds, result)
	end
	updateCompactLayout()
end

roundState:GetAttributeChangedSignal("Phase"):Connect(updateHud)
roundState:GetAttributeChangedSignal("RemainingTime"):Connect(updateHud)
roundState:GetAttributeChangedSignal("RoundNumber"):Connect(updateHud)
roundState:GetAttributeChangedSignal("RoundsPerMatch"):Connect(updateHud)
roundState:GetAttributeChangedSignal("MapName"):Connect(updateHud)
roundState:GetAttributeChangedSignal("WaitingForPlayers"):Connect(updateHud)
player:GetAttributeChangedSignal("WaitingForRound"):Connect(updateHud)
player:GetAttributeChangedSignal("RejoinedRound"):Connect(updateHud)
player:GetAttributeChangedSignal("MatchTeam"):Connect(updateHud)
for _, attribute in
	{ "GameMode", "RedKills", "BlueKills", "RedRounds", "BlueRounds", "TeamRoundWinner", "TeamMatchWinner" }
do
	roundState:GetAttributeChangedSignal(attribute):Connect(updateHud)
end
player:GetAttributeChangedSignal("ProfileAvailable"):Connect(updateWallet)
player:GetAttributeChangedSignal("PendingCoins"):Connect(updateWallet)
player:GetAttributeChangedSignal("StarterCredit"):Connect(updateWallet)

updateHud()
updateWallet()
gui.Parent = playerGui
updateCompactLayout()

task.spawn(function()
	local leaderstats = player:WaitForChild("leaderstats")
	local coins = leaderstats:WaitForChild("Coins")
	if coins:IsA("IntValue") then
		coinsValue = coins
		coins:GetPropertyChangedSignal("Value"):Connect(updateWallet)
		updateWallet()
	end
end)

task.spawn(function()
	local coinsRemotes = ReplicatedStorage:WaitForChild("CoinsRemotes")
	local roundSettlement = coinsRemotes:WaitForChild("RoundSettlement")
	if roundSettlement:IsA("RemoteEvent") then
		roundSettlement.OnClientEvent:Connect(showSettlementBanner)
	end
end)
