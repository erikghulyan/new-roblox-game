--!strict

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local AudioHelper = require(ReplicatedStorage.Shared.AudioHelper)
local InputDevice = require(ReplicatedStorage.Shared.InputDevice)
local UITheme = require(ReplicatedStorage.Shared.UITheme)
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
local coins = player:WaitForChild("leaderstats"):WaitForChild("Coins") :: IntValue

local Colors = UITheme.Colors
local Fonts = UITheme.Fonts
local Radii = UITheme.Radii

local equippedWeaponId: WeaponId = WeaponConfig.DefaultWeaponId
local owned: { [string]: boolean } = {
	[WeaponConfig.DefaultWeaponId] = true,
}
local inFlight = false

local function formatCoins(amount: number): string
	local rounded = math.max(0, math.round(amount))
	local raw = tostring(rounded)
	local reversed = string.reverse(raw):gsub("(%d%d%d)", "%1,"):gsub(",$", "")
	return string.reverse(reversed)
end

local function getPendingCoins(): number
	local value = player:GetAttribute("PendingCoins")
	if typeof(value) == "number" and value == value and math.abs(value) < math.huge then
		return math.max(0, math.floor(value))
	end
	return 0
end

local function getStarterCredit(): number
	local value = player:GetAttribute("StarterCredit")
	if typeof(value) == "number" and value == value and math.abs(value) < math.huge then
		return math.max(0, math.floor(value))
	end
	return 0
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
toggleButton.BackgroundColor3 = Colors.BgPrimary
toggleButton.BackgroundTransparency = 0.08
toggleButton.BorderSizePixel = 0
toggleButton.Font = Fonts.Heading
toggleButton.TextSize = 14
toggleButton.TextColor3 = Colors.AccentGold
toggleButton.Modal = true
toggleButton.Visible = false
toggleButton.Parent = gui

local function updateToggleText()
	if InputDevice.GetDevice() == "Touch" then
		toggleButton.Text = "BUY MENU"
	else
		toggleButton.Text = string.format("[%s] BUY MENU", InputDevice.GetPrompt("Buy"))
	end
end
updateToggleText()

UITheme.ApplyCorner(toggleButton, Radii.Sm)
UITheme.ApplyStroke(toggleButton, Colors.Border)

local panel = Instance.new("Frame")
panel.Name = "BuyMenuPanel"
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.52)
panel.Size = UDim2.new(0.92, 0, 0, 412)
panel.BackgroundColor3 = Colors.BgPrimary
panel.BackgroundTransparency = 0.05
panel.BorderSizePixel = 0
panel.Visible = false
panel.Parent = gui

local sizeConstraint = Instance.new("UISizeConstraint")
sizeConstraint.MaxSize = Vector2.new(540, 416)
sizeConstraint.Parent = panel

UITheme.ApplyCorner(panel, Radii.Md)
UITheme.ApplyStroke(panel, Colors.Border, 1)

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

local titleLabel = makeLabel(panel, "Title", "WEAPON SHOP", Fonts.Heading, 20, Colors.TextPrimary)
titleLabel.Position = UDim2.fromOffset(14, 10)
titleLabel.Size = UDim2.new(1, -60, 0, 24)

local coinsLabel = makeLabel(panel, "Coins", "COINS: 0", Fonts.Heading, 15, Colors.AccentGreen)
coinsLabel.Position = UDim2.fromOffset(14, 34)
coinsLabel.Size = UDim2.new(1, -60, 0, 20)
coinsLabel.TextTruncate = Enum.TextTruncate.AtEnd

local starterCreditLabel = makeLabel(panel, "StarterCredit", "", Fonts.Body, 11, Colors.TextMuted)
starterCreditLabel.Position = UDim2.fromOffset(14, 53)
starterCreditLabel.Size = UDim2.new(1, -28, 0, 15)
starterCreditLabel.TextTruncate = Enum.TextTruncate.AtEnd
starterCreditLabel.Visible = false

local closeButton = Instance.new("TextButton")
closeButton.Name = "Close"
closeButton.Text = "X"
closeButton.Position = UDim2.new(1, -42, 0, 12)
closeButton.Size = UDim2.fromOffset(28, 26)
closeButton.BackgroundColor3 = Colors.ButtonDefault
closeButton.BorderSizePixel = 0
closeButton.Font = Fonts.Heading
closeButton.TextSize = 14
closeButton.TextColor3 = Colors.TextPrimary
closeButton.Modal = true
closeButton.Parent = panel

UITheme.ApplyCorner(closeButton, Radii.Sm)
UITheme.ApplyStroke(closeButton, Colors.Border)

