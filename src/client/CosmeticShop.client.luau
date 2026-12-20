--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local CosmeticsConfig = require(ReplicatedStorage.Shared.CosmeticsConfig)
type CosmeticCategory = CosmeticsConfig.CosmeticCategory
type CosmeticCatalogEntry = CosmeticsConfig.CosmeticCatalogEntry
type CosmeticsSnapshot = CosmeticsConfig.CosmeticsSnapshot

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local playerScripts = player:WaitForChild("PlayerScripts")
local roundState = ReplicatedStorage:WaitForChild("RoundState")
local cosmeticRemotes = ReplicatedStorage:WaitForChild("CosmeticRemotes")
local purchaseCosmetic = cosmeticRemotes:WaitForChild("PurchaseCosmetic") :: RemoteFunction
local equipCosmetic = cosmeticRemotes:WaitForChild("EquipCosmetic") :: RemoteFunction
local getCosmetics = cosmeticRemotes:WaitForChild("GetCosmetics") :: RemoteFunction
local cosmeticsChanged = cosmeticRemotes:WaitForChild("CosmeticsChanged") :: RemoteEvent

local function getLobbyPoints(): number
	local value = player:GetAttribute("LobbyPoints")
	if typeof(value) == "number" and value == value and math.abs(value) < math.huge then
		return math.max(0, math.floor(value))
	end
	return 0
end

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
local tabActiveBg = Color3.fromRGB(36, 48, 66)
local tabIdleBg = Color3.fromRGB(22, 27, 35)

local activeCategory: CosmeticCategory = CosmeticsConfig.CategoryOrder[1]
local revision = -1
local inFlight = false

local function createDefaultOwned(): { [string]: { [string]: boolean } }
	local nextOwned: { [string]: { [string]: boolean } } = {}
	for _, category in CosmeticsConfig.CategoryOrder do
		local defaultId = CosmeticsConfig.DefaultIds[category]
		nextOwned[category] = {
			[defaultId] = true,
		}
	end
	return nextOwned
end

local function createDefaultEquipped(): { [string]: string }
	local nextEquipped: { [string]: string } = {}
	for _, category in CosmeticsConfig.CategoryOrder do
		nextEquipped[category] = CosmeticsConfig.DefaultIds[category]
	end
	return nextEquipped
end

local owned: { [string]: { [string]: boolean } } = createDefaultOwned()
local equipped: { [string]: string } = createDefaultEquipped()

local gui = Instance.new("ScreenGui")
gui.Name = "CosmeticShop"
gui.ResetOnSpawn = false
gui.DisplayOrder = 12

local toggleButton = Instance.new("TextButton")
toggleButton.Name = "ToggleCosmeticShop"
toggleButton.Text = "[C] COSMETICS"
toggleButton.AnchorPoint = Vector2.new(0, 0)
toggleButton.Position = UDim2.fromOffset(12, 95)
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
panel.Name = "CosmeticShopPanel"
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.52)
panel.Size = UDim2.new(0.92, 0, 0, 440)
panel.BackgroundColor3 = bgColor
panel.BackgroundTransparency = 0.05
panel.BorderSizePixel = 0
panel.Visible = false
panel.Parent = gui

local sizeConstraint = Instance.new("UISizeConstraint")
sizeConstraint.MaxSize = Vector2.new(580, 440)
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

local titleLabel = makeLabel(panel, "Title", "COSMETIC SHOP", Enum.Font.GothamBold, 20, textPrimary)
titleLabel.Position = UDim2.fromOffset(14, 10)
titleLabel.Size = UDim2.new(1, -60, 0, 24)

local pointsLabel = makeLabel(panel, "Points", "LOBBY POINTS: 0 PTS", Enum.Font.GothamBold, 15, accentGreen)
pointsLabel.Position = UDim2.fromOffset(14, 34)
pointsLabel.Size = UDim2.new(1, -60, 0, 20)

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

local tabBar = Instance.new("Frame")
tabBar.Name = "CategoryTabs"
tabBar.Position = UDim2.fromOffset(12, 60)
tabBar.Size = UDim2.new(1, -24, 0, 32)
tabBar.BackgroundTransparency = 1
tabBar.Parent = panel

local statusLabel = makeLabel(
	panel,
	"Status",
	"> Spend points on Ban Hammers, Ban Effects, and Executor Themes.",
	Enum.Font.GothamMedium,
	13,
	textMuted
)
statusLabel.Position = UDim2.new(0, 14, 1, -36)
statusLabel.Size = UDim2.new(1, -28, 0, 26)
statusLabel.TextTruncate = Enum.TextTruncate.AtEnd

