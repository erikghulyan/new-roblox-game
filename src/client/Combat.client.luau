--!strict

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.WeaponConfig)
local InputDevice = require(ReplicatedStorage.Shared.InputDevice)
local UITheme = require(ReplicatedStorage.Shared.UITheme)
local AudioHelper = require(ReplicatedStorage.Shared.AudioHelper)
local ViewmodelController = require(script.Parent.ViewmodelController)
type WeaponSpec = Config.WeaponSpec

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local roundState = ReplicatedStorage:WaitForChild("RoundState")
local remotes = ReplicatedStorage:WaitForChild("WeaponRemotes")
local fire = remotes:WaitForChild("FireWeapon") :: RemoteEvent
local reload = remotes:WaitForChild("ReloadWeapon") :: RemoteEvent
local shotEffect = remotes:WaitForChild("ShotEffect") :: RemoteEvent
local hitmarker = remotes:WaitForChild("Hitmarker") :: RemoteEvent
local killFeedEvent = remotes:WaitForChild("KillFeedEvent") :: RemoteEvent

local BASE_CROSSHAIR_GAP_PX = 6
local MAX_CROSSHAIR_GAP_PX = 34
local CROSSHAIR_HALF_LENGTH_PX = 4
local MAX_PITCH_RAD = math.rad(80)
local DEFAULT_CAMERA_FOV = 75
local MIN_CAMERA_FOV = 70
local MAX_CAMERA_FOV = 100

local function getCurrentWeapon(): WeaponSpec
	local weaponId = player:GetAttribute("EquippedWeaponId")
	if typeof(weaponId) == "string" then
		local spec = Config.ById[weaponId]
		if spec then
			return spec
		end
	end
	return Config.ById[Config.DefaultWeaponId]
end

local function getBaseCameraFov(): number
	local raw = player:GetAttribute("SettingCameraFov")
	if typeof(raw) == "number" and raw == raw and math.abs(raw) < math.huge then
		return math.clamp(raw, MIN_CAMERA_FOV, MAX_CAMERA_FOV)
	end
	return DEFAULT_CAMERA_FOV
end

local function isFiniteVector(vec: Vector3): boolean
	return vec.X == vec.X
		and vec.Y == vec.Y
		and vec.Z == vec.Z
		and math.abs(vec.X) < math.huge
		and math.abs(vec.Y) < math.huge
		and math.abs(vec.Z) < math.huge
end

-- Preload modern Audio API SFX presets
AudioHelper.Preload()

-- Combat HUD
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

local topLine = crosshairLine("Top", Vector2.new(2, 8), Vector2.new(20, 10))
local bottomLine = crosshairLine("Bottom", Vector2.new(2, 8), Vector2.new(20, 30))
local leftLine = crosshairLine("Left", Vector2.new(8, 2), Vector2.new(10, 20))
local rightLine = crosshairLine("Right", Vector2.new(8, 2), Vector2.new(30, 20))

local marker = Instance.new("TextLabel")
marker.Name = "Hitmarker"
marker.AnchorPoint = Vector2.new(0.5, 0.5)
marker.Position = UDim2.fromScale(0.5, 0.5)
marker.Size = UDim2.fromOffset(48, 48)
marker.BackgroundTransparency = 1
marker.Font = UITheme.Fonts.Heading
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
panel.BackgroundColor3 = UITheme.Colors.BgPrimary
panel.BackgroundTransparency = 0.12
panel.BorderSizePixel = 0
panel.Parent = gui
UITheme.ApplyCorner(panel, UITheme.Radii.Md)
UITheme.ApplyStroke(panel, UITheme.Colors.Border, 1, 0.2)

local function label(name: string, value: string, size: number, y: number, height: number): TextLabel
	local item = Instance.new("TextLabel")
	item.Name = name
	item.Text = value
	item.BackgroundTransparency = 1
	item.Position = UDim2.fromOffset(14, y)
	item.Size = UDim2.new(1, -28, 0, height)
	item.Font = UITheme.Fonts.Heading
	item.TextColor3 = UITheme.Colors.TextPrimary
	item.TextSize = size
	item.TextXAlignment = Enum.TextXAlignment.Left
	item.Parent = panel
	return item
end

local weaponLabel = label("WeaponName", Config.DisplayName, 15, 8, 22)
weaponLabel.TextColor3 = UITheme.Colors.TextSecondary
local ammoLabel = label("Ammo", "", 32, 29, 41)
local reloadLabel = label("Reload", "", 13, 72, 20)

