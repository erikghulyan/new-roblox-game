--!strict

local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local ArenaManager = require(script.Parent.ArenaManager)
local CheatManager = require(script.Parent.CheatManager)
local CoinsManager = require(script.Parent.CoinsManager)
local DataManager = require(script.Parent.DataManager)
local MatchStats = require(script.Parent.MatchStats)
local ParticipationManager = require(script.Parent.ParticipationManager)
local GameModeManager = require(script.Parent.GameModeManager)
local TribunalManager = require(script.Parent.TribunalManager)
type Phase = Config.Phase
type MatchSummaryPayload = {
	matchNumber: number,
	mapName: string,
	duration: number,
	topFragger: MatchStats.AwardEntry?,
	masterGaslighter: MatchStats.AwardEntry?,
	topDetective: MatchStats.AwardEntry?,
	standings: { MatchStats.StandingEntry },
	bankedByUserId: { [string]: number },
	teamWinner: string?,
	redRounds: number?,
	blueRounds: number?,
}

local RoundManager = {}
local started = false

local function createPodiumPart(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material
	part.Anchored = true
	part.CanCollide = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function addSurfaceLabel(part: BasePart, name: string, text: string, textColor: Color3, canvasSize: Vector2)
	local gui = Instance.new("SurfaceGui")
	gui.Name = name
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = canvasSize
	gui.LightInfluence = 0
	gui.Parent = part

	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.Size = UDim2.fromScale(0.92, 0.84)
	label.Position = UDim2.fromScale(0.04, 0.08)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.Text = text
	label.TextColor3 = textColor
	label.TextStrokeColor3 = Color3.new(0, 0, 0)
	label.TextStrokeTransparency = 0.25
	label.TextScaled = true
	label.Parent = gui
end

local function pedestalStandCFrame(pedestal: BasePart): CFrame
	local top = pedestal.Position + Vector3.new(0, pedestal.Size.Y * 0.5 + 3.2, 0)
	return CFrame.lookAt(top, top + Vector3.new(0, 0, 1))
end

local function ensureMatchPodium(): { CFrame }
	local existing = Workspace:FindFirstChild("MatchPodium")
	if existing and existing:IsA("Model") then
		local p1 = existing:FindFirstChild("Pedestal1")
		local p2 = existing:FindFirstChild("Pedestal2")
		local p3 = existing:FindFirstChild("Pedestal3")
		if p1 and p1:IsA("BasePart") and p2 and p2:IsA("BasePart") and p3 and p3:IsA("BasePart") then
			return {
				pedestalStandCFrame(p1),
				pedestalStandCFrame(p2),
				pedestalStandCFrame(p3),
			}
		end
		existing:Destroy()
	elseif existing then
		existing:Destroy()
	end

	local origin = Config.MatchPodiumOrigin
	local model = Instance.new("Model")
	model.Name = "MatchPodium"

	local floor = createPodiumPart(
		model,
		"Floor",
		Vector3.new(44, 2, 28),
		CFrame.new(origin),
		Color3.fromRGB(36, 42, 54),
		Enum.Material.Slate
	)
	model.PrimaryPart = floor

	local wallPos = origin + Vector3.new(0, 9, -13)
	local backWall = createPodiumPart(
		model,
		"BackWall",
		Vector3.new(44, 16, 2),
		CFrame.lookAt(wallPos, wallPos + Vector3.new(0, 0, 1)),
		Color3.fromRGB(22, 26, 36),
		Enum.Material.SmoothPlastic
	)
	addSurfaceLabel(
		backWall,
		"PodiumTitleGui",
		"MATCH MVP PODIUM",
		Color3.fromRGB(255, 224, 102),
		Vector2.new(960, 260)
	)

	local light = Instance.new("PointLight")
	light.Name = "PodiumLight"
	light.Range = 55
	light.Brightness = 1.8
	light.Color = Color3.fromRGB(240, 244, 255)
	light.Parent = backWall

	local floorTopY = origin.Y + 1

	local p1Pos = Vector3.new(origin.X, floorTopY + 3, origin.Z - 4)
	local pedestal1 = createPodiumPart(
		model,
		"Pedestal1",
		Vector3.new(8, 6, 8),
		CFrame.lookAt(p1Pos, p1Pos + Vector3.new(0, 0, 1)),
		Color3.fromRGB(235, 185, 50),
		Enum.Material.Metal
	)
	addSurfaceLabel(pedestal1, "RankGui", "1ST", Color3.new(1, 1, 1), Vector2.new(320, 240))

	local p2Pos = Vector3.new(origin.X - 10, floorTopY + 2, origin.Z - 4)
	local pedestal2 = createPodiumPart(
		model,
		"Pedestal2",
		Vector3.new(8, 4, 8),
		CFrame.lookAt(p2Pos, p2Pos + Vector3.new(0, 0, 1)),
		Color3.fromRGB(190, 200, 214),
		Enum.Material.Metal
	)
	addSurfaceLabel(pedestal2, "RankGui", "2ND", Color3.new(1, 1, 1), Vector2.new(320, 200))

	local p3Pos = Vector3.new(origin.X + 10, floorTopY + 1.25, origin.Z - 4)
	local pedestal3 = createPodiumPart(
		model,
		"Pedestal3",
		Vector3.new(8, 2.5, 8),
		CFrame.lookAt(p3Pos, p3Pos + Vector3.new(0, 0, 1)),
		Color3.fromRGB(184, 118, 68),
		Enum.Material.Metal
	)
	addSurfaceLabel(pedestal3, "RankGui", "3RD", Color3.new(1, 1, 1), Vector2.new(320, 160))

	model.Parent = Workspace

	return {
		pedestalStandCFrame(pedestal1),
		pedestalStandCFrame(pedestal2),
		pedestalStandCFrame(pedestal3),
	}
end

local function runPhase(state: Folder, phase: Phase)
	local duration = Config.PhaseDurations[phase]
	ParticipationManager.EnterPhase(phase)
	state:SetAttribute("RemainingTime", duration)
	state:SetAttribute("Phase", phase)
	if phase == "Intermission" then
		while #Players:GetPlayers() < GameModeManager.MinimumPlayers() do
			state:SetAttribute("WaitingForPlayers", true)
			state:SetAttribute("RemainingTime", 0)
			task.wait(0.25)
		end
		state:SetAttribute("WaitingForPlayers", false)
		state:SetAttribute("RemainingTime", duration)
	end
	local deadline = time() + duration
	print(string.format("[RoundManager] %s (%ds)", phase, duration))

	local remaining = duration
	while remaining > 0 do
		task.wait(math.min(0.1, remaining))
		if
			#Players:GetPlayers() == 0
			or (phase == "Intermission" and #Players:GetPlayers() < GameModeManager.MinimumPlayers())
		then
			if phase ~= "Intermission" then
				state:SetAttribute("RemainingTime", 0)
				return
			end
			state:SetAttribute("WaitingForPlayers", true)
			while #Players:GetPlayers() < GameModeManager.MinimumPlayers() do
				task.wait(0.25)
			end
			state:SetAttribute("WaitingForPlayers", false)
			deadline = time() + remaining
		end
		local nextRemaining = math.max(0, math.ceil(deadline - time()))
		if nextRemaining ~= remaining then
			remaining = nextRemaining
			state:SetAttribute("RemainingTime", remaining)
		end
	end
end

function RoundManager.Start()
	if started then
		return
	end
	started = true

	local state = Instance.new("Folder")
	state.Name = "RoundState"
	state:SetAttribute("Phase", Config.PhaseOrder[1])
	state:SetAttribute("RemainingTime", Config.PhaseDurations[Config.PhaseOrder[1]])
	state:SetAttribute("RoundNumber", 1)
	state:SetAttribute("RoundsPerMatch", Config.RoundsPerMatch)
	state:SetAttribute("MatchNumber", 1)
	local initialMap = ArenaManager.SelectMap(1)
	state:SetAttribute("MapId", initialMap.id)
	state:SetAttribute("MapName", initialMap.displayName)
	state.Parent = ReplicatedStorage

	local matchRemotes = Instance.new("Folder")
	matchRemotes.Name = "MatchRemotes"
	local matchSummaryEvent = Instance.new("RemoteEvent")
	matchSummaryEvent.Name = "MatchSummaryEvent"
	matchSummaryEvent.Parent = matchRemotes
	local currentSummary: MatchSummaryPayload? = nil
	local getMatchSummary = Instance.new("RemoteFunction")
	getMatchSummary.Name = "GetMatchSummary"
	getMatchSummary.Parent = matchRemotes
	getMatchSummary.OnServerInvoke = function(player: Player): MatchSummaryPayload?
		if player.Parent ~= Players or state:GetAttribute("Phase") ~= "MatchSummary" then
			return nil
		end
		return currentSummary
	end
	matchRemotes.Parent = ReplicatedStorage

	ensureMatchPodium()

	task.spawn(function()
		local sessionId = HttpService:GenerateGUID(false)
		local matchNumber = 1
		while true do
			GameModeManager.BeginMatch(state)
			local map = ArenaManager.SelectMap(matchNumber)
			state:SetAttribute("MapId", map.id)
			state:SetAttribute("MapName", map.displayName)
			state:SetAttribute("MatchNumber", matchNumber)
			local completedCompetitivePlayers: { [number]: boolean } = {}
			for roundNumber = 1, Config.RoundsPerMatch do
				state:SetAttribute("RoundNumber", roundNumber)
				CoinsManager.BeginRoundLedger(matchNumber, roundNumber)
				for _, phase in Config.PhaseOrder do
					if phase == "Tribunal" then
						if TribunalManager.ShouldRunTribunal() then
							ParticipationManager.EnterPhase("Tribunal")
							state:SetAttribute("Phase", "Tribunal")
							TribunalManager.RunTribunal(state)
						else
							print("[RoundManager] Tribunal skipped (0 suspects flagged)")
						end
						-- Idempotent safety net: guarantees every round settles once even if skipped or accused left.
						CoinsManager.SettleRound(nil, nil, CheatManager.ResolvePlayerRoundOutcome)
						for _, player in Players:GetPlayers() do
							if ParticipationManager.IsCompetitiveParticipant(player.UserId) then
								completedCompetitivePlayers[player.UserId] = true
							end
						end
					else
						if phase == "Firefight" then
							GameModeManager.BeginRound()
						end
						runPhase(state, phase)
						if phase == "Firefight" then
							GameModeManager.EndFirefight()
							CoinsManager.FreezeRoundLedger()
						end
					end
				end
			end

			local connectedPlayers = Players:GetPlayers()
			GameModeManager.EndMatch()
			local bankedByUserId: { [string]: number } = {}
			local matchKey = sessionId .. ":" .. tostring(matchNumber)
			for userId, bankableCoins in CoinsManager.GetBankableWallets() do
				if DataManager.BankMatchCoins(userId, matchKey, bankableCoins) then
					bankedByUserId[tostring(userId)] = bankableCoins
					task.spawn(DataManager.SaveUser, userId)
				end
			end
			for _, player in connectedPlayers do
				if completedCompetitivePlayers[player.UserId] then
					DataManager.IncrementStat(player, "completedMatches", 1)
				end
				task.spawn(DataManager.SavePlayer, player)
			end

			local summary = MatchStats.ComputeMatchSummary(connectedPlayers)
			local payload: MatchSummaryPayload = {
				matchNumber = matchNumber,
				mapName = map.displayName,
				duration = Config.PhaseDurations.MatchSummary,
				topFragger = summary.topFragger,
				masterGaslighter = summary.masterGaslighter,
				topDetective = summary.topDetective,
				standings = summary.standings,
				bankedByUserId = bankedByUserId,
				teamWinner = if GameModeManager.IsTeamMode()
					then state:GetAttribute("TeamMatchWinner") :: string
					else nil,
				redRounds = if GameModeManager.IsTeamMode() then state:GetAttribute("RedRounds") :: number else nil,
				blueRounds = if GameModeManager.IsTeamMode() then state:GetAttribute("BlueRounds") :: number else nil,
			}

			local podiumPositions = ensureMatchPodium()
			for rank = 1, math.min(3, #summary.standings) do
				local standing = summary.standings[rank]
				local podiumPlayer = Players:GetPlayerByUserId(standing.userId)
				local char = if podiumPlayer then podiumPlayer.Character else nil
				local root = if char then char:FindFirstChild("HumanoidRootPart") else nil
				if char and root and root:IsA("BasePart") then
					root.AssemblyLinearVelocity = Vector3.zero
					root.AssemblyAngularVelocity = Vector3.zero
					char:PivotTo(podiumPositions[rank])
				end
			end

			currentSummary = payload
			matchSummaryEvent:FireAllClients(payload)
			print(
				string.format(
					"[RoundManager] MatchSummary (%ds) - Match %d",
					Config.PhaseDurations.MatchSummary,
					matchNumber
				)
			)
			runPhase(state, "MatchSummary")
			currentSummary = nil

			MatchStats.ResetMatch()
			CoinsManager.ResetAllMatchCoins()
			CheatManager.ResetAllStreaks()
			matchNumber += 1
		end
	end)
end

return RoundManager
