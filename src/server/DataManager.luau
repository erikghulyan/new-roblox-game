--!strict

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local CosmeticsConfig = require(ReplicatedStorage.Shared.CosmeticsConfig)

export type LifetimeStats = {
	kills: number,
	deaths: number,
	correctBans: number,
	undetectedStreaks: number,
	bestUndetectedStreak: number,
	falseBansSurvived: number,
	timesBanned: number,
}

export type StatKey = "kills" | "deaths" | "correctBans" | "undetectedStreaks" | "falseBansSurvived" | "timesBanned"

export type PlayerProfile = {
	lobbyCoins: number,
	tutorialCompleted: boolean,
	unlockedCosmetics: { [string]: { [string]: boolean } },
	equippedCosmetics: { [string]: string },
	stats: LifetimeStats,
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
			if entry.cost == 0 then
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
	}
end

local function createDefaultProfile(): PlayerProfile
	return {
		lobbyCoins = Config.StartingLobbyCoins,
		tutorialCompleted = false,
		unlockedCosmetics = defaultOwnedCosmetics(),
		equippedCosmetics = defaultEquippedCosmetics(),
		stats = defaultStats(),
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
	}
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
		}
	end

	return profile
end

local function syncLobbyCoinsAttribute(player: Player, profile: PlayerProfile)
	if player.Parent == Players then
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
	if not useMemoryFallback and dataStore then
		local store = dataStore
		local ok, result = pcall(function()
			return store:GetAsync("player_" .. tostring(userId))
		end)
		if ok then
			loadedRaw = result
		elseif RunService:IsStudio() then
			useMemoryFallback = true
			logFallbackOnce()
			loadedRaw = memoryStore[userId]
		end
	elseif useMemoryFallback then
		loadedRaw = memoryStore[userId]
	end

	local profile = sanitizeProfile(loadedRaw)
	profiles[userId] = profile
	dirty[userId] = false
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
	if statKey == "kills" then
		profile.stats.kills = math.min(Config.MaxCoins, profile.stats.kills + step)
	elseif statKey == "deaths" then
		profile.stats.deaths = math.min(Config.MaxCoins, profile.stats.deaths + step)
	elseif statKey == "correctBans" then
		profile.stats.correctBans = math.min(Config.MaxCoins, profile.stats.correctBans + step)
	elseif statKey == "undetectedStreaks" then
		profile.stats.undetectedStreaks = math.min(Config.MaxCoins, profile.stats.undetectedStreaks + step)
	elseif statKey == "falseBansSurvived" then
		profile.stats.falseBansSurvived = math.min(Config.MaxCoins, profile.stats.falseBansSurvived + step)
	elseif statKey == "timesBanned" then
		profile.stats.timesBanned = math.min(Config.MaxCoins, profile.stats.timesBanned + step)
	else
		return
	end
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
	dirty[player.UserId] = true
end

function DataManager.SavePlayer(player: Player)
	local userId = player.UserId
	local profile = profiles[userId]
	if not profile then
		return
	end
	if useMemoryFallback or not dataStore then
		memoryStore[userId] = cloneProfile(profile)
		dirty[userId] = false
		return
	end
	if not dirty[userId] then
		return
	end
	local snapshot = cloneProfile(profile)
	local store = dataStore
	local ok = pcall(function()
		store:SetAsync("player_" .. tostring(userId), snapshot)
	end)
	if ok then
		dirty[userId] = false
	elseif RunService:IsStudio() then
		useMemoryFallback = true
		logFallbackOnce()
		memoryStore[userId] = snapshot
		dirty[userId] = false
	end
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
		else
			useMemoryFallback = true
			logFallbackOnce()
		end
	end

	Players.PlayerAdded:Connect(function(player: Player)
		loadProfile(player)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		DataManager.SavePlayer(player)
		profiles[player.UserId] = nil
		dirty[player.UserId] = nil
	end)
	for _, player in Players:GetPlayers() do
		loadProfile(player)
	end

	game:BindToClose(function()
		for _, player in Players:GetPlayers() do
			DataManager.SavePlayer(player)
		end
	end)
end

return DataManager
