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
local PracticeManager = require(script.Parent.PracticeManager)
local InformationAbilities = require(script.Parent.InformationAbilities)
local CombatAbilities = require(script.Parent.CombatAbilities)
local ParticipationManager = require(script.Parent.ParticipationManager)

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
local detachedStates: { [number]: PlayerState } = {}
local purchaseLocks: { [Player]: boolean } = {}
local cheatedThisRound: { [number]: boolean } = {}
local undetectedStreaks: { [number]: number } = {}
local activeUntilByUserId: { [number]: { [string]: number } } = {}
local cooldownUntilByUserId: { [number]: { [string]: number } } = {}
local usedUtilityByUserId: { [number]: boolean } = {}
local selectedUtilityByUserId: { [number]: string } = {}
local chargesByUserId: { [number]: { [string]: number } } = {}
local movement: { [Humanoid]: MovementStats } = {}
local lastBoostedJumpAt: { [Humanoid]: number } = {}
local bhopCooldownTokens: { [Humanoid]: number } = {}
local spinStates: { [Player]: SpinState } = {}
local spinHeartbeatConnection: RBXScriptConnection? = nil
local diedConnections: { [Humanoid]: RBXScriptConnection } = {}
local stateChangedConnections: { [Humanoid]: RBXScriptConnection } = {}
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

local function countActive(active: { [string]: boolean }): number
	local count = 0
	for _, isActive in active do
		if isActive then
			count += 1
		end
	end
	return count
end

local function emptySnapshot(): Snapshot
	return {
		revision = 0,
		active = {},
		intensities = createDefaultIntensities(),
		undetectedStreak = 0,
		streakMultiplier = CheatsConfig.GetStreakMultiplier(0),
		maxSlots = CheatsConfig.MaxScriptsPerRound,
		activeCount = 0,
		cooldowns = {},
		activeDurations = {},
		utilityId = "traceJam",
		utilityCharges = CheatsConfig.TraceJamCharges,
		charges = {},
	}
end

local function stateFor(player: Player): PlayerState
	local state = states[player]
	if not state then
		state = detachedStates[player.UserId]
			or {
				revision = 0,
				active = {},
				intensities = createDefaultIntensities(),
			}
		states[player] = state
		detachedStates[player.UserId] = nil
	end
	return state
end

local function snapshot(player: Player): Snapshot
	local state = stateFor(player)
	local userId = player.UserId
	local streak = undetectedStreaks[userId] or 0
	local now = time()

	local cooldowns: { [string]: number } = {}
	local userCooldowns = cooldownUntilByUserId[userId]
	if userCooldowns then
		for cheatId, expiry in userCooldowns do
			local remaining = expiry - now
			if remaining > 0 then
				cooldowns[cheatId] = remaining
			end
		end
	end

	local activeDurations: { [string]: number } = {}
	local activeTimes = activeUntilByUserId[userId]
	if activeTimes then
		for id, expiry in activeTimes do
			local remaining = expiry - now
			if remaining > 0 then
				activeDurations[id] = remaining
			end
		end
	end

	return {
		revision = state.revision,
		active = table.clone(state.active),
		intensities = cloneIntensities(state.intensities),
		undetectedStreak = streak,
		streakMultiplier = CheatsConfig.GetStreakMultiplier(streak),
		maxSlots = CheatsConfig.MaxScriptsPerRound,
		activeCount = countActive(state.active),
		cooldowns = cooldowns,
		activeDurations = activeDurations,
		utilityId = selectedUtilityByUserId[userId] or "traceJam",
		utilityCharges = if usedUtilityByUserId[userId] then 0 else CheatsConfig.TraceJamCharges,
		charges = table.clone(chargesByUserId[userId] or {}),
	}
end

local function fireChanged(player: Player)
	local remote = changedRemote
	if remote and player.Parent == Players then
		remote:FireClient(player, snapshot(player))
	end
end

function CheatManager.ConsumeStabilizerShot(player: Player)
	local userId = player.UserId
	local state = states[player]
	local activeTimes = activeUntilByUserId[userId]
	local charges = chargesByUserId[userId]
	if
		not state
		or not state.active.stabilizer
		or not activeTimes
		or (activeTimes.stabilizer or 0) <= time()
		or not charges
		or (charges.stabilizer or 0) <= 0
	then
		return
	end
	charges.stabilizer -= 1
	if charges.stabilizer == 0 then
		activeTimes.stabilizer = nil
	end
	state.revision += 1
	fireChanged(player)
