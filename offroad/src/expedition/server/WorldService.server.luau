--!strict
-- Время суток и погода (Config/World.luau). Сервер ведёт одно состояние на всех:
--   Lighting.ClockTime (реплицируется сам),
--   Workspace.Weather = id погоды, Workspace.Wetness = 0..1 мокрость земли,
--   Workspace.Lightning = номер вспышки (клиенты рисуют молнию и гром).
-- Старт и погода зависят от сида заезда.

local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local World = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("World"))
local Events = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Events"))

local seed = workspace:GetAttribute("Seed")
local waited = 0
while typeof(seed) ~= "number" and waited < 10 do
	task.wait(0.2)
	waited += 0.2
	seed = workspace:GetAttribute("Seed")
end
local rng = Random.new((if typeof(seed) == "number" then seed else os.time()) + 77)

-- ивент заезда (ставит MapLoader до постройки карты)
while workspace:GetAttribute("Event") == nil and waited < 20 do
	task.wait(0.2)
	waited += 0.2
end
local event = Events.current()

-- погоды, которые бывают в этот ивент
local function allowed(ids: { string }): { string }
	local only = event.weathers
	if not only then
		local out = {}
		for _, id in ids do
			if id ~= "snow" then -- снегопад только зимой
				table.insert(out, id)
			end
		end
		return out
	end
	local out = {}
	for _, id in ids do
		if table.find(only, id) then
			table.insert(out, id)
		end
	end
	return if #out > 0 then out else only
end

local function weighted(ids: { string }): string
	local total = 0
	for _, id in ids do
		total += World.weathers[id].weight
	end
	local roll = rng:NextNumber() * total
	for _, id in ids do
		roll -= World.weathers[id].weight
		if roll <= 0 then
			return id
		end
	end
	return ids[#ids]
end

Lighting.ClockTime = World.startHours[rng:NextInteger(1, #World.startHours)] + rng:NextNumber(0, 0.8)
-- начинаем с хорошей или облачной погоды: первое впечатление
local weather = event.startWeather or "clear" -- заезд начинается в ясную погоду (решение автора), в ивент своя
local wetness = 0
local nextChange = os.clock() + rng:NextNumber(World.weatherMin, World.weatherMax)
local nextLightning = math.huge
local lightningCount = 0
local frozenTime = false -- в Studio можно остановить время для тестов

workspace:SetAttribute("Weather", weather)
-- ветер высокогорья (зона 3): направление на весь заезд
do
	local a = rng:NextNumber(0, 2 * math.pi)
	workspace:SetAttribute("WindDir", Vector3.new(math.cos(a), 0, math.sin(a)))
	-- буря: ветер по всей горе (доля веса машины) с порывами; клиент Driving
	workspace:SetAttribute("WindStrength", event.wind)
	workspace:SetAttribute("WindGust", event.gust)
end
workspace:SetAttribute("Wetness", 0)
workspace:SetAttribute("Lightning", 0)

local function setWeather(id: string)
	if not World.weathers[id] then
		return
	end
	weather = id
	workspace:SetAttribute("Weather", id)
	nextLightning = if World.weathers[id].lightning then os.clock() + rng:NextNumber(4, 10) else math.huge
end
setWeather(weather)

local acc = 0
RunService.Heartbeat:Connect(function(dt)
	acc += dt
	if acc < 0.25 then
		return
	end
	local step = acc
	acc = 0
	if not frozenTime then
		Lighting.ClockTime = (Lighting.ClockTime + step * 24 / World.daySeconds) % 24
	end
	local now = os.clock()
	if now >= nextChange then
		setWeather(weighted(allowed(World.next[weather] or { "clear" })))
		nextChange = now + rng:NextNumber(World.weatherMin, World.weatherMax)
	end
	local rain = World.weathers[weather].rain
	if rain > 0 then
		wetness = math.min(1, wetness + step * World.wetRate * rain)
	else
		wetness = math.max(0, wetness - step * World.dryRate)
	end
	wetness = math.max(wetness, event.wetness or 0) -- паводок: земля всё время мокрая
	workspace:SetAttribute("Wetness", math.floor(wetness * 100) / 100)
	if now >= nextLightning then
		lightningCount += 1
		workspace:SetAttribute("Lightning", lightningCount)
		nextLightning = now + rng:NextNumber(6, 16)
	end
end)

-- Лагерь: "Переждать" (как палатка в оригинале). Ночью до утра, днём +2 часа, тучи расходятся.
-- Действует на всю группу, поэтому перерыв между ожиданиями 4 минуты.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Net"))
local notify = Net.event("Notify")
local WAIT_COOLDOWN = 240
local lastWait = -math.huge

local function waitOut(player: Player)
	local now = os.clock()
	if now - lastWait < WAIT_COOLDOWN then
		notify:FireClient(player, string.format("Ждать снова можно через %d с", math.ceil(WAIT_COOLDOWN - (now - lastWait))))
		return
	end
	lastWait = now
	local clock = Lighting.ClockTime
	if clock >= World.lightsAfter or clock < World.lightsBefore then
		Lighting.ClockTime = 7.2 -- переночевали
	else
		Lighting.ClockTime = (clock + 2) % 24
	end
	setWeather(weighted(allowed({ "clear", "cloudy" })))
	nextChange = now + rng:NextNumber(World.weatherMin, World.weatherMax)
	for _, p in Players:GetPlayers() do
		notify:FireClient(p, player.DisplayName .. " переждал в лагере: время прошло, небо прояснилось")
	end
end

local function addWaitPrompt(cabin: Instance)
	local base = if cabin:IsA("Model") then cabin.PrimaryPart else nil
	if not base or base:FindFirstChild("WaitPrompt") then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "WaitPrompt"
	prompt.ActionText = "Переждать"
	prompt.ObjectText = "Лагерь: ночь до утра или +2 часа, ясная погода"
	prompt.KeyboardKeyCode = Enum.KeyCode.T -- E занята лебёдкой
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonY
	prompt.HoldDuration = 1.2
	prompt.MaxActivationDistance = 40
	prompt.RequiresLineOfSight = false
	prompt.Parent = base
	prompt.Triggered:Connect(waitOut)
end

task.spawn(function()
	while workspace:GetAttribute("MapReady") ~= true do
		task.wait(0.5)
	end
	for _, cabin in CollectionService:GetTagged("Cabin") do
		addWaitPrompt(cabin)
	end
	CollectionService:GetInstanceAddedSignal("Cabin"):Connect(addWaitPrompt)
end)

-- Для тестов в Studio: game.ServerStorage.OR_WorldHook:Invoke("weather", "storm") / ("time", 21) / ("wet", 1)
if RunService:IsStudio() then
	local hook = Instance.new("BindableFunction")
	hook.Name = "OR_WorldHook"
	hook.OnInvoke = function(command: string, value: any)
		if command == "weather" then
			setWeather(value)
			nextChange = os.clock() + 600
		elseif command == "time" and typeof(value) == "number" then
			Lighting.ClockTime = value
			frozenTime = true
		elseif command == "wet" and typeof(value) == "number" then
			wetness = math.clamp(value, 0, 1)
		elseif command == "unfreeze" then
			frozenTime = false
		elseif command == "waitout" then
			lastWait = -math.huge
			waitOut(Players:GetPlayers()[1])
		end
		return string.format("weather=%s time=%.1f wet=%.2f", weather, Lighting.ClockTime, wetness)
	end
	hook.Parent = game:GetService("ServerStorage")
end
