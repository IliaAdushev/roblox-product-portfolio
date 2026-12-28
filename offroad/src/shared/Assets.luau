--!strict
-- Общие ассеты (решение автора 29.10.2026): текстуры и модели, которые можно переносить в другие
-- режимы. Скопировать этот файл в ReplicatedStorage другого режима и папку src/materials в
-- MaterialService (через Rojo), вызвать Assets.applyTerrain() на сервере, Assets.pine(...) для дерева.
-- Картинки сделаны в ForgeGUI, опубликованы на аккаунт автора; исходники лежат в offroad/assets/textures.
-- Список и как добавлять новые: docs/assets.md.

local Assets = {}

-- Текстуры рельефа: id картинки Roblox, сколько стад на один повтор текстуры, подкраска.
-- Подкраска умножается на картинку: белый = как нарисовано.
export type TerrainTexture = { id: string, studsPerTile: number, tint: Color3 }

Assets.terrain = {
	Ground = { id = "rbxassetid://139185930071603", studsPerTile = 12, tint = Color3.fromRGB(205, 205, 220) } :: TerrainTexture,
	Rock = { id = "rbxassetid://80532000292574", studsPerTile = 16, tint = Color3.fromRGB(205, 195, 182) } :: TerrainTexture,
}

local BASE: { [string]: Enum.Material } = {
	Ground = Enum.Material.Ground,
	Rock = Enum.Material.Rock,
}

-- Включить наши материалы вместо стандартных (сервер, один раз). Сами материалы (MaterialVariant)
-- игра создать не может (только плагин), поэтому они лежат файлами в src/materials и Rojo кладёт
-- их в MaterialService.SharedMaterials. Нет материала или пустой id = стандартный остаётся.
function Assets.applyTerrain()
	local materialService = game:GetService("MaterialService")
	local terrain = workspace.Terrain
	for name, tex in Assets.terrain do
		local base = BASE[name]
		local variantName = "Shared_" .. name
		if base and tex.id ~= "" and materialService:FindFirstChild(variantName, true) then
			materialService:SetBaseMaterialOverride(base, variantName)
			terrain:SetMaterialColor(base, tex.tint)
		end
	end
end

-- Ель из деталей: ствол и 4 яруса хвои (в каждом ярусе 2 повёрнутых бруска, вид "звезды"
-- сверху). Ствол помечен тегом WinchPoint (за него цепляют трос в Offroad; в других режимах
-- тег просто ничего не делает). Когда будет модель из Forge, заменить тело функции на клон модели.
local BARK = Color3.fromRGB(96, 66, 44)
function Assets.pine(parent: Instance, pos: Vector3, scale: number, rng: Random, snowy: boolean?): Model
	local m = Instance.new("Model")
	m.Name = "Tree"
	local function part(name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.Size = size
		p.CFrame = cf
		p.Color = color
		p.Material = material
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = m
		return p
	end
	-- цилиндр в Roblox лежит вдоль X: ставим его стоймя поворотом
	local trunk = part("Trunk", Vector3.new(15, 1.5, 1.5) * scale, CFrame.new(pos + Vector3.new(0, 6.5 * scale, 0)) * CFrame.Angles(0, 0, math.rad(90)), BARK, Enum.Material.Wood)
	trunk.Shape = Enum.PartType.Cylinder
	game:GetService("CollectionService"):AddTag(trunk, "WinchPoint")
	local g = rng:NextInteger(0, 22)
	local green = if snowy then Color3.fromRGB(62, 92, 74) else Color3.fromRGB(38 + g, 86 + g, 48 + math.floor(g / 2))
	local turn = rng:NextNumber(0, math.pi)
	for k = 1, 4 do
		local w = (9.5 - k * 1.9) * scale
		local h = 3.4 * scale
		local y = (4.2 + k * 2.9) * scale
		local tint = green:Lerp(Color3.new(0, 0, 0), 0.06 * (4 - k)) -- нижние ярусы чуть темнее
		for j = 0, 1 do
			local cf = CFrame.new(pos + Vector3.new(0, y, 0)) * CFrame.Angles(0, turn + k * 0.5 + j * math.pi / 4, 0)
			local tier = part("Crown", Vector3.new(w, h, w), cf, tint, Enum.Material.Grass)
			tier.CanCollide = false
			tier.CastShadow = j == 0
			if snowy and j == 0 then
				local cap = part("Snow", Vector3.new(w * 0.8, 0.5 * scale, w * 0.8), cf * CFrame.new(0, h / 2 + 0.2 * scale, 0), Color3.fromRGB(240, 244, 250), Enum.Material.Snow)
				cap.CanCollide = false
				cap.CastShadow = false
			end
		end
	end
	m.PrimaryPart = trunk
	m.Parent = parent
	return m
end

return Assets