end

function CheatManager.HasCheat(player: Player, id: string): boolean
	local state = states[player]
	return state ~= nil and state.active[id] == true
end

function CheatManager.IsSpinbotActive(player: Player): boolean
	local activeTimes = activeUntilByUserId[player.UserId]
	local activeUntil = if activeTimes then activeTimes.spinbot else nil
	if activeUntil == nil or time() >= activeUntil then
		return false
	end
	return CheatManager.HasCheat(player, "spinbot")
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
	local participant = player or ParticipationManager.GetParticipant(userId)
	if participant and ParticipationManager.IsCompetitiveParticipant(userId) then
		MatchStats.RecordUndetectedRound(participant)
		DataManager.RecordBestStreak(participant, nextStreak)
	end
	if player and player.Parent == Players then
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
				local velocity = spinState.root.AssemblyLinearVelocity
				local horizontal = Vector3.new(velocity.X, 0, velocity.Z)
				if horizontal.Magnitude > CheatsConfig.SpinbotMaxHorizontalSpeed then
					horizontal = horizontal.Unit * CheatsConfig.SpinbotMaxHorizontalSpeed
				end
				spinState.root.AssemblyLinearVelocity =
					Vector3.new(horizontal.X, math.min(velocity.Y, CheatsConfig.SpinbotMaxUpwardSpeed), horizontal.Z)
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

local function clearBhopTracking(humanoid: Humanoid)
	local stateChangedConnection = stateChangedConnections[humanoid]
	if stateChangedConnection then
		stateChangedConnection:Disconnect()
		stateChangedConnections[humanoid] = nil
	end
	lastBoostedJumpAt[humanoid] = nil
	bhopCooldownTokens[humanoid] = nil
end

local function clearMovementTracking(humanoid: Humanoid)
	local diedConnection = diedConnections[humanoid]
	if diedConnection then
		diedConnection:Disconnect()
		diedConnections[humanoid] = nil
	end
	clearBhopTracking(humanoid)
	movement[humanoid] = nil
	clearSpinForHumanoid(humanoid)
end

local function computeTargetMovement(
	player: Player,
	humanoid: Humanoid,
	baseStats: MovementStats
): (number, number, number)
	local hasBhop = CheatManager.HasCheat(player, "bhop")
	local isSpinbotActive = CheatManager.IsSpinbotActive(player)
	local targetWalkSpeed = baseStats.walkSpeed
	local targetJumpHeight = baseStats.jumpHeight
	local targetJumpPower = baseStats.jumpPower

	if hasBhop then
		local bhopSpec = CheatsConfig.BhopByIntensity[CheatManager.GetIntensity(player, "bhop")]
		targetWalkSpeed = math.max(targetWalkSpeed, bhopSpec.walkSpeed)
		local lastJump = lastBoostedJumpAt[humanoid]
		local bhopJumpReady = lastJump == nil or (time() - lastJump) >= CheatsConfig.BhopJumpCooldown
		if bhopJumpReady then
			targetJumpHeight = math.max(targetJumpHeight, bhopSpec.jumpHeight)
			targetJumpPower = math.max(targetJumpPower, bhopSpec.jumpPower)
		end
	end

	if isSpinbotActive then
		local spinSpec = CheatsConfig.SpinbotByIntensity[CheatManager.GetIntensity(player, "spinbot")]
		targetJumpHeight = math.max(targetJumpHeight, spinSpec.jumpHeight)
		targetJumpPower = math.max(targetJumpPower, spinSpec.jumpPower)
	end

	return targetWalkSpeed, targetJumpHeight, targetJumpPower
end

