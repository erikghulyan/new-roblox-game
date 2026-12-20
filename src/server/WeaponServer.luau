--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.WeaponConfig)
local CheatsConfig = require(ReplicatedStorage.Shared.CheatsConfig)
local ArenaManager = require(script.Parent.ArenaManager)
local CheatManager = require(script.Parent.CheatManager)
local CoinsManager = require(script.Parent.CoinsManager)
local MatchStats = require(script.Parent.MatchStats)
local PracticeManager = require(script.Parent.PracticeManager)
local ReplayRecorder = require(script.Parent.ReplayRecorder)
local TrainingTarget = require(script.Parent.TrainingTarget)
local TribunalManager = require(script.Parent.TribunalManager)
local ParticipationManager = require(script.Parent.ParticipationManager)

type WeaponId = Config.WeaponId
type WeaponSpec = Config.WeaponSpec

type WeaponState = {
	equippedWeaponId: WeaponId,
	owned: { [string]: boolean },
	ammo: number,
	lastShot: number,
	reloading: boolean,
	reloadToken: number,
}

local WeaponServer = {}
local states: { [Player]: WeaponState } = {}
local detachedStates: { [number]: WeaponState } = {}
local purchaseLocks: { [Player]: boolean } = {}
local lastReloadRequest: { [Player]: number } = {}
local started = false
local spreadRng = Random.new()

local function isFiniteVector(value: unknown): boolean
	if typeof(value) ~= "Vector3" then
		return false
	end
	return value.X == value.X
		and value.Y == value.Y
		and value.Z == value.Z
		and math.abs(value.X) < math.huge
		and math.abs(value.Y) < math.huge
		and math.abs(value.Z) < math.huge
end

local function isOpponent(shooter: Player, target: Player): boolean
	return shooter ~= target
		and ParticipationManager.IsEligible(target)
		and (shooter.Neutral or target.Neutral or shooter.Team == nil or shooter.Team ~= target.Team)
end

local function livingHumanoid(character: Model): Humanoid?
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health > 0 then
		return humanoid
	end
	return nil
end

local function getWeaponSpec(weaponId: WeaponId): WeaponSpec
	return Config.ById[weaponId] or Config.ById[Config.DefaultWeaponId]
end

local function combatTargets(shooter: Player): { Model }
	local targets: { Model } = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if isOpponent(shooter, player) and character and livingHumanoid(character) then
			table.insert(targets, character)
		end
	end
	local dummy = TrainingTarget.GetTarget()
	if dummy and livingHumanoid(dummy) then
		table.insert(targets, dummy)
	end
	return targets
end

local function rayParams(character: Model): RaycastParams
	local excluded: { Instance } = { character }
	for _, player in Players:GetPlayers() do
		local targetCharacter = player.Character
		if targetCharacter then
			for _, child in targetCharacter:GetChildren() do
				if child:IsA("Accessory") then
					table.insert(excluded, child)
				end
			end
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = excluded
	params.IgnoreWater = true
	return params
end

local function applySpreadCone(direction: Vector3, spreadDeg: number): Vector3
	if spreadDeg <= 0 then
		return direction
	end
	local thetaMax = math.rad(spreadDeg)
	local cosMax = math.cos(thetaMax)
	local cosTheta = cosMax + spreadRng:NextNumber() * (1 - cosMax)
	local sinTheta = math.sqrt(math.max(0, 1 - cosTheta * cosTheta))
	local phi = spreadRng:NextNumber() * (2 * math.pi)
	local up = if math.abs(direction.Y) < 0.99 then Vector3.yAxis else Vector3.xAxis
	local right = direction:Cross(up).Unit
	local orthoUp = right:Cross(direction).Unit
	return (direction * cosTheta + (right * math.cos(phi) + orthoUp * math.sin(phi)) * sinTheta).Unit
end

local function redirectedHit(
	origin: Vector3,
	direction: Vector3,
	targets: { Model },
	params: RaycastParams,
	maxRange: number,
	fovDegrees: number
): RaycastResult?
	local nearest = maxRange
	local selected: RaycastResult? = nil
	local cone = math.cos(math.rad(fovDegrees))
	for _, target in targets do
		local part = target:FindFirstChild("Head") or target:FindFirstChild("HumanoidRootPart")
		if part and part:IsA("BasePart") then
			local offset = part.Position - origin
			local distance = offset.Magnitude
			if distance > 0 and distance <= nearest and direction:Dot(offset.Unit) >= cone then
				local result = Workspace:Raycast(origin, offset, params)
				if result and result.Instance:IsDescendantOf(target) then
					nearest = distance
					selected = result
				end
			end
		end
	end
	return selected
