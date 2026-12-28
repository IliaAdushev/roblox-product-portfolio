--!strict
-- Ставит свет, дымку и эффекты из Config/Graphics и кладёт поле травы под всеми картами.
-- Шаблонные Baseplate и SpawnLocation из нового места Studio в игре не нужны: убираем их.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GraphicsConfig = require(ReplicatedStorage.Shared.Config.Graphics)

local Graphics = {}

-- Найти эффект нужного класса в Lighting или создать новый.
local function effect<T>(className: string): T
	local existing = Lighting:FindFirstChildOfClass(className)
	if existing then
		return (existing :: any) :: T
	end
	local created = Instance.new(className :: any)
	created.Parent = Lighting
	return (created :: any) :: T
end

local function apply(target: Instance, values: { [string]: any })
	for key, value in values do
		(target :: any)[key] = value
	end
end

function Graphics.apply()
	apply(Lighting, GraphicsConfig.Lighting)
	Lighting.GlobalShadows = true
	Lighting.FogEnd = 100000

	apply(effect("Atmosphere") :: Atmosphere, GraphicsConfig.Atmosphere)
	apply(effect("ColorCorrectionEffect") :: ColorCorrectionEffect, GraphicsConfig.ColorCorrection)
	apply(effect("BloomEffect") :: BloomEffect, GraphicsConfig.Bloom)
	apply(effect("SunRaysEffect") :: SunRaysEffect, GraphicsConfig.SunRays)
	local clouds = workspace.Terrain:FindFirstChildOfClass("Clouds") or Instance.new("Clouds")
	apply(clouds, GraphicsConfig.Clouds)
	clouds.Parent = workspace.Terrain
	-- размытие дали мешает видеть бой и меню
	local dof = Lighting:FindFirstChildOfClass("DepthOfFieldEffect")
	if dof then
		dof.Enabled = false
	end

	for _, name in { "Baseplate", "SpawnLocation" } do
		local template = workspace:FindFirstChild(name)
		if template then
			template:Destroy()
		end
	end

	local cfg = GraphicsConfig.Ground
	local ground = Instance.new("Part")
	ground.Name = "World_Ground"
	ground.Anchored = true
	ground.Size = cfg.Size
	ground.Position = Vector3.new(0, cfg.TopY - cfg.Size.Y / 2, 0)
	ground.Color = cfg.Color
	ground.Material = cfg.Material
	ground.TopSurface = Enum.SurfaceType.Smooth
	ground.Parent = workspace
end

return Graphics
