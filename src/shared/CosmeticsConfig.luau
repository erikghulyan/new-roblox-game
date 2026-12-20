--!strict

export type CosmeticCategory = "banHammer" | "banEffect" | "executorTheme" | "weaponFinish" | "title"

export type BanHammerStyle = {
	id: string,
	displayName: string,
	cost: number,
	description: string,
	headColor: Color3,
	headMaterial: Enum.Material,
	handleColor: Color3,
	handleMaterial: Enum.Material,
	trimColor: Color3,
	trimMaterial: Enum.Material,
	scale: number,
	swatchColor: Color3,
}

export type BanEffectStyle = {
	id: string,
	displayName: string,
	cost: number,
	description: string,
	effectKind: "flash" | "confetti" | "shockwave" | "implosion",
	primaryColor: Color3,
	secondaryColor: Color3,
	swatchColor: Color3,
}

export type ExecutorTheme = {
	id: string,
	displayName: string,
	cost: number,
	description: string,
	panelColor: Color3,
	rowColor: Color3,
	buttonColor: Color3,
	borderColor: Color3,
	accentColor: Color3,
	mutedColor: Color3,
	swatchColor: Color3,
}

export type CosmeticCatalogEntry = {
	achievementId: string?,
	id: string,
	displayName: string,
	cost: number,
	description: string,
	swatchColor: Color3,
}

export type CosmeticsSnapshot = {
	revision: number,
	owned: { [string]: { [string]: boolean } },
	equipped: { [string]: string },
	progress: { [string]: number },
}

local categoryOrder: { CosmeticCategory } = table.freeze({
	"banHammer" :: CosmeticCategory,
	"banEffect" :: CosmeticCategory,
	"executorTheme" :: CosmeticCategory,
	"weaponFinish" :: CosmeticCategory,
	"title" :: CosmeticCategory,
})

local categoryLabels: { [CosmeticCategory]: string } = table.freeze({
	banHammer = "Hammers",
	banEffect = "Effects",
	executorTheme = "Themes",
	weaponFinish = "Finishes",
	title = "Titles",
})

local attributeNames: { [CosmeticCategory]: string } = table.freeze({
	banHammer = "EquippedBanHammer",
	banEffect = "EquippedBanEffect",
	executorTheme = "EquippedExecutorTheme",
	weaponFinish = "EquippedWeaponFinish",
	title = "EquippedTitle",
})

local defaultIds: { [CosmeticCategory]: string } = table.freeze({
	banHammer = "classic_crimson",
	banEffect = "classic_flash",
	executorTheme = "terminal_green",
	weaponFinish = "standard_slate",
	title = "no_title",
})

local banHammers: { BanHammerStyle } = {
	table.freeze({
		id = "classic_crimson",
		displayName = "Classic Crimson",
		cost = 0,
		description = "Standard-issue courtroom Ban Hammer with a glowing crimson edge.",
		headColor = Color3.fromRGB(165, 28, 38),
		headMaterial = Enum.Material.SmoothPlastic,
		handleColor = Color3.fromRGB(64, 42, 30),
		handleMaterial = Enum.Material.Wood,
		trimColor = Color3.fromRGB(255, 55, 70),
		trimMaterial = Enum.Material.Neon,
		scale = 1.0,
		swatchColor = Color3.fromRGB(215, 45, 58),
	}),
	table.freeze({
		id = "golden_gavel",
		displayName = "Golden Gavel",
		cost = 250,
		description = "Polished metallic gavel forged for high-profile tribunal verdicts.",
		headColor = Color3.fromRGB(228, 178, 52),
		headMaterial = Enum.Material.Metal,
		handleColor = Color3.fromRGB(92, 42, 28),
		handleMaterial = Enum.Material.Wood,
		trimColor = Color3.fromRGB(255, 224, 110),
		trimMaterial = Enum.Material.Neon,
		scale = 1.08,
		swatchColor = Color3.fromRGB(240, 195, 72),
	}),
	table.freeze({
		id = "neon_cyber",
		displayName = "Neon Cyber",
		cost = 400,
		description = "Sleek dark-slate mallet laced with high-voltage cyan circuitry.",
		headColor = Color3.fromRGB(28, 36, 48),
		headMaterial = Enum.Material.Metal,
		handleColor = Color3.fromRGB(20, 26, 34),
		handleMaterial = Enum.Material.SmoothPlastic,
		trimColor = Color3.fromRGB(45, 235, 255),
		trimMaterial = Enum.Material.Neon,
		scale = 1.12,
		swatchColor = Color3.fromRGB(45, 235, 255),
	}),
	table.freeze({
		id = "void_obsidian",
		displayName = "Void Obsidian",
		cost = 600,
		description = "Oversized obsidian monolith pulsing with abyssal violet energy.",
		headColor = Color3.fromRGB(22, 18, 30),
		headMaterial = Enum.Material.Granite,
		handleColor = Color3.fromRGB(36, 26, 46),
		handleMaterial = Enum.Material.Slate,
		trimColor = Color3.fromRGB(185, 78, 255),
		trimMaterial = Enum.Material.Neon,
		scale = 1.2,
		swatchColor = Color3.fromRGB(165, 70, 245),
	}),
}