local reloadTrack = Instance.new("Frame")
reloadTrack.Name = "ReloadTrack"
reloadTrack.AnchorPoint = Vector2.new(0, 1)
reloadTrack.Position = UDim2.new(0, 8, 1, -4)
reloadTrack.Size = UDim2.new(1, -16, 0, 4)
reloadTrack.BackgroundColor3 = UITheme.Colors.BgElevated
reloadTrack.BorderSizePixel = 0
reloadTrack.ClipsDescendants = true
reloadTrack.Visible = false
reloadTrack.Parent = panel
UITheme.ApplyCorner(reloadTrack, 2)

local reloadFill = Instance.new("Frame")
reloadFill.Name = "ReloadFill"
reloadFill.Size = UDim2.fromScale(0, 1)
reloadFill.BackgroundColor3 = UITheme.Colors.AccentGold
reloadFill.BorderSizePixel = 0
reloadFill.Parent = reloadTrack
UITheme.ApplyCorner(reloadFill, 2)

local spawnShieldPill = Instance.new("Frame")
spawnShieldPill.Name = "SpawnShieldPill"
spawnShieldPill.AnchorPoint = Vector2.new(1, 1)
spawnShieldPill.Position = UDim2.new(1, -24, 1, -132)
spawnShieldPill.Size = UDim2.fromOffset(208, 26)
spawnShieldPill.BackgroundColor3 = Color3.fromRGB(16, 28, 38)
spawnShieldPill.BackgroundTransparency = 0.14
spawnShieldPill.BorderSizePixel = 0
spawnShieldPill.Visible = false
spawnShieldPill.Parent = gui
UITheme.ApplyCorner(spawnShieldPill, UITheme.Radii.Sm)
UITheme.ApplyStroke(spawnShieldPill, UITheme.Colors.AccentBlue, 1, 0.25)

UITheme.CreateLabel({
	parent = spawnShieldPill,
	name = "Label",
	text = "SPAWN PROTECTED",
	font = UITheme.Fonts.Heading,
	textSize = 11,
	color = UITheme.Colors.AccentBlue,
	xAlign = Enum.TextXAlignment.Center,
	yAlign = Enum.TextYAlignment.Center,
	size = UDim2.fromScale(1, 1),
})

-- Responsive Touch Combat Controls
local touchControls = Instance.new("Frame")
touchControls.Name = "TouchControls"
touchControls.AnchorPoint = Vector2.new(1, 1)
touchControls.Position = UDim2.new(1, -24, 1, -168)
touchControls.Size = UDim2.fromOffset(146, 80)
touchControls.BackgroundTransparency = 1
touchControls.BorderSizePixel = 0
touchControls.Visible = false
touchControls.Parent = gui

local touchReloadButton = Instance.new("TextButton")
touchReloadButton.Name = "TouchReloadButton"
touchReloadButton.AnchorPoint = Vector2.new(0, 0.5)
touchReloadButton.Position = UDim2.fromScale(0, 0.5)
touchReloadButton.Size = UDim2.fromOffset(56, 56)
touchReloadButton.BackgroundColor3 = UITheme.Colors.BgPrimary
touchReloadButton.BackgroundTransparency = 0.14
touchReloadButton.BorderSizePixel = 0
touchReloadButton.Font = UITheme.Fonts.Heading
touchReloadButton.Text = "RLD"
touchReloadButton.TextSize = 14
touchReloadButton.TextColor3 = UITheme.Colors.AccentGold
touchReloadButton.AutoButtonColor = true
touchReloadButton.Selectable = false
touchReloadButton.Active = true
touchReloadButton.Parent = touchControls
UITheme.ApplyCorner(touchReloadButton, 28)
UITheme.ApplyStroke(touchReloadButton, UITheme.Colors.AccentGold, 1.5, 0.25)

local touchFireButton = Instance.new("TextButton")
touchFireButton.Name = "TouchFireButton"
touchFireButton.AnchorPoint = Vector2.new(1, 0.5)
touchFireButton.Position = UDim2.fromScale(1, 0.5)
touchFireButton.Size = UDim2.fromOffset(76, 76)
touchFireButton.BackgroundColor3 = UITheme.Colors.AccentRed
touchFireButton.BackgroundTransparency = 0.22
touchFireButton.BorderSizePixel = 0
touchFireButton.Font = UITheme.Fonts.Heading
touchFireButton.Text = "FIRE"
touchFireButton.TextSize = 16
touchFireButton.TextColor3 = UITheme.Colors.TextPrimary
touchFireButton.AutoButtonColor = false
touchFireButton.Selectable = false
touchFireButton.Active = true
touchFireButton.Parent = touchControls
UITheme.ApplyCorner(touchFireButton, 38)
UITheme.ApplyStroke(touchFireButton, UITheme.Colors.TextPrimary, 1.5, 0.25)

