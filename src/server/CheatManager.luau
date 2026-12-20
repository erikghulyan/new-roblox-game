--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local CheatsConfig = require(ReplicatedStorage.Shared.CheatsConfig)
local ArenaManager = require(script.Parent.ArenaManager)
local DataManager = require(script.Parent.DataManager)
local MatchStats = require(script.Parent.MatchStats)
local CoinsManager = require(script.Parent.CoinsManager)

type CheatIntensity = CheatsConfig.CheatIntensity
type Snapshot = CheatsConfig.Snapshot
type PlayerState = {
	revision: number,
	active: { [string]: boolean },
	intensities: { [string]: CheatIntensity },
}
type MovementStats = { walkSpeed: number, jumpPower: number, jumpHeight: number }
type SpinAxis = "Y" | "Z"
type SpinState = {
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	motorJoint: Motor6D?,
	rigAttachment: Attachment?,
	axis: SpinAxis,
	originalCFrame: CFrame,
	angle: number,
	spinRadPerSec: number,
	gravityLift: number,
	attachment: Attachment,
	vectorForce: VectorForce,
}

local SPINBOT_ATTACHMENT_NAME = "SpinbotAttachment"
local SPINBOT_FORCE_NAME = "SpinbotLift"

local CheatManager = {}
local started = false
local states: { [Player]: PlayerState } = {}
local purchaseLocks: { [Player]: boolean } = {}
local cheatedThisRound: { [number]: boolean } = {}
local undetectedStreaks: { [number]: number } = {}
local movement: { [Humanoid]: MovementStats } = {}
local spinStates: { [Player]: SpinState } = {}
local spinHeartbeatConnection: RBXScriptConnection? = nil
local diedConnections: { [Humanoid]: RBXScriptConnection } = {}
local characterConnections: { [Player]: RBXScriptConnection } = {}
local changedRemote: RemoteEvent? = nil

local function createDefaultIntensities(): { [string]: CheatIntensity }
	local intensities: { [string]: CheatIntensity } = {}
	for _, cheat in CheatsConfig.Scripts do
		intensities[cheat.id] = "closet"
	end
	return intensities
end

local function cloneIntensities(source: { [string]: CheatIntensity }?): { [string]: CheatIntensity }
	local copy: { [string]: CheatIntensity } = {}
	for _, cheat in CheatsConfig.Scripts do
		local value = if source then source[cheat.id] else nil
		copy[cheat.id] = if value == "blatant" then "blatant" else "closet"
	end
	return copy
end

local function emptySnapshot(): Snapshot
	return {
		revision = 0,
		active = {},
		intensities = createDefaultIntensities(),
		undetectedStreak = 0,
		streakMultiplier = CheatsConfig.GetStreakMultiplier(0),
	}
end

local function stateFor(player: Player): PlayerState
	local state = states[player]
	if not state then
		state = {
			revision = 0,
			active = {},
			intensities = createDefaultIntensities(),
		}
		states[player] = state
	end
	return state
end

local function snapshot(player: Player): Snapshot
	local state = stateFor(player)
	local streak = undetectedStreaks[player.UserId] or 0
	return {
		revision = state.revision,
		active = table.clone(state.active),
		intensities = cloneIntensities(state.intensities),
		undetectedStreak = streak,
		streakMultiplier = CheatsConfig.GetStreakMultiplier(streak),
	}
end

local function fireChanged(player: Player)
	local remote = changedRemote
	if remote and player.Parent == Players then
		remote:FireClient(player, snapshot(player))
	end
end

function CheatManager.HasCheat(player: Player, id: string): boolean
	local state = states[player]
	return state ~= nil and state.active[id] == true
end

function CheatManager.GetIntensity(player: Player, id: string): CheatIntensity
	local state = states[player]
	local value = if state then state.intensities[id] else nil
	if value == "blatant" then
		return "blatant"
	end
	return "closet"
