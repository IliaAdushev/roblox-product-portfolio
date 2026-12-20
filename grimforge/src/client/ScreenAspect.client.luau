--!strict
-- П3: сообщает серверу забега соотношение сторон экрана (ширина / высота). По нему сервер считает, какую часть
-- пола видит камера, и ставит врагов сразу за край экрана (SpawnPlace). Шлёт при входе и когда экран меняется
-- (поворот телефона, окно ПК), не чаще Config.Run.Screen.MinInterval + SendSlack секунд.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local ServerMode = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ServerMode"))
if ServerMode.Get() ~= "Run" or ServerMode.IsSafe() then
	return -- только на сервере забега
end

local S = Config.Run.Screen
local ev = ReplicatedStorage:WaitForChild("EnemyRemotes"):WaitForChild("ScreenAspect") :: RemoteEvent

local sent: number? = nil
local lastT = -math.huge
local waiting = false

local function send()
	local v = workspace.CurrentCamera.ViewportSize
	if v.Y < 1 then
		return
	end
	local aspect = v.X / v.Y
	if sent and math.abs(aspect - sent) < 0.01 then
		return
	end
	local left = S.MinInterval + S.SendSlack - (os.clock() - lastT)
	if left > 0 then
		if not waiting then
			waiting = true
			task.delay(left, function()
				waiting = false
				send()
			end)
		end
		return
	end
	lastT = os.clock()
	sent = aspect
	ev:FireServer(aspect)
end

local watched: Camera? = nil
local function watch()
	local cam = workspace.CurrentCamera
	if cam and cam ~= watched then
		watched = cam
		cam:GetPropertyChangedSignal("ViewportSize"):Connect(send)
	end
	send()
end
workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(watch)
watch()
