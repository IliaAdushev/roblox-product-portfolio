--!strict
-- Коктейль Молотова на клиенте (задача 2.3, У3): только то, что видно. Сервер шлёт MolotovThrow(id, откуда, куда,
-- время полёта, радиус, время горения). Бутылка (Models/Effects/MolotovBottle) летит дугой и крутится, в точке
-- падения вспышка и горящая лужа: тёмный круг гари и пламя по всей площади (Config.Molotov), к концу гаснет.
-- Свет: один слабый PointLight на зону без теней, не больше Config.Molotov.Light.MaxLights зон со светом сразу.
-- Бутылки и лужи берутся из запаса и возвращаются туда. Без Highlight.
-- Время своё: идёт, только пока забег не на паузе (соло, экран прокачки), как на сервере.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local ServerMode = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ServerMode"))
if ServerMode.Get() ~= "Run" or ServerMode.IsSafe() then
	return -- только на сервере забега
end
local FxKit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("FxKit"))

local MV = Config.Molotov
local wandRemotes = ReplicatedStorage:WaitForChild("WandRemotes")
local models = ReplicatedStorage:WaitForChild("Models")

local PARKED = CFrame.new(0, -500, 0)
local folder = Instance.new("Folder")
folder.Name = "MolotovFx"
folder.Parent = workspace

local function rgb(t: { number }): Color3
	return Color3.fromRGB(t[1], t[2], t[3])
end