local reloadStartedAt = 0
local reloadDuration = 0
local wasReloading = false

local function updateSpawnShield()
	spawnShieldPill.Visible = roundState:GetAttribute("Phase") == "Firefight"
		and player:GetAttribute("SpawnProtected") == true
end

local function updateAmmo()
	local weapon = getCurrentWeapon()
	local ammo = player:GetAttribute("WeaponAmmo")
	local magSizeAttr = player:GetAttribute("WeaponMagSize")
	local reloading = player:GetAttribute("WeaponReloading") == true
	local count = if typeof(ammo) == "number" then ammo else 0
	local magSize = if typeof(magSizeAttr) == "number" then magSizeAttr else weapon.magSize

	if reloading and not wasReloading then
		wasReloading = true
		reloadStartedAt = time()
		reloadDuration = math.max(0.05, weapon.reloadTime)
	elseif not reloading then
		wasReloading = false
		reloadTrack.Visible = false
		reloadFill.Size = UDim2.fromScale(0, 1)
	end

	ammoLabel.Text = string.format("%02d / %02d", count, magSize)
	ammoLabel.TextColor3 = UITheme.Colors.TextPrimary

	weaponLabel.Text = weapon.displayName
	weaponLabel.TextColor3 = UITheme.Colors.TextSecondary
	local reloadPrompt = InputDevice.GetPrompt("Reload")
	if reloading then
		reloadLabel.Text = "RELOADING..."
	elseif count == 0 then
		reloadLabel.Text = if reloadPrompt == "RELOAD"
			then "RELOAD REQUIRED"
			else string.format("%s  RELOAD REQUIRED", reloadPrompt)
	else
		reloadLabel.Text = if reloadPrompt == "RELOAD" then "RELOAD" else string.format("%s  RELOAD", reloadPrompt)
	end
	reloadLabel.TextColor3 = if reloading or count == 0 then UITheme.Colors.AccentGold else UITheme.Colors.TextSecondary
end

-- Top-Right Kill Feed HUD
local killFeedGui = Instance.new("ScreenGui")
killFeedGui.Name = "KillFeedHUD"
killFeedGui.ResetOnSpawn = false
killFeedGui.IgnoreGuiInset = false
killFeedGui.DisplayOrder = 6
killFeedGui.Enabled = false

local killFeedContainer = Instance.new("Frame")
killFeedContainer.Name = "KillFeedContainer"
killFeedContainer.AnchorPoint = Vector2.new(1, 0)
killFeedContainer.Position = UDim2.new(1, -16, 0, 74)
killFeedContainer.Size = UDim2.fromOffset(260, 180)
killFeedContainer.BackgroundTransparency = 1
killFeedContainer.Parent = killFeedGui

local killFeedLayout = Instance.new("UIListLayout")
killFeedLayout.SortOrder = Enum.SortOrder.LayoutOrder
killFeedLayout.VerticalAlignment = Enum.VerticalAlignment.Top
killFeedLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
killFeedLayout.Padding = UDim.new(0, 6)
killFeedLayout.Parent = killFeedContainer

local activeKillFeedEntries: { Frame } = {}
local killFeedOrder = 0

local function escapeRichText(text: string): string
	local escaped = string.gsub(text, "&", "&amp;")
	escaped = string.gsub(escaped, "<", "&lt;")
	escaped = string.gsub(escaped, ">", "&gt;")
	escaped = string.gsub(escaped, '"', "&quot;")
	escaped = string.gsub(escaped, "'", "&apos;")
	return escaped
end

local function removeKillFeedEntry(entryFrame: Frame)
	local idx = table.find(activeKillFeedEntries, entryFrame)
	if idx then
		table.remove(activeKillFeedEntries, idx)
	end
	if entryFrame.Parent then
		entryFrame:Destroy()
	end
end

