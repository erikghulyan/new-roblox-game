--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local PointsManager = {}
local started = false

local function initializePlayer(player: Player)
	local leaderstats = player:FindFirstChild("leaderstats")
	if not leaderstats then
		leaderstats = Instance.new("Folder")
		leaderstats.Name = "leaderstats"
		leaderstats.Parent = player
	end

	if not leaderstats:FindFirstChild("Points") then
		local points = Instance.new("IntValue")
		points.Name = "Points"
		points.Value = Config.StartingPoints
		points.Parent = leaderstats
	end
end

local function getPoints(player: Player): IntValue?
	if typeof(player) ~= "Instance" or not player:IsA("Player") or player.Parent ~= Players then
		return nil
	end
	local leaderstats = player:FindFirstChild("leaderstats")
	local points = if leaderstats then leaderstats:FindFirstChild("Points") else nil
	if points and points:IsA("IntValue") and points.Value >= 0 and points.Value <= Config.MaxPoints then
		return points
	end
	return nil
end

local function isValidAmount(amount: number): boolean
	return typeof(amount) == "number" and amount > 0 and amount <= Config.MaxPoints and amount % 1 == 0
end

function PointsManager.GetPoints(player: Player): number
	local points = getPoints(player)
	return if points then points.Value else 0
end

function PointsManager.ResetAllMatchCash()
	for _, player in Players:GetPlayers() do
		initializePlayer(player)
		local leaderstats = player:FindFirstChild("leaderstats")
		local points = if leaderstats then leaderstats:FindFirstChild("Points") else nil
		if points and points:IsA("IntValue") then
			points.Value = Config.StartingPoints
		end
	end
end

function PointsManager.AddPoints(player: Player, amount: number): boolean
	local points = getPoints(player)
	if not points or not isValidAmount(amount) or amount > Config.MaxPoints - points.Value then
		return false
	end
	points.Value += amount
	return true
end

function PointsManager.DeductPoints(player: Player, amount: number): boolean
	local points = getPoints(player)
	if not points or not isValidAmount(amount) or amount > points.Value then
		return false
	end
	points.Value -= amount
	return true
end

function PointsManager.Start()
	if started then
		return
	end
	started = true
	Players.PlayerAdded:Connect(initializePlayer)
	for _, player in Players:GetPlayers() do
		initializePlayer(player)
	end
end

return PointsManager