local banEffects: { BanEffectStyle } = {
	table.freeze({
		id = "classic_flash",
		displayName = "Classic Red Flash",
		cost = 0,
		description = "Sharp crimson-and-white flash burst on every guilty verdict.",
		effectKind = "flash" :: "flash",
		primaryColor = Color3.fromRGB(255, 65, 75),
		secondaryColor = Color3.fromRGB(255, 240, 240),
		swatchColor = Color3.fromRGB(255, 65, 75),
	}),
	table.freeze({
		id = "neon_confetti",
		displayName = "Neon Confetti",
		cost = 200,
		description = "Celebratory shower of multi-color neon confetti over the podium.",
		effectKind = "confetti" :: "confetti",
		primaryColor = Color3.fromRGB(70, 245, 255),
		secondaryColor = Color3.fromRGB(255, 95, 200),
		swatchColor = Color3.fromRGB(255, 115, 210),
	}),
	table.freeze({
		id = "shockwave_ring",
		displayName = "Shockwave Ring",
		cost = 350,
		description = "Expanding cyan-and-gold shockwave ring with an energy pillar.",
		effectKind = "shockwave" :: "shockwave",
		primaryColor = Color3.fromRGB(65, 225, 255),
		secondaryColor = Color3.fromRGB(255, 210, 85),
		swatchColor = Color3.fromRGB(65, 225, 255),
	}),
	table.freeze({
		id = "void_implosion",
		displayName = "Void Implosion",
		cost = 500,
		description = "Collapsing dark-matter sphere that erupts into violet shards.",
		effectKind = "implosion" :: "implosion",
		primaryColor = Color3.fromRGB(175, 72, 255),
		secondaryColor = Color3.fromRGB(20, 14, 30),
		swatchColor = Color3.fromRGB(175, 72, 255),
	}),
}

local executorThemes: { ExecutorTheme } = {
	table.freeze({
		id = "terminal_green",
		displayName = "Terminal Green",
		cost = 0,
		description = "Classic dark slate console with crisp phosphor-green highlights.",
		panelColor = Color3.fromRGB(22, 29, 36),
		rowColor = Color3.fromRGB(15, 22, 28),
		buttonColor = Color3.fromRGB(28, 47, 42),
		borderColor = Color3.fromRGB(51, 70, 72),
		accentColor = Color3.fromRGB(116, 255, 166),
		mutedColor = Color3.fromRGB(140, 158, 154),
		swatchColor = Color3.fromRGB(116, 255, 166),
	}),
	table.freeze({
		id = "crimson_bloodline",
		displayName = "Crimson Bloodline",
		cost = 150,
		description = "Deep obsidian-crimson shell accented with sharp blood-red text.",
		panelColor = Color3.fromRGB(32, 16, 20),
		rowColor = Color3.fromRGB(22, 11, 14),
		buttonColor = Color3.fromRGB(58, 22, 28),
		borderColor = Color3.fromRGB(115, 38, 48),
		accentColor = Color3.fromRGB(255, 92, 108),
		mutedColor = Color3.fromRGB(178, 126, 134),
		swatchColor = Color3.fromRGB(255, 82, 98),
	}),
	table.freeze({
		id = "cyber_synthwave",
		displayName = "Cyber Synthwave",
		cost = 300,
		description = "Deep indigo mainframe lit with electric cyan and magenta.",
		panelColor = Color3.fromRGB(20, 18, 42),
		rowColor = Color3.fromRGB(14, 12, 30),
		buttonColor = Color3.fromRGB(46, 26, 68),
		borderColor = Color3.fromRGB(186, 66, 210),
		accentColor = Color3.fromRGB(72, 240, 255),
		mutedColor = Color3.fromRGB(176, 144, 214),
		swatchColor = Color3.fromRGB(72, 240, 255),
	}),
	table.freeze({
		id = "midnight_gold",
		displayName = "Midnight Gold",
		cost = 450,
		description = "Obsidian-navy terminal trimmed with warm gilded brass.",
		panelColor = Color3.fromRGB(18, 22, 34),
		rowColor = Color3.fromRGB(12, 15, 24),
		buttonColor = Color3.fromRGB(44, 38, 24),
		borderColor = Color3.fromRGB(140, 112, 52),
		accentColor = Color3.fromRGB(255, 210, 96),
		mutedColor = Color3.fromRGB(174, 162, 132),
		swatchColor = Color3.fromRGB(255, 210, 96),
	}),
}

