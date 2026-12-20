--!strict

export type CheatId =
	"esp"
	| "bhop"
	| "silentAim"
	| "hitboxExpander"
	| "spinbot"
	| "ghostPing"
	| "falseSignal"
	| "burstDash"
	| "stabilizer"
export type CheatIntensity = "closet" | "blatant"

export type Cheat = {
	id: CheatId,
	displayName: string,
	cost: number,
	description: string,
	closetDescription: string,
	blatantDescription: string,
	tell: string,
	counter: string,
	isActivatable: boolean,
}

export type Snapshot = {
	revision: number,
	active: { [string]: boolean },
	intensities: { [string]: CheatIntensity },
	undetectedStreak: number,
	streakMultiplier: number,
	maxSlots: number,
	activeCount: number,
	cooldowns: { [string]: number },
	activeDurations: { [string]: number },
	utilityId: string,
	utilityCharges: number,
	charges: { [string]: number },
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
	range: number,
	pulseDuration: number,
}

export type SpinbotSpec = {
	spinRadPerSec: number,
	gravityLift: number,
	jumpHeight: number,
	jumpPower: number,
}

local MAX_SCRIPTS_PER_ROUND = 2
local ESP_PULSE_INTERVAL = 3.0
local BHOP_JUMP_COOLDOWN = 0.45
local SPINBOT_ACTIVE_DURATION = 1.2
local SPINBOT_COOLDOWN = 8.0
local SPINBOT_SPREAD_PENALTY_DEG = 5.5

local scripts: { Cheat } = {
	{
		id = "esp",
		displayName = "ESP",
		cost = 75,
		description = "Pulse nearby players through walls.",
		closetDescription = "Closet: 75 st range, 0.75s outline pulse / 3s.",
		blatantDescription = "Blatant: 120 st range, 1.5s bright pulse / 3s.",
		tell = "Pre-aiming corners before enemies peek.",
		counter = "Change routes between pulses or reposition.",
		isActivatable = false,
	},
	{
		id = "bhop",
		displayName = "WalkSpeed / Bhop",
		cost = 100,
		description = "Boost movement and jump height.",
		closetDescription = "Closet: Mild speed (20) & jump boost (9.5).",
		blatantDescription = "Blatant: Heavy speed (25) & high bhop (14).",
		tell = "Unusually fast flanks and high jumps.",
		counter = "Movement spread still hurts moving shots.",
		isActivatable = false,
	},
	{
		id = "silentAim",
		displayName = "Silent Aim",
		cost = 150,
		description = "Bend shots toward visible targets.",
		closetDescription = "Closet: Subtle 8° FOV bullet bending.",
		blatantDescription = "Blatant: Aggressive 22° FOV snap bending.",
		tell = "Shot tracer bends away from crosshair.",
		counter = "Break line-of-sight and fight behind cover.",
		isActivatable = false,
	},
	{
		id = "hitboxExpander",
		displayName = "Hitbox Expander",
		cost = 200,
		description = "Enlarge enemy hitboxes server-side (subtle on killcam).",
		closetDescription = "Closet: +0.9 head / +1.2 torso radius.",
		blatantDescription = "Blatant: +2.2 head / +3.0 torso radius.",
		tell = "Frequent near-silhouette hits in replay.",
		counter = "Use solid cover; obeys LOS and range caps.",
		isActivatable = false,
	},
	{
		id = "spinbot",
		displayName = "Rage Spinbot / Fly",
		cost = 250,
		description = "Activated spin & hover burst (1.2s, 8s CD).",
		closetDescription = "Closet: 1.2s torso spin & 55% gravity lift.",
		blatantDescription = "Blatant: 1.2s hyper spin & 82% hover burst.",
		tell = "Violent torso spin and loud airtime.",
		counter = "Suffers +5.5° spread penalty while active.",
		isActivatable = true,
	},
	{
		id = "ghostPing",
		displayName = "Ghost Ping",
		cost = 50,
		description = "Capture a brief snapshot of nearby positions.",
		closetDescription = "Closet: 80-stud scan for 0.75s / 8s CD.",
		blatantDescription = "Blatant: 110-stud scan for 1s / 8s CD.",
		tell = "A nearby scan cue.",
		counter = "Reposition or use Trace Jam.",
		isActivatable = true,
	},
	{
		id = "falseSignal",
		displayName = "False Signal",
		cost = 75,
		description = "Project a temporary decoy silhouette.",
		closetDescription = "Closet: subtle 3s decoy / 12s CD.",
		blatantDescription = "Blatant: brighter 3s decoy / 12s CD.",
		tell = "Motionless silhouette and repeated sound.",
		counter = "Check movement; shots pass through it.",
		isActivatable = true,
	},
	{
		id = "burstDash",
		displayName = "Burst Dash",
		cost = 75,
		description = "Two fast, short movement bursts per round.",
		closetDescription = "Closet: 9-stud dash, two charges.",
		blatantDescription = "Blatant: 12-stud dash, brighter trail.",
		tell = "Sudden displacement and a visible trail.",
		counter = "Hold cover and track the landing.",
		isActivatable = true,
	},
	{
		id = "stabilizer",
		displayName = "Stabilizer",
		cost = 100,
		description = "Reduce recoil for four shots or three seconds.",
		closetDescription = "Closet: 25% less recoil, 10s cooldown.",
		blatantDescription = "Blatant: 55% less recoil, louder cue.",
		tell = "Unusually stable aim between shots.",
		counter = "Move unpredictably; spread still applies.",
		isActivatable = true,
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
	closet = table.freeze({
		fillTransparency = 0.85,
		outlineTransparency = 0.25,
		range = 75,
		pulseDuration = 0.75,
	}),
	blatant = table.freeze({
		fillTransparency = 0.4,
		outlineTransparency = 0,
		range = 120,
		pulseDuration = 1.5,
	}),
})

