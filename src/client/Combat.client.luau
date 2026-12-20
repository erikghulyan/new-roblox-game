--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local Debris = game:GetService("Debris")

local Config = require(ReplicatedStorage.Shared.WeaponConfig)
local player = Players.LocalPlayer
local roundState = ReplicatedStorage:WaitForChild("RoundState")
local remotes = ReplicatedStorage:WaitForChild("WeaponRemotes")
local fire = remotes:WaitForChild("FireWeapon") :: RemoteEvent
local reload = remotes:WaitForChild("ReloadWeapon") :: RemoteEvent
local shotEffect = remotes:WaitForChild("ShotEffect") :: RemoteEvent
local hitmarker = remotes:WaitForChild("Hitmarker") :: RemoteEvent

local gui = Instance.new("ScreenGui")
gui.Name = "CombatHUD"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.ScreenInsets = Enum.ScreenInsets.None
gui.DisplayOrder = 5
gui.Enabled = false

local crosshair = Instance.new("Frame")
crosshair.Name = "Crosshair"
crosshair.BackgroundTransparency = 1
crosshair.Size = UDim2.fromOffset(40, 40)
crosshair.Position = UDim2.fromScale(0.5, 0.5)
crosshair.AnchorPoint = Vector2.new(0.5, 0.5)
crosshair.Parent = gui

local function crosshairLine(name: string, size: Vector2, position: Vector2): Frame
	local line = Instance.new("Frame")
	line.Name = name
	line.Size = UDim2.fromOffset(size.X, size.Y)
	line.Position = UDim2.fromOffset(position.X, position.Y)
	line.AnchorPoint = Vector2.new(0.5, 0.5)
	line.BorderSizePixel = 0
	line.BackgroundColor3 = Color3.fromRGB(239, 245, 253)
	line.Parent = crosshair
	local outline = Instance.new("UIStroke")
	outline.Color = Color3.fromRGB(20, 24, 30)
	outline.Thickness = 1
	outline.Parent = line
	return line
end
crosshairLine("Top", Vector2.new(2, 8), Vector2.new(20, 10))
crosshairLine("Bottom", Vector2.new(2, 8), Vector2.new(20, 30))
crosshairLine("Left", Vector2.new(8, 2), Vector2.new(10, 20))
crosshairLine("Right", Vector2.new(8, 2), Vector2.new(30, 20))

local marker = Instance.new("TextLabel")
marker.Name = "Hitmarker"
marker.AnchorPoint = Vector2.new(0.5, 0.5)
marker.Position = UDim2.fromScale(0.5, 0.5)
marker.Size = UDim2.fromOffset(48, 48)
marker.BackgroundTransparency = 1
marker.Font = Enum.Font.GothamBold
marker.Text = "×"
marker.TextSize = 37
marker.TextStrokeTransparency = 0.25
marker.Visible = false
marker.Parent = gui

local panel = Instance.new("Frame")
panel.Name = "AmmoPanel"
panel.AnchorPoint = Vector2.new(1, 1)
panel.Position = UDim2.new(1, -24, 1, -24)
panel.Size = UDim2.fromOffset(208, 100)
panel.BackgroundColor3 = Color3.fromRGB(18, 21, 27)
panel.BackgroundTransparency = 0.12
panel.BorderSizePixel = 0
panel.Parent = gui
local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 8)
corner.Parent = panel

local function label(name: string, value: string, size: number, y: number, height: number): TextLabel
	local item = Instance.new("TextLabel")
	item.Name = name
	item.Text = value
	item.BackgroundTransparency = 1
	item.Position = UDim2.fromOffset(14, y)
	item.Size = UDim2.new(1, -28, 0, height)
	item.Font = Enum.Font.GothamBold
	item.TextColor3 = Color3.fromRGB(235, 240, 247)
	item.TextSize = size
	item.TextXAlignment = Enum.TextXAlignment.Left
	item.Parent = panel
	return item
end
local weaponLabel = label("WeaponName", Config.DisplayName, 15, 8, 22)
weaponLabel.TextColor3 = Color3.fromRGB(168, 184, 201)
local ammoLabel = label("Ammo", "", 32, 29, 41)
local reloadLabel = label("Reload", "", 13, 72, 20)

local function updateAmmo()
	local ammo = player:GetAttribute("WeaponAmmo")
	local reloading = player:GetAttribute("WeaponReloading") == true
	local count = if typeof(ammo) == "number" then ammo else 0
	ammoLabel.Text = string.format("%02d / %02d", count, Config.MagSize)
	reloadLabel.Text = if reloading then "RELOADING..." elseif count == 0 then "R  RELOAD REQUIRED" else "R  RELOAD"
	reloadLabel.TextColor3 = if reloading or count == 0
		then Color3.fromRGB(255, 188, 95)
		else Color3.fromRGB(168, 184, 201)
end

local context = Instance.new("InputContext")
context.Name = "CombatInputs"
context.Enabled = false
context.Priority = 2000
context.Sink = true
context.Parent = player:WaitForChild("PlayerScripts")
local function action(name: string, key: Enum.KeyCode): InputAction
	local inputAction = Instance.new("InputAction")
	inputAction.Name = name
	inputAction.Type = Enum.InputActionType.Bool
	inputAction.Parent = context
	local binding = Instance.new("InputBinding")
	binding.KeyCode = key
	binding.Parent = inputAction
	return inputAction
