-- Прокачка базы игрока.
-- Уровни и цены в справочнике BaseLevels. Улучшить можно во вкладке "База" в инвентаре.
-- С уровнем растёт число мест для мутантов (атрибут игрока BaseSlots, его читает MutantBase)
-- и меняется вид загона: украшения копятся от уровня к уровню.
-- Уровень хранится в сохранении игрока (BaseLevel), а база выдаётся заново при каждом заходе,
-- поэтому украшения строятся на ту базу, которую игрок получил сейчас.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BaseLevels = require(ReplicatedStorage:WaitForChild("BaseLevels"))

local CONFIG = {
	RequestCooldown = 0.5,
}

local mapFolder = Workspace:WaitForChild("Map")

local decorFolder = Instance.new("Folder")
decorFolder.Name = "BaseDecor"
decorFolder.Parent = mapFolder

local remote = ReplicatedStorage:FindFirstChild("BaseUpgradeRemote")
if not remote then
	remote = Instance.new("RemoteEvent")
	remote.Name = "BaseUpgradeRemote"
	remote.Parent = ReplicatedStorage
end

local Block, Ball, Cyl = Enum.PartType.Block, Enum.PartType.Ball, Enum.PartType.Cylinder
local Mat = Enum.Material
local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2)

local WOOD = Color3.fromRGB(150, 108, 66)
local DARK_WOOD = Color3.fromRGB(96, 66, 42)
local HAY = Color3.fromRGB(230, 196, 104)
local STONE = Color3.fromRGB(150, 146, 138)
local GOLD = Color3.fromRGB(255, 200, 60)
local GLASS = Color3.fromRGB(200, 235, 230)
local DNA_GREEN = Color3.fromRGB(90, 240, 130)
local DNA_PINK = Color3.fromRGB(255, 100, 180)

-- Строитель украшений в координатах базы: (0,0,0) это центр верхней грани базы,
-- -Z смотрит к центру карты (там вход и точка возрождения).
local function makeBuilder(basePart, model)
	local origin = basePart.CFrame * CFrame.new(0, basePart.Size.Y / 2, 0)
	return function(name, shape, size, localCF, color, material, collide)
		local p = Instance.new("Part")
		p.Name = name
		p.Shape = shape
		p.Size = size
		p.CFrame = origin * localCF
		p.Color = color
		p.Material = material or Mat.SmoothPlastic
		p.Anchored = true
		p.CanCollide = collide or false
		p.CanTouch = false
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = model
		return p
	end
end

local DECOR = {}

-- Уровень 2: корыто с водой, тюки сена, горшки с цветами.
DECOR[2] = function(P)
	P("Trough", Block, Vector3.new(7, 1.6, 2.6), CFrame.new(-25, 0.8, 18), DARK_WOOD, Mat.Wood, true)
	P("Water", Block, Vector3.new(6.4, 0.2, 2), CFrame.new(-25, 1.55, 18), Color3.fromRGB(80, 160, 230), Mat.Glass)
	for i, pos in ipairs({ Vector3.new(24, 1.1, 25), Vector3.new(19, 1.1, 27), Vector3.new(24, 3.2, 26) }) do
		P("HayBale" .. i, Block, Vector3.new(4, 2.2, 2.8), CFrame.new(pos) * CFrame.Angles(0, i * 0.4, 0), HAY, Mat.Fabric, true)
	end
	for i, x in ipairs({ -28, 28 }) do
		P("Pot" .. i, Cyl, Vector3.new(1.4, 1.6, 1.6), CFrame.new(x, 0.7, -20) * UPRIGHT, Color3.fromRGB(190, 100, 70), Mat.Slate)
		for k = 1, 5 do
			local a = k * math.pi * 2 / 5
			P("Petal", Ball, Vector3.new(0.6, 0.3, 0.6), CFrame.new(x + math.cos(a) * 0.4, 1.8, -20 + math.sin(a) * 0.4),
				(i == 1) and Color3.fromRGB(255, 120, 170) or Color3.fromRGB(255, 220, 80))
		end
	end
end

