--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.WeaponConfig)
local CheatManager = require(script.Parent.CheatManager)
local PointsManager = require(script.Parent.PointsManager)
local ReplayRecorder = require(script.Parent.ReplayRecorder)
local TrainingTarget = require(script.Parent.TrainingTarget)
local TribunalManager = require(script.Parent.TribunalManager)

type WeaponState = { ammo: number, lastShot: number, reloading: boolean }

local WeaponServer = {}
local states: { [Player]: WeaponState } = {}
local started = false

local function isFiniteVector(value: unknown): boolean
	if typeof(value) ~= "Vector3" then
		return false
	end
	return math.abs(value.X) < math.huge and math.abs(value.Y) < math.huge and math.abs(value.Z) < math.huge
end

local function isOpponent(shooter: Player, target: Player): boolean
	return shooter ~= target
		and (shooter.Neutral or target.Neutral or shooter.Team == nil or shooter.Team ~= target.Team)
end

local function livingHumanoid(character: Model): Humanoid?
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health > 0 then
		return humanoid
	end
	return nil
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

local function redirectedHit(
	origin: Vector3,
	direction: Vector3,
	targets: { Model },
	params: RaycastParams
): RaycastResult?
	local nearest = Config.Range
	local selected: RaycastResult? = nil
	local cone = math.cos(math.rad(Config.SilentAimFovDegrees))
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

function WeaponServer.Start()
	if started then
		return
	end
	started = true
	local roundState = ReplicatedStorage:WaitForChild("RoundState")
	local folder = Instance.new("Folder")
	folder.Name = "WeaponRemotes"
	local function remote(name: string): RemoteEvent
		local event = Instance.new("RemoteEvent")
		event.Name = name
		event.Parent = folder
		return event
	end
	local fire = remote("FireWeapon")
	local reload = remote("ReloadWeapon")
	local effect = remote("ShotEffect")
	local hitmarker = remote("Hitmarker")

	local function inCombat(player: Player): (Model?, BasePart?)
		if player.Parent ~= Players or roundState:GetAttribute("Phase") ~= "Firefight" then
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
		player:SetAttribute("WeaponAmmo", state.ammo)
		player:SetAttribute("WeaponReloading", state.reloading)
	end

	local function reset(player: Player)
		local state: WeaponState = {
			ammo = Config.MagSize,
			lastShot = -math.huge,
			reloading = false,
		}
		states[player] = state
		publish(player, state)
	end

	local function setup(player: Player)
		reset(player)
		player.CharacterAdded:Connect(function()
			reset(player)
		end)
	end
	Players.PlayerAdded:Connect(setup)
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		setup(player)
	end
	roundState:GetAttributeChangedSignal("Phase"):Connect(function()
		for _, player in Players:GetPlayers() do
			reset(player)
		end
	end)

	reload.OnServerEvent:Connect(function(player: Player)
		local character = inCombat(player)
		local state = states[player]
		if not character or not state or state.reloading or state.ammo == Config.MagSize then
			return
		end
		state.reloading = true
		publish(player, state)
		task.delay(Config.ReloadTime, function()
			local activeCharacter = inCombat(player)
			if states[player] ~= state or activeCharacter ~= character then
				return
			end
			state.ammo = Config.MagSize
			state.reloading = false
			publish(player, state)
		end)
	end)

	fire.OnServerEvent:Connect(function(player: Player, reportedOrigin: unknown, reportedDirection: unknown)
		local character, head = inCombat(player)
		local state = states[player]
		if not character or not head or not state or state.reloading or state.ammo <= 0 then
			return
		end
		local now = time()
		if now - state.lastShot < Config.FireRate then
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
		state.lastShot = now
		state.ammo -= 1
		publish(player, state)

		local targets = combatTargets(player)
		local params = rayParams(character)
		local result: RaycastResult? = nil
		if CheatManager.HasCheat(player, "silentAim") then
			result = redirectedHit(origin, direction, targets, params)
		end
		if not result then
			result = Workspace:Raycast(origin, direction * Config.Range, params)
		end
		local impact = if result then result.Position else origin + direction * Config.Range
		-- A small virtual muzzle offset gives the starter rifle a visible tracer without a viewmodel.
		local muzzle = origin - Vector3.new(0, 0.65, 0) + direction * 0.4
		effect:FireAllClients(muzzle, impact)
		ReplayRecorder.RecordShot(player, direction, muzzle, impact)

		if result then
			for _, target in targets do
				if result.Instance:IsDescendantOf(target) then
					local humanoid = livingHumanoid(target)
					if humanoid then
						local headshot = result.Instance.Name == "Head"
						local damage = if headshot then Config.HeadDamage else Config.BodyDamage
						local before = humanoid.Health
						humanoid:TakeDamage(damage)
						if humanoid.Health < before then
							local eliminated = humanoid.Health <= 0
							hitmarker:FireClient(player, headshot, eliminated)
							if eliminated then
								PointsManager.AddPoints(player, Config.EliminationPoints)
								local victim = Players:GetPlayerFromCharacter(target)
								if victim then
									TribunalManager.OnPlayerEliminated(player, victim)
								end
							end
						end
					end
					break
				end
			end
		end
	end)

	TrainingTarget.Start(roundState)
	folder.Parent = ReplicatedStorage
end

return WeaponServer