end

function CheatManager.GetUndetectedStreak(player: Player): number
	return undetectedStreaks[player.UserId] or 0
end

function CheatManager.GetStreakMultiplier(player: Player): number
	return CheatsConfig.GetStreakMultiplier(undetectedStreaks[player.UserId] or 0)
end

function CheatManager.ResetAllStreaks()
	table.clear(undetectedStreaks)
	for _, player in Players:GetPlayers() do
		local state = stateFor(player)
		state.revision += 1
		fireChanged(player)
	end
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

function CheatManager.ResolvePlayerRoundOutcome(
	userId: number,
	accusedUserId: number?,
	outcome: string?
): (boolean, number)
	if not CheatManager.WasCheating(userId) then
		return false, 1.0
	end

	local player = Players:GetPlayerByUserId(userId)
	if userId == accusedUserId and outcome == "EXPOSED" then
		undetectedStreaks[userId] = 0
		if player and player.Parent == Players then
			local state = stateFor(player)
			state.revision += 1
			fireChanged(player)
		end
		return true, 0
	end

	local nextStreak = (undetectedStreaks[userId] or 0) + 1
	undetectedStreaks[userId] = nextStreak
	local mult = CheatsConfig.GetStreakMultiplier(nextStreak)
	if player and player.Parent == Players then
		MatchStats.RecordUndetectedRound(player)
		DataManager.RecordBestStreak(player, nextStreak)
		local state = stateFor(player)
		state.revision += 1
		fireChanged(player)
	end
	return true, mult
end

local function updateSpinHeartbeat()
	if next(spinStates) == nil then
		if spinHeartbeatConnection then
			spinHeartbeatConnection:Disconnect()
			spinHeartbeatConnection = nil
		end
		return
	end

	if spinHeartbeatConnection then
		return
	end

	spinHeartbeatConnection = RunService.Heartbeat:Connect(function(dt: number)
		local stale: { Player } = {}
		local gravity = Workspace.Gravity
		for player, spinState in spinStates do
			local motorAlive = spinState.motorJoint ~= nil and spinState.motorJoint.Parent ~= nil
			local attAlive = spinState.rigAttachment ~= nil and spinState.rigAttachment.Parent ~= nil
			if
				player.Parent ~= Players
				or spinState.character.Parent == nil
				or spinState.root.Parent == nil
				or spinState.humanoid.Parent == nil
				or spinState.humanoid.Health <= 0
			then
				table.insert(stale, player)
			else
				spinState.angle = (spinState.angle + spinState.spinRadPerSec * dt) % (math.pi * 2)
				local deltaCF = if spinState.axis == "Z"
					then CFrame.Angles(0, 0, spinState.angle)
					else CFrame.Angles(0, spinState.angle, 0)
				if motorAlive and spinState.motorJoint then
					spinState.motorJoint.C0 = spinState.originalCFrame * deltaCF
				elseif attAlive and spinState.rigAttachment then
					spinState.rigAttachment.CFrame = spinState.originalCFrame * deltaCF
				end
				if spinState.vectorForce.Parent ~= nil then
					spinState.vectorForce.Force =
						Vector3.new(0, spinState.root.AssemblyMass * gravity * spinState.gravityLift, 0)
				end
			end
		end

		for _, player in stale do
			local spinState = spinStates[player]
			spinStates[player] = nil
			if spinState then
				if spinState.vectorForce.Parent ~= nil then
					spinState.vectorForce:Destroy()
				end
				if spinState.attachment.Parent ~= nil then
					spinState.attachment:Destroy()
				end
				if spinState.motorJoint and spinState.motorJoint.Parent ~= nil then
					spinState.motorJoint.C0 = spinState.originalCFrame
				elseif spinState.rigAttachment and spinState.rigAttachment.Parent ~= nil then
					spinState.rigAttachment.CFrame = spinState.originalCFrame
				end
			end
		end

		if next(spinStates) == nil and spinHeartbeatConnection then
			spinHeartbeatConnection:Disconnect()
			spinHeartbeatConnection = nil
		end
	end)
