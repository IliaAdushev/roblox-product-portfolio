--!strict
-- Море облаков (launch-plan.md 5.1, решение автора): слой облаков на ~170 стадов ниже камеры.
-- В деревне его нет (ты внизу), с высотой проявляется и прячет подножие и край карты.
-- Слой следует за камерой, поэтому в него никогда не въедешь; при резком падении камеры
-- опускается плавно. Свой у каждого игрока (только на клиенте).

local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")

local camera = workspace.CurrentCamera

local LAYERS = 6
local SPACING = 9 -- между слоями, стад
local BELOW = 170 -- верхний слой на столько ниже камеры
local SIZE = 2048 -- максимум размера детали в Roblox
local FADE_FROM, FADE_TO = 90, 220 -- высота камеры над деревней: от 0 до полной плотности

local folder = Instance.new("Folder")
folder.Name = "CloudSea"
folder.Parent = workspace

type Layer = { parts: { Part }, texs: { Texture }, base: number }
local layers: { Layer } = {}
for k = 1, LAYERS do
	local layer: Layer = { parts = {}, texs = {}, base = (k - 1) / (LAYERS - 1) } -- нижние слои плотнее
	-- каждый слой сеткой 3x3 (деталь не больше 2048 стадов, иначе виден край)
	for _ = 1, 9 do
		local p = Instance.new("Part")
		p.Name = "Cloud" .. k
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Size = Vector3.new(SIZE, 0.2, SIZE)
		p.Material = Enum.Material.SmoothPlastic
		p.Color = Color3.fromRGB(205, 214, 228)
		p.Transparency = 1
		p.Parent = folder
		local tex = Instance.new("Texture")
		tex.Face = Enum.NormalId.Top
		tex.Texture = "rbxasset://textures/particles/smoke_main.dds"
		tex.StudsPerTileU = 300 + k * 47
		tex.StudsPerTileV = 300 + k * 31
		tex.Color3 = Color3.fromRGB(255, 255, 255)
		tex.Transparency = 1
		tex.Parent = p
		table.insert(layer.parts, p)
		table.insert(layer.texs, tex)
	end
	table.insert(layers, layer)
end

local smoothY: number? = nil
local t = 0
RunService.RenderStepped:Connect(function(dt)
	t += dt
	local map = workspace:FindFirstChild("Map")
	local villageH = if map then map:GetAttribute("VillageHeight") else nil
	local camPos = camera.CFrame.Position
	local above = camPos.Y - (if typeof(villageH) == "number" then villageH else 30)
	local density = math.clamp((above - FADE_FROM) / (FADE_TO - FADE_FROM), 0, 1)
	-- ночью облака темнее, в непогоду серее
	local night = if Lighting.ClockTime < 6 or Lighting.ClockTime > 19 then 1 else 0
	local tint = Color3.fromRGB(205, 214, 228):Lerp(Color3.fromRGB(70, 78, 98), night * 0.8)
	local targetY = camPos.Y - BELOW
	if smoothY == nil or math.abs((smoothY :: number) - targetY) > 400 then
		smoothY = targetY
	end
	smoothY = (smoothY :: number) + (targetY - (smoothY :: number)) * math.min(1, dt * 1.5)
	for k, layer in layers do
		local y = (smoothY :: number) - (k - 1) * SPACING
		-- сетка привязана к шагу 2048, чтобы текстура не "ехала" вместе с камерой
		local gx = math.floor(camPos.X / SIZE + 0.5) * SIZE
		local gz = math.floor(camPos.Z / SIZE + 0.5) * SIZE
		local a = density * (0.35 + 0.5 * layer.base) -- насколько плотный слой
		local n = 0
		for dx = -1, 1 do
			for dz = -1, 1 do
				n += 1
				local part = layer.parts[n]
				local tex = layer.texs[n]
				part.CFrame = CFrame.new(gx + dx * SIZE, y, gz + dz * SIZE)
				part.Color = tint
				part.Transparency = 1 - a * 0.6
				tex.Transparency = 1 - a
				-- облака медленно плывут
				tex.OffsetStudsU = (t * (2 + k * 0.7)) % tex.StudsPerTileU
				tex.OffsetStudsV = (t * (1 + k * 0.4)) % tex.StudsPerTileV
				part.Parent = if a > 0.01 then folder else nil
			end
		end
	end
end)
