--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local ParticipationManager = require(script.Parent.ParticipationManager)
local DataManager = require(script.Parent.DataManager)
local GameModeManager = require(script.Parent.GameModeManager)

type TribunalOutcome = Config.TribunalOutcome
type SettlementReason = Config.SettlementReason
type RoundSettlementPayload = Config.RoundSettlementPayload

export type LedgerEntry = {
	userId: number,
	pendingCoins: number,
	settled: boolean,
	settledAmount: number,
	forfeited: boolean,
}

type WalletRecord = {
	starterCredit: number,
	earnedCoins: number,
}

type RoundLedger = {
	roundKey: string,
	open: boolean,
	frozen: boolean,
	resolved: boolean,
	entries: { [number]: LedgerEntry },
}

export type CheatOutcomeResolver = (
	userId: number,
	accusedUserId: number?,
	outcome: TribunalOutcome?
) -> (boolean, number)

local CoinsManager = {}
local started = false

-- Authoritative wallet split for the active match, keyed by UserId.
-- starterCredit is match-only purchase credit (spent FIRST, NEVER banked to Lobby Coins).
-- earnedCoins is confirmed settled earnings (banked to Lobby Coins at Match Summary).
-- Retained across disconnect/rejoin within the same match so leaving cannot
-- farm starting credit or bypass forfeiture.
local walletsByUserId: { [number]: WalletRecord } = {}
local currentLedger: RoundLedger? = nil
local settlementRemote: RemoteEvent? = nil

local function isValidPositiveInt(amount: number): boolean
	return typeof(amount) == "number"
		and amount == amount
		and amount > 0
		and amount <= Config.MaxCoins
		and amount % 1 == 0
end

local function isConnectedPlayer(player: unknown): boolean
	return typeof(player) == "Instance" and player:IsA("Player") and player.Parent == Players
end

local function ensureEntry(ledger: RoundLedger, userId: number): LedgerEntry
	local entry = ledger.entries[userId]
	if not entry then
		entry = {
			userId = userId,
			pendingCoins = 0,
			settled = false,
			settledAmount = 0,
			forfeited = false,
		}
		ledger.entries[userId] = entry
	end
	return entry
end

local function getOrInitWallet(userId: number): WalletRecord
	local wallet = walletsByUserId[userId]
	if not wallet then
		wallet = {
			starterCredit = Config.StartingMatchCoins,
			earnedCoins = 0,
		}
		walletsByUserId[userId] = wallet
	end
	return wallet
end

local function totalSpendable(wallet: WalletRecord): number
	if wallet.earnedCoins > Config.MaxCoins - wallet.starterCredit then
		return Config.MaxCoins
	end
	return wallet.starterCredit + wallet.earnedCoins
end

local function getCoinsValue(player: Player): IntValue?
	if not isConnectedPlayer(player) then
		return nil
	end
	local leaderstats = player:FindFirstChild("leaderstats")
	local coins = if leaderstats then leaderstats:FindFirstChild("Coins") else nil
	if coins and coins:IsA("IntValue") and coins.Value >= 0 and coins.Value <= Config.MaxCoins then
		return coins
	end
	return nil
end

local function syncPlayerWallet(player: Player)
	if not isConnectedPlayer(player) then
		return
	end
	local leaderstats = player:FindFirstChild("leaderstats")
	if not leaderstats then
		leaderstats = Instance.new("Folder")
		leaderstats.Name = "leaderstats"
		leaderstats.Parent = player
	end

	local wallet = getOrInitWallet(player.UserId)
	local spendable = totalSpendable(wallet)
	local coins = leaderstats:FindFirstChild("Coins")
	if not coins or not coins:IsA("IntValue") then
		if coins then
			coins:Destroy()
		end
		local newCoins = Instance.new("IntValue")
		newCoins.Name = "Coins"
		newCoins.Value = spendable
		newCoins.Parent = leaderstats
	else
		coins.Value = spendable
	end

	local pending = 0
	if currentLedger and not currentLedger.resolved then
		local entry = currentLedger.entries[player.UserId]
		if entry then
			pending = entry.pendingCoins
		end
	end
	player:SetAttribute("StarterCredit", wallet.starterCredit)
	player:SetAttribute("EarnedCoins", wallet.earnedCoins)
	player:SetAttribute("PendingCoins", pending)
end

local function initializePlayer(player: Player)
	if not isConnectedPlayer(player) then
		return
	end
	syncPlayerWallet(player)
end

