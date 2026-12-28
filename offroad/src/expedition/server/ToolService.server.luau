--!strict
-- Инструменты в экспедиции (research.md 2.5): доски, якорь для лебёдки, домкрат, ремкомплект.
-- Ячейки игрока хранятся атрибутами: Slot1Tool = "planks", Slot1Count = 3 ... SlotCount = 4.
-- Счёт = бесплатные на эту миссию (Tools.free, пополняются в хижинах) + купленные в лобби (профиль).
-- Клиент присылает, куда поставить; сервер проверяет дистанцию и ставит сам.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Units = require(Shared.Config.Units)
local Tools = require(Shared.Config.Tools)
local PlayerData = require(game:GetService("ServerScriptService"):WaitForChild("Common"):WaitForChild("PlayerData"))
local Planks = require(Shared.Vehicle.Planks)
local Shop = require(Shared.Config.Shop)
local Monetization = require(game:GetService("ServerScriptService"):WaitForChild("Common"):WaitForChild("Monetization"))
local notify = Net.event("Notify")

local M = Units.METER
local PLACED_LIFETIME = 300 -- секунд, потом доски и якоря исчезают
local MAX_PLACED_PER_PLAYER = 8

-- доска, пока ложится, не задевает машины (иначе колёса сдвинут её раньше, чем она встанет)
local PhysicsService = game:GetService("PhysicsService")
local Builder = require(Shared.Vehicle.Builder)
local SETTLING = "PlankSettling"
PhysicsService:RegisterCollisionGroup(SETTLING)
PhysicsService:RegisterCollisionGroup(Builder.WHEEL_GROUP)
PhysicsService:RegisterCollisionGroup(Builder.BODY_GROUP)
PhysicsService:CollisionGroupSetCollidable(SETTLING, Builder.WHEEL_GROUP, false)
PhysicsService:CollisionGroupSetCollidable(SETTLING, Builder.BODY_GROUP, false)
local ANCHOR_GROUP = "PlacedAnchor"
PhysicsService:RegisterCollisionGroup(ANCHOR_GROUP)
PhysicsService:CollisionGroupSetCollidable(ANCHOR_GROUP, Builder.WHEEL_GROUP, false)
PhysicsService:CollisionGroupSetCollidable(ANCHOR_GROUP, Builder.BODY_GROUP, false)

local placedFolder = Instance.new("Folder")
placedFolder.Name = "PlacedTools"
placedFolder.Parent = workspace

-- Бесплатные инструменты, оставшиеся у игрока в этой миссии
local freeLeft: { [Player]: { [string]: number } } = {}

local placedBy: { [Player]: { Instance } } = {}
local lastUse: { [Player]: number } = {}

local function carOf(player: Player): Model?
	local name = player:GetAttribute("CarName")
	local vehicles = workspace:FindFirstChild("Vehicles")
	local car = vehicles and typeof(name) == "string" and vehicles:FindFirstChild(name)
	return if car and car:IsA("Model") then car else nil
end

