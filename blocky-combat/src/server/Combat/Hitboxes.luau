--!strict
-- Невидимые хитбоксы персонажа: голова, тело, ноги. По ним идёт sweep клинка.
-- Тело и ноги прикреплены к HumanoidRootPart (не дёргаются от анимации ходьбы), голова к Head.

local Types = require(game:GetService("ReplicatedStorage").Shared.Combat.Types)

type Zone = Types.Zone

local Hitboxes = {}

local ownerOf: { [BasePart]: Model } = {}
local zoneOf: { [BasePart]: Zone } = {}
local allParts: { BasePart } = {}

local function makeBox(model: Model, zone: Zone, size: Vector3, attachTo: BasePart, cf: CFrame): BasePart
	local p = Instance.new("Part")
	p.Name = "HB_" .. zone
	p.Size = size
	p.CFrame = cf
	p.Transparency = 1
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = true
	p.Massless = true
	p.Anchored = false
	p:SetAttribute("BC_Zone", zone)
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = attachTo
	weld.Part1 = p
	weld.Parent = p
	p.Parent = model
	ownerOf[p] = model
	zoneOf[p] = zone
	table.insert(allParts, p)
	return p
end

-- Создать хитбоксы для R15 персонажа. Возвращает список частей.
function Hitboxes.create(model: Model): { BasePart }
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
	local head = model:FindFirstChild("Head") :: BasePart
	local upper = model:FindFirstChild("UpperTorso") :: BasePart?
	local lower = model:FindFirstChild("LowerTorso") :: BasePart?
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid

	local rootCF = root.CFrame
	local floorY = -(root.Size.Y / 2 + humanoid.HipHeight)
	local bodyTop = if upper then rootCF:PointToObjectSpace(upper.Position).Y + upper.Size.Y / 2 else 1.6
	local bodyBottom = if lower then rootCF:PointToObjectSpace(lower.Position).Y - lower.Size.Y / 2 else -0.8

	local parts = {}
	table.insert(parts, makeBox(model, "Head", head.Size * 1.15, head, head.CFrame))
	local bodyHeight = bodyTop - bodyBottom
	table.insert(
		parts,
		makeBox(model, "Body", Vector3.new(2.3, bodyHeight, 1.3), root, rootCF * CFrame.new(0, bodyBottom + bodyHeight / 2, 0))
	)
	local legsHeight = bodyBottom - floorY
	table.insert(
		parts,
		makeBox(model, "Legs", Vector3.new(1.9, legsHeight, 1.2), root, rootCF * CFrame.new(0, floorY + legsHeight / 2, 0))
	)
	return parts
end

function Hitboxes.remove(parts: { BasePart })
	for _, p in parts do
		ownerOf[p] = nil
		zoneOf[p] = nil
		local index = table.find(allParts, p)
		if index then
			table.remove(allParts, index)
		end
		p:Destroy()
	end
end

function Hitboxes.owner(part: BasePart): (Model?, Zone?)
	return ownerOf[part], zoneOf[part]
end

-- Все хитбоксы, кроме хитбоксов указанных моделей.
function Hitboxes.listExcept(excluded: { [Model]: boolean }): { Instance }
	local list: { Instance } = {}
	for _, p in allParts do
		local owner = ownerOf[p]
		if owner and not excluded[owner] then
			table.insert(list, p)
		end
	end
	return list
end

return Hitboxes
