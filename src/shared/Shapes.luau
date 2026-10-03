-- Форма и размер детали.
-- Шар Roblox (PartType.Ball) всегда идеально круглый: все стороны становятся равны самой маленькой.
-- Поэтому вытянутый "шар" (лист, долька, яйцо, нога) делаем блоком с мешем-сферой нужных пропорций,
-- иначе листья превращаются в точки, а дольки тыквы в круглые шарики.

local Shapes = {}

function Shapes.Apply(p, shape, size)
	local uniform = math.abs(size.X - size.Y) < 1e-3 and math.abs(size.Y - size.Z) < 1e-3
	if shape == Enum.PartType.Ball and not uniform then
		p.Shape = Enum.PartType.Block
		p.Size = size
		local mesh = p:FindFirstChildOfClass("SpecialMesh") or Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
	else
		p.Shape = shape
		p.Size = size
	end
end

return Shapes
