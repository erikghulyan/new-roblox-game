--!strict

export type Phase = "Intermission" | "Prep" | "Firefight" | "Tribunal" | "MatchSummary"
export type TribunalStage = "Replay" | "Voting" | "Verdict"
export type TribunalOutcome = "EXPOSED" | "SKILL ISSUE" | "UNDETECTED" | "LEGIT"
export type PadVote = "BAN" | "LEGIT" | "NONE"
export type SettlementReason = "LEGIT" | "ACQUITTED" | "FALSE_CONVICTION" | "UNDETECTED" | "EXPOSED"

export type RoundSettlementPayload = {
	roundKey: string,
	pendingBase: number,
	multiplier: number,
	settledAmount: number,
	forfeited: boolean,
	reason: SettlementReason,
	matchCoins: number,
	wasAccused: boolean,
}

export type SerializedOpponent = {
	userId: number,
	pos: Vector3,
	headPos: Vector3,
}

export type SerializedFrame = {
	dt: number,
	rootCFrame: CFrame,
	headPos: Vector3,
	lookVector: Vector3,
	speed: number,
	airborne: boolean,
	nearbyOpponents: { SerializedOpponent },
}

export type SerializedShot = {
	dt: number,
	muzzle: Vector3,
	impact: Vector3,
	aimDir: Vector3,
	actualDir: Vector3,
	hit: boolean,
	headshot: boolean,
	redirectedDeg: number,
}

export type SerializedClip = {
	suspectUserId: number,
	suspectName: string,
	duration: number,
	isEliminationClip: boolean,
	frames: { SerializedFrame },
	shots: { SerializedShot },
}

local phaseOrder: { Phase } = { "Intermission", "Prep", "Firefight", "Tribunal" }
local phaseDurations: { [Phase]: number } = {
	Intermission = 10,
	Prep = 10,
	Firefight = 60,
	Tribunal = 28,
	MatchSummary = 15,
}

return table.freeze({
	PhaseOrder = table.freeze(phaseOrder),
	PhaseDurations = table.freeze(phaseDurations),
	RoundsPerMatch = 5,
	StartingMatchCoins = 100,
	StartingLobbyCoins = 0,
	MaxCoins = 2 ^ 53 - 1,
	KillPendingCoins = 25,
	FalseConvictionMultiplier = 2.0,
	MatchPodiumOrigin = Vector3.new(0, 200, 1720),
	RespawnDelay = 3,
	NonCombatRespawnDelay = 1,
	SpawnProtectionDuration = 1.5,
	SpawnRecentPenaltySeconds = 8,
	SpawnRecentPenaltyScore = 45,
	KillcamSampleHz = 20,
	KillcamDuration = 3,
	KillcamMaxFrames = 60,
	KillcamMaxShots = 24,
	KillcamMaxOpponentsPerFrame = 6,
	KillcamOpponentRange = 120,
	TribunalReplayDuration = 9,
	TribunalVoteDuration = 15,
	TribunalVerdictDuration = 4,
	MaxFlagsPerRound = 2,
	TribunalLargeLobbyMinParticipants = 4,
	TribunalLargeLobbyMinFlags = 2,
	TribunalSmallLobbyMinFlags = 1,
	CourtroomOrigin = Vector3.new(0, 200, 1600),
})