local function clearKillFeed()
	for i = #activeKillFeedEntries, 1, -1 do
		local entryFrame = activeKillFeedEntries[i]
		activeKillFeedEntries[i] = nil
		if entryFrame.Parent then
			entryFrame:Destroy()
		end
	end
end

local function pushKillFeedEntry(killerName: string, victimName: string, weaponId: string, headshot: boolean)
	if roundState:GetAttribute("Phase") ~= "Firefight" then
		return
	end

	while #activeKillFeedEntries >= 5 do
		local oldest = table.remove(activeKillFeedEntries, 1)
		if oldest and oldest.Parent then
			oldest:Destroy()
		end
	end

	local spec = Config.ById[weaponId]
	local weaponName = if spec then spec.displayName else "Weapon"

	killFeedOrder += 1
	local entryFrame = Instance.new("Frame")
	entryFrame.Name = "KillEntry_" .. tostring(killFeedOrder)
	entryFrame.LayoutOrder = killFeedOrder
	entryFrame.AutomaticSize = Enum.AutomaticSize.X
	entryFrame.Size = UDim2.fromOffset(0, 28)
	entryFrame.BackgroundColor3 = UITheme.Colors.BgPrimary
	entryFrame.BackgroundTransparency = 0.14
	entryFrame.BorderSizePixel = 0
	entryFrame.Parent = killFeedContainer

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MaxSize = Vector2.new(260, 28)
	sizeConstraint.Parent = entryFrame

	UITheme.ApplyCorner(entryFrame, UITheme.Radii.Sm)
	local entryStroke =
		UITheme.ApplyStroke(entryFrame, if headshot then UITheme.Colors.AccentGold else UITheme.Colors.Border, 1, 0.3)

	local entryPadding = Instance.new("UIPadding")
	entryPadding.PaddingLeft = UDim.new(0, 10)
	entryPadding.PaddingRight = UDim.new(0, 10)
	entryPadding.Parent = entryFrame

	local entryLabel = Instance.new("TextLabel")
	entryLabel.Name = "EntryText"
	entryLabel.AutomaticSize = Enum.AutomaticSize.X
	entryLabel.Size = UDim2.fromOffset(0, 28)
	entryLabel.BackgroundTransparency = 1
	entryLabel.Font = UITheme.Fonts.Heading
	entryLabel.TextSize = 12
	entryLabel.RichText = true
	entryLabel.TextXAlignment = Enum.TextXAlignment.Right
	entryLabel.TextTruncate = Enum.TextTruncate.AtEnd

	local primaryHex = UITheme.Colors.TextPrimary:ToHex()
	local secondaryHex = UITheme.Colors.TextSecondary:ToHex()
	local goldHex = UITheme.Colors.AccentGold:ToHex()
	local redHex = UITheme.Colors.AccentRed:ToHex()
	local killerColor = if killerName == player.Name
		then "#" .. UITheme.Colors.AccentBlue:ToHex()
		else "#" .. primaryHex
	local victimColor = if victimName == player.Name then "#" .. redHex else "#FFB4B4"
	local hsMarkup = if headshot then string.format('<font color="#%s"> [HS]</font>', goldHex) else ""
	entryLabel.Text = string.format(
		'<font color="%s">%s</font>  <font color="#%s">[%s]</font>%s  <font color="%s">%s</font>',
		killerColor,
		escapeRichText(killerName),
		secondaryHex,
		escapeRichText(weaponName),
		hsMarkup,
		victimColor,
		escapeRichText(victimName)
	)
	entryLabel.Parent = entryFrame

	table.insert(activeKillFeedEntries, entryFrame)

	task.delay(4.5, function()
		if not entryFrame.Parent then
			return
		end
		local fadeInfo = TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		local fadeTween = TweenService:Create(entryFrame, fadeInfo, { BackgroundTransparency = 1 })
		TweenService:Create(entryStroke, fadeInfo, { Transparency = 1 }):Play()
		TweenService:Create(entryLabel, fadeInfo, { TextTransparency = 1 }):Play()
		fadeTween.Completed:Once(function()
			removeKillFeedEntry(entryFrame)
		end)
		fadeTween:Play()
	end)
end

-- Inputs & Combat State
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
InputDevice.BindGamepad(fireAction, Enum.KeyCode.ButtonR2)
InputDevice.BindGamepad(reloadAction, Enum.KeyCode.ButtonX)
local originalMinZoom = player.CameraMinZoomDistance
local originalMaxZoom = player.CameraMaxZoomDistance
local nextShot = 0
local combat = false
local touchFiring = false
local activeTouchInput: InputObject? = nil

