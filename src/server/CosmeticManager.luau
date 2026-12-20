--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CosmeticsConfig = require(ReplicatedStorage.Shared.CosmeticsConfig)
local DataManager = require(script.Parent.DataManager)

type CosmeticCategory = CosmeticsConfig.CosmeticCategory
type CosmeticCatalogEntry = CosmeticsConfig.CosmeticCatalogEntry
type CosmeticsSnapshot = CosmeticsConfig.CosmeticsSnapshot
type BanHammerStyle = CosmeticsConfig.BanHammerStyle
type BanEffectStyle = CosmeticsConfig.BanEffectStyle

local CosmeticManager = {}
local started = false
local states: { [Player]: CosmeticsSnapshot } = {}

local function emptySnapshot(): CosmeticsSnapshot
	return {
		revision = 0,
		owned = {},
		equipped = {},
		progress = {},
	}
end

local function cloneSnapshot(state: CosmeticsSnapshot): CosmeticsSnapshot
	local ownedCopy: { [string]: { [string]: boolean } } = {}
	for category, items in state.owned do
		ownedCopy[category] = table.clone(items)
	end
	return {
		revision = state.revision,
		owned = ownedCopy,
		equipped = table.clone(state.equipped),
		progress = table.clone(state.progress),
	}
end

local function createDefaultState(): CosmeticsSnapshot
	local owned: { [string]: { [string]: boolean } } = {}
	local equipped: { [string]: string } = {}

	for _, category in CosmeticsConfig.CategoryOrder do
		local categoryOwned: { [string]: boolean } = {}
		local defaultId = CosmeticsConfig.DefaultIds[category]
		categoryOwned[defaultId] = true
		for _, entry in CosmeticsConfig.ItemsByCategory[category] do
			if entry.cost == 0 and entry.achievementId == nil then
				categoryOwned[entry.id] = true
			end
		end
		owned[category] = categoryOwned
		equipped[category] = defaultId
	end

	return {
		revision = 0,
		owned = owned,
		equipped = equipped,
		progress = {},
	}
end

local function syncPlayerAttributes(player: Player, state: CosmeticsSnapshot)
	for _, category in CosmeticsConfig.CategoryOrder do
		local attrName = CosmeticsConfig.AttributeNames[category]
		local equippedId = state.equipped[category] or CosmeticsConfig.DefaultIds[category]
		player:SetAttribute(attrName, equippedId)
	end
end

local function ensurePlayerState(player: Player): CosmeticsSnapshot
	local existing = states[player]
	local state = existing or createDefaultState()
	local profile = DataManager.GetProfile(player)
	local changed = false
	local stats = profile.stats
	local progress = {
		kills = stats.kills,
		deaths = stats.deaths,
		correctBans = stats.correctBans,
		undetectedStreaks = stats.undetectedStreaks,
		bestUndetectedStreak = stats.bestUndetectedStreak,
		falseBansSurvived = stats.falseBansSurvived,
		timesBanned = stats.timesBanned,
		completedMatches = stats.completedMatches,
		legitRounds = stats.legitRounds,
	}
	for key, value in progress do
		if state.progress[key] ~= value then
			state.progress[key] = value
			changed = true
		end
	end
	for _, category in CosmeticsConfig.CategoryOrder do
		local catalog = CosmeticsConfig.ItemsByCategoryAndId[category]
		local profileOwned = profile.unlockedCosmetics[category]
		if profileOwned then
			for itemId, flag in profileOwned do
				if typeof(itemId) == "string" and flag == true and catalog[itemId] ~= nil then
					if not state.owned[category][itemId] then
						state.owned[category][itemId] = true
						changed = true
					end
				end
			end
		end
	end
	for _, category in CosmeticsConfig.CategoryOrder do
		local eqId = profile.equippedCosmetics[category]
		if typeof(eqId) == "string" and state.owned[category][eqId] == true then
			state.equipped[category] = eqId
		end
	end

	if changed then
		state.revision += 1
	end
	states[player] = state
	syncPlayerAttributes(player, state)
	return state
end

local function isConnectedPlayer(player: unknown): boolean
	return typeof(player) == "Instance" and player:IsA("Player") and player.Parent == Players
end

local function resolveCategoryAndItem(category: unknown, itemId: unknown): (CosmeticCategory?, CosmeticCatalogEntry?)
	if typeof(category) ~= "string" or typeof(itemId) ~= "string" then
		return nil, nil
	end

	local validCategory: CosmeticCategory? = nil
	for _, candidate in CosmeticsConfig.CategoryOrder do
		if candidate == category then
			validCategory = candidate
			break
		end
	end
	if not validCategory then
		return nil, nil
	end

	local item = CosmeticsConfig.ItemsByCategoryAndId[validCategory][itemId]
	if not item then
		return nil, nil
	end

	return validCategory, item
end

function CosmeticManager.GetEquipped(player: Player): { banHammer: string, banEffect: string, executorTheme: string }
	local defaultBanHammer = CosmeticsConfig.DefaultIds.banHammer
	local defaultBanEffect = CosmeticsConfig.DefaultIds.banEffect
	local defaultExecutorTheme = CosmeticsConfig.DefaultIds.executorTheme

	if not isConnectedPlayer(player) then
		return {
			banHammer = defaultBanHammer,
			banEffect = defaultBanEffect,
			executorTheme = defaultExecutorTheme,
		}
	end

	local state = ensurePlayerState(player)
	return {
		banHammer = state.equipped.banHammer or defaultBanHammer,
		banEffect = state.equipped.banEffect or defaultBanEffect,
		executorTheme = state.equipped.executorTheme or defaultExecutorTheme,
	}
end

