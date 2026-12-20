--!strict
-- Декор зала башни (задача Л1): арочные ниши в стене, лужи, капли сверху, тёмные полосы тумана.
-- Числа в Config.Test.LobbyTest и Config.Effects (Puddle, Drops).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local LobbyDecor = {}

local function rgb(t: { number }): Color3
	return Color3.fromRGB(t[1], t[2], t[3])
end

local function ghost(p: BasePart)
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
end

-- Вырезать арочную нишу. pIn: середина ниши на внутренней стороне стены (на полу), dir: от центра зала наружу.
-- segments: куски стены, которые задевает ниша; extra: насколько их утолстить наружу, чтобы ниша была глубже.
-- Возвращает новые куски стены (на месте старых).
function LobbyDecor.CutNiche(
	segments: { BasePart },
	pIn: Vector3,
	dir: Vector3,
	width: number,
	rectHeight: number,
	depth: number,
	extra: number
): { BasePart }
	-- рамка ниши: Z смотрит в зал, X вдоль стены
	local frame = CFrame.lookAt(pIn, pIn - dir)
	local box = Instance.new("Part")
	box.Size = Vector3.new(width, rectHeight + 0.1, depth + 0.2)
	box.CFrame = frame * CFrame.new(0, rectHeight / 2 - 0.05, depth / 2 - 0.1)
	local cyl = Instance.new("Part")
	cyl.Shape = Enum.PartType.Cylinder
	cyl.Size = Vector3.new(depth + 0.2, width, width) -- ось цилиндра по X
	cyl.CFrame = frame * CFrame.new(0, rectHeight, depth / 2 - 0.1) * CFrame.Angles(0, math.rad(90), 0)
	local result = {}
	for _, seg in segments do
		-- утолщаем кусок наружу, внутренняя сторона остаётся на месте
		local size = seg.Size
		seg.Size = Vector3.new(size.X, size.Y, size.Z + extra)
		seg.CFrame = seg.CFrame * CFrame.new(0, 0, extra / 2) -- lookAt на центр: +Z локально = наружу
		local ok, union = pcall(function()
			return seg:SubtractAsync({ box, cyl })
		end)
		if ok and union then
			union.Name = seg.Name
			union.Anchored = true
			union.Material = seg.Material
			union.MaterialVariant = seg.MaterialVariant
			union.Color = seg.Color
			union.UsePartColor = true
			-- Л9: кусок стены высотой 500, и упрощённая отрисовка издали съедала вырез у пола (ворота казались обрезанными)
			union.RenderFidelity = Enum.RenderFidelity.Precise
			union.Parent = seg.Parent
			seg:Destroy()
			table.insert(result, union)
		else
			warn("[Grimforge] ниша не вырезалась: " .. tostring(union))
			table.insert(result, seg)
		end
	end
	box:Destroy()
	cyl:Destroy()
	return result
end

-- лужа (Л8): две плоские сине-серые полупрозрачные капли разного размера (край неровный), у каждой
-- светлый край чуть шире; пол просвечивает, поэтому читается как тонкий слой воды
function LobbyDecor.Puddle(parent: Instance, center: Vector3, radius: number, seed: number)
	local cfg = Config.Effects.Puddle
	local rng = Random.new(seed)
	for i = 1, 2 do
		local r = i == 1 and radius or radius * cfg.LobeScale
		local off = i == 1 and Vector3.zero
			or Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1)).Unit * radius * cfg.LobeScale
		local squash = rng:NextNumber(0.7, 1)
		local turn = rng:NextNumber(0, math.pi)
		for layer = 1, 2 do
			local edge = layer == 1
			local rr = if edge then r + cfg.EdgeWidth else r
			local p = Instance.new("Part")
			p.Name = if edge then "PuddleEdge" else "Puddle"
			p.Shape = Enum.PartType.Cylinder
			local th = if edge then cfg.Thickness * 0.5 else cfg.Thickness
			p.Size = Vector3.new(th, rr * 2, rr * 2 * squash)
			p.CFrame = CFrame.new(center + off + Vector3.new(0, cfg.Lift + th / 2, 0)) * CFrame.Angles(0, turn, math.rad(90))
			if edge then
				p.Material = Enum.Material.SmoothPlastic
				p.Color = rgb(cfg.EdgeColor)
				p.Transparency = cfg.EdgeTransparency
			else
				p.Material = (Enum.Material :: any)[cfg.Material]
				p.Color = rgb(cfg.Color)
				p.Reflectance = cfg.Reflectance
				p.Transparency = cfg.Transparency
			end
			ghost(p)
			p.Parent = parent
		end
	end
end

-- рябь (Л8): кольца на воде там, куда падают капли, лежат плашмя и расходятся
function LobbyDecor.Ripples(parent: Instance, groundPos: Vector3)
	local cfg = Config.Effects.Puddle.Ripple
	local p = Instance.new("Part")
	p.Name = "Ripples"
	p.Size = Vector3.new(cfg.Spread, 0.05, cfg.Spread)
	p.CFrame = CFrame.new(groundPos + Vector3.new(0, Config.Effects.Puddle.Lift + Config.Effects.Puddle.Thickness + 0.02, 0))
	p.Transparency = 1
	ghost(p)
	local e = Instance.new("ParticleEmitter")
	e.Name = "Ripple"
	e.Texture = cfg.Texture
	e.Color = ColorSequence.new(rgb(cfg.Color))
	e.LightEmission = cfg.LightEmission
	e.LightInfluence = 0.5
	e.Size = NumberSequence.new(cfg.SizeStart, cfg.SizeEnd)
	e.Transparency = NumberSequence.new(cfg.Transparency, 1)
	e.Lifetime = NumberRange.new(cfg.Lifetime)
	e.Rate = cfg.Rate
	e.Speed = NumberRange.new(0.01) -- почти стоят; направление вверх, а кольцо лежит поперёк движения
	e.EmissionDirection = Enum.NormalId.Top
	e.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
	e.Parent = p
	p.Parent = parent
end

-- капли: редкие вытянутые частицы падают сверху, без физики
function LobbyDecor.Drops(parent: Instance, groundPos: Vector3, height: number)
	local cfg = Config.Effects.Drops
	local p = Instance.new("Part")
	p.Name = "Drops"
	p.Size = Vector3.new(cfg.Spread, 0.2, cfg.Spread)
	p.CFrame = CFrame.new(groundPos + Vector3.new(0, height, 0))
	p.Transparency = 1
	ghost(p)
	local e = Instance.new("ParticleEmitter")
	e.Name = "Drop"
	e.Texture = cfg.Texture
	e.Color = ColorSequence.new(rgb(cfg.Color))
	e.LightEmission = cfg.LightEmission
	e.Size = NumberSequence.new(cfg.Size)
	e.Squash = NumberSequence.new(cfg.Squash)
	e.Transparency = NumberSequence.new(cfg.Transparency)
	e.Lifetime = NumberRange.new(cfg.Lifetime)
	e.Rate = cfg.Rate
	e.Speed = NumberRange.new(cfg.Speed)
	e.EmissionDirection = Enum.NormalId.Bottom
	e.Acceleration = Vector3.new(0, -cfg.Gravity, 0)
	e.Shape = Enum.ParticleEmitterShape.Box
	e.Orientation = Enum.ParticleOrientation.VelocityParallel
	e.Parent = p
	p.Parent = parent
end

return LobbyDecor