table.insert(
	banHammers,
	table.freeze({
		id = "industrial_gavel",
		displayName = "Industrial Gavel",
		cost = 325,
		description = "Brushed alloy head with a bold orange safety stripe.",
		headColor = Color3.fromRGB(111, 126, 141),
		headMaterial = Enum.Material.Metal,
		handleColor = Color3.fromRGB(42, 47, 55),
		handleMaterial = Enum.Material.SmoothPlastic,
		trimColor = Color3.fromRGB(238, 139, 64),
		trimMaterial = Enum.Material.Neon,
		scale = 1.05,
		swatchColor = Color3.fromRGB(238, 139, 64),
	})
)
table.insert(
	banEffects,
	table.freeze({
		id = "mint_wave",
		displayName = "Mint Wave",
		cost = 275,
		description = "A luminous mint and silver shockwave.",
		effectKind = "shockwave" :: "shockwave",
		primaryColor = Color3.fromRGB(112, 233, 192),
		secondaryColor = Color3.fromRGB(209, 233, 235),
		swatchColor = Color3.fromRGB(112, 233, 192),
	})
)
table.insert(
	executorThemes,
	table.freeze({
		id = "amber_terminal",
		displayName = "Amber Terminal",
		cost = 225,
		description = "Warm amber text on a graphite console.",
		panelColor = Color3.fromRGB(29, 25, 22),
		rowColor = Color3.fromRGB(20, 18, 16),
		buttonColor = Color3.fromRGB(59, 42, 24),
		borderColor = Color3.fromRGB(119, 86, 48),
		accentColor = Color3.fromRGB(255, 181, 91),
		mutedColor = Color3.fromRGB(179, 149, 116),
		swatchColor = Color3.fromRGB(255, 181, 91),
	})
)

-- Appearance only: finish colors never change parts, visibility, spread or damage.
export type WeaponFinish = {
	id: string,
	displayName: string,
	cost: number,
	description: string,
	swatchColor: Color3,
	primary: Color3,
	secondary: Color3,
	metal: Color3,
	accent: Color3,
}

local weaponFinishes: { WeaponFinish } = {
	{
		id = "standard_slate",
		displayName = "Standard Slate",
		cost = 0,
		description = "Factory gunmetal and gold sights.",
		swatchColor = Color3.fromRGB(52, 60, 74),
		primary = Color3.fromRGB(30, 35, 44),
		secondary = Color3.fromRGB(52, 60, 74),
		metal = Color3.fromRGB(72, 82, 96),
		accent = Color3.fromRGB(255, 206, 86),
	},
	{
		id = "oxide",
		displayName = "Oxide",
		cost = 125,
		description = "Warm rust-orange panels with charcoal hardware.",
		swatchColor = Color3.fromRGB(167, 83, 41),
		primary = Color3.fromRGB(55, 38, 31),
		secondary = Color3.fromRGB(167, 83, 41),
		metal = Color3.fromRGB(86, 79, 72),
		accent = Color3.fromRGB(255, 199, 104),
	},
	{
		id = "frostline",
		displayName = "Frostline",
		cost = 250,
		description = "Matte glacier blue and pale steel.",
		swatchColor = Color3.fromRGB(119, 177, 196),
		primary = Color3.fromRGB(42, 63, 76),
		secondary = Color3.fromRGB(119, 177, 196),
		metal = Color3.fromRGB(91, 114, 125),
		accent = Color3.fromRGB(183, 238, 255),
	},
	{
		id = "violet_circuit",
		displayName = "Violet Circuit",
		cost = 350,
		description = "Dark graphite with violet circuit accents.",
		swatchColor = Color3.fromRGB(141, 92, 196),
		primary = Color3.fromRGB(37, 31, 53),
		secondary = Color3.fromRGB(85, 63, 124),
		metal = Color3.fromRGB(93, 84, 111),
		accent = Color3.fromRGB(197, 151, 248),
	},
}

