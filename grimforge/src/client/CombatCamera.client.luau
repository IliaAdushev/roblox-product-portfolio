--!strict
-- Боевая камера (задача 1.7, А18). Числа в Config.Camera.Combat и Config.Test.Arena.
-- На карте забега (Workspace/Forest, Ф2) и над площадкой ArenaTest камера сверху: наклон Pitch градусов к полу, Distance студов до персонажа,
-- не вращается, плавно едет за игроком и смотрит на +Z, поэтому W (вперёд) ведёт вверх экрана.
-- В лобби камера обычная (Custom). Аватар не трогаем: меняется только камера.
-- Клавиша TeleportKey в Studio переносит на площадку и обратно в лобби.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local ServerMode = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ServerMode"))
if ServerMode.Get() ~= "Run" or ServerMode.IsSafe() then -- Р3: в SafeMode тоже молчим
	return -- Р1: боевая камера только на сервере забега
end
local cam = Config.Camera.Combat
local arena = Config.Test.Arena

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

local arenaCenter = Vector3.new(arena.Center[1], arena.Center[2], arena.Center[3])
local half = arena.Size / 2

local function onArena(pos: Vector3): boolean
	return math.abs(pos.X - arenaCenter.X) <= half and math.abs(pos.Z - arenaCenter.Z) <= half
end

-- К1 (Б42): пока я лежу, камера плавно едет за ближайшим живым союзником (игрок или манекен-союзник в тесте)
local function followRoot(mine: BasePart): BasePart
	if player:GetAttribute("Fallen") ~= true then
		return mine
	end
	local best, bestD = nil, math.huge
	local function consider(model: Model?, dead: boolean)
		local r = model and model:FindFirstChild("HumanoidRootPart")
		if not dead and r and r:IsA("BasePart") then
			local d = (r.Position - mine.Position).Magnitude
			if d < bestD then
				best, bestD = r, d
			end
		end
	end
	for _, p in Players:GetPlayers() do
		if p ~= player then
			consider(p.Character, p:GetAttribute("Fallen") == true)
		end
	end
	for _, m in CollectionService:GetTagged("GrimforgeDummy") do
		consider(m :: Model, m:GetAttribute("Dead") == true)
	end
	return best or mine
end

-- смещение камеры от персонажа: назад (-Z) и вверх, под углом Pitch к полу
local pitch = math.rad(cam.Pitch)
local offset = Vector3.new(0, cam.Distance * math.sin(pitch), -cam.Distance * math.cos(pitch))

local combat = false
local smoothed: Vector3? = nil

RunService:BindToRenderStep("GrimforgeCombatCamera", Enum.RenderPriority.Camera.Value + 1, function(dt)
	-- К2: зал итогов: камера стоит на месте и смотрит на команду (позицию задаёт сервер)
	local hallPos = ReplicatedStorage:GetAttribute("ResultsCamPos")
	if ReplicatedStorage:GetAttribute("ResultsOn") == true and typeof(hallPos) == "Vector3" then
		camera.CameraType = Enum.CameraType.Scriptable
		camera.FieldOfView = (ReplicatedStorage:GetAttribute("ResultsFov") :: number?) or camera.FieldOfView
		camera.CFrame = CFrame.lookAt(hallPos, ReplicatedStorage:GetAttribute("ResultsCamLook") :: Vector3)
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return
	end
	if workspace:FindFirstChild("Forest") or workspace:FindFirstChild("Crypt") or onArena(root.Position) then
		if not combat then
			combat = true
			smoothed = root.Position
		end
		local k = 1 - math.exp(-cam.FollowSpeed * dt)
		smoothed = (smoothed :: Vector3):Lerp(followRoot(root).Position, k)
		local target = smoothed :: Vector3
		camera.CameraType = Enum.CameraType.Scriptable
		camera.FieldOfView = cam.FieldOfView
		camera.CFrame = CFrame.lookAt(target + offset, target)
	elseif combat then
		combat = false
		smoothed = nil
		camera.CameraType = Enum.CameraType.Custom
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			camera.CameraSubject = humanoid
		end
	end
end)

-- телепорт для теста: только в Studio
if RunService:IsStudio() then
	local key = (Enum.KeyCode :: any)[arena.TeleportKey]
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or input.KeyCode ~= key then
			return
		end
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not (character and root and root:IsA("BasePart")) then
			return
		end
		local lift = root.Position.Y - arenaCenter.Y -- та же высота над полом
		if onArena(root.Position) then
			local spawn = workspace:FindFirstChild("LobbyTest") and workspace.LobbyTest:FindFirstChild("Spawn")
			if spawn and spawn:IsA("BasePart") then
				character:PivotTo(CFrame.new(spawn.Position + Vector3.new(0, lift, 0)))
			end
		else
			character:PivotTo(CFrame.new(arenaCenter + Vector3.new(0, lift + arena.Thickness, 0)))
		end
	end)
end
