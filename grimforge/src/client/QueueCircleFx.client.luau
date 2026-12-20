--!strict
-- Свечение круга очереди на клиенте (задача 1.5, А10). Все числа и цвета в Config.QueueCircle.
-- Руны в два белых слоя (кромка и ядро) всегда своего цвета из Config. Яркость состояния
-- умножает силу свечения SurfaceGui (Brightness): она растёт ровно, в отличие от тёмного цвета (правка Л1).
-- Состояние круга в атрибуте QueueState: 0 пустой (тлеет, яркость слегка плавает),
-- 1 частично (Л4: чем больше игроков, тем ярче, от LevelOne к LevelFull), 2 полный (пульсирует
-- PulseHz раз в секунду). Число игроков из атрибутов очереди (Config.Queue.Attr). Переход плавный.
-- Для теста клавиши 1, 2, 3 меняют состояние всех кругов, только в Studio.

local CollectionService = game:GetService("CollectionService")
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local c = Config.QueueCircle
local edgeColor = Color3.fromRGB(c.EdgeColor[1], c.EdgeColor[2], c.EdgeColor[3])
local coreColor = Color3.fromRGB(c.CoreColor[1], c.CoreColor[2], c.CoreColor[3])

type CircleState = {
	model: Instance,
	gui: SurfaceGui,
	snake: { ImageLabel }, -- слои змея у круга на 4 (вращаются)
	fromLevel: number,
	level: number,
	changedAt: number,
	state: number,
}

local circles: { [Instance]: CircleState } = {}

-- Л5: картинки рун грузим сразу при входе, чтобы круги не стояли пустыми тёмными дисками
task.spawn(function()
	local ids = {}
	for _, pattern in c.Patterns do
		for _, id in pattern do
			table.insert(ids, id)
		end
	end
	pcall(function()
		ContentProvider:PreloadAsync(ids)
	end)
end)

local function stateLevel(state: number, t: number, model: Instance): number
	if state >= 2 then
		local wave = 0.5 - 0.5 * math.cos(2 * math.pi * c.PulseHz * t) -- 0..1, один раз за период
		return c.LevelFull * (1 - c.PulseDepth * wave)
	elseif state == 1 then
		local attr = Config.Queue.Attr
		local count = (model:GetAttribute(attr.Count) :: number?) or 1
		local max = (model:GetAttribute(attr.Max) :: number?) or 2
		local fill = if max > 1 then math.clamp((count - 1) / (max - 1), 0, 1) else 0
		return c.LevelOne + (c.LevelFull - c.LevelOne) * fill
	end
	local wobble = math.clamp(math.noise(t * c.EmptyWobbleSpeed, 0.5), -0.5, 0.5)
	return c.LevelEmpty * (1 + c.EmptyWobble * 2 * wobble)
end

local function track(model: Instance)
	if not model:IsDescendantOf(workspace) then
		return -- шаблон в ReplicatedStorage.Models не трогаем
	end
	-- круг приходит на клиент по частям: ждём деталь с рунами, её SurfaceGui и картинку
	local runesPart = model:WaitForChild("Runes", c.WaitTimeout)
	local gui = runesPart and runesPart:WaitForChild("RunesGui", c.WaitTimeout)
	local edge = gui and gui:WaitForChild("RunesEdge", c.WaitTimeout)
	local core = gui and gui:WaitForChild("RunesCore", c.WaitTimeout)
	if not (edge and edge:IsA("ImageLabel") and core and core:IsA("ImageLabel")) or circles[model] then
		return
	end
	if not gui:IsA("SurfaceGui") then
		return
	end
	edge.ImageColor3 = edgeColor
	core.ImageColor3 = coreColor
	local snake = {}
	for _, name in { "SnakeEdge", "SnakeCore" } do
		local img = gui:FindFirstChild(name)
		if img and img:IsA("ImageLabel") then
			img.ImageColor3 = if name == "SnakeEdge" then edgeColor else coreColor
			table.insert(snake, img)
		end
	end
	local state = (model:GetAttribute(c.StateAttribute) :: number?) or 0
	circles[model] = {
		model = model,
		gui = gui,
		snake = snake,
		fromLevel = c.LevelEmpty,
		level = c.LevelEmpty,
		changedAt = os.clock(),
		state = state,
	}
	model:GetAttributeChangedSignal(c.StateAttribute):Connect(function()
		local info = circles[model]
		if info then
			info.fromLevel = info.level
			info.changedAt = os.clock()
			info.state = (model:GetAttribute(c.StateAttribute) :: number?) or 0
		end
	end)
	model:GetAttributeChangedSignal(Config.Queue.Attr.Count):Connect(function()
		local info = circles[model]
		if info then
			info.fromLevel = info.level
			info.changedAt = os.clock()
			info.state = (model:GetAttribute(c.StateAttribute) :: number?) or 0
		end
	end)
end

for _, m in CollectionService:GetTagged(c.Tag) do
	task.spawn(track, m)
end
CollectionService:GetInstanceAddedSignal(c.Tag):Connect(function(m)
	task.spawn(track, m)
end)
CollectionService:GetInstanceRemovedSignal(c.Tag):Connect(function(m)
	circles[m] = nil
end)

RunService.RenderStepped:Connect(function()
	local now = os.clock()
	for _, info in circles do
		local target = stateLevel(info.state, now, info.model)
		local k = math.clamp((now - info.changedAt) / c.TransitionTime, 0, 1)
		k = k * k * (3 - 2 * k) -- плавно в начале и в конце перехода
		info.level = info.fromLevel + (target - info.fromLevel) * k
		info.gui.Brightness = c.GuiBrightness * info.level
	end
	-- змей медленно вращается вокруг круга (один оборот за SnakeTurnSeconds)
	local angle = (now / c.SnakeTurnSeconds * 360) % 360
	for _, info in circles do
		for _, img in info.snake do
			img.Rotation = angle
		end
	end
end)

-- тестовые клавиши: только в Studio, вне Studio не работают
if RunService:IsStudio() then
	local keys = { [Enum.KeyCode.One] = 0, [Enum.KeyCode.Two] = 1, [Enum.KeyCode.Three] = 2 }
	UserInputService.InputBegan:Connect(function(input, processed)
		local s = keys[input.KeyCode]
		if s == nil or processed then
			return
		end
		for m in circles do
			m:SetAttribute(c.StateAttribute, s)
		end
	end)
end
