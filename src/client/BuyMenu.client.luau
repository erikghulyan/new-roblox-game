--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local WeaponConfig = require(ReplicatedStorage.Shared.WeaponConfig)
type WeaponId = WeaponConfig.WeaponId
type WeaponSpec = WeaponConfig.WeaponSpec

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local playerScripts = player:WaitForChild("PlayerScripts")
local roundState = ReplicatedStorage:WaitForChild("RoundState")
local weaponRemotes = ReplicatedStorage:WaitForChild("WeaponRemotes")
local purchaseWeapon = weaponRemotes:WaitForChild("PurchaseWeapon") :: RemoteFunction
local getWeaponLoadout = weaponRemotes:WaitForChild("GetWeaponLoadout") :: RemoteFunction
local equippedWeaponChanged = weaponRemotes:WaitForChild("EquippedWeaponChanged") :: RemoteEvent
local points = player:WaitForChild("leaderstats"):WaitForChild("Points") :: IntValue

local bgColor = Color3.fromRGB(18, 21, 27)
local rowColor = Color3.fromRGB(24, 29, 38)
local borderColor = Color3.fromRGB(62, 74, 92)
local textPrimary = Color3.fromRGB(235, 240, 247)
local textMuted = Color3.fromRGB(145, 158, 175)
local accentGold = Color3.fromRGB(255, 206, 107)
local accentGreen = Color3.fromRGB(116, 255, 166)
local accentRed = Color3.fromRGB(255, 110, 120)
local buttonDefault = Color3.fromRGB(34, 42, 56)
local buttonEquipped = Color3.fromRGB(25, 52, 42)
local buttonDisabled = Color3.fromRGB(26, 30, 38)

local equippedWeaponId: WeaponId = WeaponConfig.DefaultWeaponId
local owned: { [string]: boolean } = {
	[WeaponConfig.DefaultWeaponId] = true,
}
local inFlight = false

local function formatDollars(amount: number): string
	local rounded = math.max(0, math.round(amount))
	local raw = tostring(rounded)
	local reversed = string.reverse(raw):gsub("(%d%d%d)", "%1,"):gsub(",$", "")
	return "$" .. string.reverse(reversed)
end

local gui = Instance.new("ScreenGui")
gui.Name = "BuyMenu"
gui.ResetOnSpawn = false
gui.DisplayOrder = 11

local toggleButton = Instance.new("TextButton")
toggleButton.Name = "ToggleBuyMenu"
toggleButton.Text = "[B] BUY MENU"
toggleButton.AnchorPoint = Vector2.new(0, 0)
toggleButton.Position = UDim2.fromOffset(12, 137)
toggleButton.Size = UDim2.fromOffset(150, 34)
toggleButton.BackgroundColor3 = bgColor
toggleButton.BackgroundTransparency = 0.08
toggleButton.BorderSizePixel = 0
toggleButton.Font = Enum.Font.GothamBold
toggleButton.TextSize = 14
toggleButton.TextColor3 = accentGold
toggleButton.Modal = true
toggleButton.Visible = false
toggleButton.Parent = gui

local toggleCorner = Instance.new("UICorner")
toggleCorner.CornerRadius = UDim.new(0, 6)
toggleCorner.Parent = toggleButton

local toggleStroke = Instance.new("UIStroke")
toggleStroke.Color = borderColor
toggleStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
toggleStroke.Parent = toggleButton

local panel = Instance.new("Frame")
panel.Name = "BuyMenuPanel"
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.52)
panel.Size = UDim2.new(0.92, 0, 0, 396)
panel.BackgroundColor3 = bgColor
panel.BackgroundTransparency = 0.05
panel.BorderSizePixel = 0
panel.Visible = false
panel.Parent = gui

local sizeConstraint = Instance.new("UISizeConstraint")
sizeConstraint.MaxSize = Vector2.new(540, 400)
sizeConstraint.Parent = panel

local panelCorner = Instance.new("UICorner")
panelCorner.CornerRadius = UDim.new(0, 8)
panelCorner.Parent = panel

