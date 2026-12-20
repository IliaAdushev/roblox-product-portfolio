--!strict
-- Внешний вид врагов (задача 1.7, А17, А29). Make(kind) даёт копию модели врага из Models.
-- Гнилой и худой зомби: та же модель Zombie, другой размер (Scale) и оттенок (Tint). Числа в Config.Enemies.
-- Оттенок ставится через SurfaceAppearance.Color, поэтому у модели текстуры лежат в SurfaceAppearance.
-- В1 (Б24): элитный враг крупнее, с фиолетовым оттенком и фиолетовой аурой частиц у ног (Config.Elite). Без Highlight.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local EnemyLook = {}

local function rgb(t: { number }): Color3
	return Color3.fromRGB(t[1], t[2], t[3])
end

local function mul(a: Color3, b: Color3): Color3
	return Color3.new(a.R * b.R, a.G * b.G, a.B * b.B)
end

-- оттенок на всю модель: SurfaceAppearance.Color (у моделей со своей текстурой) или цвет части
local function tint(m: Model, color: Color3)
	for _, d in m:GetDescendants() do
		local plain = d:IsA("BasePart")
			and d.Name ~= "Root"
			and d.Transparency < 1
			and not d:FindFirstChildOfClass("SurfaceAppearance")
		if d:IsA("SurfaceAppearance") or plain then
			(d :: any).Color = mul((d :: any).Color, color)
		end
	end
end

-- фиолетовая аура у ног: невидимая плоская часть внутри модели, частицы поднимаются вверх
local function addAura(m: Model)
	local A = Config.Elite.Aura
	local cf, size = m:GetBoundingBox()
	local bottom = m:GetPivot().Position.Y
	local p = Instance.new("Part")
	p.Name = "EliteAura"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	local w = math.max(A.Spread * 2, math.min(size.X, size.Z))
	p.Size = Vector3.new(w, 0.2, w)
	p.CFrame = CFrame.new(cf.Position.X, bottom + 0.1, cf.Position.Z)
	local e = Instance.new("ParticleEmitter")
	e.Name = "Aura"
	e.Color = ColorSequence.new(rgb(A.Color))
	e.LightEmission = A.LightEmission
	e.LightInfluence = 0
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.3, A.Size),
		NumberSequenceKeypoint.new(1, 0),
	})
	e.Transparency = NumberSequence.new(0.2, 1)
	e.Lifetime = NumberRange.new(A.Lifetime * 0.7, A.Lifetime)
	e.Speed = NumberRange.new(A.Rise * 0.6, A.Rise)
	e.EmissionDirection = Enum.NormalId.Top
	e.Shape = Enum.ParticleEmitterShape.Box
	e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	e.SpreadAngle = Vector2.new(10, 10)
	e.Rate = A.Rate
	e.Parent = p
	p.Parent = m
end

function EnemyLook.Make(kind: string, elite: boolean?): Model
	local cfg = (Config.Enemies :: any)[kind]
	assert(cfg and cfg.Model, "нет врага " .. kind .. " в Config.Enemies")
	local template = ReplicatedStorage:WaitForChild("Models"):FindFirstChild(cfg.Model, true)
	assert(template and template:IsA("Model"), "нет модели " .. cfg.Model .. " в ReplicatedStorage.Models")
	local m = template:Clone()
	m.Name = kind
	local scale = (cfg.Scale or 1) * (if elite then Config.Elite.Scale else 1)
	if scale ~= 1 then
		m:ScaleTo(m:GetScale() * scale)
	end
	if cfg.Tint then
		local t = rgb(cfg.Tint)
		for _, d in m:GetDescendants() do
			if d:IsA("SurfaceAppearance") then
				d.Color = t
			end
		end
	end
	if elite then
		tint(m, rgb(Config.Elite.Tint))
		addAura(m)
	end
	return m
end

return EnemyLook
