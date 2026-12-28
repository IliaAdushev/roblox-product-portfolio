--!strict
-- Камера сверху на карте склепа (задача Ск2, правило 7): стена между камерой и игроком плавно становится
-- полупрозрачной, игрок виден. Дёшево: раз в Config.Crypt.Fade.CheckEvery секунд отрезок камера-игрок против
-- ближних стен (все стены это прямые бруски), лучей нет. Прозрачность только у этого игрока (LocalTransparencyModifier).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local ServerMode = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ServerMode"))
if ServerMode.Get() ~= "Run" or ServerMode.IsSafe() then
	return
end

local cfg = Config.Crypt.Fade
local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

type Wall = {
	part: BasePart,
	min: Vector3,
	max: Vector3,
	half: Vector3,
	target: number,
	current: number,
}

local walls: { Wall } = {}
local loadedFor: Instance? = nil
local dirty = false -- стены ещё доезжают с сервера: список надо собрать заново
local watching: Instance? = nil

local function load(crypt: Instance)
	walls = {}
	dirty = false
	local folder = crypt:WaitForChild("Walls", 10)
	if not folder then
		return
	end
	if watching ~= folder then
		watching = folder
		folder.DescendantAdded:Connect(function()
			dirty = true
		end)
	end
	for _, d in folder:GetDescendants() do
		if d:IsA("BasePart") and d.Transparency < 1 then
			-- размеры повёрнутой детали: ящик по осям мира
			local cf, sz = d.CFrame, d.Size
			local rx, ry, rz = cf.RightVector, cf.UpVector, cf.LookVector
			local h = Vector3.new(
				(math.abs(rx.X) * sz.X + math.abs(ry.X) * sz.Y + math.abs(rz.X) * sz.Z) / 2,
				(math.abs(rx.Y) * sz.X + math.abs(ry.Y) * sz.Y + math.abs(rz.Y) * sz.Z) / 2,
				(math.abs(rx.Z) * sz.X + math.abs(ry.Z) * sz.Y + math.abs(rz.Z) * sz.Z) / 2
			)
			table.insert(walls, {
				part = d,
				min = d.Position - h - Vector3.new(cfg.Margin, 0, cfg.Margin),
				max = d.Position + h + Vector3.new(cfg.Margin, 0, cfg.Margin),
				half = h,
				target = 0,
				current = 0,
			})
		end
	end
	loadedFor = crypt
end

-- отрезок a-b пересекает коробку (метод плоскостей)
local function hits(a: Vector3, b: Vector3, lo: Vector3, hi: Vector3): boolean
	local t0, t1 = 0, 1
	local d = b - a
	for _, axis in { "X", "Y", "Z" } do
		local da = (d :: any)[axis]
		local pa = (a :: any)[axis]
		local l, h = (lo :: any)[axis], (hi :: any)[axis]
		if math.abs(da) < 1e-6 then
			if pa < l or pa > h then
				return false
			end
		else
			local u0, u1 = (l - pa) / da, (h - pa) / da
			if u0 > u1 then
				u0, u1 = u1, u0
			end
			t0, t1 = math.max(t0, u0), math.min(t1, u1)
			if t0 > t1 then
				return false
			end
		end
	end
	return true
end

local function check()
	local crypt = workspace:FindFirstChild("Crypt")
	if not crypt then
		return
	end
	if crypt ~= loadedFor or dirty then
		load(crypt)
	end
	local character = player.Character
	local head = character and (character:FindFirstChild("Head") or character:FindFirstChild("HumanoidRootPart"))
	if not (head and head:IsA("BasePart")) then
		return
	end
	local p = head.Position
	local c = camera.CFrame.Position
	local nearSq = cfg.Near * cfg.Near
	for _, w in walls do
		w.target = 0
		local dx, dz = w.part.Position.X - p.X, w.part.Position.Z - p.Z
		-- длинный брусок: считаем по ближайшей точке коробки, а не по центру
		local ex = math.max(0, math.abs(dx) - w.half.X)
		local ez = math.max(0, math.abs(dz) - w.half.Z)
		if ex * ex + ez * ez < nearSq and hits(p, c, w.min, w.max) then
			w.target = cfg.Transparency
		end
	end
end

local since = 0
RunService.RenderStepped:Connect(function(dt)
	since += dt
	if since >= cfg.CheckEvery then
		since = 0
		check()
	end
	local k = 1 - math.exp(-cfg.Speed * dt)
	for _, w in walls do
		if w.current ~= w.target then
			local v = w.current + (w.target - w.current) * k
			if math.abs(v - w.target) < 0.01 then
				v = w.target
			end
			w.current = v
			w.part.LocalTransparencyModifier = v
		end
	end
end)
