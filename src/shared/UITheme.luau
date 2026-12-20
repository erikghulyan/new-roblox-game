--!strict

-- Centralized RIVALS-inspired clean, modern, high-contrast tactical UI theme.
-- Note: FakeExecutor intentionally keeps its own sketchy dark-terminal/neon-green
-- aesthetic (customizable via CosmeticsConfig.ExecutorThemes) per GAME_DESIGN.md.

export type LabelProps = {
	parent: Instance,
	name: string,
	text: string,
	font: Enum.Font?,
	textSize: number,
	color: Color3?,
	xAlign: Enum.TextXAlignment?,
	yAlign: Enum.TextYAlignment?,
	position: UDim2?,
	size: UDim2?,
}

local Colors = table.freeze({
	BgPrimary = Color3.fromRGB(16, 19, 25),
	BgSecondary = Color3.fromRGB(20, 24, 32),
	BgElevated = Color3.fromRGB(24, 30, 40),
	BgRow = Color3.fromRGB(26, 32, 43),
	BgRowAlt = Color3.fromRGB(21, 26, 35),
	Border = Color3.fromRGB(58, 70, 88),
	BorderHighlight = Color3.fromRGB(108, 132, 164),
	TextPrimary = Color3.fromRGB(242, 246, 252),
	TextSecondary = Color3.fromRGB(186, 198, 214),
	TextMuted = Color3.fromRGB(138, 152, 172),
	AccentGold = Color3.fromRGB(255, 206, 86),
	AccentGreen = Color3.fromRGB(88, 240, 148),
	AccentRed = Color3.fromRGB(255, 86, 98),
	AccentBlue = Color3.fromRGB(86, 194, 255),
	AccentPurple = Color3.fromRGB(198, 118, 255),
	AccentOrange = Color3.fromRGB(255, 162, 72),
	ButtonDefault = Color3.fromRGB(34, 42, 56),
	ButtonEquipped = Color3.fromRGB(22, 56, 42),
	ButtonDisabled = Color3.fromRGB(24, 28, 36),
	TabActiveBg = Color3.fromRGB(38, 50, 70),
	TabIdleBg = Color3.fromRGB(21, 26, 34),
})

local Fonts = table.freeze({
	Heading = Enum.Font.GothamBold,
	Body = Enum.Font.GothamMedium,
	Regular = Enum.Font.Gotham,
	Mono = Enum.Font.Code,
})

local Radii = table.freeze({
	Sm = 6,
	Md = 8,
	Lg = 10,
})

local function applyCorner(parent: GuiObject, radius: number?): UICorner
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius or Radii.Md)
	corner.Parent = parent
	return corner
end

local function applyStroke(parent: GuiObject, color: Color3?, thickness: number?, transparency: number?): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color or Colors.Border
	stroke.Thickness = thickness or 1
	stroke.Transparency = transparency or 0
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = parent
	return stroke
end

local function createLabel(props: LabelProps): TextLabel
	local item = Instance.new("TextLabel")
	item.Name = props.name
	item.Text = props.text
	item.BackgroundTransparency = 1
	item.Font = props.font or Fonts.Heading
	item.TextSize = props.textSize
	item.TextColor3 = props.color or Colors.TextPrimary
	item.TextXAlignment = props.xAlign or Enum.TextXAlignment.Left
	item.TextYAlignment = props.yAlign or Enum.TextYAlignment.Center
	if props.position then
		item.Position = props.position
	end
	if props.size then
		item.Size = props.size
	end
	item.Parent = props.parent
	return item
end

return table.freeze({
	Colors = Colors,
	Fonts = Fonts,
	Radii = Radii,
	ApplyCorner = applyCorner,
	ApplyStroke = applyStroke,
	CreateLabel = createLabel,
})
