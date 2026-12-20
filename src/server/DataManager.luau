--!strict

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local CosmeticsConfig = require(ReplicatedStorage.Shared.CosmeticsConfig)
local ProgressionConfig = require(ReplicatedStorage.Shared.ProgressionConfig)

export type LifetimeStats = {
	kills: number,
	deaths: number,
	correctBans: number,
	undetectedStreaks: number,
	bestUndetectedStreak: number,
	falseBansSurvived: number,
	timesBanned: number,
	completedMatches: number,
	legitRounds: number,
}

export type StatKey =
	"kills"
	| "deaths"
	| "correctBans"
	| "undetectedStreaks"
	| "falseBansSurvived"
	| "timesBanned"
	| "completedMatches"
	| "legitRounds"

export type PlayerProfile = {
	lobbyCoins: number,
	tutorialCompleted: boolean,
	unlockedCosmetics: { [string]: { [string]: boolean } },
	equippedCosmetics: { [string]: string },
	stats: LifetimeStats,
	saveReceipts: { string },
	bankReceipts: { string },
}

local DATASTORE_NAME = "HackusationPlayerData_v1"

local DataManager = {}
local started = false
local dataStore: DataStore? = nil
local useMemoryFallback = false
local fallbackLogged = false
local profiles: { [number]: PlayerProfile } = {}
local loadingProfiles: { [number]: boolean } = {}
local dirty: { [number]: boolean } = {}
local memoryStore: { [number]: PlayerProfile } = {}
local available: { [number]: boolean } = {}
local saving: { [number]: boolean } = {}
local savedProfiles: { [number]: PlayerProfile } = {}
type SaveBatch = { id: string, baseline: PlayerProfile, snapshot: PlayerProfile }
local pendingSaves: { [number]: SaveBatch } = {}
local MAX_ATTEMPTS = 3
local MAX_RECEIPTS = 128

local function logFallbackOnce()
	if fallbackLogged then
		return
	end
	fallbackLogged = true
	print("[DataManager] Studio DataStore unavailable; using in-memory fallback.")
end

local function isValidNonNegativeInt(value: unknown): boolean
	return typeof(value) == "number"
		and value == value
		and math.abs(value) < math.huge
		and value >= 0
		and value % 1 == 0
end

local function clampInt(value: unknown, fallback: number): number
	if typeof(value) ~= "number" or value ~= value or math.abs(value) == math.huge then
		return fallback
	end
	return math.clamp(math.floor(value), 0, Config.MaxCoins)
end

local function defaultOwnedCosmetics(): { [string]: { [string]: boolean } }
	local owned: { [string]: { [string]: boolean } } = {}
	for _, category in CosmeticsConfig.CategoryOrder do
		local catOwned: { [string]: boolean } = {}
		local defaultId = CosmeticsConfig.DefaultIds[category]
		catOwned[defaultId] = true
		for _, entry in CosmeticsConfig.ItemsByCategory[category] do
			if entry.cost == 0 and entry.achievementId == nil then
				catOwned[entry.id] = true
			end
		end
		owned[category] = catOwned
	end
	return owned
end

local function defaultEquippedCosmetics(): { [string]: string }
	local equipped: { [string]: string } = {}
	for _, category in CosmeticsConfig.CategoryOrder do
		equipped[category] = CosmeticsConfig.DefaultIds[category]
	end
	return equipped
end

local function defaultStats(): LifetimeStats
	return {
		kills = 0,
		deaths = 0,
		correctBans = 0,
		undetectedStreaks = 0,
		bestUndetectedStreak = 0,
		falseBansSurvived = 0,
		timesBanned = 0,
		completedMatches = 0,
		legitRounds = 0,
	}
end

local function createDefaultProfile(): PlayerProfile
	return {
		lobbyCoins = Config.StartingLobbyCoins,
		tutorialCompleted = false,
		unlockedCosmetics = defaultOwnedCosmetics(),
		equippedCosmetics = defaultEquippedCosmetics(),
		stats = defaultStats(),
		saveReceipts = {},
		bankReceipts = {},
	}
end