-- Уровень 3: сарай у задней стены и фонари по углам.
DECOR[3] = function(P)
	local cx, cz = 0, 27
	P("ShedBack", Block, Vector3.new(14, 8, 0.6), CFrame.new(cx, 4, cz + 3), WOOD, Mat.WoodPlanks, true)
	for _, sx in ipairs({ -1, 1 }) do
		P("ShedSide", Block, Vector3.new(0.6, 8, 6), CFrame.new(cx + sx * 7, 4, cz), WOOD, Mat.WoodPlanks, true)
		P("Roof", Block, Vector3.new(8, 0.5, 7.4), CFrame.new(cx + sx * 3.6, 9.2, cz) * CFrame.Angles(0, 0, -sx * math.rad(28)),
			Color3.fromRGB(170, 60, 50), Mat.WoodPlanks, true)
	end
	P("ShedDoorFrame", Block, Vector3.new(5, 6, 0.3), CFrame.new(cx, 3, cz - 2.9), DARK_WOOD, Mat.Wood)
	for i, pos in ipairs({ Vector3.new(-29, 0, -29), Vector3.new(29, 0, -29), Vector3.new(-29, 0, 29), Vector3.new(29, 0, 29) }) do
		P("LampPost" .. i, Cyl, Vector3.new(7, 0.5, 0.5), CFrame.new(pos + Vector3.new(0, 3.5, 0)) * UPRIGHT, DARK_WOOD, Mat.Wood)
		local lamp = P("Lamp" .. i, Ball, Vector3.new(1.2, 1.2, 1.2), CFrame.new(pos + Vector3.new(0, 7.3, 0)), Color3.fromRGB(255, 220, 140), Mat.Neon)
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 210, 140)
		light.Range = 16
		light.Brightness = 1.2
		light.Parent = lamp
	end
end

-- Уровень 4: каменные дорожки и большая колба с ДНК.
DECOR[4] = function(P)
	for i = 0, 7 do
		P("PathStone", Block, Vector3.new(4.5, 0.2, 4), CFrame.new((i % 2) * 0.6 - 0.3, 0.1, -22 + i * 5.5), STONE, Mat.Slate)
	end
	local tx, tz = 26, 0
	P("TankBase", Cyl, Vector3.new(1, 5, 5), CFrame.new(tx, 0.5, tz) * UPRIGHT, Color3.fromRGB(70, 74, 82), Mat.Metal, true)
	local glass = P("TankGlass", Cyl, Vector3.new(8, 4, 4), CFrame.new(tx, 5, tz) * UPRIGHT, GLASS, Mat.Glass, true)
	glass.Transparency = 0.5
	local liquid = P("TankLiquid", Cyl, Vector3.new(6, 3.4, 3.4), CFrame.new(tx, 4, tz) * UPRIGHT, DNA_GREEN, Mat.Neon)
	P("TankLid", Cyl, Vector3.new(0.8, 4.6, 4.6), CFrame.new(tx, 9.3, tz) * UPRIGHT, Color3.fromRGB(70, 74, 82), Mat.Metal)
	local bubbles = Instance.new("ParticleEmitter")
	bubbles.Color = ColorSequence.new(Color3.fromRGB(200, 255, 210))
	bubbles.Size = NumberSequence.new(0.3)
	bubbles.Rate = 6
	bubbles.Lifetime = NumberRange.new(1.5)
	bubbles.Speed = NumberRange.new(2)
	bubbles.EmissionDirection = Enum.NormalId.Right
	bubbles.Parent = liquid
	local light = Instance.new("PointLight")
	light.Color = DNA_GREEN
	light.Range = 14
	light.Parent = liquid
end

-- Уровень 5: золотая арка над входом и светящаяся спираль ДНК.
DECOR[5] = function(P)
	for _, sx in ipairs({ -1, 1 }) do
		P("ArchPillar", Block, Vector3.new(1.4, 12, 1.4), CFrame.new(sx * 7, 6, -31), GOLD, Mat.Metal, true)
	end
	P("ArchTop", Block, Vector3.new(16, 1.6, 1.6), CFrame.new(0, 12.4, -31), GOLD, Mat.Metal, true)
	P("ArchGem", Ball, Vector3.new(2.2, 2.2, 2.2), CFrame.new(0, 14, -31), DNA_PINK, Mat.Neon)
	local hx, hz = -26, 0
	P("HelixBase", Cyl, Vector3.new(1, 5, 5), CFrame.new(hx, 0.5, hz) * UPRIGHT, GOLD, Mat.Metal, true)
	for i = 0, 15 do
		local t = i / 15
		local a = t * math.pi * 4
		local y = 1.5 + t * 10
		P("HelixA", Ball, Vector3.new(0.9, 0.9, 0.9), CFrame.new(hx + math.cos(a) * 1.6, y, hz + math.sin(a) * 1.6), DNA_GREEN, Mat.Neon)
		P("HelixB", Ball, Vector3.new(0.9, 0.9, 0.9), CFrame.new(hx - math.cos(a) * 1.6, y, hz - math.sin(a) * 1.6), DNA_PINK, Mat.Neon)
		if i % 2 == 0 then
			P("HelixRung", Cyl, Vector3.new(3.2, 0.25, 0.25), CFrame.new(hx, y, hz) * CFrame.Angles(0, -a, 0), Color3.fromRGB(240, 240, 250))
		end
	end
	local top = P("HelixStar", Ball, Vector3.new(1.4, 1.4, 1.4), CFrame.new(hx, 12.5, hz), GOLD, Mat.Neon)
	local light = Instance.new("PointLight")
	light.Color = GOLD
	light.Range = 18
	light.Parent = top