local panelStroke = Instance.new("UIStroke")
panelStroke.Color = borderColor
panelStroke.Thickness = 1
panelStroke.Parent = panel

local function makeLabel(
	parent: Instance,
	name: string,
	text: string,
	font: Enum.Font,
	size: number,
	color: Color3
): TextLabel
	local item = Instance.new("TextLabel")
	item.Name = name
	item.Text = text
	item.BackgroundTransparency = 1
	item.Font = font
	item.TextSize = size
	item.TextColor3 = color
	item.TextXAlignment = Enum.TextXAlignment.Left
	item.Parent = parent
	return item
end

local titleLabel = makeLabel(panel, "Title", "WEAPON SHOP", Enum.Font.GothamBold, 20, textPrimary)
titleLabel.Position = UDim2.fromOffset(14, 10)
titleLabel.Size = UDim2.new(1, -60, 0, 24)

local cashLabel = makeLabel(panel, "Cash", "CASH: $0", Enum.Font.GothamBold, 15, accentGreen)
cashLabel.Position = UDim2.fromOffset(14, 34)
cashLabel.Size = UDim2.new(1, -60, 0, 20)

local closeButton = Instance.new("TextButton")
closeButton.Name = "Close"
closeButton.Text = "X"
closeButton.Position = UDim2.new(1, -42, 0, 12)
closeButton.Size = UDim2.fromOffset(28, 26)
closeButton.BackgroundColor3 = buttonDefault
closeButton.BorderSizePixel = 0
closeButton.Font = Enum.Font.GothamBold
closeButton.TextSize = 14
closeButton.TextColor3 = textPrimary
closeButton.Modal = true
closeButton.Parent = panel

local closeCorner = Instance.new("UICorner")
closeCorner.CornerRadius = UDim.new(0, 5)
closeCorner.Parent = closeButton

local closeStroke = Instance.new("UIStroke")
closeStroke.Color = borderColor
closeStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
closeStroke.Parent = closeButton

local statusLabel =
	makeLabel(panel, "Status", "> Select a weapon for the upcoming round.", Enum.Font.GothamMedium, 13, textMuted)
statusLabel.Position = UDim2.new(0, 14, 1, -34)
statusLabel.Size = UDim2.new(1, -28, 0, 26)
statusLabel.TextTruncate = Enum.TextTruncate.AtEnd

type RowWidgets = {
	spec: WeaponSpec,
	stroke: UIStroke,
	priceLabel: TextLabel,
	actionButton: TextButton,
	actionStroke: UIStroke,
}

local rowWidgets: { [string]: RowWidgets } = {}

local function updateUI()
	cashLabel.Text = string.format("CASH: $%d", points.Value)
	for _, weaponId in WeaponConfig.Order do
		local entry = rowWidgets[weaponId]
		if not entry then
			continue
		end
		local spec = entry.spec
		local isEquipped = equippedWeaponId == spec.id
		local isOwned = owned[spec.id] == true or spec.cost == 0
		local canAfford = points.Value >= spec.cost

		if isEquipped then
			entry.stroke.Color = accentGreen
			entry.priceLabel.TextColor3 = accentGreen
			entry.actionButton.Text = "EQUIPPED"
			entry.actionButton.TextColor3 = accentGreen
			entry.actionButton.BackgroundColor3 = buttonEquipped
			entry.actionStroke.Color = accentGreen
			entry.actionButton.AutoButtonColor = false
		elseif isOwned then
			entry.stroke.Color = borderColor
			entry.priceLabel.TextColor3 = accentGreen
			entry.actionButton.Text = "EQUIP"
			entry.actionButton.TextColor3 = textPrimary
			entry.actionButton.BackgroundColor3 = buttonDefault
			entry.actionStroke.Color = borderColor
			entry.actionButton.AutoButtonColor = not inFlight
		elseif canAfford then
			entry.stroke.Color = borderColor
			entry.priceLabel.TextColor3 = accentGold
			entry.actionButton.Text = "BUY " .. formatDollars(spec.cost)
			entry.actionButton.TextColor3 = accentGold
			entry.actionButton.BackgroundColor3 = buttonDefault
			entry.actionStroke.Color = accentGold
			entry.actionButton.AutoButtonColor = not inFlight
		else
			entry.stroke.Color = borderColor
			entry.priceLabel.TextColor3 = textMuted
			entry.actionButton.Text = "BUY " .. formatDollars(spec.cost)
			entry.actionButton.TextColor3 = textMuted
			entry.actionButton.BackgroundColor3 = buttonDisabled
			entry.actionStroke.Color = borderColor
			entry.actionButton.AutoButtonColor = false
		end
	end
