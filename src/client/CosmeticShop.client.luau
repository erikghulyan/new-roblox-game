--!strict

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local AudioHelper = require(ReplicatedStorage.Shared.AudioHelper)
local CosmeticsConfig = require(ReplicatedStorage.Shared.CosmeticsConfig)
local ProgressionConfig = require(ReplicatedStorage.Shared.ProgressionConfig)
local InputDevice = require(ReplicatedStorage.Shared.InputDevice)
local UITheme = require(ReplicatedStorage.Shared.UITheme)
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

local function getLobbyCoins(): number
	local value = player:GetAttribute("LobbyCoins")
	if typeof(value) == "number" and value == value and math.abs(value) < math.huge then
		return math.max(0, math.floor(value))
	end
	return 0
end

local Colors = UITheme.Colors
local Fonts = UITheme.Fonts
local Radii = UITheme.Radii

local activeCategory: CosmeticCategory = CosmeticsConfig.CategoryOrder[1]
local revision = -1
local inFlight = false
local profileOpen = false
local progress: { [string]: number } = {}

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
		toggleButton.Text = "COSMETICS"
	else
		toggleButton.Text = string.format("[%s] COSMETICS", InputDevice.GetPrompt("Cosmetics"))
	end
end
updateToggleText()

UITheme.ApplyCorner(toggleButton, Radii.Sm)
UITheme.ApplyStroke(toggleButton, Colors.Border)

local panel = Instance.new("Frame")
panel.Name = "CosmeticShopPanel"
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.Size = UDim2.fromScale(0.92, 0.94)
panel.BackgroundColor3 = Colors.BgPrimary
panel.BackgroundTransparency = 0.05
panel.BorderSizePixel = 0
panel.Visible = false
panel.Parent = gui

local sizeConstraint = Instance.new("UISizeConstraint")
sizeConstraint.MaxSize = Vector2.new(620, 440)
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

local titleLabel = makeLabel(panel, "Title", "COSMETIC SHOP", Fonts.Heading, 20, Colors.TextPrimary)
titleLabel.Position = UDim2.fromOffset(14, 10)
titleLabel.Size = UDim2.new(1, -160, 0, 24)
titleLabel.TextTruncate = Enum.TextTruncate.AtEnd

local coinsLabel = makeLabel(panel, "Coins", "LOBBY COINS: 0", Fonts.Heading, 15, Colors.AccentGreen)
coinsLabel.Position = UDim2.fromOffset(14, 34)
coinsLabel.Size = UDim2.new(1, -60, 0, 20)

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

local tabBar = Instance.new("Frame")
tabBar.Name = "CategoryTabs"
tabBar.Position = UDim2.fromOffset(12, 60)
tabBar.Size = UDim2.new(1, -24, 0, 32)
tabBar.BackgroundTransparency = 1
tabBar.Parent = panel

local profileButton = Instance.new("TextButton")
profileButton.Name = "Profile"
profileButton.Text = "PROFILE"
profileButton.Position = UDim2.new(1, -147, 0, 12)
profileButton.Size = UDim2.fromOffset(96, 26)
profileButton.BackgroundColor3 = Colors.ButtonDefault
profileButton.TextColor3 = Colors.AccentGold
profileButton.Font = Fonts.Heading
profileButton.TextSize = 13
profileButton.Modal = true
profileButton.Parent = panel
UITheme.ApplyCorner(profileButton, Radii.Sm)
UITheme.ApplyStroke(profileButton, Colors.Border)

local itemList = Instance.new("ScrollingFrame")
itemList.Name = "Items"
itemList.Position = UDim2.fromOffset(12, 100)
itemList.Size = UDim2.new(1, -24, 1, -140)
itemList.BackgroundTransparency = 1
itemList.BorderSizePixel = 0
itemList.ScrollBarThickness = 5
itemList.CanvasSize = UDim2.fromOffset(0, 0)
itemList.Parent = panel

