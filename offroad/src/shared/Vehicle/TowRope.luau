--!strict
-- "Виртуальный трос" между двумя машинами (guides.md, этап 2). Настоящий RopeConstraint между
-- машинами разных игроков отдаёт обе машины одному игроку, поэтому троса нет: каждый владелец
-- сам тянет СВОЮ машину к точке на чужой. Связь хранится атрибутами на моделях машин:
--   TowLink  = имя машины-партнёра, TowEnd = "WinchFront"/"WinchRear" (своя точка),
--   TowPartnerEnd = точка партнёра, TowLength = длина троса (стады), TowForce = макс. сила,
--   TowTension = натяжение, которое посчитал сервер (одно на обе машины, чтобы силы были
--   равны: каждый клиент видит партнёра с задержкой и иначе тянул бы сильнее, чем надо).

local TowRope = {}

TowRope.STRETCH_STIFF = 4 -- стад растяжения, на котором трос даёт полную силу (мягче = меньше рывков)

export type Link = {
	selfAttachment: Attachment,
	otherAttachment: Attachment,
	length: number,
	maxForce: number,
}

function TowRope.read(car: Model): Link?
	local partnerName = car:GetAttribute("TowLink")
	if typeof(partnerName) ~= "string" then
		return nil
	end
	local folder = car.Parent
	local partner = folder and folder:FindFirstChild(partnerName)
	if not partner or not partner:IsA("Model") then
		return nil
	end
	local selfRoot = car.PrimaryPart
	local otherRoot = partner.PrimaryPart
	if not selfRoot or not otherRoot then
		return nil
	end
	local selfEnd = selfRoot:FindFirstChild(tostring(car:GetAttribute("TowEnd")))
	local otherEnd = otherRoot:FindFirstChild(tostring(car:GetAttribute("TowPartnerEnd")))
	local length = car:GetAttribute("TowLength")
	local force = car:GetAttribute("TowForce")
	if not selfEnd or not otherEnd or typeof(length) ~= "number" or typeof(force) ~= "number" then
		return nil
	end
	return {
		selfAttachment = selfEnd :: Attachment,
		otherAttachment = otherEnd :: Attachment,
		length = length,
		maxForce = force,
	}
end

-- Сила на свою машину (в мировых координатах). Трос только тянет, не толкает.
-- lead: на сколько секунд "досчитать вперёд" позицию партнёра. Мы видим чужую машину с
-- сетевой задержкой; без поправки тягач чувствует лишнее натяжение и едет медленно.
function TowRope.force(link: Link, selfRoot: BasePart, otherRoot: BasePart, lead: number?): Vector3
	local p0 = link.selfAttachment.WorldPosition
	local p1 = link.otherAttachment.WorldPosition
	if lead and lead > 0 then
		p1 += otherRoot:GetVelocityAtPosition(p1) * math.min(lead, 0.4)
	end
	local delta = p1 - p0
	local dist = delta.Magnitude
	if dist <= link.length or dist < 0.01 then
		return Vector3.zero
	end
	local dir = delta / dist
	local stretch = dist - link.length
	local v0 = selfRoot:GetVelocityAtPosition(p0)
	local v1 = otherRoot:GetVelocityAtPosition(p1)
	local separating = (v0 - v1):Dot(-dir) -- > 0: расходимся
	local k = link.maxForce / TowRope.STRETCH_STIFF
	-- Гашение в обе стороны: когда машины сближаются, трос ослабевает плавно, а не щёлкает
	local damping = link.maxForce * 0.08
	local magnitude = k * stretch + damping * separating
	return dir * math.clamp(magnitude, 0, link.maxForce)
end

-- Сила по натяжению от сервера: та же величина, направление к партнёру в своём кадре.
function TowRope.forceFromTension(link: Link, tension: number): Vector3
	local delta = link.otherAttachment.WorldPosition - link.selfAttachment.WorldPosition
	if delta.Magnitude < 0.01 or tension <= 0 then
		return Vector3.zero
	end
	return delta.Unit * math.min(tension, link.maxForce)
end

return TowRope