local function cloneProfile(profile: PlayerProfile): PlayerProfile
	local ownedCopy: { [string]: { [string]: boolean } } = {}
	for category, items in profile.unlockedCosmetics do
		ownedCopy[category] = table.clone(items)
	end
	return {
		lobbyCoins = profile.lobbyCoins,
		tutorialCompleted = profile.tutorialCompleted,
		unlockedCosmetics = ownedCopy,
		equippedCosmetics = table.clone(profile.equippedCosmetics),
		stats = table.clone(profile.stats),
		saveReceipts = table.clone(profile.saveReceipts),
		bankReceipts = table.clone(profile.bankReceipts),
	}
end

local function appendReceipt(receipts: { string }, receipt: string)
	if table.find(receipts, receipt) then
		return
	end
	table.insert(receipts, receipt)
	if #receipts > MAX_RECEIPTS then
		table.remove(receipts, 1)
	end
end

local function sanitizeReceipts(raw: unknown): { string }
	local receipts: { string } = {}
	if typeof(raw) == "table" then
		for _, value in raw :: { unknown } do
			if typeof(value) == "string" and #value <= 100 then
				appendReceipt(receipts, value)
			end
		end
	end
	return receipts
end

local function sanitizeProfile(raw: unknown): PlayerProfile
	local profile = createDefaultProfile()
	if typeof(raw) ~= "table" then
		return profile
	end
	local tbl = raw :: { [string]: unknown }
	if tbl.lobbyCoins ~= nil then
		profile.lobbyCoins = clampInt(tbl.lobbyCoins, Config.StartingLobbyCoins)
	elseif tbl.lobbyPoints ~= nil then
		profile.lobbyCoins = clampInt(tbl.lobbyPoints, Config.StartingLobbyCoins)
	else
		profile.lobbyCoins = Config.StartingLobbyCoins
	end
	profile.tutorialCompleted = tbl.tutorialCompleted == true
	profile.saveReceipts = sanitizeReceipts(tbl.saveReceipts)
	profile.bankReceipts = sanitizeReceipts(tbl.bankReceipts)

	if typeof(tbl.unlockedCosmetics) == "table" then
		local rawOwned = tbl.unlockedCosmetics :: { [unknown]: unknown }
		for _, category in CosmeticsConfig.CategoryOrder do
			local catalog = CosmeticsConfig.ItemsByCategoryAndId[category]
			local rawCat = rawOwned[category]
			if typeof(rawCat) == "table" then
				for itemId, flag in rawCat :: { [unknown]: unknown } do
					if typeof(itemId) == "string" and flag == true and catalog[itemId] ~= nil then
						profile.unlockedCosmetics[category][itemId] = true
					end
				end
			end
		end
	end

	if typeof(tbl.equippedCosmetics) == "table" then
		local rawEquipped = tbl.equippedCosmetics :: { [unknown]: unknown }
		for _, category in CosmeticsConfig.CategoryOrder do
			local catalog = CosmeticsConfig.ItemsByCategoryAndId[category]
			local itemId = rawEquipped[category]
			if
				typeof(itemId) == "string"
				and catalog[itemId] ~= nil
				and profile.unlockedCosmetics[category][itemId] == true
			then
				profile.equippedCosmetics[category] = itemId
			end
		end
	end

	if typeof(tbl.stats) == "table" then
		local rawStats = tbl.stats :: { [string]: unknown }
		profile.stats = {
			kills = clampInt(rawStats.kills, 0),
			deaths = clampInt(rawStats.deaths, 0),
			correctBans = clampInt(rawStats.correctBans, 0),
			undetectedStreaks = clampInt(rawStats.undetectedStreaks, 0),
			bestUndetectedStreak = clampInt(rawStats.bestUndetectedStreak, 0),
			falseBansSurvived = clampInt(rawStats.falseBansSurvived, 0),
			timesBanned = clampInt(rawStats.timesBanned, 0),
			completedMatches = clampInt(rawStats.completedMatches, 0),
			legitRounds = clampInt(rawStats.legitRounds, 0),
		}
	end

	return profile
end

local function refreshAchievements(profile: PlayerProfile): boolean
	local changed = false
	local owned = profile.unlockedCosmetics.title
	for _, achievement in ProgressionConfig.Achievements do
		if profile.stats[achievement.stat] >= achievement.target and not owned[achievement.titleId] then
			owned[achievement.titleId] = true
			changed = true
		end
	end
	return changed