type TabWidgets = {
	button: TextButton,
	stroke: UIStroke,
}

type RowWidgets = {
	frame: Frame,
	stroke: UIStroke,
	swatch: Frame,
	nameLabel: TextLabel,
	priceLabel: TextLabel,
	descLabel: TextLabel,
	actionButton: TextButton,
	actionStroke: UIStroke,
	currentEntry: CosmeticCatalogEntry?,
}

local tabWidgets: { [CosmeticCategory]: TabWidgets } = {}
local rowWidgets: { RowWidgets } = {}

local function setStatus(text: string, color: Color3)
	statusLabel.Text = text
	statusLabel.TextColor3 = color
end

local function formatPrice(cost: number): string
	if cost <= 0 then
		return "FREE"
	end
	return string.format("%d PTS", cost)
end

local function updateUI()
	pointsLabel.Text = string.format("LOBBY POINTS: %d PTS", getLobbyPoints())

	for _, category in CosmeticsConfig.CategoryOrder do
		local tab = tabWidgets[category]
		if tab then
			local selected = category == activeCategory
			tab.button.BackgroundColor3 = if selected then tabActiveBg else tabIdleBg
			tab.button.TextColor3 = if selected then accentGold else textMuted
			tab.stroke.Color = if selected then accentGold else borderColor
		end
	end

	local entries = CosmeticsConfig.ItemsByCategory[activeCategory]
	local categoryOwned = owned[activeCategory]
	local categoryEquipped = equipped[activeCategory]

	for index, row in rowWidgets do
		local entry = entries[index]
		row.currentEntry = entry
		if not entry then
			row.frame.Visible = false
			continue
		end

		row.frame.Visible = true
		row.swatch.BackgroundColor3 = entry.swatchColor
		row.nameLabel.Text = entry.displayName
		row.descLabel.Text = entry.description
		row.priceLabel.Text = formatPrice(entry.cost)

		local isEquipped = categoryEquipped == entry.id
		local isOwned = (categoryOwned ~= nil and categoryOwned[entry.id] == true) or entry.cost <= 0
		local canAfford = getLobbyPoints() >= entry.cost

		if isEquipped then
			row.stroke.Color = accentGreen
			row.priceLabel.TextColor3 = accentGreen
			row.actionButton.Text = "EQUIPPED"
			row.actionButton.TextColor3 = accentGreen
			row.actionButton.BackgroundColor3 = buttonEquipped
			row.actionStroke.Color = accentGreen
			row.actionButton.AutoButtonColor = false
		elseif isOwned then
			row.stroke.Color = borderColor
			row.priceLabel.TextColor3 = accentGreen
			row.actionButton.Text = "EQUIP"
			row.actionButton.TextColor3 = textPrimary
			row.actionButton.BackgroundColor3 = buttonDefault
			row.actionStroke.Color = borderColor
			row.actionButton.AutoButtonColor = not inFlight
		elseif canAfford then
			row.stroke.Color = borderColor
			row.priceLabel.TextColor3 = accentGold
			row.actionButton.Text = string.format("BUY %d PTS", entry.cost)
			row.actionButton.TextColor3 = accentGold
			row.actionButton.BackgroundColor3 = buttonDefault
			row.actionStroke.Color = accentGold
			row.actionButton.AutoButtonColor = not inFlight
		else
			row.stroke.Color = borderColor
			row.priceLabel.TextColor3 = textMuted
			row.actionButton.Text = string.format("BUY %d PTS", entry.cost)
			row.actionButton.TextColor3 = textMuted
			row.actionButton.BackgroundColor3 = buttonDisabled
			row.actionStroke.Color = borderColor
			row.actionButton.AutoButtonColor = false
		end
	end
end

