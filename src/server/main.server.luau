--!strict

local PointsManager = require(script.Parent.PointsManager)
local RoundManager = require(script.Parent.RoundManager)
local ArenaManager = require(script.Parent.ArenaManager)
local CosmeticManager = require(script.Parent.CosmeticManager)
local CheatManager = require(script.Parent.CheatManager)
local ReplayRecorder = require(script.Parent.ReplayRecorder)
local TribunalManager = require(script.Parent.TribunalManager)
local WeaponServer = require(script.Parent.WeaponServer)

PointsManager.Start()
RoundManager.Start()
ArenaManager.Start()
CosmeticManager.Start()
CheatManager.Start()
ReplayRecorder.Start()
TribunalManager.Start()
WeaponServer.Start()
