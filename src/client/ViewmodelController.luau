--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CosmeticsConfig = require(ReplicatedStorage.Shared.CosmeticsConfig)

type PartEntry = {
	part: BasePart,
	offset: CFrame,
}

type KickSpec = {
	zKick: number,
	pitchDeg: number,
	fovPunch: number,
	rollDeg: number,
	baseOffset: CFrame,
	muzzleOffset: CFrame,
	muzzleFlashSize: Vector3,
}

local MUZZLE_FLASH_DURATION = 0.045

local KICK_SPECS: { [string]: KickSpec } = table.freeze({
	pistol = table.freeze({
		zKick = 0.16,
		pitchDeg = 9.0,
		fovPunch = 1.6,
		rollDeg = 0.45,
		baseOffset = CFrame.new(0.76, -0.68, -1.32),
		muzzleOffset = CFrame.new(0, 0.12, -0.92),
		muzzleFlashSize = Vector3.new(0.26, 0.26, 0.36),
	}),
	smg = table.freeze({
		zKick = 0.11,
		pitchDeg = 5.5,
		fovPunch = 1.15,
		rollDeg = 0.35,
		baseOffset = CFrame.new(0.84, -0.72, -1.44),
		muzzleOffset = CFrame.new(0, 0.12, -1.36),
		muzzleFlashSize = Vector3.new(0.24, 0.24, 0.34),
	}),
	rifle = table.freeze({
		zKick = 0.15,
		pitchDeg = 7.5,
		fovPunch = 2.0,
		rollDeg = 0.55,
		baseOffset = CFrame.new(0.88, -0.76, -1.56),
		muzzleOffset = CFrame.new(0, 0.14, -2.46),
		muzzleFlashSize = Vector3.new(0.32, 0.32, 0.48),
	}),
	sniper = table.freeze({
		zKick = 0.28,
		pitchDeg = 12.5,
		fovPunch = 4.2,
		rollDeg = 0.9,
		baseOffset = CFrame.new(0.92, -0.78, -1.72),
		muzzleOffset = CFrame.new(0, 0.13, -3.38),
		muzzleFlashSize = Vector3.new(0.42, 0.42, 0.68),
	}),
})

local DEFAULT_KICK_SPEC: KickSpec = KICK_SPECS.pistol

local ViewmodelController = {}

local activeModel: Model? = nil
local activeCamera: Camera? = nil
local activeWeaponKey: string? = nil
local activeFinishKey: string? = nil
local activeParts: { PartEntry } = {}
local muzzleFlashPart: BasePart? = nil

local bobPhase = 0
local breathPhase = 0
local smoothedSpeed = 0

local recoilZ = 0
local recoilPitchRad = 0
local reloadBlend = 0

local fovPunch = 0
local rollPunchRad = 0
local rollSign = 1
local reducedMotionActive = false

local muzzleFlashTimer = 0
local muzzleFlashPending = false
local muzzleFlashRollRad = 0
local muzzleFlashScale = 1
local muzzleFlashBaseSize = DEFAULT_KICK_SPEC.muzzleFlashSize

local function isFinite(n: number): boolean
	return n == n and math.abs(n) < math.huge
end

local function normalizeWeaponKey(weaponKey: string): string
	if KICK_SPECS[weaponKey] then
		return weaponKey
	end
	return "pistol"
end

local function makePart(
	model: Model,
	entries: { PartEntry },
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?
)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material
	if shape then
		part.Shape = shape
	end
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = model
	table.insert(entries, {
		part = part,
		offset = offset,
	})
end