local profileList = Instance.new("ScrollingFrame")
profileList.Name = "Progression"
profileList.Position = UDim2.fromOffset(12, 60)
profileList.Size = UDim2.new(1, -24, 1, -100)
profileList.BackgroundTransparency = 1
profileList.BorderSizePixel = 0
profileList.ScrollBarThickness = 5
profileList.CanvasSize = UDim2.fromOffset(0, 440)
profileList.Visible = false
profileList.Parent = panel
local lifetimeLabel = makeLabel(profileList, "Lifetime", "", Fonts.Heading, 14, Colors.TextPrimary)
lifetimeLabel.Position = UDim2.fromOffset(8, 0)
lifetimeLabel.Size = UDim2.new(1, -16, 0, 65)
lifetimeLabel.TextWrapped = true
local achievementRows: { [string]: { name: TextLabel, progress: TextLabel } } = {}
for index, achievement in ProgressionConfig.Achievements do
	local row = Instance.new("Frame")
	row.Name = achievement.id
	row.Position = UDim2.fromOffset(0, 70 + (index - 1) * 60)
	row.Size = UDim2.new(1, -8, 0, 55)
	row.BackgroundColor3 = Colors.BgRow
	row.BorderSizePixel = 0
	row.Parent = profileList
	UITheme.ApplyCorner(row, Radii.Sm)
	local name = makeLabel(row, "Achievement", achievement.name, Fonts.Heading, 14, Colors.TextPrimary)
	name.Position = UDim2.fromOffset(10, 4)
	name.Size = UDim2.new(1, -20, 0, 23)
	local value = makeLabel(row, "Progress", "", Fonts.Body, 12, Colors.TextMuted)
	value.Position = UDim2.fromOffset(10, 27)
	value.Size = UDim2.new(1, -20, 0, 22)
	value.TextTruncate = Enum.TextTruncate.AtEnd
	achievementRows[achievement.id] = { name = name, progress = value }