local function clearTouchFire()
	touchFiring = false
	activeTouchInput = nil
	touchFireButton.BackgroundTransparency = 0.22
end

local function updateTouchControlsVisibility()
	local visible = combat and InputDevice.GetDevice() == "Touch"
	touchControls.Visible = visible
	if not visible then
		clearTouchFire()
	end
end

local targetRecoilRad = 0
local appliedRecoilRad = 0
local lastRecoilShotTime = 0
local currentBloomPx = 0

local function resetRecoil()
	targetRecoilRad = 0
	appliedRecoilRad = 0
end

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
	local weapon = getCurrentWeapon()
	local camera = Workspace.CurrentCamera
	local now = time()
	if camera and now >= nextShot then
		nextShot = now + weapon.fireRate + 0.015
		fire:FireServer(camera.CFrame.Position, camera.CFrame.LookVector)
		AudioHelper.Play("shot_" .. weapon.id)
		ViewmodelController.TriggerFireKick(weapon.id)
		local recoilScale = 1
		local stabilizedShots = player:GetAttribute("LocalStabilizerShots")
		local stabilizedScale = player:GetAttribute("LocalStabilizerScale")
		if
			typeof(stabilizedShots) == "number"
			and stabilizedShots > 0
			and typeof(stabilizedScale) == "number"
			and stabilizedScale > 0
			and stabilizedScale < 1
		then
			recoilScale = stabilizedScale
			player:SetAttribute("LocalStabilizerShots", stabilizedShots - 1)
		end
		targetRecoilRad =
			math.min(math.rad(weapon.maxRecoilDeg), targetRecoilRad + math.rad(weapon.recoilKickDeg * recoilScale))
		lastRecoilShotTime = now
	end
end

fireAction.Pressed:Connect(shoot)
touchFireButton.InputBegan:Connect(function(input: InputObject)
	if input.UserInputType ~= Enum.UserInputType.Touch and input.UserInputType ~= Enum.UserInputType.MouseButton1 then
		return
	end
	if not combat or not isAlive() or UserInputService:GetFocusedTextBox() then
		clearTouchFire()
		return
	end
	activeTouchInput = input
	touchFiring = true
	touchFireButton.BackgroundTransparency = 0.05
	shoot()
end)
touchFireButton.InputEnded:Connect(function(input: InputObject)
	if activeTouchInput ~= nil and input == activeTouchInput then
		clearTouchFire()
	end
end)
UserInputService.InputEnded:Connect(function(input: InputObject)
	if activeTouchInput ~= nil and input == activeTouchInput then
		clearTouchFire()
	end
end)
touchReloadButton.Activated:Connect(function()
	if combat and isAlive() and not UserInputService:GetFocusedTextBox() then
		reload:FireServer()
	end
end)
RunService.Heartbeat:Connect(function()
	if not combat or not isAlive() then
		if touchFiring then
			clearTouchFire()
		end
		return
	end
	if (fireAction:GetState() == true or touchFiring) and getCurrentWeapon().automatic then
		shoot()
	end
end)
reloadAction.Pressed:Connect(function()
	if combat and isAlive() and not UserInputService:GetFocusedTextBox() then
		reload:FireServer()
	end
end)

