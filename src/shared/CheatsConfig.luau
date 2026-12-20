--!strict

export type CheatId = "esp" | "bhop" | "silentAim" | "hitboxExpander" | "spinbot"
export type CheatIntensity = "closet" | "blatant"

export type Cheat = {
	id: CheatId,
	displayName: string,
	cost: number,
	description: string,
	closetDescription: string,
	blatantDescription: string,
}

export type Snapshot = {
	revision: number,
	active: { [string]: boolean },
	intensities: { [string]: CheatIntensity },
	undetectedStreak: number,
	streakMultiplier: number,
}

export type HitboxExpandSpec = {
	head: number,
	torso: number,
}

export type BhopSpec = {
	walkSpeed: number,
	jumpHeight: number,
	jumpPower: number,
}

export type EspSpec = {
	fillTransparency: number,
	outlineTransparency: number,
}

export type SpinbotSpec = {
	spinRadPerSec: number,
	gravityLift: number,
	jumpHeight: number,
	jumpPower: number,
}

local scripts: { Cheat } = {
	{
		id = "esp",
		displayName = "ESP",
		cost = 75,
		description = "See other players through walls.",
		closetDescription = "Closet: Subtle outline ESP through walls.",
		blatantDescription = "Blatant: High-visibility solid glow through walls.",
	},
	{
		id = "bhop",
		displayName = "WalkSpeed / Bhop",
		cost = 100,
		description = "Boost movement and jump height.",
		closetDescription = "Closet: Mild speed (20) & jump boost (9.5).",
		blatantDescription = "Blatant: Heavy speed (25) & high bhop (14).",
	},
	{
		id = "silentAim",
		displayName = "Silent Aim",
		cost = 150,
		description = "Bend shots toward visible targets.",
		closetDescription = "Closet: Subtle 8° FOV bullet bending.",
		blatantDescription = "Blatant: Aggressive 22° FOV snap bending.",
	},
	{
		id = "hitboxExpander",
		displayName = "Hitbox Expander",
		cost = 600,
		description = "Enlarge enemy hitboxes server-side (subtle on killcam).",
		closetDescription = "Closet: +0.9 head / +1.2 torso radius.",
		blatantDescription = "Blatant: +2.2 head / +3.0 torso radius.",
	},
	{
		id = "spinbot",
		displayName = "Rage Spinbot / Fly",
		cost = 2500,
		description = "High-chaos character spin and low-gravity hover.",
		closetDescription = "Closet: Fast torso spin & 55% gravity lift.",
		blatantDescription = "Blatant: Hyper spin & 82% low-gravity hover.",
	},
}

local byId: { [string]: Cheat } = {}
for _, cheat in scripts do
	table.freeze(cheat)
	byId[cheat.id] = cheat
end

local silentAimFovByIntensity: { [CheatIntensity]: number } = table.freeze({
	closet = 8,
	blatant = 22,
})

local hitboxExpandByIntensity: { [CheatIntensity]: HitboxExpandSpec } = table.freeze({
	closet = table.freeze({ head = 0.9, torso = 1.2 }),
	blatant = table.freeze({ head = 2.2, torso = 3.0 }),
})

local bhopByIntensity: { [CheatIntensity]: BhopSpec } = table.freeze({
	closet = table.freeze({ walkSpeed = 20, jumpHeight = 9.5, jumpPower = 56 }),
	blatant = table.freeze({ walkSpeed = 25, jumpHeight = 14, jumpPower = 72 }),
})

local espByIntensity: { [CheatIntensity]: EspSpec } = table.freeze({
	closet = table.freeze({ fillTransparency = 0.85, outlineTransparency = 0.25 }),
	blatant = table.freeze({ fillTransparency = 0.4, outlineTransparency = 0 }),
})

local spinbotByIntensity: { [CheatIntensity]: SpinbotSpec } = table.freeze({
	closet = table.freeze({ spinRadPerSec = 12, gravityLift = 0.55, jumpHeight = 14, jumpPower = 72 }),
	blatant = table.freeze({ spinRadPerSec = 28, gravityLift = 0.82, jumpHeight = 18, jumpPower = 85 }),
})

local streakMultipliers: { number } = table.freeze({ 1.5, 2.0, 2.5 })

local function getStreakMultiplier(streak: number): number
	if streak <= 0 then
		return 1.0
	elseif streak == 1 then
		return streakMultipliers[1]
	elseif streak == 2 then
		return streakMultipliers[2]
	end
	return streakMultipliers[3]
end

return table.freeze({
	Scripts = table.freeze(scripts),
	ById = table.freeze(byId),
	BoostedWalkSpeed = 22,
	BoostedJumpHeight = 12,
	BoostedJumpPower = 65,
	SilentAimFovByIntensity = silentAimFovByIntensity,
	HitboxExpandByIntensity = hitboxExpandByIntensity,
	BhopByIntensity = bhopByIntensity,
	EspByIntensity = espByIntensity,
	SpinbotByIntensity = spinbotByIntensity,
	StreakMultipliers = streakMultipliers,
	GetStreakMultiplier = getStreakMultiplier,
})