end
profileList.CanvasSize = UDim2.fromOffset(0, 70 + #ProgressionConfig.Achievements * 60)

local statusLabel =
	makeLabel(panel, "Status", "> Equip cosmetics or view achievement progress.", Fonts.Body, 13, Colors.TextMuted)
statusLabel.Position = UDim2.new(0, 14, 1, -36)
statusLabel.Size = UDim2.new(1, -28, 0, 26)
statusLabel.TextTruncate = Enum.TextTruncate.AtEnd

local function resizeContent()
	local compact = panel.AbsoluteSize.Y < 260 and panel.AbsoluteSize.X >= 400
	titleLabel.Size = if compact then UDim2.new(0.48, -16, 0, 24) else UDim2.new(1, -160, 0, 24)
	coinsLabel.Position = if compact then UDim2.new(0.48, 0, 0, 12) else UDim2.fromOffset(14, 34)
	coinsLabel.Size = if compact then UDim2.new(0.52, -154, 0, 20) else UDim2.new(1, -60, 0, 20)
	coinsLabel.TextScaled = compact
	tabBar.Position = UDim2.fromOffset(12, if compact then 40 else 60)
	itemList.Position = UDim2.fromOffset(12, if compact then 78 else 100)
	itemList.Size = UDim2.new(1, -24, 1, if compact then -104 else -140)
	profileList.Position = UDim2.fromOffset(12, if compact then 40 else 60)
	profileList.Size = UDim2.new(1, -24, 1, if compact then -66 else -100)
	statusLabel.Position = UDim2.new(0, 14, 1, if compact then -25 else -36)
	statusLabel.Size = UDim2.new(1, -28, 0, if compact then 20 else 26)
end
panel:GetPropertyChangedSignal("AbsoluteSize"):Connect(resizeContent)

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
	return string.format("%d COINS", cost)
end

local function updateUI()
	profileList.Visible = profileOpen
	itemList.Visible = not profileOpen
	tabBar.Visible = not profileOpen
	profileButton.Text = if profileOpen then "SHOP" else "PROFILE"
	titleLabel.Text = if profileOpen then "PLAYER PROFILE" else "COSMETIC SHOP"
	lifetimeLabel.Text = string.format(
		"Matches %d  |  Kills %d  |  Deaths %d\nCorrect BAN votes %d  |  Legit rounds %d  |  Unconvicted %d",
		progress.completedMatches or 0,
		progress.kills or 0,
		progress.deaths or 0,
		progress.correctBans or 0,
		progress.legitRounds or 0,
		progress.undetectedStreaks or 0
	)
	for _, achievement in ProgressionConfig.Achievements do
		local row = achievementRows[achievement.id]
		local value = math.min(achievement.target, progress[achievement.stat] or 0)
		local earned = value >= achievement.target
		row.name.TextColor3 = if earned then Colors.AccentGreen else Colors.TextPrimary
		row.name.Text = string.format("%s     %d/%d", achievement.name, value, achievement.target)
		row.progress.Text = if earned then "UNLOCKED  |  " .. achievement.description else achievement.description
	end
	coinsLabel.Text = string.format("LOBBY COINS: %d", getLobbyCoins())

	for _, category in CosmeticsConfig.CategoryOrder do
		local tab = tabWidgets[category]
		if tab then
			local selected = category == activeCategory
			tab.button.BackgroundColor3 = if selected then Colors.TabActiveBg else Colors.TabIdleBg
			tab.button.TextColor3 = if selected then Colors.AccentGold else Colors.TextMuted
			tab.stroke.Color = if selected then Colors.AccentGold else Colors.Border
		end
	end

	local entries = CosmeticsConfig.ItemsByCategory[activeCategory]
	itemList.CanvasSize = UDim2.fromOffset(0, #entries * 73)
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
		local isOwned = (categoryOwned ~= nil and categoryOwned[entry.id] == true)
			or (entry.cost <= 0 and entry.achievementId == nil)
		local canAfford = getLobbyCoins() >= entry.cost

		if isEquipped then
			row.stroke.Color = Colors.AccentGreen
			row.priceLabel.TextColor3 = Colors.AccentGreen
			row.actionButton.Text = "EQUIPPED"
			row.actionButton.TextColor3 = Colors.AccentGreen
			row.actionButton.BackgroundColor3 = Colors.ButtonEquipped
			row.actionStroke.Color = Colors.AccentGreen
			row.actionButton.AutoButtonColor = false
		elseif isOwned then
			row.stroke.Color = Colors.Border
			row.priceLabel.TextColor3 = Colors.AccentGreen
			row.actionButton.Text = "EQUIP"
			row.actionButton.TextColor3 = Colors.TextPrimary
			row.actionButton.BackgroundColor3 = Colors.ButtonDefault
			row.actionStroke.Color = Colors.Border
			row.actionButton.AutoButtonColor = not inFlight
		elseif entry.achievementId then
			local achievement = ProgressionConfig.ById[entry.achievementId]
			row.priceLabel.Text = if achievement
				then string.format(
					"%d/%d",
					math.min(achievement.target, progress[achievement.stat] or 0),
					achievement.target
				)
				else "LOCKED"
			row.priceLabel.TextColor3 = Colors.TextMuted
			row.actionButton.Text = "LOCKED"
			row.actionButton.TextColor3 = Colors.TextMuted
			row.actionButton.BackgroundColor3 = Colors.ButtonDisabled
			row.actionStroke.Color = Colors.Border
			row.stroke.Color = Colors.Border
			row.actionButton.AutoButtonColor = false
		elseif canAfford then
			row.stroke.Color = Colors.Border
			row.priceLabel.TextColor3 = Colors.AccentGold
			row.actionButton.Text = string.format("BUY %d", entry.cost)
			row.actionButton.TextColor3 = Colors.AccentGold
			row.actionButton.BackgroundColor3 = Colors.ButtonDefault
			row.actionStroke.Color = Colors.AccentGold
			row.actionButton.AutoButtonColor = not inFlight
		else
			row.stroke.Color = Colors.Border
			row.priceLabel.TextColor3 = Colors.TextMuted
			row.actionButton.Text = string.format("BUY %d", entry.cost)
			row.actionButton.TextColor3 = Colors.TextMuted
			row.actionButton.BackgroundColor3 = Colors.ButtonDisabled
			row.actionStroke.Color = Colors.Border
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
	if typeof(raw.progress) == "table" then
		for key, value in raw.progress :: { [unknown]: unknown } do
			if typeof(key) == "string" and typeof(value) == "number" and value >= 0 and value < math.huge then
				progress[key] = math.floor(value)
			end
		end
	end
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
		setStatus("> " .. entry.displayName .. " is already equipped.", Colors.TextMuted)
		return
	end

	local isOwned = (categoryOwned ~= nil and categoryOwned[entry.id] == true)
		or (entry.cost <= 0 and entry.achievementId == nil)
	if entry.achievementId and not isOwned then
		setStatus("> Earn " .. entry.description, Colors.TextMuted)
		return
	end
	inFlight = true
	setStatus(
		string.format("> %s %s...", if isOwned then "Equipping" else "Purchasing", entry.displayName),
		Colors.AccentGold
	)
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
					if accepted == true then "> OK: Cosmetic updated." else "> ERR: Request denied.",
					if accepted == true then Colors.AccentGreen else Colors.AccentRed
				)
			end
		else
			setStatus("> ERR: Connection failed. Retry.", Colors.AccentRed)
		end
		updateUI()
	end)