end

local function clearSpinState(player: Player)
	local spinState = spinStates[player]
	if not spinState then
		return
	end
	spinStates[player] = nil
	if spinState.vectorForce.Parent ~= nil then
		spinState.vectorForce:Destroy()
	end
	if spinState.attachment.Parent ~= nil then
		spinState.attachment:Destroy()
	end
	if spinState.motorJoint and spinState.motorJoint.Parent ~= nil then
		spinState.motorJoint.C0 = spinState.originalCFrame
	elseif spinState.rigAttachment and spinState.rigAttachment.Parent ~= nil then
		spinState.rigAttachment.CFrame = spinState.originalCFrame
	end
	updateSpinHeartbeat()
end

local function clearSpinForHumanoid(humanoid: Humanoid)
	local playersToClear: { Player } = {}
	for player, spinState in spinStates do
		if spinState.humanoid == humanoid then
			table.insert(playersToClear, player)
		end
	end
	for _, player in playersToClear do
		clearSpinState(player)
	end
end

local function destroyExistingSpinInstances(root: BasePart)
	local existingForce = root:FindFirstChild(SPINBOT_FORCE_NAME)
	if existingForce then
		existingForce:Destroy()
	end
	local existingAttachment = root:FindFirstChild(SPINBOT_ATTACHMENT_NAME)
	if existingAttachment then
		existingAttachment:Destroy()
	end
end

local function findRootSpinTarget(character: Model, root: BasePart): (Motor6D?, Attachment?, SpinAxis)
	local r6Joint = root:FindFirstChild("RootJoint")
	if r6Joint and r6Joint:IsA("Motor6D") then
		return r6Joint, nil, "Z"
	end
	local lowerTorso = character:FindFirstChild("LowerTorso")
	if lowerTorso and lowerTorso:IsA("BasePart") then
		local r15Root = lowerTorso:FindFirstChild("Root")
		if r15Root and r15Root:IsA("Motor6D") then
			return r15Root, nil, "Y"
		end
		if r15Root and r15Root:IsA("AnimationConstraint") and r15Root.Attachment0 then
			return nil, r15Root.Attachment0, "Y"
		end
	end
	local rootRigAttachment = root:FindFirstChild("RootRigAttachment")
	if rootRigAttachment and rootRigAttachment:IsA("Attachment") then
		return nil, rootRigAttachment, "Y"
	end
	return nil, nil, "Y"
end

local function clearMovementTracking(humanoid: Humanoid)
	local diedConnection = diedConnections[humanoid]
	if diedConnection then
		diedConnection:Disconnect()
		diedConnections[humanoid] = nil
	end
	movement[humanoid] = nil
	clearSpinForHumanoid(humanoid)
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

	local spinningPlayers: { Player } = {}
	for player in spinStates do
		table.insert(spinningPlayers, player)
	end
	for _, player in spinningPlayers do
		clearSpinState(player)
	end
	updateSpinHeartbeat()
end

