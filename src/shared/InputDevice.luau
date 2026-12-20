--!strict

local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

export type DeviceKind = "KeyboardMouse" | "Touch" | "Gamepad"

local PROMPTS: { [string]: { KeyboardMouse: string, Touch: string, Gamepad: string } } = table.freeze({
	Fire = table.freeze({ KeyboardMouse = "LMB", Touch = "TAP FIRE", Gamepad = "RT" }),
	Reload = table.freeze({ KeyboardMouse = "R", Touch = "RELOAD", Gamepad = "X" }),
	Buy = table.freeze({ KeyboardMouse = "B", Touch = "BUY", Gamepad = "Y" }),
	Executor = table.freeze({ KeyboardMouse = "RSHIFT", Touch = "EXEC", Gamepad = "LB" }),
	Cosmetics = table.freeze({ KeyboardMouse = "C", Touch = "SHOP", Gamepad = "X" }),
	Settings = table.freeze({ KeyboardMouse = "O", Touch = "SET", Gamepad = "DPadUp" }),
	Flag = table.freeze({ KeyboardMouse = "F", Touch = "FLAG", Gamepad = "DPadDown" }),
	Scoreboard = table.freeze({ KeyboardMouse = "TAB", Touch = "STATS", Gamepad = "VIEW" }),
	Close = table.freeze({ KeyboardMouse = "ESC", Touch = "CLOSE", Gamepad = "B" }),
	SlowMo = table.freeze({ KeyboardMouse = "1", Touch = "0.5x", Gamepad = "X" }),
	XRay = table.freeze({ KeyboardMouse = "2", Touch = "X-RAY", Gamepad = "Y" }),
	Restart = table.freeze({ KeyboardMouse = "3", Touch = "RESTART", Gamepad = "RB" }),
	Ability1 = table.freeze({ KeyboardMouse = "Q", Touch = "ACT 1", Gamepad = "LT" }),
	Ability2 = table.freeze({ KeyboardMouse = "E", Touch = "ACT 2", Gamepad = "DPadRight" }),
	Utility = table.freeze({ KeyboardMouse = "G", Touch = "JAM", Gamepad = "RB" }),
})

local function classifyInputType(inputType: Enum.UserInputType): DeviceKind?
	if inputType == Enum.UserInputType.Touch then
		return "Touch"
	elseif
		inputType == Enum.UserInputType.Gamepad1
		or inputType == Enum.UserInputType.Gamepad2
		or inputType == Enum.UserInputType.Gamepad3
		or inputType == Enum.UserInputType.Gamepad4
		or inputType == Enum.UserInputType.Gamepad5
		or inputType == Enum.UserInputType.Gamepad6
		or inputType == Enum.UserInputType.Gamepad7
		or inputType == Enum.UserInputType.Gamepad8
	then
		return "Gamepad"
	elseif
		inputType == Enum.UserInputType.Keyboard
		or inputType == Enum.UserInputType.MouseButton1
		or inputType == Enum.UserInputType.MouseButton2
		or inputType == Enum.UserInputType.MouseButton3
		or inputType == Enum.UserInputType.MouseWheel
		or inputType == Enum.UserInputType.MouseMovement
	then
		return "KeyboardMouse"
	end
	return nil
end

local currentDevice: DeviceKind = "KeyboardMouse"
local listeners: { [(DeviceKind) -> ()]: boolean } = {}
local initialized = false

local function detectInitialDevice(): DeviceKind
	local last = classifyInputType(UserInputService:GetLastInputType())
	if last then
		return last
	end
	if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		return "Touch"
	end
	if UserInputService.GamepadEnabled and not UserInputService.KeyboardEnabled then
		return "Gamepad"
	end
	return "KeyboardMouse"
end

local function ensureInitialized()
	if initialized or not RunService:IsClient() then
		return
	end
	initialized = true
	currentDevice = detectInitialDevice()
	UserInputService.LastInputTypeChanged:Connect(function(inputType: Enum.UserInputType)
		local nextDevice = classifyInputType(inputType)
		if nextDevice and nextDevice ~= currentDevice then
			currentDevice = nextDevice
			for callback in listeners do
				task.spawn(callback, nextDevice)
			end
		end
	end)
end

local function getDevice(): DeviceKind
	ensureInitialized()
	return currentDevice
end

local function onDeviceChanged(callback: (DeviceKind) -> ()): () -> ()
	ensureInitialized()
	listeners[callback] = true
	return function()
		listeners[callback] = nil
	end
end

local function bindGamepad(action: InputAction, keyCode: Enum.KeyCode): InputBinding
	local binding = Instance.new("InputBinding")
	binding.KeyCode = keyCode
	binding.Parent = action
	return binding
end

local function getPrompt(actionName: string): string
	local entry = PROMPTS[actionName]
	if not entry then
		return actionName
	end
	local device = getDevice()
	return entry[device]
end

return table.freeze({
	GetDevice = getDevice,
	OnDeviceChanged = onDeviceChanged,
	BindGamepad = bindGamepad,
	GetPrompt = getPrompt,
})