local function applySnapshot(snapshot: unknown)
	if typeof(snapshot) ~= "table" then
		return
	end
	local raw = snapshot :: { [string]: unknown }
	if typeof(raw.revision) ~= "number" or raw.revision < revision then
		return
	end

	revision = raw.revision

	local nextOwned = createDefaultOwned()
	if typeof(raw.owned) == "table" then
		local rawOwned = raw.owned :: { [unknown]: unknown }
		for _, category in CosmeticsConfig.CategoryOrder do
			local catalog = CosmeticsConfig.ItemsByCategoryAndId[category]
			local catTable = rawOwned[category]
			if typeof(catTable) == "table" then
				for itemId, flag in catTable :: { [unknown]: unknown } do
					if typeof(itemId) == "string" and flag == true and catalog[itemId] ~= nil then
						nextOwned[category][itemId] = true
					end
				end
			end
		end
	end

	local nextEquipped = createDefaultEquipped()
	if typeof(raw.equipped) == "table" then
		local rawEquipped = raw.equipped :: { [unknown]: unknown }
		for _, category in CosmeticsConfig.CategoryOrder do
			local catalog = CosmeticsConfig.ItemsByCategoryAndId[category]
			local eqId = rawEquipped[category]
			if typeof(eqId) == "string" and catalog[eqId] ~= nil then
				nextEquipped[category] = eqId
			end
		end
	end

	owned = nextOwned
	equipped = nextEquipped
	updateUI()
end

local function activateRow(entry: CosmeticCatalogEntry)
	if inFlight or roundState:GetAttribute("Phase") ~= "Intermission" then
		return
	end

	local category = activeCategory
	local categoryOwned = owned[category]
	local categoryEquipped = equipped[category]

	if categoryEquipped == entry.id then
		setStatus("> " .. entry.displayName .. " is already equipped.", textMuted)
		return
	end

	local isOwned = (categoryOwned ~= nil and categoryOwned[entry.id] == true) or entry.cost <= 0
	inFlight = true
	setStatus(string.format("> %s %s...", if isOwned then "Equipping" else "Purchasing", entry.displayName), accentGold)
	updateUI()

	task.spawn(function()
		local ok, accepted, message, snapshot = pcall(function()
			if isOwned then
				return equipCosmetic:InvokeServer(category, entry.id)
			else
				return purchaseCosmetic:InvokeServer(category, entry.id)
			end
		end)
		inFlight = false
		if ok then
			if snapshot ~= nil then
				applySnapshot(snapshot)
			end
			if typeof(message) == "string" then
				setStatus(
					(if accepted == true then "> OK: " else "> ERR: ") .. message,
					if accepted == true then accentGreen else accentRed
				)
			else
				setStatus(
					if accepted == true then "> OK: Cosmetic updated." else "> ERR: Request denied.",
					if accepted == true then accentGreen else accentRed
				)
			end
		else
			setStatus("> ERR: Connection failed. Retry.", accentRed)
		end
		updateUI()
	end)
end

for index, category in CosmeticsConfig.CategoryOrder do
	local tabButton = Instance.new("TextButton")
	tabButton.Name = category .. "Tab"
	tabButton.Text = CosmeticsConfig.CategoryLabels[category]
	tabButton.Position = UDim2.new((index - 1) / 3, (index - 1) * 3, 0, 0)
	tabButton.Size = UDim2.new(1 / 3, -6, 1, 0)
	tabButton.BackgroundColor3 = tabIdleBg
	tabButton.BorderSizePixel = 0
	tabButton.Font = Enum.Font.GothamBold
	tabButton.TextSize = 13
	tabButton.TextColor3 = textMuted
	tabButton.Modal = true
	tabButton.Parent = tabBar

	local tabCorner = Instance.new("UICorner")
	tabCorner.CornerRadius = UDim.new(0, 6)
	tabCorner.Parent = tabButton

	local tabStroke = Instance.new("UIStroke")
	tabStroke.Color = borderColor
	tabStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	tabStroke.Parent = tabButton

	tabWidgets[category] = {
		button = tabButton,
		stroke = tabStroke,
	}

	tabButton.Activated:Connect(function()
		if activeCategory ~= category then
			activeCategory = category
			updateUI()
		end
	end)
end