end

local function syncLobbyCoinsAttribute(player: Player, profile: PlayerProfile)
	if player.Parent == Players then
		player:SetAttribute("ProfileAvailable", available[player.UserId] == true)
		player:SetAttribute("LobbyCoins", profile.lobbyCoins)
		player:SetAttribute("TutorialCompleted", profile.tutorialCompleted == true)
	end
end

local function loadProfile(player: Player): PlayerProfile
	local userId = player.UserId
	if profiles[userId] then
		syncLobbyCoinsAttribute(player, profiles[userId])
		return profiles[userId]
	end
	while loadingProfiles[userId] do
		task.wait(0.05)
		if profiles[userId] then
			syncLobbyCoinsAttribute(player, profiles[userId])
			return profiles[userId]
		end
	end

	loadingProfiles[userId] = true
	local loadedRaw: unknown = nil
	local loaded = false
	if not useMemoryFallback and dataStore then
		local store = dataStore
		for attempt = 1, MAX_ATTEMPTS do
			local ok, result = pcall(function()
				return store:GetAsync("player_" .. tostring(userId))
			end)
			if ok then
				loadedRaw = result
				loaded = true
				break
			end
			if RunService:IsStudio() then
				useMemoryFallback = true
				logFallbackOnce()
				break
			end
			if attempt < MAX_ATTEMPTS then
				task.wait(attempt)
			end
		end
	end
	if useMemoryFallback then
		loadedRaw = memoryStore[userId]
		loaded = true
	end
	available[userId] = loaded
	if not loaded then
		warn("[DataManager] Profile unavailable after bounded retries.")
	end

	local profile = sanitizeProfile(loadedRaw)
	profiles[userId] = profile
	savedProfiles[userId] = cloneProfile(profile)
	dirty[userId] = loaded and refreshAchievements(profile)
	loadingProfiles[userId] = nil
	syncLobbyCoinsAttribute(player, profile)
	return profile
end

function DataManager.GetProfile(player: Player): PlayerProfile
	return loadProfile(player)
end

function DataManager.SetTutorialCompleted(player: Player, completed: boolean)
	if typeof(player) ~= "Instance" or not player:IsA("Player") or player.Parent ~= Players then
		return
	end
	local profile = loadProfile(player)
	if not available[player.UserId] then
		return
	end
	local flag = completed == true
	if profile.tutorialCompleted ~= flag then
		profile.tutorialCompleted = flag
		dirty[player.UserId] = true
		syncLobbyCoinsAttribute(player, profile)
	end
end

function DataManager.GetLobbyCoins(player: Player): number
	if typeof(player) ~= "Instance" or not player:IsA("Player") then
		return 0
	end
	return loadProfile(player).lobbyCoins
end

function DataManager.AddLobbyCoins(player: Player, amount: number): boolean
	if typeof(player) ~= "Instance" or not player:IsA("Player") or player.Parent ~= Players then
		return false
	end
	if not isValidNonNegativeInt(amount) or amount == 0 then
		return false
	end
	local profile = loadProfile(player)
	if not available[player.UserId] then
		return false
	end
	if amount > Config.MaxCoins - profile.lobbyCoins then
		profile.lobbyCoins = Config.MaxCoins
	else
		profile.lobbyCoins += amount
	end
	dirty[player.UserId] = true
	syncLobbyCoinsAttribute(player, profile)
	return true
end

function DataManager.DeductLobbyCoins(player: Player, amount: number): boolean
	if typeof(player) ~= "Instance" or not player:IsA("Player") or player.Parent ~= Players then
		return false
	end
	if not isValidNonNegativeInt(amount) or amount == 0 then
		return false
	end
	local profile = loadProfile(player)
	if not available[player.UserId] then
		return false
	end
	if amount > profile.lobbyCoins then
		return false
	end
	profile.lobbyCoins -= amount
	dirty[player.UserId] = true
	syncLobbyCoinsAttribute(player, profile)
	return true
end

function DataManager.IncrementStat(player: Player, statKey: StatKey, delta: number?)
	if typeof(player) ~= "Instance" or not player:IsA("Player") then
		return
	end
	local step = if delta == nil then 1 else delta
	if not isValidNonNegativeInt(step) or step == 0 then
		return
	end
	local profile = loadProfile(player)
	if not available[player.UserId] then
		return
	end
	local value = profile.stats[statKey]
	if typeof(value) ~= "number" then
		return
	end
	profile.stats[statKey] = math.min(Config.MaxCoins, value + step)
	refreshAchievements(profile)
	dirty[player.UserId] = true
