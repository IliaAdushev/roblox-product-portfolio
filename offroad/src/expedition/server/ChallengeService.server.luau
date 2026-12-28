--!strict
-- Поведение испытаний во время заезда (шаблоны строит Challenges при постройке карты).
--   * Дерево на дороге: вес ствола считаем от веса машины, чтобы его можно было утащить тросом,
--     привязав к машине и отъехав (решение автора). Лёгкое: одна машина спокойно. Огромное: в
--     группе нужны две машины, соло тянет одна, но с трудом.
--   * Камни завала стоят намертво (атрибут Sleeping), пока на них не прицепят трос (WinchService).

local Players = game:GetService("Players")

local FRICTION = 0.4
-- масса дерева в массах машины. Машина тянет: на обычной передаче ~0.34 своего веса (мотор),
-- на пониженной до ~0.8 (сцепление). Сопротивление дерева = FRICTION * масса.
local EASY = 0.5 -- 0.2 веса: на обычной передаче
local HARD_SOLO = 0.7 -- 0.28 веса: тянется, на пониженной легко
local HARD_GROUP = 2.2 -- 0.88 веса: одной машине не сдвинуть, нужны двое

local function carMass(): number?
	local vehicles = workspace:FindFirstChild("Vehicles")
	if not vehicles then
		return nil
	end
	for _, car in vehicles:GetChildren() do
		local total = 0
		for _, p in car:GetDescendants() do
			if p:IsA("BasePart") and not p.Massless then
				total += p.Mass
			end
		end
		if total > 0 then
			return total
		end
	end
	return nil
end

local function rebalance()
	local map = workspace:FindFirstChild("Map")
	local static = map and map:FindFirstChild("Static")
	local tree = static and static:FindFirstChild("Challenge_Tree")
	local log = tree and tree:FindFirstChild("Log")
	local mass = carMass()
	if not tree or not log or not log:IsA("BasePart") or log:GetAttribute("Cleared") or not mass then
		return
	end
	local factor = if tree:GetAttribute("Variant") ~= "hard" then EASY elseif #Players:GetPlayers() <= 1 then HARD_SOLO else HARD_GROUP
	local others = 0
	for _, p in tree:GetDescendants() do
		if p:IsA("BasePart") and p ~= log and not p.Massless then
			others += p.Mass
		end
	end
	local volume = log.Size.X * log.Size.Y * log.Size.Z
	local density = math.clamp((factor * mass - others) / volume, 0.05, 2)
	log.CustomPhysicalProperties = PhysicalProperties.new(density, FRICTION, 0, 1, 1)
end

while workspace:GetAttribute("MapReady") ~= true do
	task.wait(0.5)
end
-- ждём первую машину (вес считается от неё)
while not carMass() do
	task.wait(1)
end
rebalance()

Players.PlayerAdded:Connect(function()
	task.delay(3, rebalance)
end)
Players.PlayerRemoving:Connect(function()
	task.defer(rebalance)
end)
