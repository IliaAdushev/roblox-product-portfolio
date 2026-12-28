--!strict
-- Колея в грязи (как в SnowRunner): где колёса проехали по грязи, земля продавливается.
-- Каждый проезд глубже, буксование копает сильнее. Меняем настоящий рельеф на сервере,
-- поэтому колею видят все и колёса проваливаются физически (между колеями остаётся гребень).
--
-- Водитель присылает точки касания колёс с грязью (MudContact: { {pos, moved, dig}, ... }), сервер
-- проверяет, что точки рядом с его машиной и под ними правда грязь, и опускает колонку рельефа.
-- Рельеф из клеток 4x4 стада: опускаем верх колонки плавно (меняем заполненность верхней клетки).

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Net"))

local VOXEL = 4
local STEP = 0.18 -- на сколько стадов опускается колонка за один проезд колеса
local DIG_BONUS = 0.35 -- добавка при сильной пробуксовке (dig = 0..1)
local MAX_DEPTH = 1.4 -- обычная грязь: колея до ~0.4 м
local MAX_DEPTH_DEEP = 2.8 -- трясина
local terrain = workspace.Terrain

-- сколько уже продавлено в колонке (ключ "i,k")
local carved: { [string]: number } = {}
local lastReport: { [Player]: number } = {}

local function carOf(player: Player): Model?
	local name = player:GetAttribute("CarName")
	local vehicles = workspace:FindFirstChild("Vehicles")
	local car = vehicles and typeof(name) == "string" and vehicles:FindFirstChild(name)
	return if car and car:IsA("Model") then car else nil
end

local function inDeepMud(p: Vector3): boolean
	for _, zone in CollectionService:GetTagged("DeepMud") do
		if zone:IsA("BasePart") then
			local q = zone.CFrame:PointToObjectSpace(p)
			local h = zone.Size / 2
			if math.abs(q.X) <= h.X and math.abs(q.Y) <= h.Y and math.abs(q.Z) <= h.Z then
				return true
			end
		end
	end
	return false
end

-- Опустить поверхность колонки, в которой лежит точка p, на amount стадов (не глубже limit)
local function press(p: Vector3, amount: number, limit: number)
	local i = math.floor(p.X / VOXEL)
	local k = math.floor(p.Z / VOXEL)
	local key = i .. "," .. k
	local done = carved[key] or 0
	if done >= limit then
		return
	end
	local delta = math.min(amount, limit - done)
	-- столбик из 4 клеток вокруг поверхности
	local baseY = (math.floor(p.Y / VOXEL) - 2) * VOXEL
	local region = Region3.new(Vector3.new(i * VOXEL, baseY, k * VOXEL), Vector3.new((i + 1) * VOXEL, baseY + 4 * VOXEL, (k + 1) * VOXEL))
	local mats, occs = terrain:ReadVoxels(region, VOXEL)
	local col = occs[1]
	local mcol = mats[1]
	if not col then
		return
	end
	-- высота поверхности в колонке = сумма заполненности (заполнено снизу вверх)
	local fill = 0
	for b = 1, #col do
		fill += col[b][1]
	end
	local newFill = math.max(0, fill - delta / VOXEL)
	for b = 1, #col do
		local o = math.clamp(newFill - (b - 1), 0, 1)
		col[b][1] = o
		if o <= 0 then
			mcol[b][1] = Enum.Material.Air
		elseif mcol[b][1] == Enum.Material.Air then
			mcol[b][1] = Enum.Material.Mud
		end
	end
	terrain:WriteVoxels(region, VOXEL, mats, occs)
	carved[key] = done + delta
end

Net.event("MudContact").OnServerEvent:Connect(function(player: Player, points: any)
	if typeof(points) ~= "table" then
		return
	end
	local now = os.clock()
	if lastReport[player] and now - lastReport[player] < 0.2 then
		return
	end
	lastReport[player] = now
	local car = carOf(player)
	local root = car and car.PrimaryPart
	if not root then
		return
	end
	local seen: { [string]: boolean } = {}
	for n, item in points do
		if n > 16 or typeof(item) ~= "table" then
			break
		end
		local pos, moved, dig = item[1], item[2], item[3]
		if typeof(pos) ~= "Vector3" or typeof(moved) ~= "boolean" or typeof(dig) ~= "number" or pos ~= pos then
			continue
		end
		if (pos - root.Position).Magnitude > 20 then
			continue
		end
		-- под точкой правда грязь
		local probe = Region3.new(pos - Vector3.new(1, 3, 1), pos + Vector3.new(1, 1, 1)):ExpandToGrid(VOXEL)
		local mats = terrain:ReadVoxels(probe, VOXEL)
		-- (у таблицы ReadVoxels есть ещё поле Size, поэтому перебираем по номерам)
		local isMud = false
		for a = 1, #mats do
			for b = 1, #mats[a] do
				for c = 1, #mats[a][b] do
					if mats[a][b][c] == Enum.Material.Mud then
						isMud = true
					end
				end
			end
		end
		if not isMud then
			continue
		end
		-- одна колонка за раз от одной машины (две колёсные точки в одной клетке не давят вдвое)
		local key = math.floor(pos.X / VOXEL) .. "," .. math.floor(pos.Z / VOXEL)
		if seen[key] then
			continue
		end
		seen[key] = true
		local limit = if inDeepMud(pos) then MAX_DEPTH_DEEP else MAX_DEPTH
		-- проехал = колонка продавилась на шаг; буксует на месте = копает (присылается не чаще раза в 0.6 с)
		press(pos, (if moved then STEP else 0) + DIG_BONUS * math.clamp(dig, 0, 1), limit)
	end
end)

Players.PlayerRemoving:Connect(function(player)
	lastReport[player] = nil
end)
