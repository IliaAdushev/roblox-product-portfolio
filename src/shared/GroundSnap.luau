-- Опускает висящие в воздухе предметы на землю (Terrain).
-- Под предметом проверяются 5 точек (центр и 4 угла), берётся самый маленький зазор,
-- и предмет опускается на него. Вверх предметы не двигаются: то, что специально
-- утоплено в землю (лежащая морковь, корни), остаётся как есть.

local Workspace = game:GetService("Workspace")

local GroundSnap = {}

local MIN_GAP = 0.25 -- меньше этого зазор не считаем висением

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Include
params.FilterDescendantsInstances = { Workspace.Terrain }

local function bounds(obj)
	if obj:IsA("Model") then
		return obj:GetBoundingBox()
	end
	return obj.CFrame, obj.Size
end

-- Возвращает, на сколько опустили (0, если предмет и так на земле).
function GroundSnap.Snap(obj)
	if not (obj:IsA("Model") or obj:IsA("BasePart")) then
		return 0
	end
	local cf, size = bounds(obj)
	local bottom = cf.Position.Y - size.Y / 2
	local minGap = math.huge
	for _, o in ipairs({ { 0, 0 }, { 0.35, 0.35 }, { -0.35, 0.35 }, { 0.35, -0.35 }, { -0.35, -0.35 } }) do
		local x = cf.Position.X + o[1] * size.X
		local z = cf.Position.Z + o[2] * size.Z
		local hit = Workspace:Raycast(Vector3.new(x, bottom + 3, z), Vector3.new(0, -80, 0), params)
		if hit then
			minGap = math.min(minGap, bottom - hit.Position.Y)
		end
	end
	if minGap == math.huge or minGap <= MIN_GAP then
		return 0
	end
	if obj:IsA("Model") then
		obj:PivotTo(obj:GetPivot() - Vector3.new(0, minGap, 0))
	else
		obj.CFrame -= Vector3.new(0, minGap, 0)
	end
	return minGap
end

-- Проходит по детям папки (кроме папок из skip) и опускает всё висящее. Возвращает, сколько опустили.
function GroundSnap.SnapChildren(folder, skip)
	local fixed = 0
	for i, child in ipairs(folder:GetChildren()) do
		if not (skip and skip[child.Name]) and GroundSnap.Snap(child) > 0 then
			fixed += 1
		end
		if i % 200 == 0 then
			task.wait()
		end
	end
	return fixed
end

return GroundSnap