end

local HITBOX_CHECK_PARTS: { { name: string, isHead: boolean } } = {
	{ name = "Head", isHead = true },
	{ name = "UpperTorso", isHead = false },
	{ name = "Torso", isHead = false },
	{ name = "HumanoidRootPart", isHead = false },
}

local function expandedHitboxCheck(
	origin: Vector3,
	direction: Vector3,
	targets: { Model },
	params: RaycastParams,
	maxRange: number,
	headExpand: number,
	torsoExpand: number
): (Model?, boolean, Vector3?)
	local bestTarget: Model? = nil
	local bestHeadshot = false
	local bestHitPos: Vector3? = nil
	local bestT = math.huge

	for _, target in targets do
		for _, spec in HITBOX_CHECK_PARTS do
			local part = target:FindFirstChild(spec.name)
			if not part or not part:IsA("BasePart") then
				continue
			end

			local offset = part.Position - origin
			if offset.Magnitude <= 0 or offset.Magnitude > maxRange then
				continue
			end

			local t = offset:Dot(direction)
			if t <= 0 or t > maxRange then
				continue
			end
			local closestPoint = origin + direction * t
			local dist = (part.Position - closestPoint).Magnitude
			local expandRadius = if spec.isHead then headExpand else torsoExpand

			if dist > (part.Size.Magnitude * 0.5) + expandRadius then
				continue
			end

			local losResult = Workspace:Raycast(origin, offset, params)
			if not losResult or not losResult.Instance:IsDescendantOf(target) then
				continue
			end

			local isCloser = t < bestT
			local isHeadTie = t == bestT and spec.isHead and not bestHeadshot
			if isCloser or isHeadTie then
				bestTarget = target
				bestHeadshot = spec.isHead
				bestHitPos = closestPoint
				bestT = t
			end

			-- Prefer Head over torso parts on the same target if valid
			if spec.isHead then
				break
			end
		end
	end

	return bestTarget, bestHeadshot, bestHitPos
end

