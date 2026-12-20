--!strict

export type Phase = "Intermission" | "Prep" | "Firefight" | "Tribunal" | "MatchSummary"
export type TribunalStage = "Replay" | "Voting" | "Verdict"
export type TribunalOutcome = "EXPOSED" | "SKILL ISSUE" | "UNDETECTED" | "LEGIT"
export type PadVote = "BAN" | "LEGIT" | "NONE"
export type BanPunishment = "banCage" | "exposedNerf"

export type SerializedFrame = {
	dt: number,
	rootCFrame: CFrame,
	headPos: Vector3,
	lookVector: Vector3,
}

export type SerializedShot = {
	dt: number,
	muzzle: Vector3,
	impact: Vector3,
}

export type SerializedClip = {
	suspectUserId: number,
	suspectName: string,
	duration: number,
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
	StartingPoints = 100,
	StartingLobbyPoints = 0,
	MaxPoints = 2 ^ 53 - 1,
	MatchPodiumOrigin = Vector3.new(0, 200, 1720),
	RespawnDelay = 3,
	NonCombatRespawnDelay = 1,
	KillcamSampleHz = 20,
	KillcamDuration = 3,
	KillcamMaxFrames = 60,
	TribunalReplayDuration = 9,
	TribunalVoteDuration = 15,
	TribunalVerdictDuration = 4,
	CourtroomOrigin = Vector3.new(0, 200, 1600),
	BanCageOrigin = Vector3.new(0, 34, 0),
	TribunalExposedPenalty = 50,
	TribunalCriedWolfPenalty = 150,
	TribunalFlagBonus = 50,
	TribunalCorrectVoteReward = 100,
	TribunalLegitVoteReward = 50,
	TribunalFalseBanReward = 100,
	TribunalUndetectedReward = 150,
	UndetectedStreakBaseBonus = 100,
	TomatoCooldown = 0.6,
	TomatoSpeed = 85,
	TomatoGravity = 70,
	TomatoMaxFlightTime = 2.5,
	TomatoSplashRadius = 7,
	TomatoBlurDuration = 0.5,
	FoamPistolBodyDamage = 5,
	FoamPistolHeadDamage = 10,
})