for index = 1, 4 do
	local row = Instance.new("Frame")
	row.Name = "ItemRow" .. tostring(index)
	row.Position = UDim2.fromOffset(12, 100 + (index - 1) * 73)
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

	local swatch = Instance.new("Frame")
	swatch.Name = "Swatch"
	swatch.Position = UDim2.fromOffset(10, 14)
	swatch.Size = UDim2.fromOffset(40, 40)
	swatch.BackgroundColor3 = accentGold
	swatch.BorderSizePixel = 0
	swatch.Parent = row

	local swatchCorner = Instance.new("UICorner")
	swatchCorner.CornerRadius = UDim.new(0, 6)
	swatchCorner.Parent = swatch

	local swatchStroke = Instance.new("UIStroke")
	swatchStroke.Color = borderColor
	swatchStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	swatchStroke.Parent = swatch

	local nameLabel = makeLabel(row, "ItemName", "", Enum.Font.GothamBold, 15, textPrimary)
	nameLabel.Position = UDim2.fromOffset(60, 8)
	nameLabel.Size = UDim2.new(1, -280, 0, 20)
	nameLabel.TextTruncate = Enum.TextTruncate.AtEnd

	local priceLabel = makeLabel(row, "Price", "", Enum.Font.GothamBold, 13, accentGold)
	priceLabel.Position = UDim2.new(1, -216, 0, 9)
	priceLabel.Size = UDim2.fromOffset(78, 18)
	priceLabel.TextXAlignment = Enum.TextXAlignment.Right

	local descLabel = makeLabel(row, "Description", "", Enum.Font.Gotham, 11, textMuted)
	descLabel.Position = UDim2.fromOffset(60, 30)
	descLabel.Size = UDim2.new(1, -198, 0, 30)
	descLabel.TextWrapped = true
	descLabel.TextYAlignment = Enum.TextYAlignment.Top

	local actionButton = Instance.new("TextButton")
	actionButton.Name = "ActionButton"
	actionButton.Text = ""
	actionButton.Position = UDim2.new(1, -128, 0.5, -17)
	actionButton.Size = UDim2.fromOffset(118, 34)
	actionButton.BackgroundColor3 = buttonDefault
	actionButton.BorderSizePixel = 0
	actionButton.Font = Enum.Font.GothamBold
	actionButton.TextSize = 12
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

	local rowData: RowWidgets = {
		frame = row,
		stroke = rowStroke,
		swatch = swatch,
		nameLabel = nameLabel,
		priceLabel = priceLabel,
		descLabel = descLabel,
		actionButton = actionButton,
		actionStroke = actionStroke,
		currentEntry = nil,
	}
	table.insert(rowWidgets, rowData)

	actionButton.Activated:Connect(function()
		if rowData.currentEntry then
			activateRow(rowData.currentEntry)
		end
	end)
end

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

local toggleContext = Instance.new("InputContext")
toggleContext.Name = "CosmeticShopToggleContext"
toggleContext.Priority = 2060
toggleContext.Sink = false
toggleContext.Enabled = false
toggleContext.Parent = playerScripts

local toggleAction = createAction(toggleContext, "ToggleCosmeticShop", Enum.KeyCode.C)

local openContext = Instance.new("InputContext")
openContext.Name = "CosmeticShopOpenContext"
openContext.Priority = 2260
openContext.Sink = true
openContext.Enabled = false
openContext.Parent = playerScripts

local closeAction = createAction(openContext, "CloseCosmeticShop", Enum.KeyCode.Escape)

local function setPanelOpen(isOpen: boolean)
	if isOpen and roundState:GetAttribute("Phase") ~= "Intermission" then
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
	if UserInputService:GetFocusedTextBox() == nil and roundState:GetAttribute("Phase") == "Intermission" then
		setPanelOpen(not panel.Visible)
	end
end)

closeAction.Pressed:Connect(function()
	if
		UserInputService:GetFocusedTextBox() == nil
		and panel.Visible
		and roundState:GetAttribute("Phase") == "Intermission"
	then
		setPanelOpen(false)
	end
end)

panel:GetPropertyChangedSignal("Visible"):Connect(function()
	local inIntermission = roundState:GetAttribute("Phase") == "Intermission"
	if panel.Visible and not inIntermission then
		panel.Visible = false
		return
	end
	openContext.Enabled = panel.Visible and inIntermission
end)

local function updatePhase()
	local inIntermission = roundState:GetAttribute("Phase") == "Intermission"
	toggleButton.Visible = inIntermission
	toggleContext.Enabled = inIntermission
	if inIntermission then
		setStatus("> Spend points on Ban Hammers, Ban Effects, and Executor Themes.", textMuted)
	else
		panel.Visible = false
		openContext.Enabled = false
	end
end

cosmeticsChanged.OnClientEvent:Connect(applySnapshot)
player:GetAttributeChangedSignal("LobbyPoints"):Connect(updateUI)
roundState:GetAttributeChangedSignal("Phase"):Connect(updatePhase)

updateUI()
updatePhase()
gui.Parent = playerGui

task.spawn(function()
	local ok, snapshot = pcall(function()
		return getCosmetics:InvokeServer()
	end)
	if ok then
		applySnapshot(snapshot)
	end
end)