-- Total confirmed spendable balance (starterCredit + earnedCoins).
function CoinsManager.GetMatchCoins(player: Player): number
	if not isConnectedPlayer(player) then
		return 0
	end
	return totalSpendable(getOrInitWallet(player.UserId))
end

function CoinsManager.GetStarterCredit(player: Player): number
	if not isConnectedPlayer(player) then
		return 0
	end
	return getOrInitWallet(player.UserId).starterCredit
end

function CoinsManager.GetEarnedMatchCoins(player: Player): number
	if not isConnectedPlayer(player) then
		return 0
	end
	return getOrInitWallet(player.UserId).earnedCoins
end

-- Only unspent EARNED Match Coins may convert to Lobby Coins at Match Summary.
function CoinsManager.GetBankableMatchCoins(player: Player): number
	return CoinsManager.GetEarnedMatchCoins(player)
end

function CoinsManager.GetBankableWallets(): { [number]: number }
	local result: { [number]: number } = {}
	for userId, wallet in walletsByUserId do
		if wallet.earnedCoins > 0 then
			result[userId] = wallet.earnedCoins
		end
	end
	return result
end

function CoinsManager.GetPendingCoins(player: Player): number
	if not isConnectedPlayer(player) then
		return 0
	end
	if not currentLedger or currentLedger.resolved then
		return 0
	end
	local entry = currentLedger.entries[player.UserId]
	return if entry then entry.pendingCoins else 0
end

-- Spends match-only starterCredit FIRST, then earnedCoins.
function CoinsManager.DeductMatchCoins(player: Player, amount: number): boolean
	if not isConnectedPlayer(player) or not isValidPositiveInt(amount) then
		return false
	end
	local coins = getCoinsValue(player)
	local wallet = getOrInitWallet(player.UserId)
	local spendable = totalSpendable(wallet)
	if not coins or amount > spendable then
		return false
	end

	local fromStarter = math.min(wallet.starterCredit, amount)
	local remainder = amount - fromStarter
	wallet.starterCredit -= fromStarter
	wallet.earnedCoins -= remainder

	coins.Value = totalSpendable(wallet)
	player:SetAttribute("StarterCredit", wallet.starterCredit)
	player:SetAttribute("EarnedCoins", wallet.earnedCoins)
	return true
end

function CoinsManager.BeginRoundLedger(matchNumber: number, roundNumber: number)
	local roundKey = string.format("%d:%d", matchNumber, roundNumber)
	local ledger: RoundLedger = {
		roundKey = roundKey,
		open = true,
		frozen = false,
		resolved = false,
		entries = {},
	}
	currentLedger = ledger

	for _, player in Players:GetPlayers() do
		ensureEntry(ledger, player.UserId)
		player:SetAttribute("PendingCoins", 0)
	end
end

function CoinsManager.RecordKillPending(killer: Player, victim: Player): boolean
	if not isConnectedPlayer(killer) or not isConnectedPlayer(victim) or killer == victim then
		return false
	end
	if
		not ParticipationManager.IsEligible(killer)
		or not ParticipationManager.IsEligible(victim)
		or not GameModeManager.AreOpponents(killer, victim)
	then
		return false
	end
	local ledger = currentLedger
	if not ledger or not ledger.open or ledger.frozen or ledger.resolved then
		return false
	end

	local entry = ensureEntry(ledger, killer.UserId)
	local reward = Config.KillPendingCoins
	if reward <= 0 then
		return false
	end
	if reward > Config.MaxCoins - entry.pendingCoins then
		entry.pendingCoins = Config.MaxCoins
	else
		entry.pendingCoins += reward
	end

	-- Ensure the victim also has a ledger record for round resolution even with 0 kills.
	ensureEntry(ledger, victim.UserId)

	killer:SetAttribute("PendingCoins", entry.pendingCoins)
	GameModeManager.RecordKill(killer, victim)
	return true
end

function CoinsManager.FreezeRoundLedger()
	local ledger = currentLedger
	if not ledger or ledger.resolved then
		return
	end
	ledger.open = false
	ledger.frozen = true
end

