--!strict

local PointsManager = require(script.Parent.PointsManager)
local RoundManager = require(script.Parent.RoundManager)
local CheatManager = require(script.Parent.CheatManager)
local WeaponServer = require(script.Parent.WeaponServer)

PointsManager.Start()
RoundManager.Start()
CheatManager.Start()
WeaponServer.Start()
