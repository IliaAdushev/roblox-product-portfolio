--!strict
-- Лук на сервере (задача 2.3, У2, дизайн-док «Оружие», Б21, Б22). Стрела летит в ближайшего врага ближе Range
-- и слегка доворачивает к нему (TurnRate). Уровни 3, 5, 7: +1 стрела, режим лишних стрел MultiMode.
-- У3: общий код с водяной палочкой вынесен в HomingWeapon, здесь только цифры лука (Config.Weapons.Bow).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local HomingWeapon = require(ServerScriptService:WaitForChild("HomingWeapon"))

return HomingWeapon.New({ cfg = Config.Weapons.Bow, weapon = "Bow", kind = "Arrow", levelsKey = "ArrowLevels", lineKey = "Arrows" })