end

function DataManager.RecordBestStreak(player: Player, streak: number)
	if typeof(player) ~= "Instance" or not player:IsA("Player") then
		return
	end
	if not isValidNonNegativeInt(streak) then
		return
	end
	local profile = loadProfile(player)
	if not available[player.UserId] then
		return
	end
	if streak > profile.stats.bestUndetectedStreak then
		profile.stats.bestUndetectedStreak = streak
		dirty[player.UserId] = true
	end
end

function DataManager.SetCosmetics(
	player: Player,
	owned: { [string]: { [string]: boolean } },
	equipped: { [string]: string }
)
	if typeof(player) ~= "Instance" or not player:IsA("Player") then
		return
	end
	local profile = loadProfile(player)
	if not available[player.UserId] then
		return
	end
	local cleanOwned = defaultOwnedCosmetics()
	for _, category in CosmeticsConfig.CategoryOrder do
		local catalog = CosmeticsConfig.ItemsByCategoryAndId[category]
		local catTable = owned[category]
		if catTable then
			for itemId, flag in catTable do
				if typeof(itemId) == "string" and flag == true and catalog[itemId] ~= nil then
					cleanOwned[category][itemId] = true
				end
			end
		end
	end

	local cleanEquipped = defaultEquippedCosmetics()
	for _, category in CosmeticsConfig.CategoryOrder do
		local eqId = equipped[category]
		if typeof(eqId) == "string" and cleanOwned[category][eqId] == true then
			cleanEquipped[category] = eqId
		end
	end

	profile.unlockedCosmetics = cleanOwned
	profile.equippedCosmetics = cleanEquipped
	refreshAchievements(profile)
	dirty[player.UserId] = true
end

-- Merge only changes made since this server loaded or last saved the profile.
-- A receipt makes a retry safe even if Roblox committed the previous request before it failed.
local function mergeChanges(remote: PlayerProfile, baseline: PlayerProfile, snapshot: PlayerProfile): PlayerProfile
	remote.lobbyCoins = math.clamp(remote.lobbyCoins + snapshot.lobbyCoins - baseline.lobbyCoins, 0, Config.MaxCoins)
	remote.tutorialCompleted = remote.tutorialCompleted or snapshot.tutorialCompleted
	for category, items in snapshot.unlockedCosmetics do
		for id, owned in items do
			if owned then
				remote.unlockedCosmetics[category][id] = true
			end
		end
		local nextEquip = snapshot.equippedCosmetics[category]
		if nextEquip ~= baseline.equippedCosmetics[category] and remote.unlockedCosmetics[category][nextEquip] then
			remote.equippedCosmetics[category] = nextEquip
		end
	end
	local statsKeys: { StatKey } = {
		"kills",
		"deaths",
		"correctBans",
		"undetectedStreaks",
		"falseBansSurvived",
		"timesBanned",
		"completedMatches",
		"legitRounds",
	}
	for _, key in statsKeys do
		remote.stats[key] =
			math.clamp(remote.stats[key] + (snapshot.stats[key] - baseline.stats[key]), 0, Config.MaxCoins)
	end
	remote.stats.bestUndetectedStreak = math.max(remote.stats.bestUndetectedStreak, snapshot.stats.bestUndetectedStreak)
	for _, receipt in snapshot.bankReceipts do
		appendReceipt(remote.bankReceipts, receipt)
	end
	refreshAchievements(remote)
	return remote
end

function DataManager.IsAvailable(player: Player): boolean
	loadProfile(player)
	return available[player.UserId] == true
end

function DataManager.BankMatchCoins(userId: number, matchKey: string, amount: number): boolean
	local profile = profiles[userId]
	if not profile or not available[userId] or not isValidNonNegativeInt(amount) or amount == 0 then
		return false
	end
	if table.find(profile.bankReceipts, matchKey) then
		return true
	end
	appendReceipt(profile.bankReceipts, matchKey)
	profile.lobbyCoins = math.min(Config.MaxCoins, profile.lobbyCoins + amount)
	dirty[userId] = true
	local player = Players:GetPlayerByUserId(userId)
	if player then
		syncLobbyCoinsAttribute(player, profile)
	end
	return true