local function showSlots(player: Player)
	local free = freeLeft[player] or {}
	player:SetAttribute("SlotCount", #Tools.order)
	for i, tool in Tools.order do
		player:SetAttribute("Slot" .. i .. "Tool", tool)
		player:SetAttribute("Slot" .. i .. "Count", (free[tool] or 0) + PlayerData.stock(player, tool))
	end
end

-- Пополнить бесплатные (начало миссии, хижина, возрождение)
local function refill(player: Player)
	local free = {}
	-- VIP в стране с запретом платных случайных предметов: вместо бонуса монет +1 каждого вида
	local extra = if Monetization.hasPass(player, Shop.vip.gamePassId, "OR_TestVIP") and Monetization.paidRandomRestricted(player) then Shop.vip.restrictedFreeTools else 0
	for _, tool in Tools.order do
		free[tool] = Tools.list[tool].free + extra
	end
	freeLeft[player] = free
	showSlots(player)
end

local function slotOf(player: Player, tool: string): number?
	for i, t in Tools.order do
		if t == tool then
			local free = freeLeft[player]
			if (free and (free[tool] or 0) > 0) or PlayerData.stock(player, tool) > 0 then
				return i
			end
		end
	end
	return nil
end

-- Потратить: сначала бесплатный, потом купленный
local function consume(player: Player, slot: number)
	local tool = Tools.order[slot]
	local free = freeLeft[player]
	if free and (free[tool] or 0) > 0 then
		free[tool] -= 1
	else
		PlayerData.useStock(player, tool)
	end
	showSlots(player)
end

local function track(player: Player, instance: Instance)
	local list = placedBy[player] or {}
	placedBy[player] = list
	table.insert(list, instance)
	while #list > MAX_PLACED_PER_PLAYER do
		local old = table.remove(list, 1)
		if old then
			old:Destroy()
		end
	end
	task.delay(PLACED_LIFETIME, function()
		if instance.Parent then
			instance:Destroy()
		end
	end)
end

local function groundParams(ignore: { Instance }): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.IgnoreWater = true
	return params
end

local function groundY(x: number, z: number, from: number, params: RaycastParams): number?
	local hit = workspace:Raycast(Vector3.new(x, from + 40, z), Vector3.new(0, -120, 0), params)
	return if hit then hit.Position.Y else nil
end

-- Доска "начало-конец" (правила в shared Planks). Физическая: лежит на опорах сама.
-- Возвращает true или причину отказа.
local function placePlank(player: Player, a: Vector3, b: Vector3): (boolean, string?)
	local params = groundParams({ workspace:FindFirstChild("Vehicles") :: Instance })
	local layout = Planks.layout(a, b, params)
	if not layout.ok then
		return false, layout.reason
	end
	local p0, p1 = layout.p0, layout.p1
	local plank = Instance.new("Part")
	plank.Name = "Plank_" .. player.UserId
	plank.Size = Vector3.new(Planks.WIDTH, Planks.THICK, (p1 - p0).Magnitude + 1)
	plank.CFrame = CFrame.lookAt((p0 + p1) / 2 + Vector3.new(0, 0.05, 0), p1 + Vector3.new(0, 0.05, 0))
	plank.Material = Enum.Material.WoodPlanks
	plank.Color = Color3.fromRGB(164, 120, 74)
	-- тяжёлая и шершавая: под колесом не уезжает, но с края упасть может
	plank.CustomPhysicalProperties = PhysicalProperties.new(1.2, 1.4, 0, 10, 1)
	plank.TopSurface = Enum.SurfaceType.Smooth
	plank.Anchored = false
	plank.CollisionGroup = SETTLING
	-- забрать обратно (кто забрал, тому и доска)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "PickUp"
	prompt.ActionText = "Забрать доску"
	prompt.KeyboardKeyCode = Enum.KeyCode.Z
	prompt.GamepadKeyCode = Enum.KeyCode.DPadDown
	prompt.HoldDuration = 0.8
	prompt.MaxActivationDistance = 30
	prompt.RequiresLineOfSight = false
	prompt.Parent = plank
	prompt.Triggered:Connect(function(by: Player)
		if not plank.Parent then
			return
		end
		plank:Destroy()
		local free = freeLeft[by]
		if free then
			free.planks = (free.planks or 0) + 1
			showSlots(by)
		end
	end)
	plank.Parent = placedFolder
	CollectionService:AddTag(plank, "Planks")
	-- владение физикой у сервера: доска одна для всех, не дёргается у разных игроков по-разному
	plank:SetNetworkOwner(nil)
	track(player, plank)
	-- доска ложится сама; когда успокоилась, фиксируем (под колёсами не разъезжается).
	-- Положил на самый край опоры = сорвётся и упадёт.
	task.spawn(function()
		local startY = plank.Position.Y
		local still = 0
		for _ = 1, 50 do
			task.wait(0.1)
			if not plank.Parent then
				return
			end
			if plank.Position.Y < startY - 12 then
				notify:FireClient(player, "Доска сорвалась в пропасть")
				task.wait(3)
				plank:Destroy()
				return
			end
			if plank.AssemblyLinearVelocity.Magnitude < 0.3 and plank.AssemblyAngularVelocity.Magnitude < 0.3 then
				still += 0.1
				if still >= 0.5 then
					plank.Anchored = true
					plank.CollisionGroup = "Default"
					return
				end
			else
				still = 0
			end
		end
		if plank.Parent then
			plank.Anchored = true
			plank.CollisionGroup = "Default"
		end
	end)
	return true, nil
end

-- Якорь: столбик, к которому цепляется лебёдка (тег WinchPoint)
local function placeAnchor(player: Player, position: Vector3): boolean
	local params = groundParams({ workspace:FindFirstChild("Vehicles") :: Instance })
	local y = groundY(position.X, position.Z, position.Y, params)
	if not y then
		return false
	end
	local post = Instance.new("Part")
	post.Name = "Anchor_" .. player.UserId
	post.Anchored = true
	post.Size = Vector3.new(0.9, 3.6, 0.9)
	post.CFrame = CFrame.new(position.X, y + 1.4, position.Z)
	post.Material = Enum.Material.Metal
	post.Color = Color3.fromRGB(230, 170, 40)
	post.Parent = placedFolder
	local cap = Instance.new("Part")
	cap.Name = "Cap"
	cap.Anchored = true
	cap.CanCollide = false
	cap.Shape = Enum.PartType.Ball
	cap.Size = Vector3.new(1.4, 1.4, 1.4)
	cap.CFrame = post.CFrame * CFrame.new(0, 1.9, 0)
	cap.Color = Color3.fromRGB(200, 40, 30)
	cap.Material = Enum.Material.SmoothPlastic
	cap.Parent = post
	CollectionService:AddTag(post, "WinchPoint")
	-- машины об якорь не цепляются (поставил на мосту, не перекрыл дорогу) и его можно забрать
	post.CollisionGroup = ANCHOR_GROUP
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "PickUp"
	prompt.ActionText = "Забрать якорь"
	prompt.KeyboardKeyCode = Enum.KeyCode.Z
	prompt.GamepadKeyCode = Enum.KeyCode.DPadDown
	prompt.HoldDuration = 0.6
	prompt.MaxActivationDistance = 30
	prompt.RequiresLineOfSight = false
	prompt.Parent = post
	prompt.Triggered:Connect(function(by: Player)
		if not post.Parent then
			return
		end
		post:Destroy()
		local free = freeLeft[by]
		if free then
			free.anchor = (free.anchor or 0) + 1
			showSlots(by)
		end
	end)
	track(player, post)
	return true
end

-- Домкрат (решение автора: не телепорт): поднимает машину на месте на ~0.7 м и выравнивает,
-- держит jack.hold секунд, чтобы подложить доски под колёса, потом опускает. Работает, только
-- когда машина почти стоит.
local function useJack(player: Player, car: Model): boolean
	local root = car.PrimaryPart
	if not root or car:GetAttribute("Jacked") or car:GetAttribute("Broken") then
		return false
	end
	if root.AssemblyLinearVelocity.Magnitude > 2 * M then
		notify:FireClient(player, "Домкрат: сначала остановись")
		return false
	end
	local look = root.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 0.05 then
		flat = Vector3.new(0, 0, -1)
	end
	local def = Tools.list.jack
	local start = root.CFrame
	local level = CFrame.lookAt(start.Position, start.Position + flat.Unit)
	local offset = root.CFrame:ToObjectSpace(car:GetPivot())
	car:SetAttribute("Jacked", true)
	root.Anchored = true
	task.spawn(function()
		-- плавный подъём
		local steps = 20
		for k = 1, steps do
			if not root.Parent then
				return
			end
			local t = k / steps
			local cf = start:Lerp(level, t) + Vector3.new(0, def.lift * M * t, 0)
			car:PivotTo(cf * offset)
			task.wait(def.liftSeconds / steps)
		end
		notify:FireClient(player, string.format("Домкрат: машина поднята на %d с, подложи доски под колёса (1)", def.hold))
		task.wait(def.hold)
		if root.Parent then
			for _, part in car:GetDescendants() do
				if part:IsA("BasePart") then
					part.AssemblyLinearVelocity = Vector3.zero
					part.AssemblyAngularVelocity = Vector3.zero
				end
			end
			root.Anchored = false
			car:SetAttribute("Jacked", nil)
			if root:CanSetNetworkOwnership() then
				root:SetNetworkOwner(player)
			end
		end
	end)
	return true
end

local function useRepair(target: Model): boolean
	local health = target:GetAttribute("Health")
	if typeof(health) == "number" and health >= 100 then
		return false
	end
	target:SetAttribute("Health", Tools.list.repair.heal)
	return true
end

Net.event("ToolUse").OnServerEvent:Connect(function(player: Player, payload: any)
	if typeof(payload) ~= "table" or typeof(payload.tool) ~= "string" then
		return
	end
	local now = os.clock()
	if lastUse[player] and now - lastUse[player] < 0.6 then
		return
	end
	local car = carOf(player)
	local root = car and car.PrimaryPart
	if not car or not root then
		return
	end
	local slot = slotOf(player, payload.tool)
	if not slot then
		return
	end
	lastUse[player] = now
	local ok = false
	if payload.tool == "planks" and typeof(payload.a) == "Vector3" and typeof(payload.b) == "Vector3" then
		local reach = Tools.list.planks.range * M + 6
		if (payload.a - root.Position).Magnitude > reach and (payload.b - root.Position).Magnitude > reach then
			notify:FireClient(player, "Доска: слишком далеко от машины")
			return
		end
		local placed, reason = placePlank(player, payload.a, payload.b)
		if not placed then
			notify:FireClient(player, "Доска: " .. tostring(reason))
			return
		end
		ok = true
	elseif payload.tool == "anchor" and typeof(payload.position) == "Vector3" then
		local range = car:GetAttribute("WinchRangeM")
		local r = (if typeof(range) == "number" then range else Tools.winch.baseRange) * M
		if (payload.position - root.Position).Magnitude <= r + 6 then
			ok = placeAnchor(player, payload.position)
		end
	elseif payload.tool == "jack" then
		ok = useJack(player, car)
	elseif payload.tool == "repair" then
		local target = car
		if typeof(payload.target) == "Instance" and payload.target:IsA("Model") and payload.target.Parent == car.Parent then
			local other = payload.target :: Model
			local otherRoot = other.PrimaryPart
			if otherRoot and (otherRoot.Position - root.Position).Magnitude <= Tools.list.repair.range * M then
				target = other
				player:SetAttribute("OR_Helped", true) -- починил друга (для итогов)
			end
		end
		ok = useRepair(target)
	end
	if ok then
		consume(player, slot)
	end
end)

local refillEvent = game:GetService("ServerStorage"):WaitForChild("OR_RefillTools") :: BindableEvent
refillEvent.Event:Connect(function(player: Player)
	refill(player)
end)

local function watch(player: Player)
	task.spawn(function()
		PlayerData.get(player)
		refill(player)
	end)
	-- купили снаряжение / потратили: обновить счёт
	player:GetAttributeChangedSignal("ToolStock"):Connect(function()
		showSlots(player)
	end)
end
Players.PlayerAdded:Connect(watch)
for _, p in Players:GetPlayers() do
	watch(p)
end
Players.PlayerRemoving:Connect(function(player)
	for _, inst in placedBy[player] or {} do
		inst:Destroy()
	end
	placedBy[player] = nil
	freeLeft[player] = nil
end)

-- Для Studio-тестов и для хижин/механика позже
if RunService:IsStudio() then
	local hook = Instance.new("BindableFunction")
	hook.Name = "OR_ToolHook"
	hook.OnInvoke = function(command: string)
		local player = Players:GetPlayers()[1]
		if command == "refill" then
			refill(player)
			return true
		end
		return nil
	end
	hook.Parent = game:GetService("ServerStorage")
end
