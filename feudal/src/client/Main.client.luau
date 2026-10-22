--!strict
-- Точка входа клиента.

local Controllers = script.Parent:WaitForChild("Controllers")

local CameraController = require(Controllers.CameraController)
local InputController = require(Controllers.InputController)
local RigAnimator = require(Controllers.RigAnimator)
local Fx = require(Controllers.Fx)
local Hud = require(Controllers.Hud)
local Menu = require(Controllers.Menu)

CameraController.start()
InputController.start()
RigAnimator.start()
Fx.start()
Hud.start()
Menu.start()