local function buildWeaponModel(
	weaponKey: string,
	camera: Camera,
	finish: CosmeticsConfig.WeaponFinish
): (Model, { PartEntry }, BasePart)
	local model = Instance.new("Model")
	model.Name = "FPViewmodel"
	local entries: { PartEntry } = {}

	local slateDark = finish.primary
	local slateMid = finish.secondary
	local gunmetal = finish.metal
	local accentGold = finish.accent
	local steel = Color3.fromRGB(145, 158, 176)

	if weaponKey == "pistol" then
		-- Compact dark slate slide + grip + small gold accent sight
		makePart(
			model,
			entries,
			"Slide",
			Vector3.new(0.24, 0.24, 1.05),
			CFrame.new(0, 0.14, -0.18),
			slateMid,
			Enum.Material.Metal
		)
		makePart(
			model,
			entries,
			"Frame",
			Vector3.new(0.2, 0.14, 0.92),
			CFrame.new(0, 0.0, -0.14),
			slateDark,
			Enum.Material.SmoothPlastic
		)
		makePart(
			model,
			entries,
			"Grip",
			Vector3.new(0.18, 0.56, 0.28),
			CFrame.new(0, -0.26, 0.22) * CFrame.Angles(math.rad(-18), 0, 0),
			slateDark,
			Enum.Material.SmoothPlastic
		)
		makePart(
			model,
			entries,
			"BarrelTip",
			Vector3.new(0.12, 0.12, 0.14),
			CFrame.new(0, 0.12, -0.74),
			gunmetal,
			Enum.Material.Metal
		)
		makePart(
			model,
			entries,
			"FrontSight",
			Vector3.new(0.06, 0.06, 0.08),
			CFrame.new(0, 0.29, -0.62),
			accentGold,
			Enum.Material.Neon
		)
		makePart(
			model,
			entries,
			"RearSightL",
			Vector3.new(0.04, 0.05, 0.06),
			CFrame.new(-0.07, 0.29, 0.24),
			accentGold,
			Enum.Material.Neon
		)
		makePart(
			model,
			entries,
			"RearSightR",
			Vector3.new(0.04, 0.05, 0.06),
			CFrame.new(0.07, 0.29, 0.24),
			accentGold,
			Enum.Material.Neon
		)
	elseif weaponKey == "smg" then
		-- Compact tactical receiver + short barrel + angled foregrip + mag
		makePart(
			model,
			entries,
			"Receiver",
			Vector3.new(0.26, 0.3, 1.2),
			CFrame.new(0, 0.08, -0.12),
			slateDark,
			Enum.Material.SmoothPlastic
		)
		makePart(
			model,
			entries,
			"UpperShroud",
			Vector3.new(0.22, 0.14, 1.15),
			CFrame.new(0, 0.25, -0.16),
			slateMid,
			Enum.Material.Metal
		)
		makePart(
			model,
			entries,
			"ShortBarrel",
			Vector3.new(0.55, 0.12, 0.12),
			CFrame.new(0, 0.12, -0.96) * CFrame.Angles(0, math.rad(90), 0),
			gunmetal,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
		makePart(
			model,
			entries,
			"Grip",
			Vector3.new(0.18, 0.5, 0.24),
			CFrame.new(0, -0.22, 0.32) * CFrame.Angles(math.rad(-14), 0, 0),
			slateDark,
			Enum.Material.SmoothPlastic
		)
		makePart(
			model,
			entries,
			"Magazine",
			Vector3.new(0.13, 0.62, 0.2),
			CFrame.new(0, -0.32, -0.24) * CFrame.Angles(math.rad(10), 0, 0),
			gunmetal,
			Enum.Material.Metal
		)
		makePart(
			model,
			entries,
			"Foregrip",
			Vector3.new(0.12, 0.3, 0.16),
			CFrame.new(0, -0.18, -0.62) * CFrame.Angles(math.rad(-32), 0, 0),
			slateMid,
			Enum.Material.SmoothPlastic
		)
		makePart(
			model,
			entries,
			"HoloAccent",
			Vector3.new(0.08, 0.04, 0.1),
			CFrame.new(0, 0.34, -0.12),
			Color3.fromRGB(86, 194, 255),
			Enum.Material.Neon
		)
	elseif weaponKey == "rifle" then
		-- Full receiver + long barrel + magazine + stock + top rail
		makePart(
			model,
			entries,
			"Receiver",
			Vector3.new(0.24, 0.32, 1.5),
			CFrame.new(0, 0.08, -0.14),
			slateDark,
			Enum.Material.SmoothPlastic
		)
		makePart(
			model,
			entries,
			"Handguard",
			Vector3.new(0.26, 0.24, 0.92),
			CFrame.new(0, 0.1, -1.06),
			slateMid,
			Enum.Material.Metal
		)
		makePart(
			model,
			entries,
			"Barrel",
			Vector3.new(0.95, 0.1, 0.1),
			CFrame.new(0, 0.14, -1.85) * CFrame.Angles(0, math.rad(90), 0),
			gunmetal,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
		makePart(
			model,
			entries,
			"Stock",
			Vector3.new(0.2, 0.32, 0.72),
			CFrame.new(0, 0.02, 0.9),
			slateDark,
			Enum.Material.SmoothPlastic
		)
		makePart(
			model,
			entries,
			"TopRail",
			Vector3.new(0.12, 0.06, 1.85),
			CFrame.new(0, 0.27, -0.34),
			steel,
			Enum.Material.Metal
		)
		makePart(
			model,
			entries,
			"Magazine",
			Vector3.new(0.14, 0.64, 0.28),
			CFrame.new(0, -0.32, -0.4) * CFrame.Angles(math.rad(14), 0, 0),
			gunmetal,
			Enum.Material.Metal
		)
		makePart(
			model,
			entries,
			"Grip",
			Vector3.new(0.17, 0.48, 0.24),
			CFrame.new(0, -0.24, 0.36) * CFrame.Angles(math.rad(-18), 0, 0),
			slateDark,
			Enum.Material.SmoothPlastic
		)
		makePart(
			model,
			entries,
			"SightGlow",
			Vector3.new(0.05, 0.05, 0.08),
			CFrame.new(0, 0.32, -0.95),
			accentGold,
			Enum.Material.Neon
		)
	elseif weaponKey == "sniper" then
		-- Long sleek chassis + extended barrel + scope cylinder + bolt accent
		makePart(
			model,
			entries,
			"Chassis",
			Vector3.new(0.24, 0.26, 2.05),
			CFrame.new(0, 0.04, -0.18),
			slateDark,
			Enum.Material.SmoothPlastic
		)
		makePart(
			model,
			entries,
			"Forend",
			Vector3.new(0.2, 0.16, 1.15),
			CFrame.new(0, 0.04, -1.45),
			slateMid,
			Enum.Material.Metal
		)
		makePart(
			model,
			entries,
			"ExtendedBarrel",
			Vector3.new(1.7, 0.09, 0.09),
			CFrame.new(0, 0.13, -2.25) * CFrame.Angles(0, math.rad(90), 0),
			gunmetal,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
		makePart(
			model,
			entries,
			"MuzzleBrake",
			Vector3.new(0.16, 0.16, 0.24),
			CFrame.new(0, 0.13, -3.1),
			slateMid,
			Enum.Material.Metal
		)
		makePart(
			model,
			entries,
			"ScopeMountF",
			Vector3.new(0.1, 0.18, 0.12),
			CFrame.new(0, 0.24, -0.78),
			gunmetal,
			Enum.Material.Metal
		)
		makePart(
			model,
			entries,
			"ScopeMountR",
			Vector3.new(0.1, 0.18, 0.12),
			CFrame.new(0, 0.24, -0.12),
			gunmetal,
			Enum.Material.Metal
		)
		makePart(
			model,
			entries,
			"ScopeTube",
			Vector3.new(1.32, 0.22, 0.22),
			CFrame.new(0, 0.36, -0.45) * CFrame.Angles(0, math.rad(90), 0),
			slateDark,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
		makePart(
			model,
			entries,
			"ScopeLens",
			Vector3.new(0.06, 0.18, 0.18),
			CFrame.new(0, 0.36, -1.11) * CFrame.Angles(0, math.rad(90), 0),
			Color3.fromRGB(255, 92, 106),
			Enum.Material.Neon,
			Enum.PartType.Cylinder
		)
		makePart(
			model,
			entries,
			"BoltHandle",
			Vector3.new(0.24, 0.06, 0.06),
			CFrame.new(-0.18, 0.14, 0.22) * CFrame.Angles(0, 0, math.rad(-22)),
			steel,
			Enum.Material.Metal
		)
		makePart(
			model,
			entries,
			"BoltKnob",
			Vector3.new(0.11, 0.11, 0.11),
			CFrame.new(-0.28, 0.1, 0.22),
			accentGold,
			Enum.Material.Neon,
			Enum.PartType.Ball
		)
		makePart(
			model,
			entries,
			"Stock",
			Vector3.new(0.18, 0.3, 0.8),
			CFrame.new(0, -0.02, 1.1),
			slateDark,
			Enum.Material.SmoothPlastic
		)
	end

	local flashSpec = KICK_SPECS[weaponKey] or DEFAULT_KICK_SPEC
	local flash = Instance.new("Part")
	flash.Name = "MuzzleFlash"
	flash.Size = flashSpec.muzzleFlashSize
	flash.Shape = Enum.PartType.Ball
	flash.Color = Color3.fromRGB(255, 232, 168)
	flash.Material = Enum.Material.Neon
	flash.Transparency = 1
	flash.Anchored = true
	flash.CanCollide = false
	flash.CanTouch = false
	flash.CanQuery = false
	flash.CastShadow = false
	flash.TopSurface = Enum.SurfaceType.Smooth
	flash.BottomSurface = Enum.SurfaceType.Smooth
	flash.Parent = model

	model.Parent = camera
	return model, entries, flash
end

function ViewmodelController.Destroy()
	muzzleFlashTimer = 0
	muzzleFlashPending = false
	if muzzleFlashPart then
		if muzzleFlashPart.Parent then
			muzzleFlashPart:Destroy()
		end
		muzzleFlashPart = nil
	end
	if activeModel then
		activeModel:Destroy()
		activeModel = nil
	end
	activeCamera = nil
	activeWeaponKey = nil
	activeFinishKey = nil
	table.clear(activeParts)
end

function ViewmodelController.TriggerFireKick(weaponKey: string)
	local key = normalizeWeaponKey(weaponKey)
	local spec = KICK_SPECS[key] or DEFAULT_KICK_SPEC
	recoilZ = math.min(0.42, recoilZ + spec.zKick)
	recoilPitchRad = math.min(math.rad(18), recoilPitchRad + math.rad(spec.pitchDeg))
	fovPunch = math.min(6.5, fovPunch + spec.fovPunch)
	rollSign = -rollSign
	rollPunchRad = math.clamp(rollPunchRad + math.rad(spec.rollDeg) * rollSign, -math.rad(2.2), math.rad(2.2))

	muzzleFlashTimer = MUZZLE_FLASH_DURATION
	muzzleFlashPending = true
	muzzleFlashRollRad = math.random() * math.pi * 2
	muzzleFlashScale = 0.85 + math.random() * 0.4
	muzzleFlashBaseSize = spec.muzzleFlashSize
end

function ViewmodelController.TriggerHitPunch(isHeadshot: boolean)
	if isHeadshot then
		fovPunch = math.min(7.5, fovPunch + 2.4)
		rollPunchRad = math.clamp(rollPunchRad + math.rad(1.0) * rollSign, -math.rad(2.5), math.rad(2.5))
	else
		fovPunch = math.min(6.5, fovPunch + 0.9)
	end
end

function ViewmodelController.GetFovPunch(): number
	if reducedMotionActive then
		return 0
	end
	return fovPunch
end

function ViewmodelController.GetRollPunch(): number
	if reducedMotionActive then
		return 0
	end
	return rollPunchRad
end

function ViewmodelController.Update(
	dt: number,
	camera: Camera?,
	isVisible: boolean,
	weaponKey: string,
	horizontalSpeed: number,
	isReloading: boolean,
	reducedMotion: boolean?
)
	local clampedDt = if isFinite(dt) then math.clamp(dt, 0, 0.1) else 0
	local safeSpeed = if isFinite(horizontalSpeed) then math.clamp(horizontalSpeed, 0, 48) else 0
	local reduced = reducedMotion == true
	reducedMotionActive = reduced

	-- Always decay kick/punch smoothly even when hidden so re-entry is crisp.
	local recoilDecay = math.exp(-16 * clampedDt)
	recoilZ *= recoilDecay
	recoilPitchRad *= recoilDecay
	if recoilZ < 1e-4 then
		recoilZ = 0
	end
	if math.abs(recoilPitchRad) < 1e-4 then
		recoilPitchRad = 0
	end

	local punchDecay = math.exp(-14 * clampedDt)
	fovPunch *= punchDecay
	rollPunchRad *= punchDecay
	if fovPunch < 1e-3 then
		fovPunch = 0
	end
	if math.abs(rollPunchRad) < 1e-4 then
		rollPunchRad = 0
	end

	local targetReload = if isReloading then 1 else 0
	reloadBlend += (targetReload - reloadBlend) * math.min(1, 10 * clampedDt)

	if not isVisible or not camera then
		if activeModel or muzzleFlashPart then
			ViewmodelController.Destroy()
		end
		muzzleFlashTimer = 0
		muzzleFlashPending = false
		return
	end

	local key = normalizeWeaponKey(weaponKey)
	local finishId = Players.LocalPlayer:GetAttribute(CosmeticsConfig.AttributeNames.weaponFinish)
	local finish = if typeof(finishId) == "string" then CosmeticsConfig.WeaponFinishesById[finishId] else nil
	finish = finish or CosmeticsConfig.WeaponFinishesById[CosmeticsConfig.DefaultIds.weaponFinish]
	if
		not activeModel
		or not activeModel.Parent
		or activeCamera ~= camera
		or activeWeaponKey ~= key
		or activeFinishKey ~= finish.id
	then
		ViewmodelController.Destroy()
		local model, entries, flash = buildWeaponModel(key, camera, finish)
		activeModel = model
		activeCamera = camera
		activeWeaponKey = key
		activeFinishKey = finish.id
		activeParts = entries
		muzzleFlashPart = flash
	end

	-- Smooth walk bob and breathing sway driven by horizontalSpeed
	smoothedSpeed += (safeSpeed - smoothedSpeed) * math.min(1, 10 * clampedDt)
	local moveFactor = math.clamp(smoothedSpeed / 16, 0, 1.4)
	bobPhase += clampedDt * (5.2 + moveFactor * 5.8)
	breathPhase += clampedDt * 1.9

	local motionScale = if reduced then 0.35 else 1
	local bobX = math.cos(bobPhase * 0.5) * 0.032 * moveFactor * motionScale
	local bobY = math.abs(math.sin(bobPhase * 0.5)) * 0.038 * moveFactor * motionScale
	local breathY = math.sin(breathPhase) * 0.011 * (1 - math.min(1, moveFactor * 0.6)) * motionScale
	local breathX = math.cos(breathPhase * 0.5) * 0.008 * (1 - math.min(1, moveFactor * 0.6)) * motionScale

	-- Reload dip animation (-0.38 Y drop + -28 deg roll)
	local reloadDropY = -0.38 * reloadBlend
	local reloadRollRad = math.rad(-28) * reloadBlend

	local spec = KICK_SPECS[key] or DEFAULT_KICK_SPEC
	local animOffset = CFrame.new(bobX + breathX, -bobY + breathY + reloadDropY, recoilZ * motionScale)
		* CFrame.Angles(recoilPitchRad * motionScale, 0, reloadRollRad)
	local rootCFrame = camera.CFrame * spec.baseOffset * animOffset

	for _, entry in activeParts do
		if entry.part.Parent then
			entry.part.CFrame = rootCFrame * entry.offset
		end
	end

	if muzzleFlashPart and muzzleFlashPart.Parent then
		if muzzleFlashPending or muzzleFlashTimer > 0 then
			local alpha = math.clamp(muzzleFlashTimer / MUZZLE_FLASH_DURATION, 0, 1)
			muzzleFlashPart.Transparency = 0.12 + (1 - alpha) * 0.68
			muzzleFlashPart.Size = muzzleFlashBaseSize * muzzleFlashScale * (0.75 + 0.35 * alpha)
			muzzleFlashPart.CFrame = rootCFrame * spec.muzzleOffset * CFrame.Angles(0, 0, muzzleFlashRollRad)
			if muzzleFlashPending then
				muzzleFlashPending = false
			else
				muzzleFlashTimer = math.max(0, muzzleFlashTimer - clampedDt)
			end
		else
			muzzleFlashPart.Transparency = 1
		end
	end
end

return table.freeze({
	Update = ViewmodelController.Update,
	TriggerFireKick = ViewmodelController.TriggerFireKick,
	TriggerHitPunch = ViewmodelController.TriggerHitPunch,
	GetFovPunch = ViewmodelController.GetFovPunch,
	GetRollPunch = ViewmodelController.GetRollPunch,
	Destroy = ViewmodelController.Destroy,
})
