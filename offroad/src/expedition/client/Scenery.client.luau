--!strict
-- Декор вокруг горы (фото автора), только на клиенте: по сети не ходит и не зависит от стриминга.
--   * дальние хребты по кругу на горизонте, со снежными шапками (дымка Atmosphere делает их синими);
--   * облака-клочья у склонов на разной высоте и шапка облаков у пика.

local folder = Instance.new("Folder")
folder.Name = "Scenery"
folder.Parent = workspace

local function part(size: Vector3, cf: CFrame, color: Color3, material: Enum.Material): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Parent = folder
	return p
end

while workspace:GetAttribute("MapReady") ~= true do
	task.wait(0.5)
end
local map = workspace:FindFirstChild("Map")
local village = if map then map:GetAttribute("VillageHeight") else nil
local base = if typeof(village) == "number" then village else 30
local zone2 = if map then map:GetAttribute("Zone2Height") else nil
local zone3 = if map then map:GetAttribute("Zone3Height") else nil
local seed = workspace:GetAttribute("Seed")
local rng = Random.new(if typeof(seed) == "number" then seed else 1)

---------------------------------------------------------------- дальние хребты
-- куб, повёрнутый вершиной вверх = гранёный пик; сверху такой же маленький белый = снег
local CORNER_UP = CFrame.Angles(math.rad(45), 0, math.rad(35.264))
local SQRT3_2 = math.sqrt(3) / 2
for k = 1, 34 do
	local ang = (k / 34) * math.pi * 2 + rng:NextNumber(-0.06, 0.06)
	-- не дальше ~3 км: дальше дымка Atmosphere закрывает их целиком
	local dist = rng:NextNumber(2200, 3200)
	local size = rng:NextNumber(700, 1400)
	-- вершины над морем облаков: одни ниже нашей горы, другие почти вровень
	local top = Vector3.new(math.cos(ang) * dist, base + rng:NextNumber(220, 900), math.sin(ang) * dist)
	local center = top - Vector3.new(0, size * SQRT3_2, 0)
	local spin = CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
	part(Vector3.new(size, size, size), CFrame.new(center) * spin * CORNER_UP, Color3.fromRGB(96, 104, 112), Enum.Material.Slate)
	local cap = size * rng:NextNumber(0.28, 0.4)
	part(Vector3.new(cap, cap, cap) * 1.02, CFrame.new(top - Vector3.new(0, cap * SQRT3_2, 0)) * spin * CORNER_UP, Color3.fromRGB(240, 244, 250), Enum.Material.Snow)
end

---------------------------------------------------------------- облака у склонов
local CLOUD = "rbxasset://textures/particles/smoke_main.dds"
local function cloud(pos: Vector3, box: Vector3, size: number, rate: number)
	local p = part(box, CFrame.new(pos), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic)
	p.Transparency = 1
	local e = Instance.new("ParticleEmitter")
	e.Texture = CLOUD
	e.Shape = Enum.ParticleEmitterShape.Box
	e.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	e.Color = ColorSequence.new(Color3.fromRGB(245, 248, 252))
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size * 0.6), NumberSequenceKeypoint.new(0.5, size), NumberSequenceKeypoint.new(1, size * 1.2) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.55), NumberSequenceKeypoint.new(0.7, 0.6), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime = NumberRange.new(30, 45)
	e.Speed = NumberRange.new(0.5, 2)
	e.SpreadAngle = Vector2.new(180, 20)
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-2, 2)
	e.LightInfluence = 1
	e.Rate = rate
	e.Parent = p
	-- сразу видно, без ожидания: прогреть
	e:Emit(math.ceil(rate * 30))
end

local z2 = if typeof(zone2) == "number" then zone2 else base + 200
local z3 = if typeof(zone3) == "number" then zone3 else base + 400
for _ = 1, 16 do
	local ang = rng:NextNumber(0, math.pi * 2)
	-- облака держатся у склона: чем выше, тем ближе к центру горы
	local y = rng:NextNumber(z2 - 60, z3 + 80)
	local t = math.clamp((y - base) / (z3 + 200 - base), 0, 1)
	local r = 1000 - 760 * t + rng:NextNumber(-60, 120)
	cloud(Vector3.new(math.cos(ang) * r, y, math.sin(ang) * r), Vector3.new(220, 30, 220), rng:NextNumber(70, 120), 0.25)
end
-- шапка облаков у пика (как на фото: вершина в облаке)
cloud(Vector3.new(0, z3 + 330, 0), Vector3.new(260, 40, 260), 110, 0.35)
