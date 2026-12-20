--!strict

export type Phase = "Intermission" | "Prep" | "Firefight" | "Tribunal"

local phaseOrder: { Phase } = { "Intermission", "Prep", "Firefight", "Tribunal" }
local phaseDurations: { [Phase]: number } = {
	Intermission = 10,
	Prep = 10,
	Firefight = 60,
	Tribunal = 20,
}

return table.freeze({
	PhaseOrder = table.freeze(phaseOrder),
	PhaseDurations = table.freeze(phaseDurations),
	StartingPoints = 100,
	MaxPoints = 2 ^ 53 - 1,
})