local function spawnDamageNumber(
	hitPosition: Vector3,
	damage: number,
	headshot: boolean,
	eliminated: boolean,
	shielded: boolean?
)
	if not isFiniteVector(hitPosition) then
		return
	end
	local isShielded = shielded == true
	local anchor = Instance.new("Part")
	anchor.Name = "DamageNumberAnchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanTouch = false
	anchor.CanQuery = false
	anchor.CastShadow = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Position = hitPosition + Vector3.new(0, 0.4, 0)
	anchor.Parent = Workspace

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "DamageBillboard"
	billboard.AlwaysOnTop = true
	billboard.Size = if isShielded then UDim2.fromOffset(110, 34) else UDim2.fromOffset(90, 34)
	billboard.LightInfluence = 0
	billboard.StudsOffset = Vector3.new(0, 0, 0)
	billboard.Adornee = anchor
	billboard.Parent = anchor

	local dmgLabel = Instance.new("TextLabel")
	dmgLabel.Name = "Amount"
	dmgLabel.Size = UDim2.fromScale(1, 1)
	dmgLabel.BackgroundTransparency = 1
	dmgLabel.Font = Enum.Font.GothamBold
	dmgLabel.Text = if isShielded then "SHIELDED" else tostring(math.round(damage))
	dmgLabel.TextSize = if isShielded then 16 elseif headshot or eliminated then 22 else 18
	dmgLabel.TextColor3 = if isShielded
		then UITheme.Colors.AccentBlue
		elseif eliminated then Color3.fromRGB(255, 95, 95)
		elseif headshot then Color3.fromRGB(255, 209, 109)
		else Color3.new(1, 1, 1)
	dmgLabel.TextStrokeColor3 = Color3.fromRGB(16, 18, 22)
	dmgLabel.TextStrokeTransparency = 0.2
	dmgLabel.Parent = billboard

	local tweenInfo = TweenInfo.new(0.65, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(billboard, tweenInfo, {
		StudsOffset = Vector3.new(0, 1.8, 0),
	}):Play()
	TweenService:Create(dmgLabel, tweenInfo, {
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	}):Play()

	Debris:AddItem(anchor, 0.7)
end

local markerGeneration = 0
hitmarker.OnClientEvent:Connect(
	function(headshot: unknown, eliminated: unknown, damage: unknown, hitPosition: unknown, shielded: unknown)
		if not combat then
			return
		end
		local isShielded = shielded == true
		local isHeadshot = headshot == true
		local isEliminated = eliminated == true

		markerGeneration += 1
		local generation = markerGeneration
		marker.TextColor3 = if isShielded
			then UITheme.Colors.AccentBlue
			elseif isEliminated then UITheme.Colors.AccentRed
			elseif isHeadshot then UITheme.Colors.AccentGold
			else UITheme.Colors.TextPrimary
		marker.Visible = true
		task.delay(0.18, function()
			if markerGeneration == generation then
				marker.Visible = false
			end
		end)

		if isShielded then
			if typeof(hitPosition) == "Vector3" then
				spawnDamageNumber(hitPosition, 0, false, false, true)
			end
			return
		end

		ViewmodelController.TriggerHitPunch(isHeadshot)
		if isHeadshot then
			AudioHelper.Play("headshot")
		end

		if typeof(damage) == "number" and typeof(hitPosition) == "Vector3" then
			spawnDamageNumber(hitPosition, damage, isHeadshot, isEliminated, false)
		end
	end
)

shotEffect.OnClientEvent:Connect(function(origin: unknown, impact: unknown, weaponId: unknown)
	if typeof(origin) ~= "Vector3" or typeof(impact) ~= "Vector3" then
		return
	end
	if not isFiniteVector(origin) or not isFiniteVector(impact) then
		return
	end
	local length = (impact - origin).Magnitude
	if length < 0.05 then
		return
	end
	local spec = if typeof(weaponId) == "string" then Config.ById[weaponId] else nil
	local tracer = Instance.new("Part")
	tracer.Name = "BulletTracer"
	tracer.Anchored = true
	tracer.CanCollide = false
	tracer.CanTouch = false
	tracer.CanQuery = false
	tracer.CastShadow = false
	tracer.Material = Enum.Material.Neon
	tracer.Color = if spec then spec.tracerColor else Color3.fromRGB(255, 211, 110)
	tracer.Size = Vector3.new(0.075, 0.075, length)
	tracer.CFrame = CFrame.lookAt((origin + impact) / 2, impact)
	tracer.Parent = Workspace
	Debris:AddItem(tracer, 0.18)
end)

killFeedEvent.OnClientEvent:Connect(function(entry: unknown)
	if typeof(entry) ~= "table" then
		return
	end
	local payload = entry :: { [string]: unknown }
	local killerName = payload.killerName
	local victimName = payload.victimName
	local weaponId = payload.weaponId
	local headshot = payload.headshot == true
	if typeof(killerName) ~= "string" or typeof(victimName) ~= "string" or typeof(weaponId) ~= "string" then
		return
	end
	pushKillFeedEntry(killerName, victimName, weaponId, headshot)
end)

-- Delta vertical recoil, recovery, viewmodel, FOV punch & dynamic crosshair bloom
local wasApplyingFov = false

local function onRenderStep(dt: number)
	local weapon = getCurrentWeapon()
	local phase = roundState:GetAttribute("Phase")
	local inFirefight = phase == "Firefight" and player:GetAttribute("WaitingForRound") ~= true
	local inPractice = player:GetAttribute("InPractice") == true and (phase == "Intermission" or phase == "Prep")
	local combatActive = inFirefight or inPractice
	local killcamActive = player:GetAttribute("KillcamActive") == true
	local flagMenuOpen = player:GetAttribute("FlagMenuOpen") == true
	local anyMenuOpen = player:GetAttribute("AnyMenuOpen") == true
	local isReloading = player:GetAttribute("WeaponReloading") == true
	local reducedMotion = player:GetAttribute("SettingReducedMotion") == true
	local camera = Workspace.CurrentCamera
	local alive = isAlive()

	if
		combat
		and combatActive
		and not killcamActive
		and alive
		and camera
		and camera.CameraType == Enum.CameraType.Custom
	then
		if targetRecoilRad > 0 and (time() - lastRecoilShotTime) >= math.min(weapon.fireRate * 0.65, 0.12) then
			targetRecoilRad = math.max(0, targetRecoilRad - math.rad(weapon.recoilRecoveryDegPerSec) * dt)
		end

		local nextApplied = appliedRecoilRad + (targetRecoilRad - appliedRecoilRad) * math.min(1, 28 * dt)
		local delta = nextApplied - appliedRecoilRad
		local rx, _, _ = camera.CFrame:ToEulerAnglesYXZ()
		local clampedRx = math.clamp(rx + delta, -MAX_PITCH_RAD, MAX_PITCH_RAD)
		delta = clampedRx - rx

		if math.abs(delta) > 1e-6 then
			camera.CFrame = camera.CFrame * CFrame.Angles(delta, 0, 0)
		end
		appliedRecoilRad += delta

		if targetRecoilRad <= 1e-6 and math.abs(appliedRecoilRad) <= 1e-5 then
			resetRecoil()
		end
	else
		resetRecoil()
	end

	-- Character movement speed (shared between crosshair bloom & viewmodel bob)
	local horizontalSpeed = 0
	local spreadDeg = weapon.baseSpreadDeg + math.deg(targetRecoilRad) * 0.6
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if root and root:IsA("BasePart") and humanoid and humanoid.Health > 0 then
		local vel = root.AssemblyLinearVelocity
		horizontalSpeed = Vector3.new(vel.X, 0, vel.Z).Magnitude
		local moveFactor =
			math.clamp((horizontalSpeed - Config.MoveSpeedThreshold) / Config.MoveSpeedReference, 0, 1.25)
		local humState = humanoid:GetState()
		local isAirborne = humState == Enum.HumanoidStateType.Freefall
			or humState == Enum.HumanoidStateType.Jumping
			or humanoid.FloorMaterial == Enum.Material.Air
		spreadDeg += weapon.moveSpreadDeg * moveFactor + (if isAirborne then weapon.airSpreadDeg else 0)
	end

	-- First-person viewmodel & zero-drift FOV punch
	local vmVisible = combatActive
		and not killcamActive
		and not flagMenuOpen
		and not anyMenuOpen
		and alive
		and camera ~= nil
		and camera.CameraType == Enum.CameraType.Custom
	ViewmodelController.Update(dt, camera, vmVisible, weapon.id, horizontalSpeed, isReloading, reducedMotion)

	local baseFov = getBaseCameraFov()
	if combatActive and not killcamActive and camera and camera.CameraType == Enum.CameraType.Custom then
		camera.FieldOfView = if reducedMotion then baseFov else baseFov + ViewmodelController.GetFovPunch()
		wasApplyingFov = true
	elseif wasApplyingFov then
		if camera and camera.CameraType == Enum.CameraType.Custom then
			camera.FieldOfView = baseFov
		end
		wasApplyingFov = false
	end

	-- Reload progress bar animation
	if isReloading and combatActive then
		if not wasReloading then
			wasReloading = true
			reloadStartedAt = time()
			reloadDuration = math.max(0.05, weapon.reloadTime)
		end
		local progress = math.clamp((time() - reloadStartedAt) / reloadDuration, 0, 1)
		reloadTrack.Visible = true
		reloadFill.Size = UDim2.fromScale(progress, 1)
	else
		wasReloading = false
		reloadTrack.Visible = false
		reloadFill.Size = UDim2.fromScale(0, 1)
	end

	-- Dynamic crosshair bloom
	local targetBloomPx = math.clamp(spreadDeg * 2.2, 0, MAX_CROSSHAIR_GAP_PX - BASE_CROSSHAIR_GAP_PX)
	currentBloomPx += (targetBloomPx - currentBloomPx) * math.min(1, 18 * dt)

	local gapPx = math.clamp(BASE_CROSSHAIR_GAP_PX + currentBloomPx, BASE_CROSSHAIR_GAP_PX, MAX_CROSSHAIR_GAP_PX)
	local centerOffset = gapPx + CROSSHAIR_HALF_LENGTH_PX
	topLine.Position = UDim2.fromOffset(20, 20 - centerOffset)
	bottomLine.Position = UDim2.fromOffset(20, 20 + centerOffset)
	leftLine.Position = UDim2.fromOffset(20 - centerOffset, 20)
	rightLine.Position = UDim2.fromOffset(20 + centerOffset, 20)
end

RunService:BindToRenderStep("WeaponRecoilAndCrosshair", Enum.RenderPriority.Camera.Value + 1, onRenderStep)

local function updateState()
	local phase = roundState:GetAttribute("Phase")
	local inFirefight = phase == "Firefight" and player:GetAttribute("WaitingForRound") ~= true
	local inPractice = player:GetAttribute("InPractice") == true and (phase == "Intermission" or phase == "Prep")
	local combatActive = inFirefight or inPractice
	local killcamActive = player:GetAttribute("KillcamActive") == true
	local flagMenuOpen = player:GetAttribute("FlagMenuOpen") == true
	local anyMenuOpen = player:GetAttribute("AnyMenuOpen") == true
	local tribunalReplayActive = player:GetAttribute("TribunalReplayActive") == true

	combat = combatActive and not killcamActive and not flagMenuOpen and not anyMenuOpen
	context.Enabled = combat
	gui.Enabled = combatActive and not killcamActive
	killFeedGui.Enabled = inFirefight
	updateSpawnShield()
	updateTouchControlsVisibility()

	if not combat or not combatActive or killcamActive then
		nextShot = 0
		clearTouchFire()
		resetRecoil()
	end

	if not inFirefight then
		clearKillFeed()
	end

	if not combatActive then
		ViewmodelController.Destroy()
	end

	if killcamActive then
		markerGeneration += 1
		marker.Visible = false
		ViewmodelController.Destroy()
	end

	local camera = Workspace.CurrentCamera
	if combatActive then
		if not killcamActive then
			player.CameraMinZoomDistance = originalMinZoom
			player.CameraMaxZoomDistance = originalMaxZoom
			player.CameraMode = Enum.CameraMode.LockFirstPerson
			UserInputService.MouseIconEnabled = flagMenuOpen or anyMenuOpen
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
			camera.FieldOfView = getBaseCameraFov()
			local character = player.Character
			local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
			if humanoid then
				camera.CameraSubject = humanoid
			end
		end
	end
end

local function watchCharacter(character: Model)
	clearTouchFire()
	resetRecoil()
	local humanoid = character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", 5)
	if humanoid and humanoid:IsA("Humanoid") then
		humanoid.Died:Connect(function()
			clearTouchFire()
			resetRecoil()
		end)
	end
end

player:GetAttributeChangedSignal("EquippedWeaponId"):Connect(updateAmmo)
player:GetAttributeChangedSignal("WeaponAmmo"):Connect(updateAmmo)
player:GetAttributeChangedSignal("WeaponMagSize"):Connect(updateAmmo)
player:GetAttributeChangedSignal("WeaponReloading"):Connect(updateAmmo)
player:GetAttributeChangedSignal("SpawnProtected"):Connect(updateSpawnShield)
player:GetAttributeChangedSignal("KillcamActive"):Connect(updateState)
player:GetAttributeChangedSignal("FlagMenuOpen"):Connect(updateState)
player:GetAttributeChangedSignal("AnyMenuOpen"):Connect(updateState)
player:GetAttributeChangedSignal("TribunalReplayActive"):Connect(updateState)
player:GetAttributeChangedSignal("InPractice"):Connect(updateState)
player:GetAttributeChangedSignal("WaitingForRound"):Connect(updateState)
roundState:GetAttributeChangedSignal("Phase"):Connect(updateState)
InputDevice.OnDeviceChanged(function()
	updateAmmo()
	updateTouchControlsVisibility()
end)
player.CharacterAdded:Connect(function(character: Model)
	watchCharacter(character)
	task.defer(updateState)
end)
if player.Character then
	watchCharacter(player.Character)
end

updateAmmo()
updateState()
gui.Parent = playerGui
killFeedGui.Parent = playerGui