end

function DataManager.SaveUser(userId: number): boolean
	if saving[userId] then
		while saving[userId] do
			task.wait(0.05)
		end
	end
	local profile = profiles[userId]
	if not profile or not available[userId] then
		return false
	end
	if not dirty[userId] and not pendingSaves[userId] then
		return true
	end
	saving[userId] = true
	local batch = pendingSaves[userId]
	if not batch then
		batch =
			{ id = HttpService:GenerateGUID(false), baseline = savedProfiles[userId], snapshot = cloneProfile(profile) }
		pendingSaves[userId] = batch
		dirty[userId] = false
	end
	-- Freeze the batch until success. Any newer mutation remains dirty for a later save.
	local result: PlayerProfile? = nil
	if useMemoryFallback then
		local remote = sanitizeProfile(memoryStore[userId])
		if not table.find(remote.saveReceipts, batch.id) then
			remote = mergeChanges(remote, batch.baseline, batch.snapshot)
			appendReceipt(remote.saveReceipts, batch.id)
		end
		memoryStore[userId] = cloneProfile(remote)
		result = remote
	elseif dataStore then
		local store = dataStore
		local currentBatch = batch
		for attempt = 1, MAX_ATTEMPTS do
			local ok, raw = pcall(function()
				return store:UpdateAsync("player_" .. tostring(userId), function(old)
					local remote = sanitizeProfile(old)
					if not table.find(remote.saveReceipts, currentBatch.id) then
						remote = mergeChanges(remote, currentBatch.baseline, currentBatch.snapshot)
						appendReceipt(remote.saveReceipts, currentBatch.id)
					end
					return remote
				end)
			end)
			if ok and raw ~= nil then
				result = sanitizeProfile(raw)
				break
			end
			if attempt < MAX_ATTEMPTS then
				task.wait(attempt)
			end
		end
	end
	if result then
		savedProfiles[userId] = cloneProfile(result)
		pendingSaves[userId] = nil
		local current = profiles[userId]
		if current then
			-- Preserve any changes made during the yielding DataStore call.
			local merged = mergeChanges(result, batch.snapshot, current)
			profiles[userId] = merged
			local player = Players:GetPlayerByUserId(userId)
			if player then
				syncLobbyCoinsAttribute(player, merged)
			end
		end
	else
		dirty[userId] = true
		warn("[DataManager] Save unavailable; retained pending profile changes for retry.")
	end
	saving[userId] = nil
	return result ~= nil
end

function DataManager.SavePlayer(player: Player)
	DataManager.SaveUser(player.UserId)
end

function DataManager.Start()
	if started then
		return
	end
	started = true

	if RunService:IsStudio() and game:GetAttribute("EnableStudioDataStore") ~= true then
		useMemoryFallback = true
		logFallbackOnce()
	else
		local ok, result = pcall(function()
			return DataStoreService:GetDataStore(DATASTORE_NAME)
		end)
		if ok and result then
			dataStore = result
		elseif RunService:IsStudio() then
			useMemoryFallback = true
			logFallbackOnce()
		end
	end

	Players.PlayerAdded:Connect(function(player: Player)
		loadProfile(player)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		DataManager.SavePlayer(player)
		if not available[player.UserId] then
			profiles[player.UserId] = nil
			savedProfiles[player.UserId] = nil
		end
	end)
	for _, player in Players:GetPlayers() do
		loadProfile(player)
	end

	task.spawn(function()
		while true do
			task.wait(60)
			for userId in profiles do
				if dirty[userId] or pendingSaves[userId] then
					task.spawn(DataManager.SaveUser, userId)
				end
			end
		end
	end)
	game:BindToClose(function()
		local remaining = 0
		for userId in profiles do
			if dirty[userId] or pendingSaves[userId] then
				remaining += 1
				task.spawn(function()
					DataManager.SaveUser(userId)
					remaining -= 1
				end)
			end
		end
		local deadline = time() + 25
		while remaining > 0 and time() < deadline do
			task.wait(0.1)
		end
	end)
end

return DataManager