local statusLabel =
	makeLabel(panel, "Status", "> Select a weapon for the upcoming round.", Fonts.Body, 13, Colors.TextMuted)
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
	local pending = getPendingCoins()
	if pending > 0 then
		coinsLabel.Text =
			string.format("COINS: %s  |  +%s PENDING (LOCKED)", formatCoins(coins.Value), formatCoins(pending))
	else
		coinsLabel.Text = string.format("COINS: %s", formatCoins(coins.Value))
	end
	local starterCredit = getStarterCredit()
	if starterCredit > 0 then
		coinsLabel.Position = UDim2.fromOffset(14, 34)
		starterCreditLabel.Text =
			string.format("Includes %s starter (match-only, spent first)", formatCoins(starterCredit))
		starterCreditLabel.Visible = true
	else
		coinsLabel.Position = UDim2.fromOffset(14, 38)
		starterCreditLabel.Text = ""
		starterCreditLabel.Visible = false
	end
	for _, weaponId in WeaponConfig.Order do
		local entry = rowWidgets[weaponId]
		if not entry then
			continue
		end
		local spec = entry.spec
		local isEquipped = equippedWeaponId == spec.id
		local isOwned = owned[spec.id] == true or spec.cost == 0
		local canAfford = coins.Value >= spec.cost

		if isEquipped then
			entry.stroke.Color = Colors.AccentGreen
			entry.priceLabel.TextColor3 = Colors.AccentGreen
			entry.actionButton.Text = "EQUIPPED"
			entry.actionButton.TextColor3 = Colors.AccentGreen
			entry.actionButton.BackgroundColor3 = Colors.ButtonEquipped
			entry.actionStroke.Color = Colors.AccentGreen
			entry.actionButton.AutoButtonColor = false
		elseif isOwned then
			entry.stroke.Color = Colors.Border
			entry.priceLabel.TextColor3 = Colors.AccentGreen
			entry.actionButton.Text = "EQUIP"
			entry.actionButton.TextColor3 = Colors.TextPrimary
			entry.actionButton.BackgroundColor3 = Colors.ButtonDefault
			entry.actionStroke.Color = Colors.Border
			entry.actionButton.AutoButtonColor = not inFlight
		elseif canAfford then
			entry.stroke.Color = Colors.Border
			entry.priceLabel.TextColor3 = Colors.AccentGold
			entry.actionButton.Text = string.format("BUY %s", formatCoins(spec.cost))
			entry.actionButton.TextColor3 = Colors.AccentGold
			entry.actionButton.BackgroundColor3 = Colors.ButtonDefault
			entry.actionStroke.Color = Colors.AccentGold
			entry.actionButton.AutoButtonColor = not inFlight
		else
			entry.stroke.Color = Colors.Border
			entry.priceLabel.TextColor3 = Colors.TextMuted
			entry.actionButton.Text = string.format("BUY %s", formatCoins(spec.cost))
			entry.actionButton.TextColor3 = Colors.TextMuted
			entry.actionButton.BackgroundColor3 = Colors.ButtonDisabled
			entry.actionStroke.Color = Colors.Border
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
		setStatus("> " .. spec.displayName .. " is already equipped.", Colors.TextMuted)
		return
	end

	inFlight = true
	setStatus("> Processing " .. spec.displayName .. "...", Colors.AccentGold)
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
			if accepted == true then
				AudioHelper.Play("buy")
			end
			if typeof(message) == "string" then
				setStatus(
					(if accepted == true then "> OK: " else "> ERR: ") .. message,
					if accepted == true then Colors.AccentGreen else Colors.AccentRed
				)
			else
				setStatus(
					if accepted == true then "> OK: Loadout updated." else "> ERR: Purchase denied.",
					if accepted == true then Colors.AccentGreen else Colors.AccentRed
				)
			end
		else
			setStatus("> ERR: Connection failed. Retry.", Colors.AccentRed)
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
	row.Position = UDim2.fromOffset(12, 72 + (index - 1) * 73)
	row.Size = UDim2.new(1, -24, 0, 68)
	row.BackgroundColor3 = Colors.BgRow
	row.BorderSizePixel = 0
	row.Parent = panel

	UITheme.ApplyCorner(row, Radii.Sm)
	local rowStroke = UITheme.ApplyStroke(row, Colors.Border)

	local keyTag = makeLabel(row, "KeyTag", string.format("[%d]", index), Fonts.Heading, 13, Colors.AccentGold)
	keyTag.Position = UDim2.fromOffset(10, 8)
	keyTag.Size = UDim2.fromOffset(28, 20)

	local weaponName = makeLabel(row, "WeaponName", spec.displayName, Fonts.Heading, 16, Colors.TextPrimary)
	weaponName.Position = UDim2.fromOffset(40, 7)
	weaponName.Size = UDim2.fromOffset(136, 22)

	local priceText = if spec.cost <= 0 then "FREE" else string.format("%s Coins", formatCoins(spec.cost))
	local priceLabel = makeLabel(row, "Price", priceText, Fonts.Heading, 14, Colors.AccentGold)
	priceLabel.Position = UDim2.fromOffset(180, 8)
	priceLabel.Size = UDim2.new(1, -310, 0, 20)

	local rpm = math.round(60 / spec.fireRate)
	local statsText =
		string.format("DMG %d/%d  |  %d RPM  |  MAG %d", spec.bodyDamage, spec.headDamage, rpm, spec.magSize)
	local statsLabel = makeLabel(row, "Stats", statsText, Fonts.Body, 11, Colors.TextSecondary)
	statsLabel.Position = UDim2.fromOffset(10, 29)
	statsLabel.Size = UDim2.new(1, -142, 0, 16)

	local descLabel = makeLabel(row, "Description", spec.description, Fonts.Regular, 11, Colors.TextMuted)
	descLabel.Position = UDim2.fromOffset(10, 46)
	descLabel.Size = UDim2.new(1, -142, 0, 16)
	descLabel.TextTruncate = Enum.TextTruncate.AtEnd

	local actionButton = Instance.new("TextButton")
	actionButton.Name = "ActionButton"
	actionButton.Text = ""
	actionButton.Position = UDim2.new(1, -122, 0.5, -17)
	actionButton.Size = UDim2.fromOffset(112, 34)
	actionButton.BackgroundColor3 = Colors.ButtonDefault
	actionButton.BorderSizePixel = 0
	actionButton.Font = Fonts.Heading
	actionButton.TextSize = 13
	actionButton.TextColor3 = Colors.TextPrimary
	actionButton.Modal = true
	actionButton.Parent = row

	UITheme.ApplyCorner(actionButton, Radii.Sm)
	local actionStroke = UITheme.ApplyStroke(actionButton, Colors.Border)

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
InputDevice.BindGamepad(toggleAction, Enum.KeyCode.ButtonY)