local function applyMovementForPlayer(player: Player, character: Model)
	if player.Parent ~= Players or player.Character ~= character or character.Parent == nil then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end

	local hasBhop = CheatManager.HasCheat(player, "bhop")
	local hasSpinbot = CheatManager.HasCheat(player, "spinbot")
	if not hasBhop and not hasSpinbot then
		restoreMovement(humanoid)
		clearSpinState(player)
		return
	end

	local baseStats = movement[humanoid]
	if not baseStats then
		baseStats = {
			walkSpeed = humanoid.WalkSpeed,
			jumpPower = humanoid.JumpPower,
			jumpHeight = humanoid.JumpHeight,
		}
		movement[humanoid] = baseStats
	end
	if not diedConnections[humanoid] then
		diedConnections[humanoid] = humanoid.Died:Connect(function()
			clearMovementTracking(humanoid)
		end)
	end

	local targetWalkSpeed = baseStats.walkSpeed
	local targetJumpHeight = baseStats.jumpHeight
	local targetJumpPower = baseStats.jumpPower

	if hasBhop then
		local bhopSpec = CheatsConfig.BhopByIntensity[CheatManager.GetIntensity(player, "bhop")]
		targetWalkSpeed = math.max(targetWalkSpeed, bhopSpec.walkSpeed)
		targetJumpHeight = math.max(targetJumpHeight, bhopSpec.jumpHeight)
		targetJumpPower = math.max(targetJumpPower, bhopSpec.jumpPower)
	end

	if hasSpinbot then
		local spinSpec = CheatsConfig.SpinbotByIntensity[CheatManager.GetIntensity(player, "spinbot")]
		targetJumpHeight = math.max(targetJumpHeight, spinSpec.jumpHeight)
		targetJumpPower = math.max(targetJumpPower, spinSpec.jumpPower)

		local root = character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			local existingSpin = spinStates[player]
			local motorJoint, rigAttachment, axis = findRootSpinTarget(character, root)
			if
				existingSpin
				and existingSpin.character == character
				and existingSpin.humanoid == humanoid
				and existingSpin.root == root
				and existingSpin.motorJoint == motorJoint
				and existingSpin.rigAttachment == rigAttachment
				and existingSpin.attachment.Parent == root
				and existingSpin.vectorForce.Parent == root
			then
				existingSpin.spinRadPerSec = spinSpec.spinRadPerSec
				existingSpin.gravityLift = spinSpec.gravityLift
				existingSpin.vectorForce.Force =
					Vector3.new(0, root.AssemblyMass * Workspace.Gravity * spinSpec.gravityLift, 0)
			else
				clearSpinState(player)
				destroyExistingSpinInstances(root)
				local attachment = Instance.new("Attachment")
				attachment.Name = SPINBOT_ATTACHMENT_NAME
				attachment.Parent = root

				local vectorForce = Instance.new("VectorForce")
				vectorForce.Name = SPINBOT_FORCE_NAME
				vectorForce.Attachment0 = attachment
				vectorForce.RelativeTo = Enum.ActuatorRelativeTo.World
				vectorForce.ApplyAtCenterOfMass = true
				vectorForce.Force = Vector3.new(0, root.AssemblyMass * Workspace.Gravity * spinSpec.gravityLift, 0)
				vectorForce.Parent = root

				local originalCF = if motorJoint
					then motorJoint.C0
					elseif rigAttachment then rigAttachment.CFrame
					else CFrame.identity

				spinStates[player] = {
					character = character,
					humanoid = humanoid,
					root = root,
					motorJoint = motorJoint,
					rigAttachment = rigAttachment,
					axis = axis,
					originalCFrame = originalCF,
					angle = 0,
					spinRadPerSec = spinSpec.spinRadPerSec,
					gravityLift = spinSpec.gravityLift,
					attachment = attachment,
					vectorForce = vectorForce,
				}
				updateSpinHeartbeat()
			end
		else
			clearSpinState(player)
		end
	else
		clearSpinState(player)
	end

	humanoid.WalkSpeed = targetWalkSpeed
	humanoid.JumpHeight = targetJumpHeight
	humanoid.JumpPower = targetJumpPower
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
	local setIntensity = Instance.new("RemoteFunction")
	setIntensity.Name = "SetCheatIntensity"
	setIntensity.Parent = remoteFolder
	local getActive = Instance.new("RemoteFunction")
	getActive.Name = "GetActiveCheats"
	getActive.Parent = remoteFolder
	local changed = Instance.new("RemoteEvent")
	changed.Name = "ActiveCheatsChanged"
	changed.Parent = remoteFolder
	changedRemote = changed

	local function applyCharacter(player: Player, character: Model)
		local humanoid = character:WaitForChild("Humanoid", 5)
		local root = character:WaitForChild("HumanoidRootPart", 5)
		if
			humanoid
			and humanoid:IsA("Humanoid")
			and root
			and root:IsA("BasePart")
			and humanoid.Health > 0
			and player.Character == character
			and player.Parent == Players
		then
			if
				roundState:GetAttribute("Phase") == "Firefight"
				and (CheatManager.HasCheat(player, "bhop") or CheatManager.HasCheat(player, "spinbot"))
			then
				applyMovementForPlayer(player, character)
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
		clearSpinState(player)
		states[player] = nil
		purchaseLocks[player] = nil
		undetectedStreaks[player.UserId] = nil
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

	local function handlePurchase(player: Player, id: unknown): (boolean, string, Snapshot)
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
		if not CoinsManager.DeductMatchCoins(player, cheat.cost) then
			return false, "Insufficient Coins.", snapshot(player)
		end
		state.active[cheat.id] = true
		state.revision += 1
		cheatedThisRound[player.UserId] = true
		fireChanged(player)
		return true, cheat.displayName .. " injected.", snapshot(player)
	end

	purchase.OnServerInvoke = function(player: Player, id: unknown): (boolean, string, Snapshot)
		if player.Parent ~= Players then
			return false, "Player unavailable.", emptySnapshot()
		end
		if purchaseLocks[player] then
			return false, "Injection already in progress.", snapshot(player)
		end
		purchaseLocks[player] = true
		local ok, message, nextSnapshot = handlePurchase(player, id)
		purchaseLocks[player] = nil
		return ok, message, nextSnapshot
	end

	setIntensity.OnServerInvoke = function(
		player: Player,
		cheatId: unknown,
		intensity: unknown
	): (boolean, string, Snapshot)
		if player.Parent ~= Players then
			return false, "Player unavailable.", emptySnapshot()
		end
		local cheat = if typeof(cheatId) == "string" then CheatsConfig.ById[cheatId] else nil
		if not cheat then
			return false, "Unknown script.", snapshot(player)
		end
		if intensity ~= "closet" and intensity ~= "blatant" then
			return false, "Invalid intensity.", snapshot(player)
		end
		local state = stateFor(player)
		local phase = roundState:GetAttribute("Phase")
		local canChange = phase == "Prep" or (phase == "Firefight" and state.active[cheat.id] == true)
		if not canChange then
			return false, "Intensity cannot be changed right now.", snapshot(player)
		end
		state.intensities[cheat.id] = intensity
		state.revision += 1
		if phase == "Firefight" then
			if
				state.active[cheat.id] == true
				and (cheat.id == "silentAim" or cheat.id == "hitboxExpander" or cheat.id == "spinbot")
			then
				ArenaManager.ClearSpawnProtection(player)
			end
			if cheat.id == "bhop" or cheat.id == "spinbot" then
				local character = player.Character
				if character then
					applyMovementForPlayer(player, character)
				end
			end
		end
		fireChanged(player)
		return true, cheat.displayName .. " set to " .. string.upper(intensity) .. ".", snapshot(player)
	end

	getActive.OnServerInvoke = function(player: Player): Snapshot
		if player.Parent ~= Players then
			return emptySnapshot()
		end
		return snapshot(player)
	end

	roundState:GetAttributeChangedSignal("Phase"):Connect(function()
		local phase = roundState:GetAttribute("Phase")
		if phase == "Firefight" then
			for _, player in Players:GetPlayers() do
				local character = player.Character
				if
					character and (CheatManager.HasCheat(player, "bhop") or CheatManager.HasCheat(player, "spinbot"))
				then
					task.spawn(applyCharacter, player, character)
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
				fireChanged(player)
			end
		end
	end)

	remoteFolder.Parent = ReplicatedStorage
end

return CheatManager
