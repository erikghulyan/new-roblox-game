--!strict

export type PartSpec = { name: string, size: Vector3, position: Vector3, color: Color3, material: Enum.Material }
export type SpawnSpec = { name: string, position: Vector3 }
export type Layout = { parts: { PartSpec }, spawns: { SpawnSpec }, perimeterColor: Color3 }

local layouts: { [string]: Layout } = {}
local function block(name: string, size: Vector3, position: Vector3, color: Color3, material: Enum.Material): PartSpec
	return { name = name, size = size, position = position, color = color, material = material }
end

local function edgeSpawns(): { SpawnSpec }
	local positions = {
		Vector3.new(-62, 3.7, -64),
		Vector3.new(62, 3.7, -64),
		Vector3.new(-62, 3.7, 64),
		Vector3.new(62, 3.7, 64),
		Vector3.new(-68, 3.7, -20),
		Vector3.new(-68, 3.7, 20),
		Vector3.new(68, 3.7, -20),
		Vector3.new(68, 3.7, 20),
		Vector3.new(-20, 3.7, -68),
		Vector3.new(20, 3.7, -68),
		Vector3.new(-20, 3.7, 68),
		Vector3.new(20, 3.7, 68),
	}
	local spawns: { SpawnSpec } = {}
	for i, p in positions do
		table.insert(spawns, { name = "Spawn_" .. tostring(i), position = p })
	end
	return spawns
end

local steel = Color3.fromRGB(83, 92, 100)
local rust = Color3.fromRGB(139, 81, 49)
local blue = Color3.fromRGB(48, 83, 103)
local wood = Color3.fromRGB(145, 112, 74)
local cargoParts: { PartSpec } = {
	block(
		"DepotFloor",
		Vector3.new(160, 0.4, 160),
		Vector3.new(0, -0.05, 0),
		Color3.fromRGB(79, 76, 72),
		Enum.Material.Concrete
	),
	block("LoadingCounterNorth", Vector3.new(14, 3, 3), Vector3.new(0, 1.65, -50), steel, Enum.Material.Metal),
	block("LoadingCounterSouth", Vector3.new(14, 3, 3), Vector3.new(0, 1.65, 50), steel, Enum.Material.Metal),
}
for _, x in { -29, 29 } do
	for _, z in { -36, 0, 36 } do
		local suffix = string.format("_%d_%d", x, z)
		local color = if x < 0 then rust else blue
		table.insert(
			cargoParts,
			block("Cargo" .. suffix, Vector3.new(8, 8, 18), Vector3.new(x, 4.15, z), color, Enum.Material.Metal)
		)
		table.insert(
			cargoParts,
			block(
				"CargoTrim" .. suffix,
				Vector3.new(8.2, 0.4, 18.2),
				Vector3.new(x, 8.2, z),
				steel,
				Enum.Material.Metal
			)
		)
	end
end
for _, x in { -49, 49 } do
	for _, z in { -44, 44 } do
		local suffix = string.format("_%d_%d", x, z)
		table.insert(
			cargoParts,
			block("CrateStack" .. suffix, Vector3.new(7, 5, 7), Vector3.new(x, 2.65, z), wood, Enum.Material.WoodPlanks)
		)
		table.insert(
			cargoParts,
			block("StackCap" .. suffix, Vector3.new(6, 2.5, 6), Vector3.new(x, 6.4, z), wood, Enum.Material.WoodPlanks)
		)
	end
end
for _, z in { -20, 20 } do
	table.insert(
		cargoParts,
		block(
			"CentralForkliftCover_" .. z,
			Vector3.new(12, 4.4, 6),
			Vector3.new(0, 2.35, z),
			wood,
			Enum.Material.WoodPlanks
		)
	)
end
for _, x in { -47, 47 } do
	table.insert(
		cargoParts,
		block("OverheadGirder_" .. x, Vector3.new(2, 1.5, 128), Vector3.new(x, 15, 0), steel, Enum.Material.Metal)
	)
end
layouts.freightDepot = { parts = cargoParts, spawns = edgeSpawns(), perimeterColor = Color3.fromRGB(66, 68, 70) }

local concrete = Color3.fromRGB(150, 157, 164)
local accent = Color3.fromRGB(66, 103, 128)
local dark = Color3.fromRGB(60, 72, 82)
local officeParts: { PartSpec } = {
	block(
		"RoofFloor",
		Vector3.new(160, 0.4, 160),
		Vector3.new(0, -0.05, 0),
		Color3.fromRGB(115, 126, 135),
		Enum.Material.Concrete
	),
	block("ServiceDeck", Vector3.new(22, 3, 20), Vector3.new(0, 1.65, 0), concrete, Enum.Material.Concrete),
	block("DeckVentA", Vector3.new(5, 3, 5), Vector3.new(-5, 4.65, 0), dark, Enum.Material.Metal),
	block("DeckVentB", Vector3.new(5, 3, 5), Vector3.new(5, 4.65, 0), dark, Enum.Material.Metal),
}
-- Two broad walkable stair approaches to the elevated central deck.
for _, sign in { -1, 1 } do
	for step = 1, 3 do
		local height = step * 0.78
		local z = sign * (10 + (4 - step) * 2.5 - 0.8)
		table.insert(
			officeParts,
			block(
				string.format("DeckStep_%d_%d", sign, step),
				Vector3.new(8, height, 2.6),
				Vector3.new(0, 0.15 + height / 2, z),
				accent,
				Enum.Material.Metal
			)
		)
	end
end
for _, x in { -36, 36 } do
	for _, z in { -38, 38 } do
		local suffix = string.format("_%d_%d", x, z)
		table.insert(
			officeParts,
			block(
				"OfficePartition" .. suffix,
				Vector3.new(16, 6, 2),
				Vector3.new(x, 3.15, z),
				concrete,
				Enum.Material.Concrete
			)
		)
		table.insert(
			officeParts,
			block(
				"PartitionReturn" .. suffix,
				Vector3.new(2, 6, 12),
				Vector3.new(x + (if x < 0 then 7 else -7), 3.15, z + (if z < 0 then 5 else -5)),
				accent,
				Enum.Material.Metal
			)
		)
	end
end
for _, x in { -52, 52 } do
	table.insert(
		officeParts,
		block("RoofVent_" .. x, Vector3.new(7, 4, 11), Vector3.new(x, 2.15, 0), dark, Enum.Material.Metal)
	)
end
for _, z in { -53, 53 } do
	table.insert(
		officeParts,
		block("Bench_" .. z, Vector3.new(9, 3.4, 3), Vector3.new(0, 1.85, z), accent, Enum.Material.Metal)
	)
end
for _, x in { -22, 22 } do
	table.insert(
		officeParts,
		block("UtilityWall_" .. x, Vector3.new(3, 5, 12), Vector3.new(x, 2.65, 0), concrete, Enum.Material.Concrete)
	)
end
layouts.skylineOffice = { parts = officeParts, spawns = edgeSpawns(), perimeterColor = Color3.fromRGB(99, 122, 139) }

return table.freeze(layouts)
