--!strict
-- Запуск оружия на сервере (задача 1.9, 2.2, У2, У3): каналы огненной палочки, меча, лука, ножей, водяной палочки
-- и Молотова, шаг каждый кадр.
-- Только на сервере забега (Р1). У1: какое оружие и какого уровня у игрока, решает LevelService (старт только с мечом,
-- остальное через карточки). В Studio клавиши ToggleKey глушат и включают оружие, которое уже есть.
-- На паузе (соло, экран прокачки) оружие молчит, снаряды и бутылки висят, зоны Молотова не тикают, перезарядка стоит.

require(game:GetService("ServerScriptService"):WaitForChild("BootLog")) -- Р3: журнал забега начинается с первого запущенного скрипта

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local RunPause = require(ServerScriptService:WaitForChild("RunPause"))

local WandService = require(ServerScriptService:WaitForChild("WandService"))
local SwordService = require(ServerScriptService:WaitForChild("SwordService"))
local ShotService = require(ServerScriptService:WaitForChild("ShotService"))
local BowService = require(ServerScriptService:WaitForChild("BowService"))
local KnifeService = require(ServerScriptService:WaitForChild("KnifeService"))
local WaterWandService = require(ServerScriptService:WaitForChild("WaterWandService"))
local MolotovService = require(ServerScriptService:WaitForChild("MolotovService"))
local BleedService = require(ServerScriptService:WaitForChild("BleedService"))
local SynergyService = require(ServerScriptService:WaitForChild("SynergyService"))

local ServerMode = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ServerMode"))
if not ServerMode.IsRun() or ServerMode.IsSafe() then -- Р3: SafeMode, ничего не запускаем
	return -- Р1: враги и бой только на сервере забега, в лобби их нет совсем
end
local folder = Instance.new("Folder")
folder.Name = "WandRemotes"
local remotes: { [string]: RemoteEvent } = {}
for _, name in {
	"Launch",
	"Retarget",
	"Explode",
	"WandTest",
	"Swing",
	"SwordAim", -- П1: клиент шлёт, куда смотрит аватар в момент удара
	"SwordTest",
	"ShotLaunch",
	"ShotRetarget",
	"ShotEnd",
	"BowTest",
	"KnivesTest",
	"WaterTest",
	"MolotovTest",
	"MolotovThrow",
	"SwordWave", -- Лг1: волна легендарного меча (откуда, куда, длина, скорость, полуширина)
	"Bleed", -- Лг1: кровотечение ножей (id врага, секунд)
	"SynFx", -- Сн1: вид синергий (клинок, волна, конус, стена, шипы), рисует SynergyFx
} do
	local ev = Instance.new("RemoteEvent")
	ev.Name = name
	ev.Parent = folder
	remotes[name] = ev
end
folder.Parent = ReplicatedStorage
WandService.SetRemotes(remotes)
SwordService.SetRemotes(remotes)
ShotService.SetRemotes(remotes)
MolotovService.SetRemote(remotes.MolotovThrow)
BleedService.SetRemote(remotes.Bleed)
SynergyService.SetRemotes(remotes)
require(ServerScriptService:WaitForChild("BootLog")).Step("оружие: каналы готовы")

-- клиент только просит включить или выключить, и только в Studio
remotes.WandTest.OnServerEvent:Connect(function(player, action)
	if not RunService:IsStudio() then
		return
	end
	if action == "Toggle" then
		WandService.SetEnabled(player, not WandService.IsEnabled(player))
	elseif action == "On" or action == "Off" then -- У3: для тестов, явно включить или выключить
		WandService.SetEnabled(player, action == "On")
	end
end)

-- П1: направление удара меча от клиента (проверка в SwordService.Request)
remotes.SwordAim.OnServerEvent:Connect(function(player, dir)
	SwordService.Request(player, dir)
end)

remotes.SwordTest.OnServerEvent:Connect(function(player, action)
	if not RunService:IsStudio() then
		return
	end
	if action == "Toggle" then
		SwordService.SetEnabled(player, not SwordService.IsEnabled(player))
	elseif action == "On" or action == "Off" then
		SwordService.SetEnabled(player, action == "On")
	end
end)

for name, service in
	{ BowTest = BowService, KnivesTest = KnifeService, WaterTest = WaterWandService, MolotovTest = MolotovService } :: { [string]: any }
do
	remotes[name].OnServerEvent:Connect(function(player, action)
		if not RunService:IsStudio() then
			return
		end
		if action == "Toggle" then
			service.SetEnabled(player, not service.IsEnabled(player))
		elseif action == "On" or action == "Off" then
			service.SetEnabled(player, action == "On")
		end
	end)
end

RunService.Heartbeat:Connect(function(dt)
	if RunPause.Is() then
		return
	end
	WandService.Step(dt)
	SwordService.Step(dt)
	BowService.Step(dt)
	KnifeService.Step(dt)
	WaterWandService.Step(dt)
	MolotovService.Step(dt)
	BleedService.Step(dt)
	SynergyService.Step(dt)
	ShotService.Step(dt)
end)