local function ghost(name: string, size: Vector3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.CFrame = PARKED
	p.Parent = folder
	return p
end

local function pool<T>(make: () -> T): { take: () -> T, give: (T) -> () }
	local free: { T } = {}
	return {
		take = function(): T
			return table.remove(free) or make()
		end,
		give = function(x: T)
			table.insert(free, x)
		end,
	}
end

-- ---------------------------------------------------------------- запас бутылок и луж

local template = models:FindFirstChild(MV.Bottle.Model, true)
local bottles = pool(function(): Model
	local m: Model
	if template and template:IsA("Model") then
		m = template:Clone()
	else
		-- модели нет в Models: простой брусок, чтобы было видно, что бутылка летит
		m = Instance.new("Model")
		local p = Instance.new("Part")
		p.Name = "Root"
		p.Size = Vector3.new(0.5, 1, 0.5)
		p.Parent = m
		m.PrimaryPart = p
	end
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.CastShadow = false
		end
	end
	m:PivotTo(PARKED)
	m.Parent = folder
	return m
end)

type Puddle = {
	scorch: Part,
	area: Part, -- плоская невидимая деталь размером с зону: по её кругу рождается пламя
	flames: { ParticleEmitter },
	rates: { number },
	burst: { [string]: { e: ParticleEmitter, n: number } },
	point: Attachment,
	light: PointLight,
}

local puddles = pool(function(): Puddle
	local scorch = ghost("Scorch", Vector3.new(MV.Scorch.Height, 2, 2))
	scorch.Shape = Enum.PartType.Cylinder
	scorch.Material = Enum.Material.SmoothPlastic
	scorch.Color = rgb(MV.Scorch.Color)
	local area = ghost("Fire", Vector3.new(2, 0.2, 2))
	local flames, rates = {}, {}
	for _, spec in MV.Flames do
		local e = FxKit.Emitter(spec, area)
		e.Enabled = false
		table.insert(flames, e)
		table.insert(rates, spec.Rate or 0)
	end
	local point = Instance.new("Attachment")
	point.Parent = area
	local burst = {}
	for _, spec in MV.Burst do
		local e = FxKit.Emitter(spec, point)
		e.Rate = 0
		burst[spec.Name] = { e = e, n = spec.Burst or 1 }
	end
	local light = Instance.new("PointLight")
	light.Color = rgb(MV.Light.Color)
	light.Range = MV.Light.Range
	light.Brightness = MV.Light.Brightness
	light.Shadows = false
	light.Enabled = false
	light.Parent = point
	return { scorch = scorch, area = area, flames = flames, rates = rates, burst = burst, point = point, light = light }
end)

-- ---------------------------------------------------------------- броски

type Throw = {
	from: Vector3,
	to: Vector3,
	flight: number,
	radius: number,
	life: number,
	t: number, -- секунд с броска (только без паузы)
	bottle: Model?,
	puddle: Puddle?,
	lit: boolean, -- у лужи горит свет
	fading: boolean,
}
local throws: { [number]: Throw } = {}
local lights = 0
local rng = Random.new()

local function land(th: Throw)
	if th.bottle then
		th.bottle:PivotTo(PARKED)
		bottles.give(th.bottle)
		th.bottle = nil
	end
	local p = puddles.take()
	local r = th.radius
	p.scorch.Size = Vector3.new(MV.Scorch.Height, r * 2, r * 2)
	p.scorch.CFrame = CFrame.new(th.to + Vector3.new(0, MV.Scorch.Height / 2, 0)) * CFrame.Angles(0, 0, math.rad(90))
	p.scorch.Transparency = MV.Scorch.Transparency
	p.area.Size = Vector3.new(r * 2, 0.2, r * 2)
	p.area.CFrame = CFrame.new(th.to + Vector3.new(0, 0.2, 0))
	-- больше зона: больше частиц (Rate в Config для радиуса Weapons.Molotov.Radius)
	local k = (r / Config.Weapons.Molotov.Radius) ^ 2
	for i, e in p.flames do
		e.Rate = p.rates[i] * k
		e.Enabled = true
	end
	for _, b in p.burst do
		b.e:Emit(b.n)
	end
	if lights < MV.Light.MaxLights then
		lights += 1
		th.lit = true
		p.light.Enabled = true
		p.light.Brightness = MV.Light.Brightness
	end
	th.puddle = p
end

local function finish(id: number)
	local th = throws[id]
	if not th then
		return
	end
	throws[id] = nil
	if th.bottle then
		th.bottle:PivotTo(PARKED)
		bottles.give(th.bottle)
	end
	local p = th.puddle
	if p then
		for _, e in p.flames do
			e.Enabled = false
		end
		p.light.Enabled = false
		if th.lit then
			lights -= 1
		end
		p.scorch.CFrame = PARKED
		p.area.CFrame = PARKED
		puddles.give(p)
	end
end

wandRemotes:WaitForChild("MolotovThrow").OnClientEvent:Connect(
	function(id: number, from: Vector3, to: Vector3, flight: number, radius: number, life: number)
		local b = bottles.take()
		throws[id] = {
			from = from,
			to = to,
			flight = flight,
			radius = radius,
			life = life,
			t = 0,
			bottle = b,
			puddle = nil,
			lit = false,
			fading = false,
		}
		b:PivotTo(CFrame.new(from) * CFrame.Angles(0, rng:NextNumber() * math.pi * 2, 0))
	end
)

local pausedAttr = Config.Xp.Attr.Paused
RunService.RenderStepped:Connect(function(dt)
	if ReplicatedStorage:GetAttribute(pausedAttr) == true then
		return -- соло, экран прокачки: бутылки висят, лужи горят на месте и не гаснут
	end
	for id, th in throws do
		th.t += dt
		if th.t < th.flight then
			-- дуга: по прямой от руки до точки плюс подъём Arc посередине, бутылка крутится
			local a = th.t / th.flight
			local pos = th.from:Lerp(th.to, a) + Vector3.new(0, MV.Bottle.Arc * 4 * a * (1 - a), 0)
			local spin = math.rad(MV.Bottle.Spin) * th.t
			if th.bottle then
				th.bottle:PivotTo(CFrame.new(pos) * CFrame.Angles(spin, 0, spin * 0.3))
			end
		elseif not th.puddle then
			land(th)
		else
			local left = th.flight + th.life - th.t
			if left <= 0 then
				finish(id)
			elseif left <= MV.Fade then
				-- гаснет: новое пламя не рождается, гарь бледнеет, свет слабеет
				local p = th.puddle
				if not th.fading then
					th.fading = true
					for _, e in p.flames do
						e.Enabled = false
					end
				end
				local f = left / MV.Fade
				p.scorch.Transparency = 1 - (1 - MV.Scorch.Transparency) * f
				p.light.Brightness = MV.Light.Brightness * f
			end
		end
	end
end)
