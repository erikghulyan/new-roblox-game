--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
local roundState = ReplicatedStorage:WaitForChild("RoundState")

local gui = Instance.new("ScreenGui")
gui.Name = "RoundHUD"
gui.ResetOnSpawn = false

local panel = Instance.new("Frame")
panel.Name = "RoundPanel"
panel.AnchorPoint = Vector2.new(0.5, 0)
panel.Position = UDim2.new(0.5, 0, 0, 12)
panel.Size = UDim2.fromOffset(220, 78)
panel.BackgroundColor3 = Color3.fromRGB(18, 21, 27)
panel.BackgroundTransparency = 0.12
panel.BorderSizePixel = 0
panel.Parent = gui

local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 8)
corner.Parent = panel

local phaseLabel = Instance.new("TextLabel")
phaseLabel.Name = "Phase"
phaseLabel.Size = UDim2.new(1, 0, 0, 30)
phaseLabel.Position = UDim2.fromOffset(0, 4)
phaseLabel.BackgroundTransparency = 1
phaseLabel.Font = Enum.Font.GothamBold
phaseLabel.TextColor3 = Color3.fromRGB(218, 224, 234)
phaseLabel.TextSize = 16
phaseLabel.Parent = panel

local timerLabel = Instance.new("TextLabel")
timerLabel.Name = "Countdown"
timerLabel.Size = UDim2.new(1, 0, 0, 38)
timerLabel.Position = UDim2.fromOffset(0, 30)
timerLabel.BackgroundTransparency = 1
timerLabel.Font = Enum.Font.GothamBold
timerLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
timerLabel.TextSize = 30
timerLabel.Parent = panel

local function updateHud()
	local phase = roundState:GetAttribute("Phase")
	local remaining = roundState:GetAttribute("RemainingTime")
	phaseLabel.Text = if typeof(phase) == "string" then phase else "Waiting"
	if typeof(remaining) == "number" then
		local seconds = math.max(0, math.floor(remaining))
		timerLabel.Text = string.format("%02d:%02d", math.floor(seconds / 60), seconds % 60)
	else
		timerLabel.Text = "--:--"
	end
end

roundState:GetAttributeChangedSignal("Phase"):Connect(updateHud)
roundState:GetAttributeChangedSignal("RemainingTime"):Connect(updateHud)
updateHud()
gui.Parent = playerGui
