-- Масштаб вида. Roblox не рисует то, что дальше ~300 studs от камеры, а большой дыре нужна
-- далёкая камера. Поэтому клиент рисует мир уменьшенным: render = world / k.
-- k меняется ступеньками (×2), так что дыра на экране всегда 1.8..4 studs и камера рядом.
-- Сервер ничего про это не знает: он считает в настоящих координатах мира.

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)

local View = {}
View.k = 1
View.changed = Instance.new("BindableEvent") -- (newK, oldK)

local RENDER_MIN, RENDER_MAX = 1.8, 4

local function pick(size: number, k: number): number
	-- гистерезис: не дёргаемся туда-сюда на границе
	while size / k >= RENDER_MAX do
		k *= 2
	end
	while size / k < RENDER_MIN do
		k /= 2
	end
	return k
end

-- мир → вид (Y земли = 0)
function View.toRender(x: number, y: number, z: number): Vector3
	local k = View.k
	return Vector3.new(x / k, (y - Config.GroundY) / k, z / k)
end

function View.len(worldLen: number): number
	return worldLen / View.k
end

function View.init()
	local player = Players.LocalPlayer
	View.k = pick(player:GetAttribute("HoleSize") or Config.StartSize, 1)
	local function update()
		local size = player:GetAttribute("HoleSize") or Config.StartSize
		local newK = pick(size, View.k)
		if newK ~= View.k then
			local old = View.k
			View.k = newK
			View.changed:Fire(newK, old)
		end
	end
	player:GetAttributeChangedSignal("HoleSize"):Connect(update)
end

return View