local spinbotByIntensity: { [CheatIntensity]: SpinbotSpec } = table.freeze({
	closet = table.freeze({ spinRadPerSec = 12, gravityLift = 0.55, jumpHeight = 14, jumpPower = 72 }),
	blatant = table.freeze({ spinRadPerSec = 28, gravityLift = 0.82, jumpHeight = 18, jumpPower = 85 }),
})

local streakMultipliers: { number } = table.freeze({ 1.5, 2.0, 2.5 })
local utilities: { [string]: { displayName: string, description: string } } = table.freeze({
	traceJam = table.freeze({ displayName = "Trace Jam", description = "Hide from scans for 2s." }),
	flashPulse = table.freeze({
		displayName = "Flash Pulse",
		description = "Brief visible distraction in line of sight.",
	}),
})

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
	MaxScriptsPerRound = MAX_SCRIPTS_PER_ROUND,
	EspPulseInterval = ESP_PULSE_INTERVAL,
	BhopJumpCooldown = BHOP_JUMP_COOLDOWN,
	SpinbotActiveDuration = SPINBOT_ACTIVE_DURATION,
	SpinbotCooldown = SPINBOT_COOLDOWN,
	SpinbotSpreadPenaltyDeg = SPINBOT_SPREAD_PENALTY_DEG,
	SpinbotActivationLift = 18,
	SpinbotMaxHorizontalSpeed = 25,
	SpinbotMaxUpwardSpeed = 32,
	AbilityCueRange = 80,
	GhostPingByIntensity = table.freeze({
		closet = table.freeze({ range = 80, duration = 0.75, cueRange = 35 }),
		blatant = table.freeze({ range = 110, duration = 1, cueRange = 70 }),
	}),
	GhostPingCooldown = 8,
	FalseSignalDuration = 3,
	FalseSignalCooldown = 12,
	FalseSignalMaxDistance = 20,
	TraceJamDuration = 2,
	TraceJamCharges = 1,
	Utilities = utilities,
	BurstDashByIntensity = table.freeze({ closet = 9, blatant = 12 }),
	BurstDashCharges = 2,
	BurstDashCooldown = 3,
	StabilizerRecoilScale = table.freeze({ closet = 0.75, blatant = 0.45 }),
	StabilizerShots = 4,
	StabilizerDuration = 3,
	StabilizerCooldown = 10,
	FlashPulseRange = 18,
	FlashPulseDuration = 0.8,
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
