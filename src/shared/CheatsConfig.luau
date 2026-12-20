--!strict

export type CheatId = "esp" | "bhop" | "silentAim"
export type Cheat = {
	id: CheatId,
	displayName: string,
	cost: number,
	description: string,
}
export type Snapshot = { revision: number, active: { [string]: boolean } }

local scripts: { Cheat } = {
	{ id = "esp", displayName = "ESP", cost = 75, description = "See other players through walls." },
	{ id = "bhop", displayName = "WalkSpeed / Bhop", cost = 100, description = "Boost movement and jump height." },
	{
		id = "silentAim",
		displayName = "Silent Aim",
		cost = 150,
		description = "Bend shots 15° toward visible targets.",
	},
}

local byId: { [string]: Cheat } = {}
for _, cheat in scripts do
	table.freeze(cheat)
	byId[cheat.id] = cheat
end

return table.freeze({
	Scripts = table.freeze(scripts),
	ById = table.freeze(byId),
	BoostedWalkSpeed = 22,
	BoostedJumpHeight = 12,
	BoostedJumpPower = 65,
})
