local Shapes = require(script.Parent:WaitForChild("Shapes"))
local NetModel = {}

NetModel.Width = 3
NetModel.Height = 3

local ROPE = Color3.fromRGB(226, 210, 168)
local WOOD = Color3.fromRGB(120, 84, 52)
local IRON = Color3.fromRGB(70, 72, 78)

local function make(parent, name, shape, size, cf, color, material)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	Shapes.Apply(p, shape, size)
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

function NetModel.build()
	local W, H = NetModel.Width, NetModel.Height
	local Block, Ball, Cyl = Enum.PartType.Block, Enum.PartType.Ball, Enum.PartType.Cylinder
	local Fabric = Enum.Material.Fabric

	local model = Instance.new("Model")
	model.Name = "NetVisual"

	local root = make(model, "Root", Block, Vector3.new(0.2, 0.2, 0.2), CFrame.new(), ROPE, Fabric)
	root.Transparency = 1
	model.PrimaryPart = root

	local cols, rows = 7, 6

	for r = 0, rows - 1 do
		local y = H / 2 - r * H / (rows - 1)
		make(model, "RopeH", Block, Vector3.new(W, 0.07, 0.07), CFrame.new(0, y, 0), ROPE, Fabric)
	end
	for c = 0, cols - 1 do
		local x = -W / 2 + c * W / (cols - 1)
		make(model, "RopeV", Block, Vector3.new(0.07, H, 0.07), CFrame.new(x, 0, 0), ROPE, Fabric)
	end

	for r = 0, rows - 1 do
		local y = H / 2 - r * H / (rows - 1)
		for c = 0, cols - 1 do
			local x = -W / 2 + c * W / (cols - 1)
			make(model, "Knot", Ball, Vector3.new(0.16, 0.16, 0.16), CFrame.new(x, y, 0), ROPE, Fabric)
		end
	end

	make(model, "TopRope", Block, Vector3.new(W + 0.3, 0.14, 0.14), CFrame.new(0, H / 2, 0), ROPE, Fabric)
	for _, sx in ipairs({-1, 1}) do
		make(model, "Grip", Cyl, Vector3.new(1.0, 0.3, 0.3),
			CFrame.new(sx * W / 2, H / 2, 0) * CFrame.Angles(0, 0, math.pi / 2), WOOD, Enum.Material.Wood)
	end

	for c = 0, cols - 1 do
		local x = -W / 2 + c * W / (cols - 1)
		make(model, "Weight", Ball, Vector3.new(0.34, 0.34, 0.34), CFrame.new(x, -H / 2 - 0.1, 0), IRON, Enum.Material.Metal)
	end

	return model
end

return NetModel