local function scheduleBhopRestore(player: Player, humanoid: Humanoid, delaySec: number)
	local token = (bhopCooldownTokens[humanoid] or 0) + 1
	bhopCooldownTokens[humanoid] = token
	task.delay(math.max(0, delaySec) + 0.01, function()
		if bhopCooldownTokens[humanoid] ~= token then
			return
		end
		if player.Parent ~= Players or humanoid.Parent == nil or humanoid.Health <= 0 then
			return
		end
		local baseStats = movement[humanoid]
		if not baseStats then
			return
		end
		local lastJump = lastBoostedJumpAt[humanoid]
		if lastJump ~= nil then
			local remaining = CheatsConfig.BhopJumpCooldown - (time() - lastJump)
			if remaining > 0 then
				scheduleBhopRestore(player, humanoid, remaining)
				return
			end
		end
		local _, targetJumpHeight, targetJumpPower = computeTargetMovement(player, humanoid, baseStats)
		humanoid.JumpHeight = targetJumpHeight
		humanoid.JumpPower = targetJumpPower
	end)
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
	local isSpinbotActive = CheatManager.IsSpinbotActive(player)
	if not hasBhop and not isSpinbotActive then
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

	if hasBhop then
		if not stateChangedConnections[humanoid] then
			stateChangedConnections[humanoid] = humanoid.StateChanged:Connect(function(_, newState)
				if newState ~= Enum.HumanoidStateType.Jumping then
					return
				end
				if player.Parent ~= Players or humanoid.Parent == nil or humanoid.Health <= 0 then
					return
				end
				if not CheatManager.HasCheat(player, "bhop") then
					return
				end
				local currentBase = movement[humanoid]
				if not currentBase then
					return
				end
				local now = time()
				local lastJump = lastBoostedJumpAt[humanoid]
				if lastJump == nil or (now - lastJump) >= CheatsConfig.BhopJumpCooldown then
					lastBoostedJumpAt[humanoid] = now
					-- Drop jump boost after this frame's impulse so follow-up jumps obey the cooldown rhythm.
					task.defer(function()
						if player.Parent ~= Players or humanoid.Parent == nil or humanoid.Health <= 0 then
							return
						end
						local deferredBase = movement[humanoid]
						if not deferredBase then
							return
						end
						local _, deferredJumpHeight, deferredJumpPower =
							computeTargetMovement(player, humanoid, deferredBase)
						humanoid.JumpHeight = deferredJumpHeight
						humanoid.JumpPower = deferredJumpPower
					end)
					scheduleBhopRestore(player, humanoid, CheatsConfig.BhopJumpCooldown)
				else
					local remaining = CheatsConfig.BhopJumpCooldown - (now - lastJump)
					local _, droppedJumpHeight, droppedJumpPower = computeTargetMovement(player, humanoid, currentBase)
					humanoid.JumpHeight = droppedJumpHeight
					humanoid.JumpPower = droppedJumpPower
					scheduleBhopRestore(player, humanoid, remaining)
				end
			end)
		end
	else
		clearBhopTracking(humanoid)
	end

	local targetWalkSpeed, targetJumpHeight, targetJumpPower = computeTargetMovement(player, humanoid, baseStats)

	if isSpinbotActive then
		local spinSpec = CheatsConfig.SpinbotByIntensity[CheatManager.GetIntensity(player, "spinbot")]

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
	local activateScript = Instance.new("RemoteFunction")
	activateScript.Name = "ActivateScript"
	activateScript.Parent = remoteFolder
	local selectUtility = Instance.new("RemoteFunction")
	selectUtility.Name = "SelectUtility"
	selectUtility.Parent = remoteFolder
	local getActive = Instance.new("RemoteFunction")
	getActive.Name = "GetActiveCheats"
	getActive.Parent = remoteFolder
	local changed = Instance.new("RemoteEvent")
	changed.Name = "ActiveCheatsChanged"
	changed.Parent = remoteFolder
	changedRemote = changed
	local abilityCue = Instance.new("RemoteEvent")
	abilityCue.Name = "AbilityCue"
	abilityCue.Parent = remoteFolder
	local pingReveal = Instance.new("RemoteEvent")
	pingReveal.Name = "GhostPingReveal"
	pingReveal.Parent = remoteFolder
	local flashPulse = Instance.new("RemoteEvent")
	flashPulse.Name = "FlashPulseHit"
	flashPulse.Parent = remoteFolder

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
				and (CheatManager.HasCheat(player, "bhop") or CheatManager.IsSpinbotActive(player))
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
		InformationAbilities.ClearPlayer(player)
		detachedStates[player.UserId] = states[player]
		states[player] = nil
		purchaseLocks[player] = nil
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
		if
			roundState:GetAttribute("Phase") ~= "Prep"
			or not ParticipationManager.IsEligible(player)
			or PracticeManager.IsInPractice(player)
		then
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
		local activeCount = countActive(state.active)
		if activeCount >= CheatsConfig.MaxScriptsPerRound then
			return false,
				string.format("Script limit reached (%d/%d slots).", activeCount, CheatsConfig.MaxScriptsPerRound),
				snapshot(player)
		end
		if not CoinsManager.DeductMatchCoins(player, cheat.cost) then
			return false, "Insufficient Coins.", snapshot(player)
		end
		state.active[cheat.id] = true
		if cheat.id == "burstDash" then
			local charges = chargesByUserId[player.UserId] or {}
			if charges.burstDash == nil then
				charges.burstDash = CheatsConfig.BurstDashCharges
			end
			chargesByUserId[player.UserId] = charges
		end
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
		local canChange = ParticipationManager.IsEligible(player)
			and not PracticeManager.IsInPractice(player)
			and (phase == "Prep" or (phase == "Firefight" and state.active[cheat.id] == true))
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

	selectUtility.OnServerInvoke = function(player: Player, id: unknown): (boolean, string, Snapshot)
		if player.Parent ~= Players then
			return false, "Player unavailable.", emptySnapshot()
		end
		if
			roundState:GetAttribute("Phase") ~= "Prep"
			or not ParticipationManager.IsEligible(player)
			or PracticeManager.IsInPractice(player)
		then
			return false, "Choose a utility during Prep.", snapshot(player)
		end
		if typeof(id) ~= "string" or not CheatsConfig.Utilities[id] then
			return false, "Unknown utility.", snapshot(player)
		end
		selectedUtilityByUserId[player.UserId] = id
		local state = stateFor(player)
		state.revision += 1
		fireChanged(player)
		return true, CheatsConfig.Utilities[id].displayName .. " selected.", snapshot(player)
	end

	activateScript.OnServerInvoke = function(player: Player, requestedId: unknown): (boolean, string, Snapshot)
		if player.Parent ~= Players then
			return false, "Player unavailable.", emptySnapshot()
		end
		if
			roundState:GetAttribute("Phase") ~= "Firefight"
			or not ParticipationManager.IsEligible(player)
			or PracticeManager.IsInPractice(player)
		then
			return false, "Abilities can only be activated during Firefight.", snapshot(player)
		end
		if typeof(requestedId) ~= "string" then
			return false, "Unknown ability.", snapshot(player)
		end
		local id = requestedId
		local state = stateFor(player)
		local isUtility = CheatsConfig.Utilities[id] ~= nil
		local cheat = CheatsConfig.ById[id]
		if not isUtility and (not cheat or not cheat.isActivatable or state.active[id] ~= true) then
			return false, "Ability not available.", snapshot(player)
		end
		local character = player.Character
		local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if
			not character
			or character.Parent == nil
			or not humanoid
			or humanoid.Health <= 0
			or not root
			or not root:IsA("BasePart")
		then
			return false, "Must be alive to activate.", snapshot(player)
		end
		local userId = player.UserId
		if isUtility and id ~= (selectedUtilityByUserId[userId] or "traceJam") then
			return false, "Utility not selected.", snapshot(player)
		end
		local now = time()
		local cooldowns = cooldownUntilByUserId[userId]
		if not cooldowns then
			cooldowns = {}
			cooldownUntilByUserId[userId] = cooldowns
		end
		if now < (cooldowns[id] or 0) then
			return false, "Ability recharging.", snapshot(player)
		end
		if isUtility and usedUtilityByUserId[userId] then
			return false, "Utility used this round.", snapshot(player)
		end

		local duration: number
		local cooldown: number
		local charges = chargesByUserId[userId] or {}
		chargesByUserId[userId] = charges
		local mode = CheatManager.GetIntensity(player, id)
		if id == "spinbot" then
			duration = CheatsConfig.SpinbotActiveDuration
			cooldown = CheatsConfig.SpinbotCooldown
		elseif id == "ghostPing" then
			local spec = CheatsConfig.GhostPingByIntensity[mode]
			duration = spec.duration
			cooldown = CheatsConfig.GhostPingCooldown
			local points = InformationAbilities.GhostPing(player, root.Position, spec.range)
			pingReveal:FireClient(player, points, duration, mode)
			InformationAbilities.PlayCue(abilityCue, root.Position, id, spec.cueRange)
		elseif id == "falseSignal" then
			duration = CheatsConfig.FalseSignalDuration
			cooldown = CheatsConfig.FalseSignalCooldown
			if not InformationAbilities.FalseSignal(player, character, root, mode, abilityCue) then
				return false, "No valid decoy space. Move into open ground.", snapshot(player)
			end
		elseif id == "traceJam" then
			duration = CheatsConfig.TraceJamDuration
			cooldown = 0
			usedUtilityByUserId[userId] = true
			InformationAbilities.TraceJam(player, character)
			InformationAbilities.PlayCue(abilityCue, root.Position, id, CheatsConfig.AbilityCueRange)
		elseif id == "flashPulse" then
			duration = CheatsConfig.FlashPulseDuration
			cooldown = 0
			usedUtilityByUserId[userId] = true
			CombatAbilities.FlashPulse(player, character, root, flashPulse)
			InformationAbilities.PlayCue(abilityCue, root.Position, id, CheatsConfig.AbilityCueRange)
		elseif id == "burstDash" then
			duration = 0.2
			cooldown = CheatsConfig.BurstDashCooldown
			if (charges.burstDash or 0) <= 0 then
				return false, "Dash charges used this round.", snapshot(player)
			end
			if not CombatAbilities.BurstDash(character, root, humanoid, mode) then
				return false, "Dash path blocked or unsafe.", snapshot(player)
			end
			charges.burstDash -= 1
			InformationAbilities.PlayCue(abilityCue, root.Position, id, CheatsConfig.AbilityCueRange)
		elseif id == "stabilizer" then
			duration = CheatsConfig.StabilizerDuration
			cooldown = CheatsConfig.StabilizerCooldown
			charges.stabilizer = CheatsConfig.StabilizerShots
			InformationAbilities.PlayCue(abilityCue, root.Position, id, if mode == "blatant" then 55 else 22)
		else
			return false, "Unknown ability.", snapshot(player)
		end

		local activeTimes = activeUntilByUserId[userId]
		if not activeTimes then
			activeTimes = {}
			activeUntilByUserId[userId] = activeTimes
		end
		local expiry = now + duration
		activeTimes[id] = expiry
		cooldowns[id] = now + cooldown
		if not isUtility or id == "flashPulse" then
			ArenaManager.ClearSpawnProtection(player)
		end
		if id == "spinbot" then
			applyMovementForPlayer(player, character)
			local velocity = root.AssemblyLinearVelocity
			root.AssemblyLinearVelocity =
				Vector3.new(velocity.X, math.max(velocity.Y, CheatsConfig.SpinbotActivationLift), velocity.Z)
			InformationAbilities.PlayCue(abilityCue, root.Position, id, CheatsConfig.AbilityCueRange)
		end
		state.revision += 1
		fireChanged(player)

		task.delay(duration, function()
			if activeUntilByUserId[userId] ~= activeTimes or activeTimes[id] ~= expiry then
				return
			end
			activeTimes[id] = nil
			if id == "stabilizer" then
				charges.stabilizer = 0
			end
			local connectedPlayer = Players:GetPlayerByUserId(userId)
			if not connectedPlayer then
				return
			end
			if id == "spinbot" then
				local currentCharacter = connectedPlayer.Character
				local currentHumanoid = if currentCharacter
					then currentCharacter:FindFirstChildOfClass("Humanoid")
					else nil
				if
					currentCharacter
					and currentHumanoid
					and currentHumanoid.Health > 0
					and roundState:GetAttribute("Phase") == "Firefight"
				then
					applyMovementForPlayer(connectedPlayer, currentCharacter)
				else
					clearSpinState(connectedPlayer)
				end
			end
			local currentState = states[connectedPlayer]
			if currentState then
				currentState.revision += 1
				fireChanged(connectedPlayer)
			end
		end)

		return true,
			(if isUtility then CheatsConfig.Utilities[id].displayName else (cheat :: CheatsConfig.Cheat).displayName)
				.. " activated.",
			snapshot(player)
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
				if character and (CheatManager.HasCheat(player, "bhop") or CheatManager.IsSpinbotActive(player)) then
					task.spawn(applyCharacter, player, character)
				end
			end
		else
			CheatManager.RestoreAllMovement()
			InformationAbilities.ClearAll()
			CombatAbilities.Clear()
		end
		if phase == "Intermission" then
			table.clear(detachedStates)
			table.clear(cheatedThisRound)
			table.clear(activeUntilByUserId)
			table.clear(cooldownUntilByUserId)
			table.clear(usedUtilityByUserId)
			table.clear(chargesByUserId)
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
