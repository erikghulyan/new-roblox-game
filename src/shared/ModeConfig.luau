--!strict

export type Mode = "FFA" | "Team5v5"
export type Side = "Red" | "Blue"
export type Winner = Side | "Tie" | "None"

local playersPerTeam = 5
local function chooseSide(assignments: { [number]: Side }): Side?
	local red, blue = 0, 0
	for _, side in assignments do
		if side == "Red" then
			red += 1
		else
			blue += 1
		end
	end
	if red >= playersPerTeam and blue >= playersPerTeam then
		return nil
	end
	return if red <= blue then "Red" else "Blue"
end

local function determineWinner(red: number, blue: number): Winner
	if red == blue then
		return "Tie"
	end
	return if red > blue then "Red" else "Blue"
end

local function areOpponents(mode: Mode, shooterId: number, targetId: number, assignments: { [number]: Side }): boolean
	if shooterId == targetId then
		return false
	end
	if mode == "FFA" then
		return true
	end
	local shooterSide = assignments[shooterId]
	local targetSide = assignments[targetId]
	return shooterSide ~= nil and targetSide ~= nil and shooterSide ~= targetSide
end

return table.freeze({
	DefaultMode = "FFA" :: Mode,
	StudioTeamModeAttribute = "EnableStudioTeamMode",
	PlayersPerTeam = playersPerTeam,
	MinimumPublicFFAPlayers = 2,
	TeamMapId = "freightDepot",
	ChooseSide = chooseSide,
	DetermineWinner = determineWinner,
	AreOpponents = areOpponents,
})
