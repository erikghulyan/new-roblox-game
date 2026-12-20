--!strict

export type ProgressStat = "completedMatches" | "correctBans" | "kills" | "undetectedStreaks" | "legitRounds"
export type Achievement = {
	id: string,
	name: string,
	stat: ProgressStat,
	target: number,
	titleId: string,
	description: string,
}

local achievements: { Achievement } = {
	{
		id = "firstMatch",
		name = "First Match",
		stat = "completedMatches",
		target = 1,
		titleId = "contender",
		description = "Complete a competitive match.",
	},
	{
		id = "firstVerdict",
		name = "Sharp Eye",
		stat = "correctBans",
		target = 1,
		titleId = "detective",
		description = "Correctly vote BAN on a cheater.",
	},
	{
		id = "tenKills",
		name = "On Target",
		stat = "kills",
		target = 10,
		titleId = "marksman",
		description = "Earn 10 competitive eliminations.",
	},
	{
		id = "fiftyKills",
		name = "Veteran",
		stat = "kills",
		target = 50,
		titleId = "veteran",
		description = "Earn 50 competitive eliminations.",
	},
	{
		id = "fiveUndetected",
		name = "Under the Radar",
		stat = "undetectedStreaks",
		target = 5,
		titleId = "ghost",
		description = "Complete five unconvicted cheat rounds.",
	},
	{
		id = "fiveLegit",
		name = "Clean Record",
		stat = "legitRounds",
		target = 5,
		titleId = "clean_shot",
		description = "Complete five competitive legit rounds.",
	},
}
local byId: { [string]: Achievement } = {}
for _, achievement in achievements do
	table.freeze(achievement)
	byId[achievement.id] = achievement
end
return table.freeze({ Achievements = table.freeze(achievements), ById = table.freeze(byId) })