function CosmeticManager.GetBanHammerStyle(playerOrId: (Player | string)?): BanHammerStyle
	local defaultStyle = CosmeticsConfig.BanHammersById[CosmeticsConfig.DefaultIds.banHammer]

	if typeof(playerOrId) == "string" then
		return CosmeticsConfig.BanHammersById[playerOrId] or defaultStyle
	end

	if isConnectedPlayer(playerOrId) then
		local equipped = CosmeticManager.GetEquipped(playerOrId :: Player)
		return CosmeticsConfig.BanHammersById[equipped.banHammer] or defaultStyle
	end

	return defaultStyle
end

function CosmeticManager.GetBanEffectStyle(playerOrId: (Player | string)?): BanEffectStyle
	local defaultStyle = CosmeticsConfig.BanEffectsById[CosmeticsConfig.DefaultIds.banEffect]

	if typeof(playerOrId) == "string" then
		return CosmeticsConfig.BanEffectsById[playerOrId] or defaultStyle
	end

	if isConnectedPlayer(playerOrId) then
		local equipped = CosmeticManager.GetEquipped(playerOrId :: Player)
		return CosmeticsConfig.BanEffectsById[equipped.banEffect] or defaultStyle
	end

	return defaultStyle
end

function CosmeticManager.Start()
	if started then
		return
	end
	started = true

	local remoteFolder = Instance.new("Folder")
	remoteFolder.Name = "CosmeticRemotes"

	local purchaseRemote = Instance.new("RemoteFunction")
	purchaseRemote.Name = "PurchaseCosmetic"
	purchaseRemote.Parent = remoteFolder

	local equipRemote = Instance.new("RemoteFunction")
	equipRemote.Name = "EquipCosmetic"
	equipRemote.Parent = remoteFolder

	local getRemote = Instance.new("RemoteFunction")
	getRemote.Name = "GetCosmetics"
	getRemote.Parent = remoteFolder

	local changedRemote = Instance.new("RemoteEvent")
	changedRemote.Name = "CosmeticsChanged"
	changedRemote.Parent = remoteFolder

	Players.PlayerAdded:Connect(function(player: Player)
		ensurePlayerState(player)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		states[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		ensurePlayerState(player)
	end

	local roundState = ReplicatedStorage:FindFirstChild("RoundState") or ReplicatedStorage:WaitForChild("RoundState")

	purchaseRemote.OnServerInvoke = function(
		player: Player,
		category: unknown,
		itemId: unknown
	): (boolean, string, CosmeticsSnapshot)
		if not isConnectedPlayer(player) then
			return false, "Player unavailable.", emptySnapshot()
		end

		local state = ensurePlayerState(player)
		if not DataManager.IsAvailable(player) then
			return false, "Profile store unavailable. Try rejoining later.", cloneSnapshot(state)
		end
		if roundState:GetAttribute("Phase") ~= "Intermission" then
			return false, "Cosmetic Shop is only open during Intermission.", cloneSnapshot(state)
		end

		local validCategory, item = resolveCategoryAndItem(category, itemId)
		if not validCategory or not item then
			return false, "Unknown cosmetic item.", cloneSnapshot(state)
		end

		if item.achievementId then
			return false, "Earn the achievement to unlock this title.", cloneSnapshot(state)
		end
		if state.owned[validCategory][item.id] == true then
			return false, "Cosmetic already owned.", cloneSnapshot(state)
		end

		if item.cost > 0 then
			if not DataManager.DeductLobbyCoins(player, item.cost) then
				return false, "Insufficient Lobby Coins.", cloneSnapshot(state)
			end
		end

		state.owned[validCategory][item.id] = true
		state.equipped[validCategory] = item.id
		state.revision += 1
		DataManager.SetCosmetics(player, state.owned, state.equipped)
		syncPlayerAttributes(player, state)

		local snap = cloneSnapshot(state)
		changedRemote:FireClient(player, snap)
		return true, item.displayName .. " unlocked and equipped.", snap
	end

	equipRemote.OnServerInvoke = function(
		player: Player,
		category: unknown,
		itemId: unknown
	): (boolean, string, CosmeticsSnapshot)
		if not isConnectedPlayer(player) then
			return false, "Player unavailable.", emptySnapshot()
		end

		local state = ensurePlayerState(player)
		if not DataManager.IsAvailable(player) then
			return false, "Profile store unavailable. Try rejoining later.", cloneSnapshot(state)
		end
		local phase = roundState:GetAttribute("Phase")
		if phase ~= "Intermission" and phase ~= "Prep" then
			return false, "Cannot change cosmetics during active round.", cloneSnapshot(state)
		end

		local validCategory, item = resolveCategoryAndItem(category, itemId)
		if not validCategory or not item then
			return false, "Unknown cosmetic item.", cloneSnapshot(state)
		end

		if state.owned[validCategory][item.id] ~= true then
			if item.cost == 0 and item.achievementId == nil then
				state.owned[validCategory][item.id] = true
			else
				return false, "Cosmetic not owned.", cloneSnapshot(state)
			end
		end

		state.equipped[validCategory] = item.id
		state.revision += 1
		DataManager.SetCosmetics(player, state.owned, state.equipped)
		syncPlayerAttributes(player, state)

		local snap = cloneSnapshot(state)
		changedRemote:FireClient(player, snap)
		return true, item.displayName .. " equipped.", snap
	end

	getRemote.OnServerInvoke = function(player: Player): CosmeticsSnapshot
		if not isConnectedPlayer(player) then
			return emptySnapshot()
		end
		return cloneSnapshot(ensurePlayerState(player))
	end

	remoteFolder.Parent = ReplicatedStorage
end

return CosmeticManager