end

local function applyLoadout(newEquipped: unknown, newOwned: unknown)
	if typeof(newEquipped) == "string" and WeaponConfig.ById[newEquipped] ~= nil then
		equippedWeaponId = newEquipped :: WeaponId
	end
	if typeof(newOwned) == "table" then
		local nextOwned: { [string]: boolean } = {
			[WeaponConfig.DefaultWeaponId] = true,
		}
		for key, value in newOwned :: { [unknown]: unknown } do
			if typeof(key) == "string" and value == true and WeaponConfig.ById[key] ~= nil then
				nextOwned[key] = true
			end
		end
		owned = nextOwned
	end
	updateUI()
end

local function setStatus(text: string, color: Color3)
	statusLabel.Text = text
	statusLabel.TextColor3 = color
end

local function attemptPurchase(weaponId: WeaponId)
	if inFlight or roundState:GetAttribute("Phase") ~= "Prep" then
		return
	end
	local spec = WeaponConfig.ById[weaponId]
	if not spec then
		return
	end
	if equippedWeaponId == spec.id then
		setStatus("> " .. spec.displayName .. " is already equipped.", textMuted)
		return
	end

	inFlight = true
	setStatus("> Processing " .. spec.displayName .. "...", accentGold)
	updateUI()

	task.spawn(function()
		local ok, accepted, message, returnedWeaponId = pcall(function()
			return purchaseWeapon:InvokeServer(weaponId)
		end)
		inFlight = false
		if ok then
			if typeof(returnedWeaponId) == "string" and WeaponConfig.ById[returnedWeaponId] ~= nil then
				equippedWeaponId = returnedWeaponId :: WeaponId
				if accepted == true then
					owned[returnedWeaponId] = true
				end
			end
			if typeof(message) == "string" then
				setStatus(
					(if accepted == true then "> OK: " else "> ERR: ") .. message,
					if accepted == true then accentGreen else accentRed
				)
			else
				setStatus(
					if accepted == true then "> OK: Loadout updated." else "> ERR: Purchase denied.",
					if accepted == true then accentGreen else accentRed
				)
			end
		else
			setStatus("> ERR: Connection failed. Retry.", accentRed)
		end
		updateUI()
	end)
end