local titles: { CosmeticCatalogEntry } = {
	{
		id = "no_title",
		displayName = "No Title",
		cost = 0,
		description = "Remove your equipped title.",
		swatchColor = Color3.fromRGB(105, 114, 128),
	},
	{
		id = "contender",
		displayName = "Contender",
		cost = 0,
		achievementId = "firstMatch",
		description = "Complete your first competitive match.",
		swatchColor = Color3.fromRGB(113, 184, 225),
	},
	{
		id = "detective",
		displayName = "Detective",
		cost = 0,
		achievementId = "firstVerdict",
		description = "Correctly vote BAN once.",
		swatchColor = Color3.fromRGB(255, 207, 114),
	},
	{
		id = "marksman",
		displayName = "Marksman",
		cost = 0,
		achievementId = "tenKills",
		description = "Earn 10 competitive eliminations.",
		swatchColor = Color3.fromRGB(126, 211, 163),
	},
	{
		id = "veteran",
		displayName = "Veteran",
		cost = 0,
		achievementId = "fiftyKills",
		description = "Earn 50 competitive eliminations.",
		swatchColor = Color3.fromRGB(230, 143, 93),
	},
	{
		id = "ghost",
		displayName = "Ghost",
		cost = 0,
		achievementId = "fiveUndetected",
		description = "Complete five unconvicted cheat rounds.",
		swatchColor = Color3.fromRGB(181, 133, 242),
	},
	{
		id = "clean_shot",
		displayName = "Clean Shot",
		cost = 0,
		achievementId = "fiveLegit",
		description = "Complete five competitive legit rounds.",
		swatchColor = Color3.fromRGB(109, 221, 205),
	},
}

local finishesById: { [string]: WeaponFinish } = {}
local finishEntries: { CosmeticCatalogEntry } = {}
local finishEntriesById: { [string]: CosmeticCatalogEntry } = {}
for _, item in weaponFinishes do
	table.freeze(item)
	finishesById[item.id] = item
	table.insert(finishEntries, item)
	finishEntriesById[item.id] = item
end
local titleEntriesById: { [string]: CosmeticCatalogEntry } = {}
for _, item in titles do
	table.freeze(item)
	titleEntriesById[item.id] = item
end

local banHammersById: { [string]: BanHammerStyle } = {}
local banHammerEntries: { CosmeticCatalogEntry } = {}
local banHammerEntriesById: { [string]: CosmeticCatalogEntry } = {}
for _, item in banHammers do
	banHammersById[item.id] = item
	table.insert(banHammerEntries, item)
	banHammerEntriesById[item.id] = item
end

local banEffectsById: { [string]: BanEffectStyle } = {}
local banEffectEntries: { CosmeticCatalogEntry } = {}
local banEffectEntriesById: { [string]: CosmeticCatalogEntry } = {}
for _, item in banEffects do
	banEffectsById[item.id] = item
	table.insert(banEffectEntries, item)
	banEffectEntriesById[item.id] = item
end

local executorThemesById: { [string]: ExecutorTheme } = {}
local executorThemeEntries: { CosmeticCatalogEntry } = {}
local executorThemeEntriesById: { [string]: CosmeticCatalogEntry } = {}
for _, item in executorThemes do
	executorThemesById[item.id] = item
	table.insert(executorThemeEntries, item)
	executorThemeEntriesById[item.id] = item
end

local itemsByCategory: { [CosmeticCategory]: { CosmeticCatalogEntry } } = table.freeze({
	banHammer = table.freeze(banHammerEntries),
	banEffect = table.freeze(banEffectEntries),
	executorTheme = table.freeze(executorThemeEntries),
	weaponFinish = table.freeze(finishEntries),
	title = table.freeze(titles),
})

local itemsByCategoryAndId: { [CosmeticCategory]: { [string]: CosmeticCatalogEntry } } = table.freeze({
	banHammer = table.freeze(banHammerEntriesById),
	banEffect = table.freeze(banEffectEntriesById),
	executorTheme = table.freeze(executorThemeEntriesById),
	weaponFinish = table.freeze(finishEntriesById),
	title = table.freeze(titleEntriesById),
})

return table.freeze({
	CategoryOrder = categoryOrder,
	CategoryLabels = categoryLabels,
	AttributeNames = attributeNames,
	DefaultIds = defaultIds,
	BanHammers = table.freeze(banHammers),
	BanEffects = table.freeze(banEffects),
	ExecutorThemes = table.freeze(executorThemes),
	BanHammersById = table.freeze(banHammersById),
	BanEffectsById = table.freeze(banEffectsById),
	ExecutorThemesById = table.freeze(executorThemesById),
	WeaponFinishesById = table.freeze(finishesById),
	ItemsByCategory = itemsByCategory,
	ItemsByCategoryAndId = itemsByCategoryAndId,
})
