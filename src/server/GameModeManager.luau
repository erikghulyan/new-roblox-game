--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Teams = game:GetService("Teams")
local Workspace = game:GetService("Workspace")
local ModeConfig = require(ReplicatedStorage.Shared.ModeConfig)

type Side = ModeConfig.Side

local GameModeManager = {}
local mode: ModeConfig.Mode = ModeConfig.DefaultMode
local assignments: { [number]: Side } = {}
local teamInstances: { [Side]: Team } = {}
local redKills = 0
local blueKills = 0
local redRounds = 0
local blueRounds = 0
local roundOpen = false
local stateRef: Folder? = nil
local started = false

local function assignPlayer(player: Player)
	local side = assignments[player.UserId]
	if mode == "Team5v5" and not side then
		side = ModeConfig.ChooseSide(assignments)
		if side then
			assignments[player.UserId] = side
		end
	end
	if mode == "Team5v5" and side then
		player.Team = teamInstances[side]
		player.Neutral = false
		player:SetAttribute("MatchTeam", side)
	else
		player.Team = nil
		player.Neutral = true
		player:SetAttribute("MatchTeam", if mode == "Team5v5" then "Spectator" else "FFA")
	end
end

function GameModeManager.IsTeamMode(): boolean
	return mode == "Team5v5"
end

function GameModeManager.GetSide(player: Player): Side?
	if mode ~= "Team5v5" then
		return nil
	end
	return assignments[player.UserId]
end

function GameModeManager.CanParticipate(player: Player): boolean
	return mode == "FFA" or assignments[player.UserId] ~= nil
end

function GameModeManager.AreOpponents(shooter: Player, target: Player): boolean
	return ModeConfig.AreOpponents(mode, shooter.UserId, target.UserId, assignments)
end

function GameModeManager.MinimumPlayers(): number
	return if RunService:IsStudio() then 1 else ModeConfig.MinimumPublicFFAPlayers
end

local function publishScores()
	local state = stateRef
	if not state then
		return
	end
	state:SetAttribute("RedKills", redKills)
	state:SetAttribute("BlueKills", blueKills)
	state:SetAttribute("RedRounds", redRounds)
	state:SetAttribute("BlueRounds", blueRounds)
end

function GameModeManager.BeginMatch(state: Folder)
	stateRef = state
	-- Mode selection is Studio-only. Public servers always use FFA.
	mode = if RunService:IsStudio() and Workspace:GetAttribute(ModeConfig.StudioTeamModeAttribute) == true
		then "Team5v5"
		else ModeConfig.DefaultMode
	table.clear(assignments)
	for _, team in teamInstances do
		team:Destroy()
	end
	table.clear(teamInstances)
	if mode == "Team5v5" then
		for _, side in { "Red" :: Side, "Blue" :: Side } do
			local team = Instance.new("Team")
			team.Name = side
			team.TeamColor = BrickColor.new(if side == "Red" then "Really red" else "Really blue")
			team.AutoAssignable = false
			team.Parent = Teams
			teamInstances[side] = team
		end
	end
	local connected = Players:GetPlayers()
	table.sort(connected, function(a, b)
		return a.UserId < b.UserId
	end)
	for _, player in connected do
		assignPlayer(player)
	end
	redKills, blueKills, redRounds, blueRounds = 0, 0, 0, 0
	roundOpen = false
	state:SetAttribute("GameMode", mode)
	state:SetAttribute("TeamRoundWinner", "None")
	state:SetAttribute("TeamMatchWinner", "None")
	publishScores()
end

function GameModeManager.BeginRound()
	redKills, blueKills = 0, 0
	roundOpen = true
	if stateRef then
		stateRef:SetAttribute("TeamRoundWinner", "None")
	end
	publishScores()
end

function GameModeManager.RecordKill(killer: Player, victim: Player)
	if not roundOpen or mode ~= "Team5v5" or not GameModeManager.AreOpponents(killer, victim) then
		return
	end
	if assignments[killer.UserId] == "Red" then
		redKills += 1
	else
		blueKills += 1
	end
	publishScores()
end

function GameModeManager.EndFirefight()
	if not roundOpen then
		return
	end
	roundOpen = false
	if mode ~= "Team5v5" then
		return
	end
	local result = ModeConfig.DetermineWinner(redKills, blueKills)
	if result == "Red" then
		redRounds += 1
	elseif result == "Blue" then
		blueRounds += 1
	end
	if stateRef then
		stateRef:SetAttribute("TeamRoundWinner", result)
	end
	publishScores()
end

function GameModeManager.EndMatch()
	if mode == "Team5v5" and stateRef then
		stateRef:SetAttribute("TeamMatchWinner", ModeConfig.DetermineWinner(redRounds, blueRounds))
	end
end

function GameModeManager.Start()
	if started then
		return
	end
	started = true
	Players.PlayerAdded:Connect(assignPlayer)
	for _, player in Players:GetPlayers() do
		assignPlayer(player)
	end
end

return GameModeManager