for index, weaponId in WeaponConfig.Order do
	local spec = WeaponConfig.ById[weaponId]
	if not spec then
		continue
	end

	local row = Instance.new("Frame")
	row.Name = spec.id
	row.Position = UDim2.fromOffset(12, 62 + (index - 1) * 73)
	row.Size = UDim2.new(1, -24, 0, 68)
	row.BackgroundColor3 = rowColor
	row.BorderSizePixel = 0
	row.Parent = panel

	local rowCorner = Instance.new("UICorner")
	rowCorner.CornerRadius = UDim.new(0, 6)
	rowCorner.Parent = row

	local rowStroke = Instance.new("UIStroke")
	rowStroke.Color = borderColor
	rowStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	rowStroke.Parent = row

	local keyTag = makeLabel(row, "KeyTag", string.format("[%d]", index), Enum.Font.GothamBold, 13, accentGold)
	keyTag.Position = UDim2.fromOffset(10, 8)
	keyTag.Size = UDim2.fromOffset(28, 20)

	local weaponName = makeLabel(row, "WeaponName", spec.displayName, Enum.Font.GothamBold, 16, textPrimary)
	weaponName.Position = UDim2.fromOffset(40, 7)
	weaponName.Size = UDim2.fromOffset(136, 22)

	local priceText = if spec.cost <= 0 then "FREE" else formatDollars(spec.cost)
	local priceLabel = makeLabel(row, "Price", priceText, Enum.Font.GothamBold, 14, accentGold)
	priceLabel.Position = UDim2.fromOffset(180, 8)
	priceLabel.Size = UDim2.new(1, -310, 0, 20)

	local rpm = math.round(60 / spec.fireRate)
	local statsText =
		string.format("DMG %d/%d  |  %d RPM  |  MAG %d", spec.bodyDamage, spec.headDamage, rpm, spec.magSize)
	local statsLabel = makeLabel(row, "Stats", statsText, Enum.Font.GothamMedium, 11, Color3.fromRGB(168, 184, 201))
	statsLabel.Position = UDim2.fromOffset(10, 29)
	statsLabel.Size = UDim2.new(1, -142, 0, 16)

	local descLabel = makeLabel(row, "Description", spec.description, Enum.Font.Gotham, 11, textMuted)
	descLabel.Position = UDim2.fromOffset(10, 46)
	descLabel.Size = UDim2.new(1, -142, 0, 16)
	descLabel.TextTruncate = Enum.TextTruncate.AtEnd

	local actionButton = Instance.new("TextButton")
	actionButton.Name = "ActionButton"
	actionButton.Text = ""
	actionButton.Position = UDim2.new(1, -122, 0.5, -17)
	actionButton.Size = UDim2.fromOffset(112, 34)
	actionButton.BackgroundColor3 = buttonDefault
	actionButton.BorderSizePixel = 0
	actionButton.Font = Enum.Font.GothamBold
	actionButton.TextSize = 13
	actionButton.TextColor3 = textPrimary
	actionButton.Modal = true
	actionButton.Parent = row

	local actionCorner = Instance.new("UICorner")
	actionCorner.CornerRadius = UDim.new(0, 6)
	actionCorner.Parent = actionButton

	local actionStroke = Instance.new("UIStroke")
	actionStroke.Color = borderColor
	actionStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	actionStroke.Parent = actionButton

	rowWidgets[spec.id] = {
		spec = spec,
		stroke = rowStroke,
		priceLabel = priceLabel,
		actionButton = actionButton,
		actionStroke = actionStroke,
	}

	actionButton.Activated:Connect(function()
		attemptPurchase(spec.id)
	end)
end

local buyToggleContext = Instance.new("InputContext")
buyToggleContext.Name = "BuyMenuToggleContext"
buyToggleContext.Priority = 2050
buyToggleContext.Sink = false
buyToggleContext.Enabled = false
buyToggleContext.Parent = playerScripts

local function createAction(parent: InputContext, name: string, keyCode: Enum.KeyCode): InputAction
	local inputAction = Instance.new("InputAction")
	inputAction.Name = name
	inputAction.Type = Enum.InputActionType.Bool
	inputAction.Parent = parent

	local binding = Instance.new("InputBinding")
	binding.KeyCode = keyCode
	binding.Parent = inputAction

	return inputAction
end

local toggleAction = createAction(buyToggleContext, "ToggleBuyMenu", Enum.KeyCode.B)

local buyMenuOpenContext = Instance.new("InputContext")
buyMenuOpenContext.Name = "BuyMenuOpenContext"
buyMenuOpenContext.Priority = 2250
buyMenuOpenContext.Sink = true
buyMenuOpenContext.Enabled = false
buyMenuOpenContext.Parent = playerScripts

local closeAction = createAction(buyMenuOpenContext, "CloseBuyMenu", Enum.KeyCode.Escape)
local quickBuyKeys: { Enum.KeyCode } = {
	Enum.KeyCode.One,
	Enum.KeyCode.Two,
	Enum.KeyCode.Three,
	Enum.KeyCode.Four,
}

for index, keyCode in quickBuyKeys do
	local weaponId = WeaponConfig.Order[index]
	if weaponId then
		local quickAction = createAction(buyMenuOpenContext, "QuickBuy" .. tostring(index), keyCode)
		quickAction.Pressed:Connect(function()
			if
				UserInputService:GetFocusedTextBox() == nil
				and panel.Visible
				and roundState:GetAttribute("Phase") == "Prep"
			then
				attemptPurchase(weaponId)
			end
		end)
	end
