--!strict

export type MapId = "concreteYard" | "freightDepot" | "skylineOffice"
export type MapInfo = { id: MapId, displayName: string, description: string }

local maps: { MapInfo } = {
	{ id = "concreteYard", displayName = "Concrete Yard", description = "Compact cover lanes and open outer flanks." },
	{
		id = "freightDepot",
		displayName = "Freight Depot",
		description = "Industrial cargo stacks, shelving and loading aisles.",
	},
	{
		id = "skylineOffice",
		displayName = "Skyline Office",
		description = "Office partitions and a raised rooftop service deck.",
	},
}
local byId: { [string]: MapInfo } = {}
for _, info in maps do
	table.freeze(info)
	byId[info.id] = info
end

return table.freeze({ Maps = table.freeze(maps), ById = table.freeze(byId) })