end
local fireAction = action("Fire", Enum.KeyCode.MouseLeftButton)
local reloadAction = action("Reload", Enum.KeyCode.R)
local originalMinZoom = player.CameraMinZoomDistance
local originalMaxZoom = player.CameraMaxZoomDistance
local nextShot = 0
local combat = false

local function isAlive(): boolean
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	return humanoid ~= nil and humanoid.Health > 0
end

local function shoot()
	if not combat or not isAlive() or UserInputService:GetFocusedTextBox() then
		return
	end
	local ammo = player:GetAttribute("WeaponAmmo")
	if typeof(ammo) ~= "number" or ammo <= 0 or player:GetAttribute("WeaponReloading") == true then
		return
	end
	local camera = Workspace.CurrentCamera
	local now = time()
	if camera and now >= nextShot then
		nextShot = now + Config.FireRate + 0.01
		fire:FireServer(camera.CFrame.Position, camera.CFrame.LookVector)
	end
end

fireAction.Pressed:Connect(shoot)
RunService.Heartbeat:Connect(function()
	if combat and fireAction:GetState() == true then
		shoot()
	end
end)
reloadAction.Pressed:Connect(function()
	if combat and isAlive() and not UserInputService:GetFocusedTextBox() then
		reload:FireServer()
	end
end)

local markerGeneration = 0
hitmarker.OnClientEvent:Connect(function(headshot: boolean, eliminated: boolean)
	if not combat then
		return
	end
	markerGeneration += 1
	local generation = markerGeneration
	marker.TextColor3 = if eliminated
		then Color3.fromRGB(255, 95, 95)
		elseif headshot then Color3.fromRGB(255, 209, 109)
		else Color3.new(1, 1, 1)
	marker.Visible = true
	task.delay(0.18, function()
		if markerGeneration == generation then
			marker.Visible = false
		end
	end)
end)

shotEffect.OnClientEvent:Connect(function(origin: Vector3, impact: Vector3)
	local length = (impact - origin).Magnitude
	if length < 0.05 then
		return
	end
	local tracer = Instance.new("Part")
	tracer.Name = "BulletTracer"
	tracer.Anchored = true
	tracer.CanCollide = false
	tracer.CanTouch = false
	tracer.CanQuery = false
	tracer.CastShadow = false
	tracer.Material = Enum.Material.Neon
	tracer.Color = Color3.fromRGB(255, 211, 110)
	tracer.Size = Vector3.new(0.075, 0.075, length)
	tracer.CFrame = CFrame.lookAt((origin + impact) / 2, impact)
	tracer.Parent = Workspace
	Debris:AddItem(tracer, 0.18)
end)

local function updateState()
	local inFirefight = roundState:GetAttribute("Phase") == "Firefight"
	local killcamActive = player:GetAttribute("KillcamActive") == true
	local flagMenuOpen = player:GetAttribute("FlagMenuOpen") == true
	local tribunalReplayActive = player:GetAttribute("TribunalReplayActive") == true

	combat = inFirefight and not killcamActive and not flagMenuOpen
	context.Enabled = combat
	gui.Enabled = inFirefight and not killcamActive

	if not combat then
		nextShot = 0
	end

	if killcamActive then
		markerGeneration += 1
		marker.Visible = false
	end

	local camera = Workspace.CurrentCamera
	if inFirefight then
		if not killcamActive then
			player.CameraMinZoomDistance = originalMinZoom
			player.CameraMaxZoomDistance = originalMaxZoom
			player.CameraMode = Enum.CameraMode.LockFirstPerson
			UserInputService.MouseIconEnabled = flagMenuOpen
			if camera then
				camera.CameraType = Enum.CameraType.Custom
				local character = player.Character
				local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
				if humanoid and humanoid.Health > 0 then
					camera.CameraSubject = humanoid
				end
			end
		end
	else
		markerGeneration += 1
		marker.Visible = false
		player.CameraMode = Enum.CameraMode.Classic
		player.CameraMaxZoomDistance = math.max(originalMaxZoom, 6)
		player.CameraMinZoomDistance = math.max(originalMinZoom, 6)
		UserInputService.MouseIconEnabled = true
		if camera and not tribunalReplayActive then
			camera.CameraType = Enum.CameraType.Custom
			local character = player.Character
			local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
			if humanoid then
				camera.CameraSubject = humanoid
			end
		end
	end
end

player:GetAttributeChangedSignal("WeaponAmmo"):Connect(updateAmmo)
player:GetAttributeChangedSignal("WeaponReloading"):Connect(updateAmmo)
player:GetAttributeChangedSignal("KillcamActive"):Connect(updateState)
player:GetAttributeChangedSignal("FlagMenuOpen"):Connect(updateState)
player:GetAttributeChangedSignal("TribunalReplayActive"):Connect(updateState)
roundState:GetAttributeChangedSignal("Phase"):Connect(updateState)
player.CharacterAdded:Connect(function()
	task.defer(updateState)
end)
updateAmmo()
updateState()
gui.Parent = player:WaitForChild("PlayerGui")
