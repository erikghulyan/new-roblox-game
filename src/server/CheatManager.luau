--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CheatsConfig = require(ReplicatedStorage.Shared.CheatsConfig)
local PointsManager = require(script.Parent.PointsManager)

type Snapshot = CheatsConfig.Snapshot
type MovementStats = { walkSpeed: number, jumpPower: number, jumpHeight: number }

local CheatManager = {}
local started = false
local states: { [Player]: Snapshot } = {}
local cheatedThisRound: { [number]: boolean } = {}
local movement: { [Humanoid]: MovementStats } = {}
local diedConnections: { [Humanoid]: RBXScriptConnection } = {}
local characterConnections: { [Player]: RBXScriptConnection } = {}

local function stateFor(player: Player): Snapshot
	local state = states[player]
	if not state then
		state = { revision = 0, active = {} }
		states[player] = state
	end
	return state
end

local function snapshot(player: Player): Snapshot
	local state = stateFor(player)
	return { revision = state.revision, active = table.clone(state.active) }
end

function CheatManager.HasCheat(player: Player, id: string): boolean
	local state = states[player]
	return state ~= nil and state.active[id] == true
end

function CheatManager.WasCheating(playerOrUserId: Player | number): boolean
	if typeof(playerOrUserId) == "number" then
		if cheatedThisRound[playerOrUserId] == true then
			return true
		end
		local player = Players:GetPlayerByUserId(playerOrUserId)
		if player then
			local state = states[player]
			if state then
				for _, active in state.active do
					if active then
						return true
					end
				end
			end
		end
		return false
	end

	if cheatedThisRound[playerOrUserId.UserId] == true then
		return true
	end
	local state = states[playerOrUserId]
	if state then
		for _, active in state.active do
			if active then
				return true
			end
		end
	end
	return false
end

local function clearMovementTracking(humanoid: Humanoid)
	local diedConnection = diedConnections[humanoid]
	if diedConnection then
		diedConnection:Disconnect()
		diedConnections[humanoid] = nil
	end
	movement[humanoid] = nil
end

local function restoreMovement(humanoid: Humanoid)
	local old = movement[humanoid]
	clearMovementTracking(humanoid)
	if old then
		humanoid.WalkSpeed = old.walkSpeed
		humanoid.JumpPower = old.jumpPower
		humanoid.JumpHeight = old.jumpHeight
	end
end

function CheatManager.RestoreAllMovement()
	local humanoids: { Humanoid } = {}
	for humanoid in movement do
		table.insert(humanoids, humanoid)
	end
	for _, humanoid in humanoids do
		restoreMovement(humanoid)
	end
	table.clear(movement)
end

local function boostMovement(humanoid: Humanoid)
	if not movement[humanoid] then
		movement[humanoid] = {
			walkSpeed = humanoid.WalkSpeed,
			jumpPower = humanoid.JumpPower,
			jumpHeight = humanoid.JumpHeight,
		}
	end
	if not diedConnections[humanoid] then
		diedConnections[humanoid] = humanoid.Died:Connect(function()
			clearMovementTracking(humanoid)
		end)
	end
	humanoid.WalkSpeed = CheatsConfig.BoostedWalkSpeed
	humanoid.JumpHeight = CheatsConfig.BoostedJumpHeight
	humanoid.JumpPower = CheatsConfig.BoostedJumpPower
end

function CheatManager.Start()
	if started then
		return
	end
	started = true
	local roundState = ReplicatedStorage:WaitForChild("RoundState")
	local remoteFolder = Instance.new("Folder")
	remoteFolder.Name = "CheatRemotes"

	local purchase = Instance.new("RemoteFunction")
	purchase.Name = "PurchaseCheat"
	purchase.Parent = remoteFolder
	local getActive = Instance.new("RemoteFunction")
	getActive.Name = "GetActiveCheats"
	getActive.Parent = remoteFolder
	local changed = Instance.new("RemoteEvent")
	changed.Name = "ActiveCheatsChanged"
	changed.Parent = remoteFolder

	local function applyCharacter(player: Player, character: Model)
		local humanoid = character:WaitForChild("Humanoid", 5)
		if
			humanoid
			and humanoid:IsA("Humanoid")
			and humanoid.Health > 0
			and player.Character == character
			and player.Parent == Players
		then
			if roundState:GetAttribute("Phase") == "Firefight" and CheatManager.HasCheat(player, "bhop") then
				boostMovement(humanoid)
			end
		end
	end

	local function setupPlayer(player: Player)
		stateFor(player)
		characterConnections[player] = player.CharacterAdded:Connect(function(character)
			task.spawn(applyCharacter, player, character)
		end)
		if player.Character then
			task.spawn(applyCharacter, player, player.Character)
		end
	end

	Players.PlayerAdded:Connect(setupPlayer)
	Players.PlayerRemoving:Connect(function(player)
		local connection = characterConnections[player]
		if connection then
			connection:Disconnect()
			characterConnections[player] = nil
		end
		states[player] = nil
		local stale: { Humanoid } = {}
		for humanoid in movement do
			if humanoid.Parent == player.Character or humanoid.Parent == nil then
				table.insert(stale, humanoid)
			end
		end
		for _, humanoid in stale do
			restoreMovement(humanoid)
		end
	end)
	for _, player in Players:GetPlayers() do
		setupPlayer(player)
	end

	purchase.OnServerInvoke = function(player: Player, id: unknown): (boolean, string, Snapshot)
		if player.Parent ~= Players then
			return false, "Player unavailable.", { revision = 0, active = {} }
		end
		if roundState:GetAttribute("Phase") ~= "Prep" then
			return false, "Injection window closed.", snapshot(player)
		end
		local cheat = if typeof(id) == "string" then CheatsConfig.ById[id] else nil
		if not cheat then
			return false, "Unknown script.", snapshot(player)
		end
		local state = stateFor(player)
		if state.active[cheat.id] then
			return false, "Script already injected.", snapshot(player)
		end
		if not PointsManager.DeductPoints(player, cheat.cost) then
			return false, "Insufficient points.", snapshot(player)
		end
		state.active[cheat.id] = true
		state.revision += 1
		cheatedThisRound[player.UserId] = true
		return true, cheat.displayName .. " injected.", snapshot(player)
	end

	getActive.OnServerInvoke = function(player: Player): Snapshot
		return snapshot(player)
	end

	roundState:GetAttributeChangedSignal("Phase"):Connect(function()
		local phase = roundState:GetAttribute("Phase")
		if phase == "Firefight" then
			for _, player in Players:GetPlayers() do
				if player.Character and CheatManager.HasCheat(player, "bhop") then
					task.spawn(applyCharacter, player, player.Character)
				end
			end
		else
			CheatManager.RestoreAllMovement()
		end
		if phase == "Intermission" then
			table.clear(cheatedThisRound)
			for player, state in states do
				table.clear(state.active)
				state.revision += 1
				changed:FireClient(player, snapshot(player))
			end
		end
	end)

	remoteFolder.Parent = ReplicatedStorage
end

return CheatManager
