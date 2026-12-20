--!strict

local Players = game:GetService("Players")

local DataManager = require(script.Parent.DataManager)

export type AwardEntry = {
	userId: number,
	name: string,
	value: number,
}

export type StandingEntry = {
	userId: number,
	name: string,
	kills: number,
	deaths: number,
	timesBanned: number,
	coins: number,
}

export type MatchSummaryData = {
	topFragger: AwardEntry?,
	masterGaslighter: AwardEntry?,
	topDetective: AwardEntry?,
	standings: { StandingEntry },
}

type PlayerMatchStats = {
	kills: number,
	deaths: number,
	correctBans: number,
	undetectedRounds: number,
	timesBanned: number,
	falseBansSurvived: number,
}

local MatchStats = {}
local started = false
local matchData: { [number]: PlayerMatchStats } = {}

local function ensureEntry(player: Player): PlayerMatchStats
	local entry = matchData[player.UserId]
	if not entry then
		entry = {
			kills = 0,
			deaths = 0,
			correctBans = 0,
			undetectedRounds = 0,
			timesBanned = 0,
			falseBansSurvived = 0,
		}
		matchData[player.UserId] = entry
	end
	return entry
end

local function publishSafeAttributes(player: Player, entry: PlayerMatchStats)
	if player.Parent ~= Players then
		return
	end
	player:SetAttribute("MatchKills", entry.kills)
	player:SetAttribute("MatchDeaths", entry.deaths)
	player:SetAttribute("TimesBanned", entry.timesBanned)
end

local function getPlayerCoins(player: Player): number
	local leaderstats = player:FindFirstChild("leaderstats")
	local coins = if leaderstats then leaderstats:FindFirstChild("Coins") else nil
	if coins and coins:IsA("IntValue") then
		return coins.Value
	end
	return 0
end

function MatchStats.RecordKill(player: Player)
	local entry = ensureEntry(player)
	entry.kills += 1
	publishSafeAttributes(player, entry)
	DataManager.IncrementStat(player, "kills", 1)
end

function MatchStats.RecordDeath(player: Player)
	local entry = ensureEntry(player)
	entry.deaths += 1
	publishSafeAttributes(player, entry)
	DataManager.IncrementStat(player, "deaths", 1)
end

function MatchStats.RecordCorrectBan(player: Player)
	local entry = ensureEntry(player)
	entry.correctBans += 1
	DataManager.IncrementStat(player, "correctBans", 1)
end

function MatchStats.RecordUndetectedRound(player: Player)
	local entry = ensureEntry(player)
	entry.undetectedRounds += 1
	DataManager.IncrementStat(player, "undetectedStreaks", 1)
end

function MatchStats.RecordBanReceived(player: Player)
	local entry = ensureEntry(player)
	entry.timesBanned += 1
	publishSafeAttributes(player, entry)
	DataManager.IncrementStat(player, "timesBanned", 1)
end

function MatchStats.RecordFalseBanSurvived(player: Player)
	local entry = ensureEntry(player)
	entry.falseBansSurvived += 1
	DataManager.IncrementStat(player, "falseBansSurvived", 1)
end

function MatchStats.ComputeMatchSummary(players: { Player }): MatchSummaryData
	local topFragger: AwardEntry? = nil
	local masterGaslighter: AwardEntry? = nil
	local topDetective: AwardEntry? = nil
	local standings: { StandingEntry } = {}

	for _, player in players do
		if player.Parent ~= Players then
			continue
		end
		local entry = ensureEntry(player)
		local coins = getPlayerCoins(player)

		if entry.kills > 0 and (topFragger == nil or entry.kills > topFragger.value) then
			topFragger = {
				userId = player.UserId,
				name = player.Name,
				value = entry.kills,
			}
		end

		if
			entry.undetectedRounds > 0 and (masterGaslighter == nil or entry.undetectedRounds > masterGaslighter.value)
		then
			masterGaslighter = {
				userId = player.UserId,
				name = player.Name,
				value = entry.undetectedRounds,
			}
		end

		if entry.correctBans > 0 and (topDetective == nil or entry.correctBans > topDetective.value) then
			topDetective = {
				userId = player.UserId,
				name = player.Name,
				value = entry.correctBans,
			}
		end

		table.insert(standings, {
			userId = player.UserId,
			name = player.Name,
			kills = entry.kills,
			deaths = entry.deaths,
			timesBanned = entry.timesBanned,
			coins = coins,
		})
	end

	table.sort(standings, function(a: StandingEntry, b: StandingEntry): boolean
		if a.kills ~= b.kills then
			return a.kills > b.kills
		end
		if a.coins ~= b.coins then
			return a.coins > b.coins
		end
		return a.name < b.name
	end)

	return {
		topFragger = topFragger,
		masterGaslighter = masterGaslighter,
		topDetective = topDetective,
		standings = standings,
	}
end

function MatchStats.ResetMatch()
	table.clear(matchData)
	for _, player in Players:GetPlayers() do
		local entry = ensureEntry(player)
		publishSafeAttributes(player, entry)
	end
end

function MatchStats.Start()
	if started then
		return
	end
	started = true

	local function setup(player: Player)
		local entry = ensureEntry(player)
		publishSafeAttributes(player, entry)
	end

	Players.PlayerAdded:Connect(setup)
	Players.PlayerRemoving:Connect(function(player: Player)
		matchData[player.UserId] = nil
	end)
	for _, player in Players:GetPlayers() do
		setup(player)
	end
end

return MatchStats
