--!strict
-- Водяная палочка на сервере (задача 2.3, У3, дизайн-док «Оружие», Б21, Б22). Раз в 1.5 с медленный шар воды летит
-- в ближайшего врага ближе Range и очень сильно доворачивает (TurnRate, растёт на TurnGrow за секунду полёта):
-- при промахе разворачивается по дуге и возвращается, пока не попадёт. Живёт не дольше Life секунд.
-- Уровни 4 и 7: +1 шар, режим лишних шаров MultiMode как у лука. Общий код с луком: HomingWeapon.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local HomingWeapon = require(ServerScriptService:WaitForChild("HomingWeapon"))

return HomingWeapon.New({ cfg = Config.Weapons.WaterWand, weapon = "WaterWand", kind = "Water", levelsKey = "BallLevels", lineKey = "Balls" })