local buyMenuOpenContext = Instance.new("InputContext")
buyMenuOpenContext.Name = "BuyMenuOpenContext"
buyMenuOpenContext.Priority = 2250
buyMenuOpenContext.Sink = true
buyMenuOpenContext.Enabled = false
buyMenuOpenContext.Parent = playerScripts

local closeAction = createAction(buyMenuOpenContext, "CloseBuyMenu", Enum.KeyCode.Escape)
InputDevice.BindGamepad(closeAction, Enum.KeyCode.ButtonB)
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

local OTHER_MENUS: { { guiName: string, panelName: string } } = {
	{ guiName = "SettingsMenu", panelName = "SettingsPanel" },
	{ guiName = "CosmeticShop", panelName = "CosmeticShopPanel" },
	{ guiName = "FakeExecutor", panelName = "ExecutorPanel" },
}

local function syncAnyMenuOpen()
	local anyVisible = panel.Visible
	if not anyVisible then
		for _, spec in OTHER_MENUS do
			local otherGui = playerGui:FindFirstChild(spec.guiName)
			local otherPanel = if otherGui then otherGui:FindFirstChild(spec.panelName) else nil
			if otherPanel and otherPanel:IsA("GuiObject") and otherPanel.Visible then
				anyVisible = true
				break
			end
		end
	end
	player:SetAttribute("AnyMenuOpen", anyVisible)
end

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
		if InputDevice.GetDevice() == "Gamepad" then
			local firstOrder = WeaponConfig.Order[1]
			local firstRow = if firstOrder then rowWidgets[firstOrder] else nil
			GuiService.SelectedObject = if firstRow then firstRow.actionButton else closeButton
		end
	else
		local selected = GuiService.SelectedObject
		if selected and selected:IsDescendantOf(panel) then
			GuiService.SelectedObject = nil
		end
	end
	buyMenuOpenContext.Enabled = panel.Visible and inPrep
	syncAnyMenuOpen()
end)

local disconnectDeviceChanged = InputDevice.OnDeviceChanged(function()
	updateToggleText()
end)

gui.Destroying:Connect(function()
	disconnectDeviceChanged()
end)

local function updatePhase()
	local inPrep = roundState:GetAttribute("Phase") == "Prep"
	toggleButton.Visible = inPrep
	buyToggleContext.Enabled = inPrep
	if inPrep then
		setStatus("> Select a weapon for the upcoming round.", Colors.TextMuted)
	else
		panel.Visible = false
		buyMenuOpenContext.Enabled = false
	end
end

equippedWeaponChanged.OnClientEvent:Connect(applyLoadout)
coins:GetPropertyChangedSignal("Value"):Connect(updateUI)
player:GetAttributeChangedSignal("PendingCoins"):Connect(updateUI)
player:GetAttributeChangedSignal("StarterCredit"):Connect(updateUI)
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
