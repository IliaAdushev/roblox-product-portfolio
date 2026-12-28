--!strict
-- Машины игроков: спавн, посадка, владение физикой у водителя, команды (перевернуть, сменить класс).
-- Игрок в экспедиции всегда сидит в своей машине (как в over the hill).

local Players = game:GetService("Players")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Builder = require(Shared.Vehicle.Builder)
local VehiclesConfig = require(Shared.Config.Vehicles)
local PlayerData = require(game:GetService("ServerScriptService"):WaitForChild("Common"):WaitForChild("PlayerData"))
local IS_STUDIO = game:GetService("RunService"):IsStudio()
local Units = require(Shared.Config.Units)

PhysicsService:RegisterCollisionGroup(Builder.WHEEL_GROUP)
PhysicsService:RegisterCollisionGroup(Builder.BODY_GROUP)
PhysicsService:CollisionGroupSetCollidable(Builder.WHEEL_GROUP, Builder.BODY_GROUP, false)
PhysicsService:CollisionGroupSetCollidable(Builder.WHEEL_GROUP, Builder.WHEEL_GROUP, true)

-- Пополнить инструменты игрока (слушает ToolService)
local refillEvent = Instance.new("BindableEvent")
refillEvent.Name = "OR_RefillTools"
refillEvent.Parent = game:GetService("ServerStorage")

local vehiclesFolder = Instance.new("Folder")
vehiclesFolder.Name = "Vehicles"
vehiclesFolder.Parent = workspace

local cars: { [Player]: Model } = {}
local chosenClass: { [Player]: string } = {}