end

for index, category in CosmeticsConfig.CategoryOrder do
	local tabButton = Instance.new("TextButton")
	tabButton.Name = category .. "Tab"
	tabButton.Text = CosmeticsConfig.CategoryLabels[category]
	tabButton.Position = UDim2.fromScale((index - 1) / #CosmeticsConfig.CategoryOrder, 0)
	tabButton.Size = UDim2.new(1 / #CosmeticsConfig.CategoryOrder, -4, 1, 0)
	tabButton.TextScaled = true
	local textConstraint = Instance.new("UITextSizeConstraint")
	textConstraint.MinTextSize = 9
	textConstraint.MaxTextSize = 13
	textConstraint.Parent = tabButton
	tabButton.BackgroundColor3 = Colors.TabIdleBg
	tabButton.BorderSizePixel = 0
	tabButton.Font = Fonts.Heading
	tabButton.TextSize = 13
	tabButton.TextColor3 = Colors.TextMuted
	tabButton.Modal = true
	tabButton.Parent = tabBar

	UITheme.ApplyCorner(tabButton, Radii.Sm)
	local tabStroke = UITheme.ApplyStroke(tabButton, Colors.Border)

	tabWidgets[category] = {
		button = tabButton,
		stroke = tabStroke,
	}

	tabButton.Activated:Connect(function()
		if activeCategory ~= category then
			activeCategory = category
			itemList.CanvasPosition = Vector2.zero
			updateUI()
		end
	end)
end

local maximumRows = 0
for _, category in CosmeticsConfig.CategoryOrder do
	maximumRows = math.max(maximumRows, #CosmeticsConfig.ItemsByCategory[category])
end
for index = 1, maximumRows do
	local row = Instance.new("Frame")
	row.Name = "ItemRow" .. tostring(index)
	row.Position = UDim2.fromOffset(0, (index - 1) * 73)
	row.Size = UDim2.new(1, -8, 0, 68)
	row.BackgroundColor3 = Colors.BgRow
	row.BorderSizePixel = 0
	row.Parent = itemList

	UITheme.ApplyCorner(row, Radii.Sm)
	local rowStroke = UITheme.ApplyStroke(row, Colors.Border)

	local swatch = Instance.new("Frame")
	swatch.Name = "Swatch"
	swatch.Position = UDim2.fromOffset(10, 14)
	swatch.Size = UDim2.fromOffset(40, 40)
	swatch.BackgroundColor3 = Colors.AccentGold
	swatch.BorderSizePixel = 0
	swatch.Parent = row

	UITheme.ApplyCorner(swatch, Radii.Sm)
	UITheme.ApplyStroke(swatch, Colors.Border)

	local nameLabel = makeLabel(row, "ItemName", "", Fonts.Heading, 15, Colors.TextPrimary)
	nameLabel.Position = UDim2.fromOffset(60, 8)
	nameLabel.Size = UDim2.new(1, -176, 0, 20)
	nameLabel.TextTruncate = Enum.TextTruncate.AtEnd

	local priceLabel = makeLabel(row, "Price", "", Fonts.Heading, 13, Colors.AccentGold)
	priceLabel.Position = UDim2.new(1, -110, 0, 43)
	priceLabel.Size = UDim2.fromOffset(100, 18)
	priceLabel.TextXAlignment = Enum.TextXAlignment.Center

	local descLabel = makeLabel(row, "Description", "", Fonts.Regular, 11, Colors.TextMuted)
	descLabel.Position = UDim2.fromOffset(60, 30)
	descLabel.Size = UDim2.new(1, -176, 0, 30)
	descLabel.TextWrapped = true
	descLabel.TextYAlignment = Enum.TextYAlignment.Top

	local actionButton = Instance.new("TextButton")
	actionButton.Name = "ActionButton"
	actionButton.Text = ""
	actionButton.Position = UDim2.new(1, -110, 0, 7)
	actionButton.Size = UDim2.fromOffset(100, 34)
	actionButton.BackgroundColor3 = Colors.ButtonDefault
	actionButton.BorderSizePixel = 0
	actionButton.Font = Fonts.Heading
	actionButton.TextSize = 12
	actionButton.TextColor3 = Colors.TextPrimary
	actionButton.Modal = true
	actionButton.Parent = row

	UITheme.ApplyCorner(actionButton, Radii.Sm)
	local actionStroke = UITheme.ApplyStroke(actionButton, Colors.Border)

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
InputDevice.BindGamepad(toggleAction, Enum.KeyCode.ButtonX)

local openContext = Instance.new("InputContext")
openContext.Name = "CosmeticShopOpenContext"
openContext.Priority = 2260
openContext.Sink = true
openContext.Enabled = false
openContext.Parent = playerScripts

local closeAction = createAction(openContext, "CloseCosmeticShop", Enum.KeyCode.Escape)
InputDevice.BindGamepad(closeAction, Enum.KeyCode.ButtonB)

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

local OTHER_MENUS: { { guiName: string, panelName: string } } = {
	{ guiName = "SettingsMenu", panelName = "SettingsPanel" },
	{ guiName = "BuyMenu", panelName = "BuyMenuPanel" },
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

local function getFirstVisibleActionButton(): GuiObject
	if profileOpen then
		return profileButton
	end
	for _, row in rowWidgets do
		if row.frame.Visible then
			return row.actionButton
		end
	end
	return closeButton
end

panel:GetPropertyChangedSignal("Visible"):Connect(function()
	local inIntermission = roundState:GetAttribute("Phase") == "Intermission"
	if panel.Visible and not inIntermission then
		panel.Visible = false
		return
	end
	if panel.Visible then
		task.spawn(function()
			local ok, snapshot = pcall(function()
				return getCosmetics:InvokeServer()
			end)
			if ok then
				applySnapshot(snapshot)
			end
		end)
		if InputDevice.GetDevice() == "Gamepad" then
			GuiService.SelectedObject = getFirstVisibleActionButton()
		end
	else
		local selected = GuiService.SelectedObject
		if selected and selected:IsDescendantOf(panel) then
			GuiService.SelectedObject = nil
		end
	end
	openContext.Enabled = panel.Visible and inIntermission
	syncAnyMenuOpen()
end)

local disconnectDeviceChanged = InputDevice.OnDeviceChanged(function()
	updateToggleText()
end)

gui.Destroying:Connect(function()
	disconnectDeviceChanged()
end)

local function updatePhase()
	local inIntermission = roundState:GetAttribute("Phase") == "Intermission"
	toggleButton.Visible = inIntermission
	toggleContext.Enabled = inIntermission
	if inIntermission then
		setStatus("> Equip cosmetics or view achievement progress.", Colors.TextMuted)
	else
		panel.Visible = false
		openContext.Enabled = false
	end
end

cosmeticsChanged.OnClientEvent:Connect(applySnapshot)
player:GetAttributeChangedSignal("LobbyCoins"):Connect(updateUI)
roundState:GetAttributeChangedSignal("Phase"):Connect(updatePhase)

updateUI()
updatePhase()
gui.Parent = playerGui
resizeContent()
profileButton.Activated:Connect(function()
	profileOpen = not profileOpen
	updateUI()
end)

task.spawn(function()
	local ok, snapshot = pcall(function()
		return getCosmetics:InvokeServer()
	end)
	if ok then
		applySnapshot(snapshot)
	end
end)