function CoinsManager.SettleRound(
	accusedUserId: number?,
	outcome: TribunalOutcome?,
	resolveCheatOutcome: CheatOutcomeResolver
)
	local ledger = currentLedger
	if not ledger or ledger.resolved then
		return
	end

	ledger.open = false
	ledger.frozen = true
	ledger.resolved = true

	-- Collect union of ledger participants and currently connected players.
	local userIdsToResolve: { [number]: boolean } = {}
	for userId in ledger.entries do
		userIdsToResolve[userId] = true
	end
	for userId in ParticipationManager.GetParticipants() do
		userIdsToResolve[userId] = true
	end

	for userId in userIdsToResolve do
		local entry = ensureEntry(ledger, userId)
		if entry.settled then
			continue
		end

		local wasCheating, streakMultiplier = resolveCheatOutcome(userId, accusedUserId, outcome)
		local base = entry.pendingCoins
		local multiplier = 1.0
		local settledAmount = base
		local forfeited = false
		local reason: SettlementReason = "LEGIT"
		local wasAccused = (accusedUserId ~= nil and userId == accusedUserId)

		if wasAccused and outcome == "EXPOSED" then
			multiplier = 0
			settledAmount = 0
			forfeited = true
			reason = "EXPOSED"
		elseif wasAccused and outcome == "SKILL ISSUE" then
			multiplier = Config.FalseConvictionMultiplier
			settledAmount = math.round(base * multiplier)
			forfeited = false
			reason = "FALSE_CONVICTION"
		elseif wasCheating then
			multiplier = streakMultiplier
			settledAmount = math.round(base * multiplier)
			forfeited = false
			reason = "UNDETECTED"
		else
			multiplier = 1.0
			settledAmount = base
			forfeited = false
			reason = if wasAccused and outcome == "LEGIT" then "ACQUITTED" else "LEGIT"
		end

		-- Guarantee zero-kill rounds always settle zero at any multiplier.
		if base <= 0 then
			settledAmount = 0
		end
		if settledAmount < 0 then
			settledAmount = 0
		end

		entry.settled = true
		entry.settledAmount = settledAmount
		entry.forfeited = forfeited
		entry.pendingCoins = 0

		local wallet = getOrInitWallet(userId)
		if settledAmount > Config.MaxCoins - wallet.earnedCoins then
			wallet.earnedCoins = Config.MaxCoins
		else
			wallet.earnedCoins += settledAmount
		end
		local nextSpendable = totalSpendable(wallet)

		local player = Players:GetPlayerByUserId(userId)
		if player and player.Parent == Players then
			if not wasCheating and ParticipationManager.IsCompetitiveParticipant(userId) then
				DataManager.IncrementStat(player, "legitRounds", 1)
			end
			syncPlayerWallet(player)
			if settlementRemote then
				local payload: RoundSettlementPayload = {
					roundKey = ledger.roundKey,
					pendingBase = base,
					multiplier = multiplier,
					settledAmount = settledAmount,
					forfeited = forfeited,
					reason = reason,
					matchCoins = nextSpendable,
					wasAccused = wasAccused,
				}
				settlementRemote:FireClient(player, payload)
			end
		end
	end
end

function CoinsManager.ResetAllMatchCoins()
	table.clear(walletsByUserId)
	currentLedger = nil

	for _, player in Players:GetPlayers() do
		walletsByUserId[player.UserId] = {
			starterCredit = Config.StartingMatchCoins,
			earnedCoins = 0,
		}
		syncPlayerWallet(player)
	end
end

function CoinsManager.Start()
	if started then
		return
	end
	started = true

	local remoteFolder = Instance.new("Folder")
	remoteFolder.Name = "CoinsRemotes"

	local roundSettlement = Instance.new("RemoteEvent")
	roundSettlement.Name = "RoundSettlement"
	roundSettlement.Parent = remoteFolder
	settlementRemote = roundSettlement

	local getWallet = Instance.new("RemoteFunction")
	getWallet.Name = "GetWallet"
	getWallet.Parent = remoteFolder

	getWallet.OnServerInvoke = function(player: Player): {
		matchCoins: number,
		starterCredit: number,
		earnedCoins: number,
		pendingCoins: number,
	}
		if not isConnectedPlayer(player) then
			return { matchCoins = 0, starterCredit = 0, earnedCoins = 0, pendingCoins = 0 }
		end
		return {
			matchCoins = CoinsManager.GetMatchCoins(player),
			starterCredit = CoinsManager.GetStarterCredit(player),
			earnedCoins = CoinsManager.GetEarnedMatchCoins(player),
			pendingCoins = CoinsManager.GetPendingCoins(player),
		}
	end

	remoteFolder.Parent = ReplicatedStorage

	Players.PlayerAdded:Connect(initializePlayer)
	for _, player in Players:GetPlayers() do
		initializePlayer(player)
	end
end

return CoinsManager