end

local function setPanelOpen(isOpen: boolean)
	if isOpen and roundState:GetAttribute("Phase") ~= "Prep" then
		panel.Visible = false
		return
	end
	panel.Visible = isOpen
end

toggleButton.Activated:Connect(function()
	setPanelOpen(not panel.Visible)
end)

closeButton.Activated:Connect(function()
	setPanelOpen(false)
end)

toggleAction.Pressed:Connect(function()
	if UserInputService:GetFocusedTextBox() == nil and roundState:GetAttribute("Phase") == "Prep" then
		setPanelOpen(not panel.Visible)
	end
end)

closeAction.Pressed:Connect(function()
	if UserInputService:GetFocusedTextBox() == nil and panel.Visible then
		setPanelOpen(false)
	end
end)

local execVisibleConnection: RBXScriptConnection? = nil
local execChildConnection: RBXScriptConnection? = nil

local function watchExecutorPanel(execPanel: Instance)
	if not execPanel:IsA("GuiObject") then
		return
	end
	if execVisibleConnection then
		execVisibleConnection:Disconnect()
		execVisibleConnection = nil
	end
	if execPanel.Visible and panel.Visible then
		panel.Visible = false
	end
	execVisibleConnection = execPanel:GetPropertyChangedSignal("Visible"):Connect(function()
		if execPanel.Visible and panel.Visible then
			panel.Visible = false
		end
	end)
end

local function hookFakeExecutor(fakeExecutor: Instance)
	if execChildConnection then
		execChildConnection:Disconnect()
		execChildConnection = nil
	end
	local existingPanel = fakeExecutor:FindFirstChild("ExecutorPanel")
	if existingPanel then
		watchExecutorPanel(existingPanel)
	end
	execChildConnection = fakeExecutor.ChildAdded:Connect(function(child: Instance)
		if child.Name == "ExecutorPanel" then
			watchExecutorPanel(child)
		end
	end)
end

local existingExecutor = playerGui:FindFirstChild("FakeExecutor")
if existingExecutor then
	hookFakeExecutor(existingExecutor)
end
playerGui.ChildAdded:Connect(function(child: Instance)
	if child.Name == "FakeExecutor" then
		hookFakeExecutor(child)
	end
end)

panel:GetPropertyChangedSignal("Visible"):Connect(function()
	local inPrep = roundState:GetAttribute("Phase") == "Prep"
	if panel.Visible and not inPrep then
		panel.Visible = false
		return
	end
	if panel.Visible then
		local fakeExecutor = playerGui:FindFirstChild("FakeExecutor")
		local execPanel = if fakeExecutor then fakeExecutor:FindFirstChild("ExecutorPanel") else nil
		if execPanel and execPanel:IsA("GuiObject") and execPanel.Visible then
			execPanel.Visible = false
		end
	end
	buyMenuOpenContext.Enabled = panel.Visible and inPrep
end)

local function updatePhase()
	local inPrep = roundState:GetAttribute("Phase") == "Prep"
	toggleButton.Visible = inPrep
	buyToggleContext.Enabled = inPrep
	if inPrep then
		setStatus("> Select a weapon for the upcoming round.", textMuted)
	else
		panel.Visible = false
		buyMenuOpenContext.Enabled = false
	end
end

equippedWeaponChanged.OnClientEvent:Connect(applyLoadout)
points:GetPropertyChangedSignal("Value"):Connect(updateUI)
roundState:GetAttributeChangedSignal("Phase"):Connect(updatePhase)

updateUI()
updatePhase()
gui.Parent = playerGui

task.spawn(function()
	local ok, loadout = pcall(function()
		return getWeaponLoadout:InvokeServer()
	end)
	if ok and typeof(loadout) == "table" then
		local loadoutTable = loadout :: { [string]: unknown }
		applyLoadout(loadoutTable.equippedWeaponId, loadoutTable.owned)
	end
end)
