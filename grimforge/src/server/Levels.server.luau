--!strict
-- Запуск опыта и карточек уровня на сервере забега (задача 2.3, У1): каналы, кристаллы, общий уровень, тест в Studio.
-- Логика: XpService (кристаллы, опыт, уровень), LevelService (карточки, оружие игрока), RunPause (пауза в соло).

require(game:GetService("ServerScriptService"):WaitForChild("BootLog")) -- Р3: журнал забега начинается с первого запущенного скрипта

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local ServerMode = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ServerMode"))
if not ServerMode.IsRun() or ServerMode.IsSafe() then -- Р3: SafeMode, ничего не запускаем
	return -- опыт и уровни только на сервере забега
end

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local XpService = require(ServerScriptService:WaitForChild("XpService"))
local LevelService = require(ServerScriptService:WaitForChild("LevelService"))
local ItemService = require(ServerScriptService:WaitForChild("ItemService"))
local ChestService = require(ServerScriptService:WaitForChild("ChestService"))
local CoinService = require(ServerScriptService:WaitForChild("CoinService"))
local EnemyService = require(ServerScriptService:WaitForChild("EnemyService"))

local folder = Instance.new("Folder")
folder.Name = "LevelRemotes"
local remotes: { [string]: RemoteEvent } = {}
for _, name in {
	"CrystalSpawned",
	"CrystalChanged",
	"CrystalPicked",
	"CrystalsCleared",
	"Offer",
	"Closed",
	"Choose",
	"LevelTest",
	"ChestSpawned", -- Пр1: сундук лёг (id, место)
	"ChestPicked", -- Пр1: сундук подобран (id, игрок)
	"ChestsCleared",
	"ItemFx", -- Пр1: Шипы (круг) и Ток (молния) на клиенте
	"Legend", -- Лг1: игрок взял легендарку (игрок, оружие): вспышка у всех, надпись у взявшего
} do
	local ev = Instance.new("RemoteEvent")
	ev.Name = name
	ev.Parent = folder
	remotes[name] = ev
end
folder.Parent = ReplicatedStorage
XpService.SetRemotes(remotes)
LevelService.SetRemotes(remotes)
ItemService.SetRemotes(remotes)
ChestService.SetRemotes(remotes)
EnemyService.SetDifficulty(ItemService.EnemyMul) -- Пр1: «Сложность»
ChestService.SetOnOpen(function()
	LevelService.OnChest() -- Б35: у каждого игрока забега свой экран сундука
end)

ItemService.Start()
XpService.Start()
LevelService.Start()
ChestService.Start()
CoinService.Start() -- Мт1: монеты с врагов
XpService.SetOnLevelUp(LevelService.OnLevelUp)
require(ServerScriptService:WaitForChild("BootLog")).Step("опыт и уровни: каналы готовы")

remotes.Choose.OnServerEvent:Connect(function(player, offerId, cardId)
	LevelService.Choose(player, offerId, cardId)
end)

RunService.Heartbeat:Connect(function(dt)
	XpService.Step()
	ChestService.Step()
	CoinService.Step()
	ItemService.Step(dt)
	LevelService.Step()
end)

-- только в Studio: опыт тестом, уровень оружия тестом, убрать кристаллы
remotes.LevelTest.OnServerEvent:Connect(function(player, action, a: any, b: any, c: any, extra: any)
	if not RunService:IsStudio() or typeof(action) ~= "string" then
		return
	end
	if action == "Xp" and typeof(a) == "number" then
		XpService.Add(a)
	elseif action == "Weapon" and typeof(a) == "string" and typeof(b) == "number" then
		LevelService.SetWeaponLevel(player, a, math.clamp(math.floor(b), 1, Config.Levels.WeaponCap))
	elseif action == "Measure" and typeof(a) == "string" then
		-- Сн1: замер урона в секунду набора a (b: секунд, по умолчанию 60), результат в Output и атрибут игрока MeasureResult
		task.spawn(function()
			require(ServerScriptService:WaitForChild("SynergyMeasure")).Run(player, a, if typeof(b) == "number" then b else nil)
		end)
	elseif action == "ItemTest" and typeof(a) == "string" then
		task.spawn(function()
			require(ServerScriptService:WaitForChild("ItemTest")).Run(player, a, b, c, extra)
		end)
	elseif action == "Mt1Test" and typeof(a) == "string" then
		task.spawn(function()
			require(ServerScriptService:WaitForChild("Mt1Test")).Run(player, a, b, c)
		end)
	elseif action == "Mt2Test" and typeof(a) == "string" then
		task.spawn(function()
			require(ServerScriptService:WaitForChild("Mt2Test")).Run(player, a, b, c)
		end)
	elseif action == "Wow" and typeof(a) == "string" then
		LevelService.Wow(player, a) -- Лг1: только посмотреть «вау»
	elseif action == "Chest" then
		-- Пр1: сундук перед игроком (Config.Test.ChestKey), дальше радиуса подбора, чтобы дойти самому
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			local look = root.CFrame.LookVector
			local ahead = Vector3.new(look.X, 0, look.Z)
			ahead = if ahead.Magnitude > 1e-3 then ahead.Unit else Vector3.new(0, 0, -1)
			local floor = root.Position - Vector3.new(0, 3, 0)
			ChestService.Spawn(floor + ahead * (Config.Test.ChestAhead :: number), true)
		end
	elseif action == "ClearCrystals" then
		XpService.Clear()
	elseif action == "Crystals" and typeof(a) == "number" and typeof(b) == "number" then
		-- замер: a кристаллов по 1 опыту на кольце от радиуса подбора до b студов вокруг игрока
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			local inner = Config.Player.PickupRadius + 2
			for _ = 1, math.min(a, Config.Xp.MaxCrystals) do
				local ang = math.random() * 2 * math.pi
				local d = inner + math.random() * (b - inner)
				local floor = root.Position.Y - 3
				XpService.Drop(Vector3.new(root.Position.X + math.cos(ang) * d, floor, root.Position.Z + math.sin(ang) * d), 1)
			end
		end
	end
end)
