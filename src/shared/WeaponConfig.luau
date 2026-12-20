--!strict

export type WeaponId = "pistol" | "smg" | "rifle" | "sniper"

export type WeaponSpec = {
	id: WeaponId,
	displayName: string,
	cost: number,
	description: string,
	fireRate: number,
	bodyDamage: number,
	headDamage: number,
	range: number,
	magSize: number,
	reloadTime: number,
	automatic: boolean,
	baseSpreadDeg: number,
	moveSpreadDeg: number,
	airSpreadDeg: number,
	recoilKickDeg: number,
	recoilRecoveryDegPerSec: number,
	maxRecoilDeg: number,
	tracerColor: Color3,
}

local pistol: WeaponSpec = table.freeze({
	id = "pistol" :: WeaponId,
	displayName = "Pistol",
	cost = 0,
	description = "Reliable semi-auto sidearm with low movement penalty.",
	fireRate = 0.18,
	bodyDamage = 25,
	headDamage = 55,
	range = 260,
	magSize = 12,
	reloadTime = 1.3,
	automatic = false,
	baseSpreadDeg = 0.25,
	moveSpreadDeg = 1.25,
	airSpreadDeg = 3.5,
	recoilKickDeg = 1.1,
	recoilRecoveryDegPerSec = 9.0,
	maxRecoilDeg = 8.0,
	tracerColor = Color3.fromRGB(255, 224, 130),
})

local smg: WeaponSpec = table.freeze({
	id = "smg" :: WeaponId,
	displayName = "SMG",
	cost = 1200,
	description = "Fast-firing submachine gun built for close-range rushes.",
	fireRate = 0.085,
	bodyDamage = 18,
	headDamage = 36,
	range = 200,
	magSize = 30,
	reloadTime = 1.6,
	automatic = true,
	baseSpreadDeg = 0.50,
	moveSpreadDeg = 1.40,
	airSpreadDeg = 4.0,
	recoilKickDeg = 0.85,
	recoilRecoveryDegPerSec = 10.0,
	maxRecoilDeg = 11.0,
	tracerColor = Color3.fromRGB(165, 235, 255),
})

local rifle: WeaponSpec = table.freeze({
	id = "rifle" :: WeaponId,
	displayName = "Rifle",
	cost = 2700,
	description = "Accurate automatic rifle; deadly when standing still.",
	fireRate = 0.11,
	bodyDamage = 28,
	headDamage = 75,
	range = 350,
	magSize = 25,
	reloadTime = 1.8,
	automatic = true,
	baseSpreadDeg = 0.15,
	moveSpreadDeg = 3.60,
	airSpreadDeg = 7.5,
	recoilKickDeg = 1.45,
	recoilRecoveryDegPerSec = 9.5,
	maxRecoilDeg = 14.0,
	tracerColor = Color3.fromRGB(255, 196, 92),
})

local sniper: WeaponSpec = table.freeze({
	id = "sniper" :: WeaponId,
	displayName = "Sniper",
	cost = 4500,
	description = "Pinpoint bolt-action rifle that punishes moving shots.",
	fireRate = 1.15,
	bodyDamage = 75,
	headDamage = 120,
	range = 500,
	magSize = 5,
	reloadTime = 2.4,
	automatic = false,
	baseSpreadDeg = 0.00,
	moveSpreadDeg = 6.50,
	airSpreadDeg = 12.0,
	recoilKickDeg = 4.00,
	recoilRecoveryDegPerSec = 8.0,
	maxRecoilDeg = 10.0,
	tracerColor = Color3.fromRGB(255, 110, 120),
})

local weapons: { WeaponSpec } = { pistol, smg, rifle, sniper }
local order: { WeaponId } = { "pistol", "smg", "rifle", "sniper" }
local byId: { [string]: WeaponSpec } = {}
for _, spec in weapons do
	byId[spec.id] = spec
end

return table.freeze({
	DefaultWeaponId = "pistol" :: WeaponId,
	Order = table.freeze(order),
	Weapons = table.freeze(weapons),
	ById = table.freeze(byId),
	SilentAimFovDegrees = 15,
	EliminationPendingCoins = 25,
	MaxCameraDistance = 5,
	StudioDummyEnabled = true,
	MoveSpeedThreshold = 1.5,
	MoveSpeedReference = 14.5,
	HeadshotDingAssetId = "rbxasset://sounds/volume_slider.ogg",
	HeadshotDingPlaybackSpeed = 1.75,
	-- Backward-compatible top-level pistol defaults
	DisplayName = pistol.displayName,
	FireRate = pistol.fireRate,
	BodyDamage = pistol.bodyDamage,
	HeadDamage = pistol.headDamage,
	Range = pistol.range,
	MagSize = pistol.magSize,
	ReloadTime = pistol.reloadTime,
})
