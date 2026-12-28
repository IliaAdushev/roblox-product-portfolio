--!strict
-- Sweep клинка: лучи от прошлых позиций точек клинка к текущим.
-- Возвращает самое раннее попадание за шаг: либо в мир (стена, пол, проп), либо в хитбокс персонажа.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatConfig = require(ReplicatedStorage.Shared.Config.Combat)
local Types = require(ReplicatedStorage.Shared.Combat.Types)
local Hitboxes = require(script.Parent.Hitboxes)

export type Hit = {
	kind: "World" | "Body",
	fraction: number, -- 0..1, насколько далеко вдоль шага (кто раньше, тот и считается)
	position: Vector3,
	normal: Vector3,
	part: BasePart,
	material: Enum.Material,
	target: Model?,
	zone: Types.Zone?,
}

local HitDetection = {}

local worldParams = RaycastParams.new()
worldParams.FilterType = Enum.RaycastFilterType.Exclude
worldParams.IgnoreWater = true
worldParams.RespectCanCollide = true -- некоторые декорации без коллизии клинок не останавливают

local ignoredModels: { Instance } = {}
local extraIgnored: { Instance } = {}

local function rebuildWorldFilter()
	local list = table.clone(ignoredModels)
	for _, inst in extraIgnored do
		table.insert(list, inst)
	end
	worldParams.FilterDescendantsInstances = list
end

-- Модели бойцов не считаются "миром" (по ним бьют через хитбоксы).
function HitDetection.setCombatantModels(models: { Instance })
	ignoredModels = models
	rebuildWorldFilter()
end

-- Ещё что-то, что клинок пролетает насквозь (например, папка с эффектами).
function HitDetection.ignoreWorld(inst: Instance)
	table.insert(extraIgnored, inst)
	rebuildWorldFilter()
end

local function isNoBounce(part: BasePart): boolean
	local node: Instance? = part
	while node and node ~= workspace do
		if CollectionService:HasTag(node, "NoBounce") then
			return true
		end
		node = node.Parent
	end
	return false
end

local function castWorld(origin: Vector3, direction: Vector3): RaycastResult?
	for _ = 1, 8 do
		local result = workspace:Raycast(origin, direction, worldParams)
		if not result then
			return nil
		end
		local part = result.Instance :: BasePart
		if isNoBounce(part) then
			table.insert(extraIgnored, part)
			rebuildWorldFilter()
		else
			return result
		end
	end
	return nil
end

-- Есть ли стена/проп между двумя точками (для ударов по площади, например удара в скольжении).
function HitDetection.worldBlocked(from: Vector3, to: Vector3): RaycastResult?
	return castWorld(from, to - from)
end

local function better(current: Hit?, candidate: Hit): Hit
	if current == nil or candidate.fraction < current.fraction then
		return candidate
	end
	return current
end

local function worldHit(result: RaycastResult, fraction: number): Hit
	return {
		kind = "World",
		fraction = fraction,
		position = result.Position,
		normal = result.Normal,
		part = result.Instance :: BasePart,
		material = result.Material,
	}
end

local function bodyHit(result: RaycastResult, fraction: number): Hit?
	local part = result.Instance :: BasePart
	local owner, zone = Hitboxes.owner(part)
	if not owner then
		return nil
	end
	return {
		kind = "Body",
		fraction = fraction,
		position = result.Position,
		normal = result.Normal,
		part = part,
		material = result.Material,
		target = owner,
		zone = zone :: Types.Zone?,
	}
end

-- Группа хитбоксов для проверки. shift: как сдвинуть клинок для этих хитбоксов (компенсация пинга),
-- nil = как есть.
type Group = { params: RaycastParams, shift: CFrame? }

local function include(list: { Instance }): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = list
	return params
end

-- Разбить хитбоксы на группы: обычные и те, у кого есть сдвиг.
local function groupsOf(bodyParams: RaycastParams, shifts: { [Model]: CFrame }?): { Group }
	if not shifts then
		return { { params = bodyParams, shift = nil } }
	end
	local plain: { Instance } = {}
	local byOwner: { [Model]: { Instance } } = {}
	for _, inst in bodyParams.FilterDescendantsInstances do
		local owner = if inst:IsA("BasePart") then Hitboxes.owner(inst) else nil
		if owner and shifts[owner] then
			local list = byOwner[owner]
			if not list then
				list = {}
				byOwner[owner] = list
			end
			table.insert(list, inst)
		else
			table.insert(plain, inst)
		end
	end
	local groups: { Group } = { { params = include(plain), shift = nil } }
	for owner, list in byOwner do
		table.insert(groups, { params = include(list), shift = shifts[owner] })
	end
	return groups
end

local function castBody(from: Vector3, delta: Vector3, group: Group): RaycastResult?
	local shift = group.shift
	if shift then
		return workspace:Spherecast(shift * from, CombatConfig.Sweep.HitRadius, shift:VectorToWorldSpace(delta), group.params)
	end
	return workspace:Spherecast(from, CombatConfig.Sweep.HitRadius, delta, group.params)
end

-- prev/cur: точки клинка (от рукояти к острию) в прошлом и текущем шаге.
-- bodyParams: RaycastParams с Include = хитбоксы, по которым ещё можно попасть.
-- shifts: сдвиги целей для компенсации пинга (LagCompensation.shifts), nil = без компенсации.
function HitDetection.trace(prev: { Vector3 }, cur: { Vector3 }, bodyParams: RaycastParams, shifts: { [Model]: CFrame }?): Hit?
	local best: Hit? = nil
	local groups = groupsOf(bodyParams, shifts)

	for i = 1, #cur do
		local from = prev[i]
		local delta = cur[i] - from
		local length = delta.Magnitude
		if length > 1e-3 then
			local w = castWorld(from, delta)
			if w then
				best = better(best, worldHit(w, w.Distance / length))
			end
			for _, group in groups do
				local b = castBody(from, delta, group)
				if b then
					local hit = bodyHit(b, b.Distance / length)
					if hit then
						best = better(best, hit)
					end
				end
			end
		end
	end

	if best then
		return best
	end

	-- Клинок мог целиком оказаться внутри стены или врага за один шаг (стоят вплотную).
	-- Проверяем сам клинок от рукояти к острию.
	local base = cur[1]
	local along = cur[#cur] - base
	local w = castWorld(base, along)
	local alongBest: Hit? = nil
	if w then
		alongBest = better(alongBest, worldHit(w, 1 + w.Distance / along.Magnitude))
	end
	for _, group in groups do
		local b = castBody(base, along, group)
		if b then
			local hit = bodyHit(b, 1 + b.Distance / along.Magnitude)
			if hit then
				alongBest = better(alongBest, hit)
			end
		end
	end
	return alongBest
end

return HitDetection
