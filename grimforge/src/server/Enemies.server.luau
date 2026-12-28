--!strict
-- Запуск врагов на сервере (задача 1.8): каналы связи с клиентом, шаг движения, рассылка положений
-- и тестовые клавиши (только в Studio; клиент лишь просит, всё решает сервер).

require(game:GetService("ServerScriptService"):WaitForChild("BootLog")) -- Р3: журнал забега начинается с первого запущенного скрипта

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local EnemyService = require(ServerScriptService:WaitForChild("EnemyService"))

local ServerMode = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ServerMode"))
if not ServerMode.IsRun() or ServerMode.IsSafe() then -- Р3: SafeMode, ничего не запускаем
	return -- Р1: враги и бой только на сервере забега, в лобби их нет совсем
end

local folder = Instance.new("Folder")
folder.Name = "EnemyRemotes"
local remotes: { [string]: RemoteEvent } = {}
for _, name in {
	"EnemySpawned",
	"EnemyHit",
	"EnemyDied",
	"EnemiesCleared",
	"EnemySnapshot",
	"EnemyTest",
	"EnemyDive", -- В1: водяной нырнул
	"EnemyPhase", -- Ск3: призрак исчезает
	"EnemyShot", -- В1: стрела скелета вылетела
	"EnemyShotEnd", -- В1: стрела скелета исчезла
	"EnemyShotsCleared",
	-- В3: боссы
	"BossWarn", -- стрелка: где появится босс, через сколько секунд
	"BossSpawned", -- полоса HP: id, вид, макс. HP, HP
	"WolfAim", -- волк замер перед рывком: красная полоса
	"LeshySlam", -- удар лешего: волна по земле
	"SpiderEgg", -- яйцо паука легло
	"SpiderEggHatched",
	"SpiderEggsCleared",
	"ForestCleared", -- 10:00 «Лес пройден»
	"ScreenAspect", -- П3: клиент шлёт соотношение сторон экрана (SpawnPlace)
} do
	local ev = Instance.new("RemoteEvent")
	ev.Name = name
	ev.Parent = folder
	remotes[name] = ev
end
folder.Parent = ReplicatedStorage
EnemyService.SetRemotes(remotes)
require(ServerScriptService:WaitForChild("SpawnPlace")).Listen(remotes.ScreenAspect) -- П3

-- 2.2: своё HP игрока и удар касанием (Б9, Б10)
local PlayerHealth = require(ServerScriptService:WaitForChild("PlayerHealth"))
PlayerHealth.Start()
require(ServerScriptService:WaitForChild("RunResults")).Start() -- К2: убийства и урон по оружию за забег
EnemyService.SetToucher(PlayerHealth.Damage)

-- В1 (Б29): стрелы скелетов
local EnemyShots = require(ServerScriptService:WaitForChild("EnemyShots"))
EnemyShots.SetRemotes(remotes)
EnemyShots.SetHurt(PlayerHealth.Damage)
EnemyService.SetShooter(EnemyShots.Fire)

-- В3: боссы
local BossService = require(ServerScriptService:WaitForChild("BossService"))
BossService.SetRemotes(remotes)
BossService.SetHurt(PlayerHealth.Damage)
require(ServerScriptService:WaitForChild("BootLog")).Step("враги: каналы готовы")

-- кто зашёл позже, получает уже живых врагов
Players.PlayerAdded:Connect(function(player)
	for id, e in EnemyService.All() do
		remotes.EnemySpawned:FireClient(player, id, e.kind, e.pos, e.elite)
	end
	BossService.SendTo(player)
end)

-- движение каждый кадр, положения клиентам SyncRate раз в секунду
local sinceSync = 0
RunService.Heartbeat:Connect(function(dt)
	EnemyService.Step(dt)
	EnemyShots.Step(dt)
	sinceSync += dt
	if sinceSync >= 1 / Config.EnemyMove.SyncRate then
		sinceSync = 0
		if EnemyService.Count() > 0 then
			remotes.EnemySnapshot:FireAllClients(EnemyService.Snapshot())
		end
	end
end)

-- точка появления: на SpawnDistance от игрока в случайную сторону, на высоте пола под игроком
-- (полы на картах ровные; так враг не окажется ниже пола, если точка вышла за край площадки)
local function spawnPoint(root: BasePart): Vector3
	local a = math.random() * 2 * math.pi
	local p = root.Position + Vector3.new(math.cos(a), 0, math.sin(a)) * Config.EnemyMove.SpawnDistance
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { root.Parent :: Instance, workspace:FindFirstChild("EnemyViews") :: Instance }
	local hit = workspace:Raycast(root.Position, Vector3.new(0, -Config.EnemyMove.FloorProbe, 0), params)
	local floorY = hit and hit.Position.Y or root.Position.Y
	return Vector3.new(p.X, floorY, p.Z)
end

-- тестовые клавиши: работают только в Studio
local keys = Config.Test.EnemyKeys
remotes.EnemyTest.OnServerEvent:Connect(function(player, action, a: any, b: any, c: any)
	if not RunService:IsStudio() or typeof(action) ~= "string" then
		return
	end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return
	end
	if action == "SpawnZombie" then
		EnemyService.Spawn("Zombie", spawnPoint(root))
	elseif action == "SpawnFive" then
		for _ = 1, keys.FiveCount do
			EnemyService.Spawn("Zombie", spawnPoint(root))
		end
	elseif action == "SpawnRotten" then
		EnemyService.Spawn("RottenZombie", spawnPoint(root))
	elseif action == "Damage" then
		local e = EnemyService.Nearest(root.Position)
		if e then
			EnemyService.Damage(e.id, keys.DamageAmount, root.Position)
		end
	elseif action == "SpawnThin" then
		EnemyService.Spawn("ThinZombie", spawnPoint(root))
	elseif action == "SpawnBats" then
		EnemyService.SpawnPack("Bat", spawnPoint(root))
	elseif action == "SpawnSkeleton" then
		EnemyService.Spawn("Skeleton", spawnPoint(root))
	elseif action == "SpawnVodyanoy" then
		EnemyService.Spawn("Vodyanoy", spawnPoint(root))
	elseif action == "SpawnEliteZombie" then
		EnemyService.Spawn("Zombie", spawnPoint(root), true)
	elseif action == "SpawnSpider" or action == "SpawnWolf" or action == "SpawnLeshy" then
		BossService.Spawn(string.sub(action, 6), spawnPoint(root)) -- В3
	elseif action == "BossAt" and typeof(a) == "string" and typeof(b) == "Vector3" then
		BossService.Spawn(a, b) -- В3: босс в заданной точке
	elseif action == "Clear" then
		EnemyService.Clear()
		EnemyShots.Clear()
		BossService.Clear()
	elseif action == "Freeze" then
		EnemyService.SetFrozen(not EnemyService.IsFrozen())
	elseif action == "SpawnAt" and typeof(a) == "string" and typeof(b) == "Vector3" then
		-- 1.9: враг в заданной точке (проверка взрыва по куче врагов); В1: третий аргумент true = элитный
		EnemyService.Spawn(a, b, c == true)
	elseif action == "PackAt" and typeof(a) == "string" and typeof(b) == "Vector3" then
		-- В1: запись таблицы волн в точке (мыши стаей)
		EnemyService.SpawnPack(a, b, c == true)
	end
end)