end

local decorByPlayer = {}

local function getBasePart(player)
	local baseName = player:GetAttribute("BaseName")
	return baseName and mapFolder:FindFirstChild(baseName)
end

-- Табличка над базой: имя игрока и уровень.
local function updateSign(player, level)
	local basePart = getBasePart(player)
	local label = basePart and basePart:FindFirstChild("SignAnchor")
	label = label and label:FindFirstChildWhichIsA("BillboardGui")
	label = label and label:FindFirstChild("NameLabel")
	if label then
		label.Text = player.DisplayName .. " · ур. " .. level
	end
end

local function rebuildDecor(player)
	if decorByPlayer[player] then
		decorByPlayer[player]:Destroy()
		decorByPlayer[player] = nil
	end
	local basePart = getBasePart(player)
	if not basePart then return end
	local level = _G.Money.GetBaseLevel(player)
	local model = Instance.new("Model")
	model.Name = "Decor_" .. player.UserId
	local P = makeBuilder(basePart, model)
	for lvl = 2, level do
		if DECOR[lvl] then
			DECOR[lvl](P)
		end
	end
	model.Parent = decorFolder
	decorByPlayer[player] = model
end

local function applyLevel(player)
	local level = _G.Money.GetBaseLevel(player)
	player:SetAttribute("BaseLevel", level)
	player:SetAttribute("BaseSlots", BaseLevels.Slots(level))
	updateSign(player, level)
	rebuildDecor(player)
end

local function sendInfo(player)
	remote:FireClient(player, "Info", _G.Money.GetBaseLevel(player))
end

local function watchPlayer(player)
	local function ready()
		-- База выдаётся BaseManager при заходе; ждём её имя, если ещё не выдана.
		local waited = 0
		while not player:GetAttribute("BaseName") and waited < 10 and player.Parent do
			waited += task.wait(0.2)
		end
		if player.Parent then
			applyLevel(player)
		end
	end
	if player:GetAttribute("DataLoaded") then
		task.spawn(ready)
	else
		local conn
		conn = player:GetAttributeChangedSignal("DataLoaded"):Connect(function()
			if player:GetAttribute("DataLoaded") then
				conn:Disconnect()
				ready()
			end
		end)
	end
end

Players.PlayerAdded:Connect(watchPlayer)
for _, p in ipairs(Players:GetPlayers()) do
	watchPlayer(p)
end

local lastRequest = {}
Players.PlayerRemoving:Connect(function(player)
	lastRequest[player] = nil
	if decorByPlayer[player] then
		decorByPlayer[player]:Destroy()
		decorByPlayer[player] = nil
	end
end)

remote.OnServerEvent:Connect(function(player, action)
	if not _G.Money or not player:GetAttribute("DataLoaded") then return end
	local now = os.clock()
	if lastRequest[player] and now - lastRequest[player] < CONFIG.RequestCooldown then
		remote:FireClient(player, "Result", false, "Секунду...")
		return
	end
	lastRequest[player] = now

	if action == "RequestInfo" then
		sendInfo(player)
	elseif action == "Upgrade" then
		local level = _G.Money.GetBaseLevel(player)
		if level >= BaseLevels.Max then
			remote:FireClient(player, "Result", false, "База уже максимального уровня")
			return
		end
		local nextInfo = BaseLevels.Get(level + 1)
		if not _G.Money.Spend(player, nextInfo.Price) then
			remote:FireClient(player, "Result", false, "Нужно $" .. nextInfo.Price)
			return
		end
		_G.Money.SetBaseLevel(player, level + 1)
		applyLevel(player)
		remote:FireClient(player, "Result", true, "База улучшена: " .. nextInfo.Name .. "!")
		sendInfo(player)
	end
end)
