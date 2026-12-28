--!strict
-- Руки для вида от первого лица: плечо -> локоть -> запястье -> кисть (two-bone IK).
-- Руки берутся с персонажа игрока (R15: форма, цвет кожи, рубашка). Если у персонажа нет
-- R15 рук (например, R6 или ещё не загрузился), собираются простые бруски.

-- Кусок руки: деталь и две точки на ней (в координатах детали): верх (к плечу) и низ (к кисти).
-- ref: направление "перед" куска в его координатах, по нему рука поворачивается вокруг своей оси.
export type Segment = {
	part: BasePart,
	top: Vector3,
	bottom: Vector3,
	ref: Vector3,
}

export type Arm = {
	upper: Segment,
	lower: Segment,
	hand: Segment,
	a: number, -- длина плеча (от плеча до локтя)
	b: number, -- длина предплечья (от локтя до запястья)
	handLength: number, -- от запястья до точки хвата
}

local ArmIK = {}

local function prepare(p: BasePart)
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Massless = true
	p.LocalTransparencyModifier = 0
end

local function box(parent: Instance, name: string, color: Color3, width: number, length: number): Segment
	local p = Instance.new("Part")
	p.Name = name
	p.Size = Vector3.new(width, width, length)
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	prepare(p)
	p.Parent = parent
	return { part = p, top = Vector3.new(0, 0, length / 2), bottom = Vector3.new(0, 0, -length / 2), ref = Vector3.new(0, 1, 0) }
end

-- Простые бруски (запасной вариант).
function ArmIK.newArm(parent: Instance, color: Color3, width: number, upperLength: number, lowerLength: number): Arm
	local handLength = width * 1.05
	return {
		upper = box(parent, "UpperArm", color, width, upperLength),
		lower = box(parent, "LowerArm", color, width * 0.9, lowerLength),
		hand = box(parent, "Hand", color, width * 1.05, handLength),
		a = upperLength,
		b = lowerLength,
		handLength = handLength,
	}
end

local function attachment(part: Instance, name: string): Attachment?
	local a = part:FindFirstChild(name)
	return if a and a:IsA("Attachment") then a else nil
end

-- Копия детали руки персонажа, ужатая до нужной толщины и длины.
-- topName / bottomName: суставы R15 (RightShoulderRigAttachment и т.п.) на этой детали.
local function cloneSegment(
	parent: Instance,
	source: BasePart,
	topName: string,
	bottomName: string,
	thickness: number,
	length: number?
): Segment?
	local topA, bottomA = attachment(source, topName), attachment(source, bottomName)
	if not topA or not bottomA then
		return nil
	end
	local part = source:Clone()
	for _, d in part:GetChildren() do
		-- суставы, скрипты и лишние точки не нужны: деталь двигаем сами
		if not (d:IsA("SurfaceAppearance") or d:IsA("SpecialMesh")) then
			d:Destroy()
		end
	end
	local top, bottom = topA.Position, bottomA.Position
	local original = (bottom - top).Magnitude
	local kw = thickness / math.max(source.Size.X, 0.05)
	local kl = if length and original > 1e-3 then length / original else kw
	local scale = Vector3.new(kw, kl, kw)
	part.Size = source.Size * scale
	prepare(part)
	part.Parent = parent
	return { part = part, top = top * scale, bottom = bottom * scale, ref = Vector3.new(0, 0, -1) }
end

-- Руки с персонажа. side: "Right" или "Left". Вернёт nil, если у персонажа нет R15 рук.
function ArmIK.fromCharacter(
	parent: Instance,
	character: Model,
	side: string,
	thickness: number,
	upperLength: number,
	lowerLength: number
): Arm?
	local upperSrc = character:FindFirstChild(side .. "UpperArm")
	local lowerSrc = character:FindFirstChild(side .. "LowerArm")
	local handSrc = character:FindFirstChild(side .. "Hand")
	if not (upperSrc and upperSrc:IsA("BasePart") and lowerSrc and lowerSrc:IsA("BasePart") and handSrc and handSrc:IsA("BasePart")) then
		return nil
	end
	local upper = cloneSegment(parent, upperSrc, side .. "ShoulderRigAttachment", side .. "ElbowRigAttachment", thickness, upperLength)
	local lower = cloneSegment(parent, lowerSrc, side .. "ElbowRigAttachment", side .. "WristRigAttachment", thickness * 0.95, lowerLength)
	local hand = cloneSegment(parent, handSrc, side .. "WristRigAttachment", side .. "GripAttachment", thickness * 1.05, nil)
	if not upper or not lower or not hand then
		for _, s in { upper, lower, hand } do
			if s then
				s.part:Destroy()
			end
		end
		return nil
	end
	return {
		upper = upper,
		lower = lower,
		hand = hand,
		a = upperLength,
		b = lowerLength,
		handLength = (hand.bottom - hand.top).Magnitude,
	}
end

-- Поворот, который переводит ось axis в первый столбец, а ref (без составляющей вдоль оси) во второй.
local function basis(axis: Vector3, ref: Vector3): CFrame
	local x = axis.Unit
	local y = ref - x * ref:Dot(x)
	if y.Magnitude < 1e-4 then
		y = if math.abs(x.Y) < 0.9 then Vector3.yAxis else Vector3.xAxis
		y -= x * y:Dot(x)
	end
	y = y.Unit
	return CFrame.fromMatrix(Vector3.zero, x, y, x:Cross(y))
end

-- Поставить кусок так, чтобы его верх был в from, низ смотрел на to, а перед в сторону front.
local function place(s: Segment, from: Vector3, to: Vector3, front: Vector3)
	local localAxis = s.bottom - s.top
	local worldAxis = to - from
	if localAxis.Magnitude < 1e-4 or worldAxis.Magnitude < 1e-4 then
		s.part.CFrame = CFrame.new(from)
		return
	end
	local rotation = basis(worldAxis, front) * basis(localAxis, s.ref):Inverse()
	s.part.CFrame = CFrame.new(from) * rotation * CFrame.new(-s.top)
end

-- shoulder: плечо, target: куда тянется кисть (точка хвата), pole: куда выгибается локоть.
function ArmIK.solve(arm: Arm, shoulder: Vector3, target: Vector3, pole: Vector3)
	local a, b = arm.a, arm.b
	local toTarget = target - shoulder
	local dist = toTarget.Magnitude
	local dir = if dist > 1e-4 then toTarget / dist else Vector3.new(0, 0, -1)
	-- до запястья: кисть занимает конец пути
	local d = math.clamp(dist - arm.handLength, 0.05, a + b - 0.01)
	local cosA = math.clamp((a * a + d * d - b * b) / (2 * a * d), -1, 1)
	local sinA = math.sqrt(1 - cosA * cosA)
	local bend = pole - dir * pole:Dot(dir)
	if bend.Magnitude < 1e-4 then
		bend = Vector3.new(0, -1, 0)
	end
	bend = bend.Unit
	local elbow = shoulder + dir * (a * cosA) + bend * (a * sinA)
	local wrist = shoulder + dir * d
	-- перед руки смотрит от локтевого сгиба (как у человека)
	local front = -bend
	place(arm.upper, shoulder, elbow, front)
	place(arm.lower, elbow, wrist, front)
	place(arm.hand, wrist, wrist + dir * arm.handLength, front)
end

return ArmIK
