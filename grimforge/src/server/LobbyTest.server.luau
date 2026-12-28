--!strict
-- Старт сервера (задачи 1.2, 1.7, Р1): общий свет из Config, потом сцена по режиму сервера.
-- Лобби (обычный сервер): только зал башни; боевой площадки и врагов нет.
-- Забег (зарезервированный сервер, куда телепортирует круг): карта «Лес» (Ф2), игроки на ней, враги.
-- Сцены сохранены в месте; пересобрать в Studio:
--   require(ServerScriptService.LobbyTestBuilder).Build()
--   require(ServerScriptService.ArenaTestBuilder).Build()

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

-- Р3: журнал первым делом (на сервере забега он сам пишет первую строку в DataStore), потом режим
local BootLog = require(ServerScriptService:WaitForChild("BootLog"))
local ServerMode = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ServerMode"))
local isRun = ServerMode.IsRun()
if ServerMode.IsSafe() then
	BootLog.Step(
		"LobbyTest: SafeMode, ничего не строю, зал остаётся как есть, обычный спавн"
	)
	return
end
if isRun then
	BootLog.Step("LobbyTest: режим Run, убираю лобби")
	for _, name in { "LobbyTest", "TestZone" } do
		local old = workspace:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end
	BootLog.Step("лобби и тестовая зона убраны из Workspace")
end

local LightingSetup = require(ServerScriptService:WaitForChild("LightingSetup"))
local LobbyTestBuilder = require(ServerScriptService:WaitForChild("LobbyTestBuilder"))
local ArenaTestBuilder = require(ServerScriptService:WaitForChild("ArenaTestBuilder"))
local RunDirector = require(ServerScriptService:WaitForChild("RunDirector"))

local RunService = game:GetService("RunService")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
-- Ф2: в Studio можно вернуть старую площадку 1.7 (Config.Test.RunMap = "Arena"), иначе забег идёт в лесу
local useArena = isRun and RunService:IsStudio() and Config.Test.RunMap == "Arena"

-- П2: свет леса на этот забег (день, один из двух пресетов); имя в Workspace.ForestLight для клиентов и журнала
local forestLight: { [string]: any }? = nil
-- Ск2: склеп (пока только Config.Test.ForceMap = "Crypt" в Studio) ставит свой свет, лесные пресеты не выбираются
local cryptRun = isRun and RunService:IsStudio() and Config.Test.ForceMap == "Crypt"
if cryptRun then
	forestLight = Config.Lighting.Crypt
	workspace:SetAttribute("ForestLight", "Crypt")
	BootLog.Step("свет склепа")
elseif isRun and not useArena then
	local name, preset = LightingSetup.PickForest()
	forestLight = preset
	workspace:SetAttribute("ForestLight", name)
	BootLog.Step("свет леса: " .. name)
end
local failed = LightingSetup.Apply(forestLight)
if #failed > 0 then
	warn(
		"[Grimforge] свет: не удалось поставить из кода: "
			.. table.concat(failed, ", ")
	)
end

if isRun then
	BootLog.Step("свет поставлен")
	if useArena then
		if not workspace:FindFirstChild("ArenaTest") then
			ArenaTestBuilder.Build()
		end
		BootLog.Step("площадка 1.7 (тест в Studio)")
		RunDirector.Start(nil)
	else
		local arena = workspace:FindFirstChild("ArenaTest")
		if arena then
			arena:Destroy()
		end
		-- Ф3: серая плита шаблона видна за краем леса сверху: в лесу её нет
		local baseplate = workspace:FindFirstChild("Baseplate")
		if baseplate then
			baseplate:Destroy()
		end
		-- Ск2: в Studio Config.Test.ForceMap = "Crypt" ставит склеп; иначе лес (карта из телепорта известна только
		-- когда зайдёт первый игрок, склеп закрыт: открытие и выбор сборщика по телепорту в Ск4)
		local forced = if RunService:IsStudio() then Config.Test.ForceMap else nil
		if forced == "Crypt" then
			local CryptBuilder = require(ServerScriptService:WaitForChild("CryptBuilder"))
			local crypt = CryptBuilder.Build(nil, false)
			workspace:SetAttribute("RunMapBuilt", "Crypt")
			BootLog.Step(string.format("склеп собран: брусков %d, проёмов %d", crypt.objects, #crypt.layout.openings))
			RunDirector.Start(crypt)
		else
			local ForestBuilder = require(ServerScriptService:WaitForChild("ForestBuilder"))
			local forest = ForestBuilder.Build(nil, forestLight and forestLight.Look)
			workspace:SetAttribute("RunMapBuilt", "Forest")
			BootLog.Step(
				string.format(
					"лес собран: объектов %d, деревьев %d, карманов %d, убрано %d",
					forest.objects,
					forest.trees,
					forest.pockets,
					forest.removed
				)
			)
			RunDirector.Start(forest)
		end
	end
	BootLog.Step("RunDirector запущен, ждём игроков")
else
	-- лобби: только зал, площадки нет (ни один враг не появится рядом с игроком)
	local arena = workspace:FindFirstChild("ArenaTest")
	if arena then
		arena:Destroy()
	end
	-- Р4: в журнал лобби: строится ли зал, сколько секунд, где точка появления
	local t = os.clock()
	if workspace:FindFirstChild("LobbyTest") then
		BootLog.Step("зал уже сохранён в месте, не строю")
	else
		BootLog.Step("зала в месте нет, строю")
		LobbyTestBuilder.Build()
	end
	require(ServerScriptService:WaitForChild("Leaderboard")).StartLobby() -- К3: таблица лучшего времени на доске ниши
	local hall = workspace:FindFirstChild("LobbyTest")
	BootLog.Step(string.format(
		"зал готов за %.2f с, частей в зале %d",
		os.clock() - t,
		if hall then #hall:GetDescendants() else 0
	))
	for _, d in workspace:GetDescendants() do
		if d:IsA("SpawnLocation") then
			BootLog.Step(string.format(
				"точка появления %s в (%.1f, %.1f, %.1f), Enabled %s",
				d:GetFullName(),
				d.Position.X,
				d.Position.Y,
				d.Position.Z,
				tostring(d.Enabled)
			))
		end
	end
end
