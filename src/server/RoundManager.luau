--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local CheatManager = require(script.Parent.CheatManager)
local TribunalManager = require(script.Parent.TribunalManager)
type Phase = Config.Phase

local RoundManager = {}
local started = false

local function runPhase(state: Folder, phase: Phase)
	local duration = Config.PhaseDurations[phase]
	local deadline = time() + duration
	state:SetAttribute("RemainingTime", duration)
	state:SetAttribute("Phase", phase)
	print(string.format("[RoundManager] %s (%ds)", phase, duration))

	local remaining = duration
	while remaining > 0 do
		task.wait(math.min(0.1, remaining))
		local nextRemaining = math.max(0, math.ceil(deadline - time()))
		if nextRemaining ~= remaining then
			remaining = nextRemaining
			state:SetAttribute("RemainingTime", remaining)
		end
	end
end

function RoundManager.Start()
	if started then
		return
	end
	started = true

	local state = Instance.new("Folder")
	state.Name = "RoundState"
	state:SetAttribute("Phase", Config.PhaseOrder[1])
	state:SetAttribute("RemainingTime", Config.PhaseDurations[Config.PhaseOrder[1]])
	state.Parent = ReplicatedStorage

	task.spawn(function()
		while true do
			for _, phase in Config.PhaseOrder do
				if phase == "Tribunal" then
					if TribunalManager.ShouldRunTribunal() then
						state:SetAttribute("Phase", "Tribunal")
						TribunalManager.RunTribunal(state)
					else
						print("[RoundManager] Tribunal skipped (0 suspects flagged)")
						CheatManager.OnRoundResolved(nil, nil)
					end
				else
					runPhase(state, phase)
				end
			end
		end
	end)
end

return RoundManager
