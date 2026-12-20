--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local GameModeManager = require(script.Parent.GameModeManager)

local ParticipationManager = {}
local phase: Config.Phase = "Intermission"
local eligibleByUserId: { [number]: Player } = {}
local competitiveParticipants: { [number]: boolean } = {}
local started = false
local LOBBY_ORIGIN = Vector3.new(0, 200, 1240)

local function updatePlayer(player: Player)
	local canParticipate = GameModeManager.CanParticipate(player)
	if canParticipate and (phase == "Prep" or eligibleByUserId[player.UserId]) then
		eligibleByUserId[player.UserId] = player
	end
	player:SetAttribute(
		"WaitingForRound",
		not canParticipate or (phase ~= "Intermission" and phase ~= "Prep" and eligibleByUserId[player.UserId] == nil)
	)
end

local function updateCompetitiveParticipants()
	if phase ~= "Firefight" then
		return
	end
	local connected: { Player } = {}
	for _, player in Players:GetPlayers() do
		if eligibleByUserId[player.UserId] then
			table.insert(connected, player)
		end
	end
	if #connected >= 2 then
		for _, player in connected do
			competitiveParticipants[player.UserId] = true
		end
	end
end

function ParticipationManager.IsCompetitiveParticipant(userId: number): boolean
	return competitiveParticipants[userId] == true
end

function ParticipationManager.EnterPhase(nextPhase: Config.Phase)
	phase = nextPhase
	if nextPhase == "Intermission" then
		table.clear(eligibleByUserId)
		table.clear(competitiveParticipants)
	end
	for _, player in Players:GetPlayers() do
		updatePlayer(player)
	end
	updateCompetitiveParticipants()
end

function ParticipationManager.IsEligible(player: Player): boolean
	return player.Parent == Players
		and GameModeManager.CanParticipate(player)
		and (phase == "Intermission" or eligibleByUserId[player.UserId] ~= nil)
end

function ParticipationManager.GetParticipants(): { [number]: Player }
	return table.clone(eligibleByUserId)
end

function ParticipationManager.GetParticipant(userId: number): Player?
	return eligibleByUserId[userId]
end

function ParticipationManager.GetWaitingSpawn(): CFrame
	return CFrame.lookAt(LOBBY_ORIGIN + Vector3.new(0, 4, 0), LOBBY_ORIGIN + Vector3.new(0, 4, -1))
end

function ParticipationManager.Start()
	if started then
		return
	end
	started = true
	local lobby = Instance.new("Model")
	lobby.Name = "RoundWaitingLobby"
	local function createPart(name: string, size: Vector3, offset: Vector3)
		local part = Instance.new("Part")
		part.Name = name
		part.Size = size
		part.Position = LOBBY_ORIGIN + offset
		part.Anchored = true
		part.Color = Color3.fromRGB(46, 53, 66)
		part.Material = Enum.Material.Concrete
		part.Parent = lobby
	end
	createPart("Floor", Vector3.new(48, 1, 40), Vector3.zero)
	createPart("North", Vector3.new(48, 16, 2), Vector3.new(0, 8, -20))
	createPart("South", Vector3.new(48, 16, 2), Vector3.new(0, 8, 20))
	createPart("West", Vector3.new(2, 16, 40), Vector3.new(-24, 8, 0))
	createPart("East", Vector3.new(2, 16, 40), Vector3.new(24, 8, 0))
	lobby.Parent = Workspace
	Players.PlayerAdded:Connect(function(player)
		local previous = eligibleByUserId[player.UserId]
		updatePlayer(player)
		updateCompetitiveParticipants()
		if previous and previous ~= player then
			player:SetAttribute("RejoinedRound", true)
			task.delay(5, function()
				if player.Parent == Players then
					player:SetAttribute("RejoinedRound", false)
				end
			end)
		end
	end)
	for _, player in Players:GetPlayers() do
		updatePlayer(player)
	end
end

return ParticipationManager
