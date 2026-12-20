--!strict
-- Частицы из описаний в Config (задача 1.9): одно описание = один ParticleEmitter.
-- Size, Transparency: { {время 0..1, значение}, ... }; Color: { {время, {r, g, b}}, ... }.
-- Остальное: Texture, LightEmission, Brightness, Lifetime {мин, макс}, Speed {мин, макс}, Rate, Spread {x, y},
-- Accel {x, y, z}, Drag, Flip (флипбук 4x4) и FlipFps, Rotation, RotSpeed, ZOffset, Locked (частицы едут с источником),
-- Shape: "Ring" по краю круга детали, "Area" по всей площади круга.

local FxKit = {}

local function numSeq(keys: { { number } }?, default: number): NumberSequence
	if not keys then
		return NumberSequence.new(default)
	end
	local list = {}
	for _, k in keys do
		table.insert(list, NumberSequenceKeypoint.new(k[1], k[2]))
	end
	if #list == 1 then
		return NumberSequence.new(list[1].Value)
	end
	return NumberSequence.new(list)
end

local function colorSeq(keys: { any }?): ColorSequence
	if not keys then
		return ColorSequence.new(Color3.new(1, 1, 1))
	end
	local list = {}
	for _, k in keys do
		local c = k[2]
		table.insert(list, ColorSequenceKeypoint.new(k[1], Color3.fromRGB(c[1], c[2], c[3])))
	end
	if #list == 1 then
		return ColorSequence.new(list[1].Value)
	end
	return ColorSequence.new(list)
end

local function range(t: { number }?, default: number): NumberRange
	if not t then
		return NumberRange.new(default)
	end
	return NumberRange.new(t[1], t[2] or t[1])
end

-- новый эмиттер по описанию; Rate из описания ставится только если enabled (для взрыва Rate = 0, частицы через Emit)
function FxKit.Emitter(spec: any, parent: Instance): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = spec.Name or "Fx"
	e.Texture = spec.Texture
	e.Size = numSeq(spec.Size, 1)
	e.Transparency = numSeq(spec.Transparency, 0)
	e.Color = colorSeq(spec.Color)
	e.LightEmission = spec.LightEmission or 0
	e.LightInfluence = 0
	e.Brightness = spec.Brightness or 1
	e.Lifetime = range(spec.Lifetime, 1)
	e.Speed = range(spec.Speed, 0)
	e.Rate = spec.Rate or 0
	local spread = spec.Spread or { 0, 0 }
	e.SpreadAngle = Vector2.new(spread[1], spread[2])
	local acc = spec.Accel or { 0, 0, 0 }
	e.Acceleration = Vector3.new(acc[1], acc[2], acc[3])
	e.Drag = spec.Drag or 0
	e.Rotation = range(spec.Rotation, 0)
	e.RotSpeed = range(spec.RotSpeed, 0)
	e.ZOffset = spec.ZOffset or 0
	e.LockedToPart = spec.Locked == true
	e.EmissionDirection = Enum.NormalId.Top
	if spec.Flip then
		e.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
		e.FlipbookMode = Enum.ParticleFlipbookMode.Loop
		e.FlipbookFramerate = range(spec.FlipFps, 18)
		e.FlipbookStartRandom = true
	end
	if spec.Shape == "Ring" then
		e.Shape = Enum.ParticleEmitterShape.Disc
		e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	elseif spec.Shape == "Area" then
		-- У3: частицы рождаются по всей площади круга (лужа Молотова), летят вверх
		e.Shape = Enum.ParticleEmitterShape.Disc
		e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	end
	e.Parent = parent
	return e
end

return FxKit
