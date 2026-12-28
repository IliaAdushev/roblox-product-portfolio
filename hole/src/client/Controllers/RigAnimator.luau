-- Анимация моделей из частей (лапы, руки, крылья, хвост, уши). Части заданы в инструменте моделей
-- (m.part(...) в hole/tools/models), у каждой атрибуты: Anim (вид движения), Pivot (точка крепления),
-- Center (где стоит), Phase (сдвиг по циклу 0..1), Side (-1 левая, 1 правая), Amp (размах).
-- Каждый кадр WorldRenderer ставит модель на место и зовёт RigAnimator.pose: части поворачиваются
-- вокруг своих опор. Фазу шага даёт Motion.cycle, поэтому лапы идут в такт с движением.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Motion = require(Shared.Motion)

local RigAnimator = {}

type Bone = { part: BasePart, anim: string, pivot: Vector3, center: Vector3, phase: number, side: number, amp: number? }
local cache: { [Model]: { Bone } } = setmetatable({}, { __mode = "k" }) :: any

local FLIP = CFrame.Angles(0, math.pi, 0) -- импорт Roblox разворачивает меш, части стоят с этим поворотом
local TAU = math.pi * 2

local function bonesOf(m: Model): { Bone }
	local b = cache[m]
	if b then
		return b
	end
	b = {}
	for _, d in m:GetChildren() do
		if d:IsA("BasePart") and d:GetAttribute("Anim") then
			table.insert(b, {
				part = d,
				anim = d:GetAttribute("Anim"),
				pivot = d:GetAttribute("Pivot"),
				center = d:GetAttribute("Center"),
				phase = d:GetAttribute("Phase") or 0,
				side = d:GetAttribute("Side") or 0,
				amp = d:GetAttribute("Amp"),
			})
		end
	end
	cache[m] = b
	return b
end

-- поворот части (вокруг опоры) и сдвиг, в осях модели
local function boneMotion(bone: Bone, cyc: number, mv: number, hop: number, flying: boolean, t: number): (CFrame, number)
	local a = bone.anim
	local ph = bone.phase * TAU
	if a == "leg" then
		if hop >= 0 then
			return CFrame.Angles(0.5 * math.sin(hop * math.pi), 0, 0), 0
		end
		return CFrame.Angles((bone.amp or 0.55) * math.sin(cyc + ph) * mv, 0, 0), 0
	elseif a == "arm" then
		return CFrame.Angles((bone.amp or 0.6) * math.sin(cyc + ph) * mv, 0, 0), 0
	elseif a == "hopb" then
		-- задние лапы толкают и вытягиваются назад в прыжке
		local k = if hop >= 0 then math.sin(hop * math.pi) else 0
		return CFrame.Angles(0.8 * k, 0, 0), 0
	elseif a == "hopf" then
		-- передние тянутся вперёд к приземлению
		local k = if hop >= 0 then math.sin(hop * math.pi) else 0
		return CFrame.Angles(-0.6 * k, 0, 0), 0
	elseif a == "wing" then
		local flap
		if flying then
			-- быстрые взмахи (частота ограничена, иначе на 60 кадрах крыло "стоит")
			flap = 0.35 + 0.65 * math.sin(t * 14 + ph)
		elseif hop >= 0 then
			flap = math.sin(hop * math.pi)
		else
			flap = 0.15 * math.sin(cyc * 2 + ph) * mv
		end
		return CFrame.Angles(0, 0, bone.side * (bone.amp or 1) * flap), 0
	elseif a == "tail" then
		return CFrame.Angles(0, (bone.amp or 0.3) * math.sin(t * (2 + (bone.amp or 0.3) * 6)), 0), 0
	elseif a == "tailup" then
		return CFrame.Angles(-(bone.amp or 0.25) * (0.5 + 0.5 * math.sin(cyc * 2)), 0, 0), 0
	elseif a == "ear" then
		return CFrame.Angles(0, 0, bone.side * 0.12 * math.sin(cyc * 2 + 1) * (0.3 + mv)), 0
	elseif a == "antenna" then
		return CFrame.Angles(0.22 * math.sin(t * 4 + ph), 0, 0.1 * math.sin(t * 3 + ph)), 0
	elseif a == "head" then
		return CFrame.Angles(0.12 * math.sin(t * 1.6), 0, 0), 0
	elseif a == "wheel" then
		-- угол сворачиваем в один оборот: время сервера огромное, а CFrame точен только в малых числах.
		-- колёса крутятся, пока машина едет (у стоящей mv = 0)
		return CFrame.Angles((cyc * 2.5) % TAU, 0, 0), 0
	elseif a == "spin" then
		return CFrame.Angles(0, (t * 0.7) % TAU, 0), 0
	elseif a == "spinz" or a == "cabin" then
		return CFrame.Angles(0, 0, (t * 0.25) % TAU), 0
	elseif a == "seg" then
		-- волна по телу червяка от хвоста к голове
		return CFrame.identity, math.max(0, math.sin(t * 5 - ph * 1.5)) * 0.035
	end
	return CFrame.identity, 0
end

local parts: { BasePart } = {}
local cframes: { CFrame } = {}

-- поставить части модели m (уже стоящей на месте) в позу на момент t
function RigAnimator.pose(m: Model, it, kind, size: number, t: number)
	if not m:GetAttribute("Rig") or not m.PrimaryPart then
		return
	end
	local root = m.PrimaryPart.CFrame
	local s = m:GetScale()
	local cyc, mv, hop, flying = Motion.cycle(it, kind, size, t)
	for _, bone in bonesOf(m) do
		local rot, lift = boneMotion(bone, cyc, mv, hop, flying, t)
		local p = bone.pivot * s
		local rel
		if bone.anim == "cabin" then
			-- кабинка колеса обозрения: едет по кругу, но не поворачивается (висит ровно)
			rel = CFrame.new(p + rot:VectorToWorldSpace(bone.center * s - p)) * FLIP
		else
			rel = CFrame.new(p) * rot * CFrame.new(bone.center * s - p + Vector3.new(0, lift * s, 0)) * FLIP
		end
		table.insert(parts, bone.part)
		table.insert(cframes, root * rel)
	end
end

-- модель из частей? (для стоящих предметов вроде карусели: их тоже надо крутить каждый кадр)
function RigAnimator.isRig(m: Model): boolean
	return m:GetAttribute("Rig") == true
end

-- сдвинуть всё, что набрали за кадр, одним вызовом
function RigAnimator.flush()
	if #parts > 0 then
		workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
		table.clear(parts)
		table.clear(cframes)
	end
end

return RigAnimator