-- Точка спавна: детали с тегом "CarSpawn" (по порядку игроков), иначе SpawnLocation, иначе центр.
local function spawnCFrame(player: Player): CFrame
	local spawns = CollectionService:GetTagged("CarSpawn")
	table.sort(spawns, function(a, b)
		return a.Name < b.Name
	end)
	if #spawns > 0 then
		local index = 1
		for i, p in Players:GetPlayers() do
			if p == player then
				index = i
			end
		end
		local s = spawns[((index - 1) % #spawns) + 1] :: BasePart
		return s.CFrame * CFrame.new(0, -s.Size.Y / 2, 0)
	end
	local loc = workspace:FindFirstChildWhichIsA("SpawnLocation")
	if loc then
		return CFrame.new(loc.Position + Vector3.new(0, loc.Size.Y / 2 + 0.5, 0))
	end
	return CFrame.new(0, 5, 0)
end

-- Найти землю под точкой, чтобы машина не падала с высоты и не застревала.
local function groundAt(cf: CFrame, ignore: { Instance }): CFrame
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	local origin = cf.Position + Vector3.new(0, 60, 0)
	local hit = workspace:Raycast(origin, Vector3.new(0, -200, 0), params)
	local y = if hit then hit.Position.Y else cf.Position.Y
	local look = cf.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 0.01 then
		flat = Vector3.new(0, 0, -1)
	end
	return CFrame.lookAt(Vector3.new(cf.X, y + 0.3, cf.Z), Vector3.new(cf.X, y + 0.3, cf.Z) + flat.Unit)
end

local function ignoreList(): { Instance }
	local list: { Instance } = { vehiclesFolder }
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(list, p.Character)
		end
	end
	return list
end

local function setOwner(car: Model, player: Player?)
	local root = car.PrimaryPart
	if root and root:CanSetNetworkOwnership() then
		root:SetNetworkOwner(player)
	end
end

local function seat(player: Player, car: Model)
	local character = player.Character
	if not character then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local driverSeat = car:FindFirstChild("DriverSeat") :: Seat?
	if not humanoid or not driverSeat then
		return
	end
	for _, d in character:GetDescendants() do
		if d:IsA("BasePart") then
			d.Massless = true
		end
	end
	if driverSeat.Occupant ~= humanoid then
		driverSeat:Sit(humanoid)
	end
end

local function spawnCar(player: Player, at: CFrame?)
	local old = cars[player]
	if old then
		old:Destroy()
		cars[player] = nil
	end
	local data = PlayerData.get(player)
	if player.Parent ~= Players then
		return nil
	end
	local classId = chosenClass[player] or (data and data.selectedCar) or VehiclesConfig.default
	local cls = VehiclesConfig.classes[classId] or VehiclesConfig.classes[VehiclesConfig.default]
	-- карта ещё строится: ждём (иначе машина упадёт в пустоту; точки старта тоже ещё не выбраны)
	while workspace:GetAttribute("MapReady") ~= true do
		task.wait(0.5)
	end
	local where = at or spawnCFrame(player)
	pcall(function()
		player:RequestStreamAroundAsync(where.Position, 8)
	end)
	local ground = groundAt(where, ignoreList())
	local car = Builder.build(cls, ground)
	car.Name = "Car_" .. player.UserId
	car:SetAttribute("OwnerUserId", player.UserId)
	player:SetAttribute("SlotCount", 4)
	car.Parent = vehiclesFolder
	cars[player] = car
	setOwner(car, player)
	player:SetAttribute("CarName", car.Name)
	task.defer(seat, player, car)
	return car
end

-- Водитель невидим (решение автора 29.10.2026): аватары разного размера и торчат из любой кабины.
-- Игрок всегда сидит в машине, так что прячем персонажа целиком; имя над машиной остаётся.
local function hidePart(d: Instance)
	if d:IsA("BasePart") then
		d.Transparency = 1
		d.CastShadow = false
	elseif d:IsA("Decal") then
		d.Transparency = 1
	end
end
local function hideCharacter(character: Model)
	for _, d in character:GetDescendants() do
		hidePart(d)
	end
	character.DescendantAdded:Connect(hidePart) -- аксессуары догружаются позже
end

local function onCharacter(player: Player, character: Model)
	hideCharacter(character)
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	local car = cars[player]
	if car and car.Parent then
		task.wait(0.2)
		seat(player, car)
	else
		task.wait(0.2)
		spawnCar(player)
	end
	-- Если игрока выбило из сиденья (например, взрывом физики) — посадить обратно.
	humanoid:GetPropertyChangedSignal("SeatPart"):Connect(function()
		if humanoid.SeatPart == nil and humanoid.Health > 0 then
			task.wait(0.5)
			local c = cars[player]
			if c and c.Parent and humanoid.SeatPart == nil then
				seat(player, c)
			end
		end
	end)
end

Players.PlayerAdded:Connect(function(player)
	player.CharacterAdded:Connect(function(character)
		onCharacter(player, character)
	end)
	if player.Character then
		onCharacter(player, player.Character)
	end
end)
for _, player in Players:GetPlayers() do
	player.CharacterAdded:Connect(function(character)
		onCharacter(player, character)
	end)
	if player.Character then
		task.spawn(onCharacter, player, player.Character)
	end
end

Players.PlayerRemoving:Connect(function(player)
	local car = cars[player]
	if car then
		car:Destroy()
	end
	cars[player] = nil
	chosenClass[player] = nil
end)

-- Команды от клиента
local lastCommand: { [Player]: number } = {}
Net.event("VehicleCommand").OnServerEvent:Connect(function(player: Player, payload: any)
	if typeof(payload) ~= "table" or typeof(payload.action) ~= "string" then
		return
	end
	local now = os.clock()
	if lastCommand[player] and now - lastCommand[player] < 1 then
		return
	end
	lastCommand[player] = now
	local car = cars[player]
	if payload.action == "beam" then
		-- L: дальний свет (виден всем: атрибут машины)
		if car then
			car:SetAttribute("HighBeam", not car:GetAttribute("HighBeam"))
		end
	elseif payload.action == "flip" then
		-- R: только поставить на колёса там же (без ремонта). Разбитую не поднимаем.
		local root = car and car.PrimaryPart
		if not car or not root or car:GetAttribute("Broken") then
			return
		end
		if root.AssemblyLinearVelocity.Magnitude > Units.kmh(10) then
			return
		end
		local look = root.CFrame.LookVector
		local flat = Vector3.new(look.X, 0, look.Z)
		if flat.Magnitude < 0.1 then
			flat = Vector3.new(root.CFrame.UpVector.X, 0, root.CFrame.UpVector.Z)
		end
		if flat.Magnitude < 0.1 then
			flat = Vector3.new(0, 0, -1)
		end
		local ground = groundAt(CFrame.lookAt(root.Position, root.Position + flat.Unit), ignoreList())
		car:PivotTo(ground + Vector3.new(0, 2.5, 0))
		for _, part in car:GetDescendants() do
			if part:IsA("BasePart") then
				part.AssemblyLinearVelocity = Vector3.zero
				part.AssemblyAngularVelocity = Vector3.zero
			end
		end
	elseif payload.action == "class" then
		local id = payload.value
		if typeof(id) == "string" and VehiclesConfig.classes[id] and (IS_STUDIO or PlayerData.ownsCar(player, id)) then
			chosenClass[player] = id
			local at = if car and car.PrimaryPart then car.PrimaryPart.CFrame else nil
			spawnCar(player, at)
		end
	end
end)

-- Проседание в грязи: водитель сообщает, насколько колёса ушли в грунт (м). Только для вида
-- (грязь вокруг колёс у всех игроков), на физику сервера не влияет.
local lastSink: { [Player]: number } = {}
Net.event("SinkReport").OnServerEvent:Connect(function(player: Player, depth: any)
	if typeof(depth) ~= "number" or depth ~= depth then
		return
	end
	local now = os.clock()
	if lastSink[player] and now - lastSink[player] < 0.2 then
		return
	end
	lastSink[player] = now
	local car = cars[player]
	if car then
		car:SetAttribute("Sink", math.clamp(depth, 0, 1))
	end
end)
Players.PlayerRemoving:Connect(function(player)
	lastSink[player] = nil
end)

-- Урон: клиент-водитель сообщает скорость удара, сервер проверяет и считает урон
local Damage = require(Shared.Vehicle.Damage)
local lastDamage: { [Player]: number } = {}
Net.event("DamageReport").OnServerEvent:Connect(function(player: Player, impact: any)
	if typeof(impact) ~= "number" or impact ~= impact or impact <= 0 then
		return
	end
	local now = os.clock()
	if lastDamage[player] and now - lastDamage[player] < 0.18 then
		return
	end
	lastDamage[player] = now
	local car = cars[player]
	if not car then
		return
	end
	local mul = car:GetAttribute("DamageMul")
	local dmg = Damage.fromImpact(math.min(impact, 60), if typeof(mul) == "number" then mul else 1)
	local health = car:GetAttribute("Health")
	if typeof(health) == "number" and dmg > 0 then
		car:SetAttribute("Health", math.max(0, health - dmg))
	end
end)

-- Грязь на кузове: раз в 0.5 с смотрим, по чему едет машина. Пыль/грязь/песок ~60 с до полной,
-- снег 30 с, вода отмывает за 15 с. Клиенты красят кузов по атрибутам Dirt и DirtColor.
local Surfaces = require(Shared.Config.Surfaces)
local dirtLevel: { [Instance]: number } = setmetatable({}, { __mode = "k" }) :: any
local dirtParams = RaycastParams.new()
dirtParams.FilterType = Enum.RaycastFilterType.Exclude
dirtParams.IgnoreWater = true
task.spawn(function()
	while true do
		task.wait(0.5)
		dirtParams.FilterDescendantsInstances = { vehiclesFolder }
		for _, car in vehiclesFolder:GetChildren() do
			local root = car:IsA("Model") and car.PrimaryPart
			if not root then
				continue
			end
			local dirt = dirtLevel[car] or 0
			local speed = root.AssemblyLinearVelocity.Magnitude
			local inWater = false
			local voxels = workspace.Terrain:ReadVoxels(Region3.new(root.Position - Vector3.new(2, 4, 2), root.Position + Vector3.new(2, 0, 2)):ExpandToGrid(4), 4)
			if voxels[1] and voxels[1][1] and voxels[1][1][1] == Enum.Material.Water then
				inWater = true
			end
			local newDirt = dirt
			if inWater then
				newDirt = math.max(0, dirt - 0.5 / 15)
			elseif speed > 2 then
				local hit = workspace:Raycast(root.Position, Vector3.new(0, -12, 0), dirtParams)
				local surface = Surfaces.get(hit and hit.Material)
				if surface.dust then
					local rate = if hit and hit.Material == Enum.Material.Snow then 1 / 30 else 1 / 60
					newDirt = math.min(1, dirt + 0.5 * rate)
					car:SetAttribute("DirtColor", surface.dust)
				end
			end
			dirtLevel[car] = newDirt
			-- в атрибут шагом 0.05, чтобы не гонять по сети каждую мелочь
			local shown = math.floor(newDirt * 20 + 0.5) / 20
			if car:GetAttribute("Dirt") ~= shown then
				car:SetAttribute("Dirt", shown)
			end
		end
	end
end)

-- Для других сервисов (хижины, быстрое перемещение): поставить новую машину игрока в точку
local spawnHook = Instance.new("BindableFunction")
spawnHook.Name = "OR_SpawnCarAt"
spawnHook.OnInvoke = function(player: Player, at: CFrame?)
	if at then
		pcall(function()
			player:RequestStreamAroundAsync((at :: CFrame).Position, 5)
		end)
	end
	spawnCar(player, at)
	return true
end
spawnHook.Parent = game:GetService("ServerStorage")

-- Только для Studio: хук для автотестов (переставить машину, сменить класс).
-- Вызов из execute_luau на сервере: game.ServerStorage.OR_DevHook:Invoke("place", cframe)
if game:GetService("RunService"):IsStudio() then
	local hook = Instance.new("BindableFunction")
	hook.Name = "OR_DevHook"
	hook.OnInvoke = function(command: string, arg: any, arg2: any)
		local player = Players:GetPlayers()[1]
		if not player then
			return "no player"
		end
		if command == "place" then
			spawnCar(player, arg)
			return "placed"
		elseif command == "class" then
			chosenClass[player] = arg
			spawnCar(player, arg2)
			return "class " .. tostring(arg)
		elseif command == "car" then
			return cars[player]
		end
		return "unknown"
	end
	hook.Parent = game:GetService("ServerStorage")
end

local lastPos: { [Player]: Vector3 } = {}
local statParams = RaycastParams.new()
statParams.FilterType = Enum.RaycastFilterType.Exclude
statParams.FilterDescendantsInstances = { vehiclesFolder }
statParams.IgnoreWater = true

-- Следим, чтобы владение физикой оставалось у водителя (Roblox может его сбросить,
-- например после присоединения троса).
task.spawn(function()
	while true do
		task.wait(2)
		for player, car in cars do
			local root = car.PrimaryPart
			if root and root.Parent and root:CanSetNetworkOwnership() then
				local ok, owner = pcall(root.GetNetworkOwner, root)
				if ok and owner ~= player then
					root:SetNetworkOwner(player)
				end
			end
			-- Пробег: машина и общий, плюс по типу земли (для достижений)
			if root and root.Parent then
				local last = lastPos[player]
				lastPos[player] = root.Position
				if last then
					local km = (root.Position - last).Magnitude / Units.METER / 1000
					if km > 0.0005 and km < 0.2 then
						local data = PlayerData.peek(player)
						local carData = data and data.cars[tostring(car:GetAttribute("Class"))]
						if carData then
							carData.distanceKm += km
						end
						PlayerData.addStat(player, "distanceKm", km)
						local hit = workspace:Raycast(root.Position, Vector3.new(0, -12, 0), statParams)
						if hit then
							PlayerData.addStat(player, "km_" .. hit.Material.Name, km)
						end
					end
				end
			end
			-- Упала под карту — вернуть на спавн
			if root and root.Position.Y < workspace.FallenPartsDestroyHeight + 50 then
				spawnCar(player)
			end
		end
	end
end)

