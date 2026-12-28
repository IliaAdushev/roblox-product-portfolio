--!strict
-- Загрузка карты и сборка заезда по сиду (maps.md).
-- 1) Карта: если в Workspace уже есть папка Map (запечена в плейс), берём её. Иначе строим
--    генератором (сейчас "Долина"). В Studio атрибут Workspace OR_Map = "testtrack" включает полигон.
-- 2) Заезд: по сиду (Workspace.Seed) выбираем варианты в Map.Variants так, чтобы хотя бы один
--    маршрут к вершине остался открыт, точку старта, места для ящиков; применяем TerrainOp.
-- Когда всё готово: Workspace.MapReady = true (машины спавнятся только после этого).

local CollectionService = game:GetService("CollectionService")
local ServerStorage = game:GetService("ServerStorage")

local Generator = require(script.Parent:WaitForChild("MountainGenerator"))

local choice = workspace:GetAttribute("OR_Map")
if choice == "testtrack" then
	return -- полигон строит TestTrack.server.luau
end

local terrain = workspace.Terrain

-- Вид рельефа: свои материалы (MaterialVariant в MaterialService этой плейс) вместо стандартных
-- и подкраска. Подкраска умножается на текстуру: белый = как нарисовано.
-- Если варианта в плейс нет, остаётся стандартный материал.
local TERRAIN_LOOK: { [Enum.Material]: { variant: string, tint: Color3 } } = {
	[Enum.Material.Mud] = { variant = "OR_Mud3", tint = Color3.fromRGB(170, 125, 85) },
	[Enum.Material.Grass] = { variant = "OR_Grass", tint = Color3.fromRGB(235, 245, 225) },
	[Enum.Material.Ground] = { variant = "OR_Ground", tint = Color3.fromRGB(240, 225, 205) },
	[Enum.Material.Rock] = { variant = "OR_Rock1", tint = Color3.fromRGB(235, 235, 235) },
	[Enum.Material.Basalt] = { variant = "OR_WetBasalt", tint = Color3.fromRGB(150, 140, 130) }, -- мокрый камень под водопадом: тёмно-серый, не синий
}
do
	local materialService = game:GetService("MaterialService")
	for material, look in TERRAIN_LOOK do
		local variant = materialService:FindFirstChild(look.variant, true)
		if variant and variant:IsA("MaterialVariant") then
			materialService:SetBaseMaterialOverride(material, look.variant)
			terrain:SetMaterialColor(material, look.tint)
		end
	end
	-- общие текстуры из Forge (shared/Assets): земля и камень поверх вариантов выше
	local Assets = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Assets"))
	Assets.applyTerrain()
	-- "соль" у нас укатанный снег на дороге (ивент "Зима"): бело-голубой
	terrain:SetMaterialColor(Enum.Material.Salt, Color3.fromRGB(222, 230, 240))
end

-- Сид заезда нужен уже при постройке карты (порядок и варианты испытаний)
local seed = workspace:GetAttribute("Seed")
local waited = 0
-- (в Studio сида нет: не ждём)
while typeof(seed) ~= "number" and waited < 10 and not game:GetService("RunService"):IsStudio() do
	task.wait(0.2)
	waited += 0.2
	seed = workspace:GetAttribute("Seed")
end
local runSeed: number = if typeof(seed) == "number" then seed else os.time()
workspace:SetAttribute("Seed", runSeed)

-- погодный ивент горы (общий календарь по 2 часа, Config/Events); в Studio можно задать
-- атрибутом Workspace OR_ForceEvent = "winter" | "storm" | "flood" | "normal"
do
	local Events = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Events"))
	local forced = workspace:GetAttribute("OR_ForceEvent")
	local id = if typeof(forced) == "string" and Events.list[forced] then forced else (Events.at(os.time()))
	workspace:SetAttribute("Event", id)
	if id ~= "normal" then
		print("[MapLoader] ивент на горе: " .. Events.list[id].name)
	end
end

-- 1. Карта
local map = workspace:FindFirstChild("Map")
if not map then
	local base = workspace:FindFirstChild("Baseplate")
	if base then
		base:Destroy()
	end
	local started = os.clock()
	-- автопроверка сида: если дорога вышла кривой, берём соседний сид (до 5 попыток)
	local built = Generator.computeHeights(runSeed)
	for attempt = 1, 5 do
		local problems = Generator.validate(built)
		if #problems == 0 then
			break
		end
		warn(string.format("[MapLoader] сид %d не прошёл проверку: %s", runSeed, table.concat(problems, "; ")))
		if attempt == 5 then
			break
		end
		runSeed += 7919
		workspace:SetAttribute("Seed", runSeed)
		built = Generator.computeHeights(runSeed)
	end
	Generator.writeTerrain(built)
	local folder = Generator.buildObjects(built, runSeed)
	folder.Parent = workspace
	map = folder
	local center, size = Generator.bounds()
	workspace:SetAttribute("MapCenter", center)
	workspace:SetAttribute("MapSize", size)
	print(string.format("[MapLoader] Гора построена за %.1f с", os.clock() - started))