function WeaponServer.Start()
	if started then
		return
	end
	started = true
	local roundState = ReplicatedStorage:WaitForChild("RoundState")
	local folder = Instance.new("Folder")
	folder.Name = "WeaponRemotes"

	local function remoteEvent(name: string): RemoteEvent
		local event = Instance.new("RemoteEvent")
		event.Name = name
		event.Parent = folder
		return event
	end

	local function remoteFunction(name: string): RemoteFunction
		local fn = Instance.new("RemoteFunction")
		fn.Name = name
		fn.Parent = folder
		return fn
	end

	local fire = remoteEvent("FireWeapon")
	local reload = remoteEvent("ReloadWeapon")
	local effect = remoteEvent("ShotEffect")
	local hitmarker = remoteEvent("Hitmarker")
	local killFeed = remoteEvent("KillFeedEvent")
	local purchaseWeapon = remoteFunction("PurchaseWeapon")
	local getWeaponLoadout = remoteFunction("GetWeaponLoadout")
	local equippedChanged = remoteEvent("EquippedWeaponChanged")

	local function inCombat(player: Player): (Model?, BasePart?)
		if player.Parent ~= Players then
			return nil, nil
		end
		local phase = roundState:GetAttribute("Phase")
		local remaining = roundState:GetAttribute("RemainingTime")
		local canFight = (
			phase == "Firefight"
			and typeof(remaining) == "number"
			and remaining > 0
			and ParticipationManager.IsEligible(player)
		) or (PracticeManager.IsInPractice(player) and (phase == "Intermission" or phase == "Prep"))
		if not canFight then
			return nil, nil
		end
		local character = player.Character
		if not character or not livingHumanoid(character) then
			return nil, nil
		end
		local head = character:FindFirstChild("Head")
		if not head or not head:IsA("BasePart") then
			return nil, nil
		end
		return character, head
	end

	local function publish(player: Player, state: WeaponState)
		local weapon = getWeaponSpec(state.equippedWeaponId)
		player:SetAttribute("EquippedWeaponId", state.equippedWeaponId)
		player:SetAttribute("WeaponAmmo", state.ammo)
		player:SetAttribute("WeaponMagSize", weapon.magSize)
		player:SetAttribute("WeaponReloading", state.reloading)
	end

	local function initState(player: Player): WeaponState
		local defaultId = Config.DefaultWeaponId
		local defaultWeapon = getWeaponSpec(defaultId)
		local state: WeaponState = detachedStates[player.UserId]
			or {
				equippedWeaponId = defaultId,
				owned = { [defaultId] = true },
				ammo = defaultWeapon.magSize,
				lastShot = -math.huge,
				reloading = false,
				reloadToken = 0,
			}
		states[player] = state
		detachedStates[player.UserId] = nil
		publish(player, state)
		return state
	end

	local function refreshMagazine(player: Player)
		local state = states[player]
		if not state then
			initState(player)
			return
		end
		local weapon = getWeaponSpec(state.equippedWeaponId)
		state.reloadToken += 1
		state.ammo = weapon.magSize
		state.reloading = false
		state.lastShot = -math.huge
		publish(player, state)
	end

	local function resetLoadout(player: Player)
		local state = states[player]
		local defaultId = Config.DefaultWeaponId
		local defaultWeapon = getWeaponSpec(defaultId)
		if not state then
			state = initState(player)
		else
			state.reloadToken += 1
			state.equippedWeaponId = defaultId
			state.owned = { [defaultId] = true }
			state.ammo = defaultWeapon.magSize
			state.reloading = false
			state.lastShot = -math.huge
			publish(player, state)
		end
		equippedChanged:FireClient(player, state.equippedWeaponId, table.clone(state.owned))
	end

	local function setup(player: Player)
		initState(player)
		player.CharacterAdded:Connect(function()
			refreshMagazine(player)
		end)
	end

	Players.PlayerAdded:Connect(setup)
	Players.PlayerRemoving:Connect(function(player)
		local state = states[player]
		if state then
			state.reloadToken += 1
			state.reloading = false
			detachedStates[player.UserId] = state
		end
		states[player] = nil
		purchaseLocks[player] = nil
		lastReloadRequest[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		setup(player)
	end

	roundState:GetAttributeChangedSignal("Phase"):Connect(function()
		local phase = roundState:GetAttribute("Phase")
		if phase == "Intermission" then
			table.clear(detachedStates)
			for _, player in Players:GetPlayers() do
				resetLoadout(player)
			end
		else
			for _, player in Players:GetPlayers() do
				refreshMagazine(player)
			end
		end
	end)

	getWeaponLoadout.OnServerInvoke = function(
		player: Player
	): { equippedWeaponId: WeaponId, owned: { [string]: boolean } }
		local state = states[player]
		if player.Parent ~= Players or not state then
			return {
				equippedWeaponId = Config.DefaultWeaponId,
				owned = { [Config.DefaultWeaponId] = true },
			}
		end
		return {
			equippedWeaponId = state.equippedWeaponId,
			owned = table.clone(state.owned),
		}
	end

	local function handlePurchase(player: Player, state: WeaponState, weaponId: unknown): (boolean, string, WeaponId)
		if roundState:GetAttribute("Phase") ~= "Prep" or not ParticipationManager.IsEligible(player) then
			return false, "Weapon shop is only open during Prep.", state.equippedWeaponId
		end
		if typeof(weaponId) ~= "string" then
			return false, "Unknown weapon.", state.equippedWeaponId
		end
		local weapon = Config.ById[weaponId]
		if not weapon then
			return false, "Unknown weapon.", state.equippedWeaponId
		end
		if state.equippedWeaponId == weapon.id then
			return false, weapon.displayName .. " is already equipped.", state.equippedWeaponId
		end

		if state.owned[weapon.id] == true or weapon.cost == 0 then
			state.owned[weapon.id] = true
			state.equippedWeaponId = weapon.id
			state.ammo = weapon.magSize
			state.reloading = false
			state.reloadToken += 1
			state.lastShot = -math.huge
			publish(player, state)
			equippedChanged:FireClient(player, state.equippedWeaponId, table.clone(state.owned))
			return true, weapon.displayName .. " equipped.", weapon.id
		end

		if not CoinsManager.DeductMatchCoins(player, weapon.cost) then
			return false, "Insufficient Coins.", state.equippedWeaponId
		end

		state.owned[weapon.id] = true
		state.equippedWeaponId = weapon.id
		state.ammo = weapon.magSize
		state.reloading = false
		state.reloadToken += 1
		state.lastShot = -math.huge
		publish(player, state)
		equippedChanged:FireClient(player, state.equippedWeaponId, table.clone(state.owned))
		return true, weapon.displayName .. " purchased & equipped.", weapon.id
	end

	purchaseWeapon.OnServerInvoke = function(player: Player, weaponId: unknown): (boolean, string, WeaponId)
		local state = states[player]
		if player.Parent ~= Players or not state then
			return false, "Player unavailable.", Config.DefaultWeaponId
		end
		if purchaseLocks[player] then
			return false, "Purchase already in progress.", state.equippedWeaponId
		end
		purchaseLocks[player] = true
		local ok, message, equippedId = handlePurchase(player, state, weaponId)
		purchaseLocks[player] = nil
		return ok, message, equippedId
	end

	reload.OnServerEvent:Connect(function(player: Player)
		if player.Parent ~= Players then
			return
		end
		local now = time()
		local last = lastReloadRequest[player]
		if last and now - last < 0.2 then
			return
		end
		lastReloadRequest[player] = now
		local character = inCombat(player)
		local state = states[player]
		if not character or not state then
			return
		end
		local weapon = getWeaponSpec(state.equippedWeaponId)
		if state.reloading or state.ammo >= weapon.magSize then
			return
		end
		state.reloadToken += 1
		local token = state.reloadToken
		state.reloading = true
		publish(player, state)
		task.delay(weapon.reloadTime, function()
			local activeCharacter = inCombat(player)
			if
				states[player] ~= state
				or state.reloadToken ~= token
				or activeCharacter ~= character
				or state.equippedWeaponId ~= weapon.id
			then
				return
			end
			state.ammo = weapon.magSize
			state.reloading = false
			publish(player, state)
		end)
	end)

	local function applyTargetHit(
		shooter: Player,
		weapon: WeaponSpec,
		target: Model,
		headshot: boolean,
		hitPosition: Vector3
	)
		local humanoid = livingHumanoid(target)
		if not humanoid then
			return
		end
		local victim = Players:GetPlayerFromCharacter(target)
		if victim ~= nil and ArenaManager.IsSpawnProtected(victim) then
			hitmarker:FireClient(shooter, false, false, 0, hitPosition, true)
			return
		end
		local damage = if headshot then weapon.headDamage else weapon.bodyDamage
		local before = humanoid.Health
		humanoid:TakeDamage(damage)
		if humanoid.Health < before then
			local eliminated = humanoid.Health <= 0
			hitmarker:FireClient(shooter, headshot, eliminated, damage, hitPosition, false)
			if eliminated then
				local victimName = if victim then victim.Name else humanoid.DisplayName
				killFeed:FireAllClients({
					killerName = shooter.Name,
					victimName = victimName,
					weaponId = weapon.id,
					headshot = headshot,
				})
				if victim and CoinsManager.RecordKillPending(shooter, victim) then
					MatchStats.RecordKill(shooter)
					MatchStats.RecordDeath(victim)
					TribunalManager.OnPlayerEliminated(shooter, victim)
				end
			end
		end
	end

	fire.OnServerEvent:Connect(function(player: Player, reportedOrigin: unknown, reportedDirection: unknown)
		local character, head = inCombat(player)
		local state = states[player]
		if not character or not head or not state or state.reloading or state.ammo <= 0 then
			return
		end
		local root = character:FindFirstChild("HumanoidRootPart")
		local shooterHumanoid = livingHumanoid(character)
		if not root or not root:IsA("BasePart") or not shooterHumanoid then
			return
		end

		local weapon = getWeaponSpec(state.equippedWeaponId)
		local now = time()
		if now - state.lastShot < weapon.fireRate * 0.95 then
			return
		end
		if not isFiniteVector(reportedOrigin) or not isFiniteVector(reportedDirection) then
			return
		end
		local cameraOrigin = reportedOrigin :: Vector3
		local aim = reportedDirection :: Vector3
		if
			(cameraOrigin - head.Position).Magnitude > Config.MaxCameraDistance
			or aim.Magnitude < 0.99
			or aim.Magnitude > 1.01
		then
			return
		end

		local origin = head.Position
		local direction = aim.Unit

		local inPractice = PracticeManager.IsInPractice(player)
		local horizontalSpeed = Vector3.new(root.AssemblyLinearVelocity.X, 0, root.AssemblyLinearVelocity.Z).Magnitude
		local moveFactor =
			math.clamp((horizontalSpeed - Config.MoveSpeedThreshold) / Config.MoveSpeedReference, 0, 1.25)
		local humState = shooterHumanoid:GetState()
		local isAirborne = humState == Enum.HumanoidStateType.Freefall
			or humState == Enum.HumanoidStateType.Jumping
			or shooterHumanoid.FloorMaterial == Enum.Material.Air
		local spreadDeg = weapon.baseSpreadDeg
			+ weapon.moveSpreadDeg * moveFactor
			+ (if isAirborne then weapon.airSpreadDeg else 0)
		if not inPractice and CheatManager.IsSpinbotActive(player) then
			spreadDeg += CheatsConfig.SpinbotSpreadPenaltyDeg
		end
		local spreadDirection = applySpreadCone(direction, spreadDeg)

		state.lastShot = now
		state.ammo -= 1
		publish(player, state)
		if not inPractice then
			ArenaManager.ClearSpawnProtection(player)
			CheatManager.ConsumeStabilizerShot(player)
		end

		local targets = if inPractice then PracticeManager.GetPracticeTargets() else combatTargets(player)
		local params = rayParams(character)
		local result: RaycastResult? = nil
		if inPractice then
			if PracticeManager.IsRedirectDemoEnabled(player) then
				result = redirectedHit(origin, direction, targets, params, weapon.range, 12)
			end
		elseif CheatManager.HasCheat(player, "silentAim") then
			local fov = CheatsConfig.SilentAimFovByIntensity[CheatManager.GetIntensity(player, "silentAim")]
				or Config.SilentAimFovDegrees
			local assistDirection = if CheatManager.IsSpinbotActive(player) then spreadDirection else direction
			result = redirectedHit(origin, assistDirection, targets, params, weapon.range, fov)
		end
		if not result then
			result = Workspace:Raycast(origin, spreadDirection * weapon.range, params)
		end

		local hitTarget: Model? = nil
		local hitHeadshot = false
		local hitPos: Vector3? = nil
		if result then
			for _, target in targets do
				if result.Instance:IsDescendantOf(target) then
					hitTarget = target
					hitHeadshot = result.Instance.Name == "Head"
					hitPos = result.Position
					break
				end
			end
		end

		if not inPractice and not hitTarget and CheatManager.HasCheat(player, "hitboxExpander") then
			local expandSpec = CheatsConfig.HitboxExpandByIntensity[CheatManager.GetIntensity(player, "hitboxExpander")]
			if expandSpec then
				local expandedTarget, expandedHeadshot, expandedPos = expandedHitboxCheck(
					origin,
					spreadDirection,
					targets,
					params,
					if result then math.min(weapon.range, result.Distance) else weapon.range,
					expandSpec.head,
					expandSpec.torso
				)
				if expandedTarget and expandedPos then
					hitTarget = expandedTarget
					hitHeadshot = expandedHeadshot
					hitPos = expandedPos
				end
			end
		end

		local impact = if hitPos
			then hitPos
			elseif result then result.Position
			else origin + spreadDirection * weapon.range
		local muzzle = origin - Vector3.new(0, 0.65, 0) + direction * 0.4
		local didHitTarget = hitTarget ~= nil and hitPos ~= nil
		local didHeadshot = didHitTarget and hitHeadshot
		effect:FireAllClients(muzzle, impact, weapon.id)
		if not inPractice then
			ReplayRecorder.RecordShot(player, direction, muzzle, impact, didHitTarget, didHeadshot)
		end

		if hitTarget and hitPos then
			if inPractice then
				local humanoid = livingHumanoid(hitTarget)
				if humanoid then
					local damage = if hitHeadshot then weapon.headDamage else weapon.bodyDamage
					local before = humanoid.Health
					humanoid:TakeDamage(damage)
					if humanoid.Health < before then
						local eliminated = humanoid.Health <= 0
						hitmarker:FireClient(player, hitHeadshot, eliminated, damage, hitPos, false)
					end
				end
			else
				applyTargetHit(player, weapon, hitTarget, hitHeadshot, hitPos)
			end
		end
	end)

	TrainingTarget.Start(roundState)
	folder.Parent = ReplicatedStorage
end

return WeaponServer
