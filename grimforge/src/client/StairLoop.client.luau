--!strict
-- Бесконечная лестница на клиенте (задача Л3): незаметный телепорт и туман по высоте.
-- Числа в Config.Test.LobbyTest.Stair.
--
-- Телепорт: когда свой персонаж поднялся выше TeleportAbove над полом лобби, он и камера в одном
-- и том же кадре опускаются на четверть оборота лестницы (Л8): вниз на TurnHeight * TeleportTurn и на столько же
-- градусов назад по кругу. Ступени, куски стены и факелы через это расстояние повторяются, вид вокруг не меняется.
-- Персонажем управляет его клиент, поэтому двигаем его здесь, без рывка от сервера.
--
-- Туман: чем выше камера, тем гуще (Atmosphere от значений лобби к Stair.Fog). Выше FogFull туман
-- уже не меняется, а телепорт идёт между высотами, которые обе выше FogFull.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local ServerMode = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ServerMode"))
if ServerMode.Get() ~= "Lobby" then
	return -- Р1: лестница и туман по высоте только в лобби
end
local lobby = Config.Test.LobbyTest
local st = lobby.Stair
local base = Config.Lighting.Atmosphere

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

local floorY = lobby.Center[2] + lobby.FloorThickness
-- Л8: опускаем на часть оборота (TeleportTurn): вниз на эту долю высоты оборота и на столько же назад по кругу
local moduleHeight = st.TurnHeight * st.TeleportTurn
local backAngle = math.rad(-st.Direction * 360 * st.TeleportTurn)
local lobbyCenter = Vector3.new(lobby.Center[1], 0, lobby.Center[3])

local function rgb(t: { number }): Color3
	return Color3.fromRGB(t[1], t[2], t[3])
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

-- телепорт только в шахте башни (рядом со стеной лобби), а не где-то ещё на карте
local function inShaft(pos: Vector3): boolean
	local flat = Vector3.new(pos.X, 0, pos.Z) - lobbyCenter
	return flat.Magnitude <= lobby.WallRadius + 1
end

-- перед обновлением камеры: если персонаж выше порога, опустить его и камеру на один отрезок
RunService:BindToRenderStep("GF_StairLoop", Enum.RenderPriority.Camera.Value - 1, function()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	if not (character and root and root:IsA("BasePart") and hum and hum.Health > 0) then
		return
	end
	if root.Position.Y - floorY > st.TeleportAbove and inShaft(root.Position) then
		-- поворот вокруг оси башни и сдвиг вниз: персонаж и камера одним и тем же движением
		local axis = Vector3.new(lobbyCenter.X, 0, lobbyCenter.Z)
		local move = CFrame.new(axis) * CFrame.Angles(0, backAngle, 0) * CFrame.new(-axis) + Vector3.new(0, -moduleHeight, 0)
		character:PivotTo(move * character:GetPivot())
		camera.CFrame = move * camera.CFrame
		camera.Focus = move * camera.Focus
	end
end)

-- туман по высоте камеры (после камеры, чтобы высота была уже новая)
local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
local fog = st.Fog
local baseColor, fogColor = rgb(base.Color), rgb(fog.Color)
local baseDecay, fogDecay = rgb(base.Decay), rgb(fog.Decay)
RunService:BindToRenderStep("GF_StairFog", Enum.RenderPriority.Camera.Value + 1, function()
	if not atmo or not atmo.Parent then
		atmo = Lighting:FindFirstChildOfClass("Atmosphere")
		if not atmo then
			return
		end
	end
	local t = math.clamp((camera.CFrame.Position.Y - floorY - st.FogStart) / (st.FogFull - st.FogStart), 0, 1)
	atmo.Density = lerp(base.Density, fog.Density, t)
	atmo.Offset = lerp(base.Offset, fog.Offset, t)
	atmo.Haze = lerp(base.Haze, fog.Haze, t)
	atmo.Glare = lerp(base.Glare, fog.Glare, t)
	atmo.Color = baseColor:Lerp(fogColor, t)
	atmo.Decay = baseDecay:Lerp(fogDecay, t)
end)