end
assert(map, "карта не построена")
if workspace:GetAttribute("MapId") == nil then
	workspace:SetAttribute("MapId", "mountain")
end

-- 2. Заезд по сиду
local rng = Random.new(runSeed)

local function split(s: any): { string }
	local out = {}
	if typeof(s) == "string" then
		for part in string.gmatch(s, "[^,%s]+") do
			table.insert(out, part)
		end
	end
	return out
end

local routes = split(map:GetAttribute("Routes"))
local variants = map:FindFirstChild("Variants")
local unused = Instance.new("Folder")
unused.Name = "UnusedVariants"
unused.Parent = ServerStorage

local function weightedPick(options: { Instance }): Instance
	local total = 0
	for _, o in options do
		local w = o:GetAttribute("Weight")
		total += if typeof(w) == "number" then w else 1
	end
	local roll = rng:NextNumber() * total
	for _, o in options do
		local w = o:GetAttribute("Weight")
		roll -= if typeof(w) == "number" then w else 1
		if roll <= 0 then
			return o
		end
	end
	return options[#options]
end

local chosen: { [Instance]: Instance } = {}
if variants then
	local groups = variants:GetChildren()
	-- до 40 попыток: хотя бы один маршрут открыт (а если маршрутов больше двух, то два)
	local needOpen = if #routes >= 3 then 2 else 1
	for attempt = 1, 40 do
		local blocked: { [string]: boolean } = {}
		for _, g in groups do
			local opts = g:GetChildren()
			if #opts > 0 then
				local pick = weightedPick(opts)
				-- тест в Studio: атрибут Workspace OR_ForceVariants = "WestBridge=Broken,EastTree=Fallen"
				local forced = workspace:GetAttribute("OR_ForceVariants")
				if typeof(forced) == "string" then
					local want = string.match(forced, g.Name .. "=([%w_]+)")
					local opt = want and g:FindFirstChild(want)
					if opt then
						pick = opt
					end
				end
				chosen[g] = pick
				for _, r in split(pick:GetAttribute("Blocks")) do
					blocked[r] = true
				end
			end
		end
		local open = 0
		for _, r in routes do
			if not blocked[r] then
				open += 1
			end
		end
		local forcedTest = typeof(workspace:GetAttribute("OR_ForceVariants")) == "string"
		if forcedTest or open >= math.min(needOpen, #routes) or #routes == 0 then
			break
		end
		if attempt == 40 then
			-- не повезло: всё открыто (первый вариант каждой группы)
			for _, g in groups do
				local first = g:GetChildren()[1]
				if first then
					chosen[g] = first
				end
			end
		end
	end
	for g, pick in chosen do
		for _, o in g:GetChildren() do
			if o ~= pick then
				-- невыбранный вариант убираем и снимаем теги, чтобы сервисы его не видели
				for _, d in o:GetDescendants() do
					for _, tag in CollectionService:GetTags(d) do
						CollectionService:RemoveTag(d, tag)
					end
				end
				o.Parent = unused
			end
		end
		-- изменения террейна внутри выбранного варианта
		for _, d in pick:GetDescendants() do
			local op = d:GetAttribute("TerrainOp")
			if d:IsA("BasePart") and typeof(op) == "string" then
				local half = d.Size / 2
				local region = Region3.new(d.Position - half, d.Position + half):ExpandToGrid(4)
				if op == "Mud" then
					for _, m in { Enum.Material.Grass, Enum.Material.LeafyGrass, Enum.Material.Ground } do
						terrain:ReplaceMaterial(region, 4, m, Enum.Material.Mud)
					end
				elseif op == "Water" then
					terrain:ReplaceMaterial(region, 4, Enum.Material.Air, Enum.Material.Water)
				elseif op == "Air" then
					terrain:FillBlock(d.CFrame, d.Size, Enum.Material.Air)
				end
				d.Transparency = 1
				d.CanCollide = false
			end
		end
		workspace:SetAttribute("Variant_" .. g.Name, pick.Name)
	end
end

-- старт: одна из StartArea, её точки становятся CarSpawn
local starts = CollectionService:GetTagged("StartArea")
if #starts > 0 then
	local area = starts[rng:NextInteger(1, #starts)]
	for _, pad in area:GetChildren() do
		if pad:IsA("BasePart") then
			CollectionService:AddTag(pad, "CarSpawn")
		end
	end
	local spawnLoc = workspace:FindFirstChildWhichIsA("SpawnLocation", true)
	local first = area:FindFirstChildWhichIsA("BasePart")
	if spawnLoc and spawnLoc:IsA("BasePart") and first then
		-- персонаж сразу садится в машину: точку появления прячем под стартом
		spawnLoc.CFrame = first.CFrame + Vector3.new(0, 4, 20)
		spawnLoc.Transparency = 1
		spawnLoc.CanCollide = false
		for _, d in spawnLoc:GetChildren() do
			if d:IsA("Decal") then
				d.Transparency = 1
			end
		end
	end
end

workspace:SetAttribute("MapReady", true)
