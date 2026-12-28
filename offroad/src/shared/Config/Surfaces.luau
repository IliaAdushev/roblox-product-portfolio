--!strict
-- Поверхности: как каждый материал земли влияет на колесо.
-- grip: сцепление шины (трение колеса), 1.0 = сухой асфальт.
-- drag: сопротивление качению в мягком грунте, доля от веса на колесе (0.1 = 10%).
-- sink: как глубоко колесо может уйти в грунт, м (проседает, если буксует или стоит; см. Driving).
-- dust: цвет пыли/брызг из-под колёс (nil = без частиц). track: цвет следа (nil = без следа).

export type Surface = {
	grip: number,
	drag: number,
	sink: number,
	dust: Color3?,
	track: Color3?,
	soft: boolean, -- мягкий грунт: колея утрамбовывается
}

local function s(grip: number, drag: number, sink: number, dust: Color3?, track: Color3?, soft: boolean?): Surface
	return { grip = grip, drag = drag, sink = sink, dust = dust, track = track, soft = soft == true }
end

local DIRT = Color3.fromRGB(120, 96, 70)
local MUD = Color3.fromRGB(78, 58, 40)
local SAND = Color3.fromRGB(214, 190, 140)
local SNOW = Color3.fromRGB(235, 240, 248)

local byMaterial: { [Enum.Material]: Surface } = {
	[Enum.Material.Grass] = s(0.78, 0.02, 0.01, nil, Color3.fromRGB(70, 84, 46)),
	[Enum.Material.LeafyGrass] = s(0.74, 0.02, 0.01, nil, Color3.fromRGB(70, 84, 46)),
	[Enum.Material.Ground] = s(0.82, 0.02, 0.01, DIRT, DIRT),
	[Enum.Material.Mud] = s(0.38, 0.1, 0.2, MUD, MUD, true), -- мокрая грязь: вязнешь, но мельче клиренса (трясина = зоны DeepMud)
	[Enum.Material.Sand] = s(0.58, 0.09, 0.08, SAND, Color3.fromRGB(190, 164, 116), true),
	[Enum.Material.Sandstone] = s(0.85, 0.01, 0, SAND, nil),
	[Enum.Material.Snow] = s(0.5, 0.07, 0.08, SNOW, Color3.fromRGB(200, 208, 222), true),
	[Enum.Material.Glacier] = s(0.42, 0.01, 0, nil, nil), -- лёд: держит вдвое хуже, без жести (решение автора)
	[Enum.Material.Ice] = s(0.4, 0.0, 0, nil, nil),
	[Enum.Material.Rock] = s(0.95, 0.0, 0, nil, nil),
	[Enum.Material.Slate] = s(0.9, 0.0, 0, nil, nil),
	[Enum.Material.Basalt] = s(0.55, 0.0, 0, nil, nil), -- мокрый камень под водопадом: скользковато
	[Enum.Material.Limestone] = s(0.88, 0.0, 0, nil, nil),
	[Enum.Material.Pavement] = s(0.98, 0.0, 0, nil, nil),
	[Enum.Material.Asphalt] = s(1.0, 0.0, 0, nil, nil),
	[Enum.Material.Concrete] = s(0.95, 0.0, 0, nil, nil),
	[Enum.Material.Cobblestone] = s(0.85, 0.0, 0, nil, nil),
	[Enum.Material.Wood] = s(0.9, 0.0, 0, nil, nil),
	[Enum.Material.WoodPlanks] = s(0.9, 0.0, 0, nil, nil),
	-- укатанный снег на дороге (ивент "Зима"): держит втрое хуже сухой земли
	[Enum.Material.Salt] = s(0.32, 0.03, 0.02, SNOW, Color3.fromRGB(200, 208, 222), true),
	[Enum.Material.CrackedLava] = s(0.85, 0.0, 0, nil, nil),
	[Enum.Material.Water] = s(0.45, 0.12, 0, Color3.fromRGB(200, 220, 230), nil),
}

local DEFAULT = s(0.85, 0.01, 0, nil, nil)
local AIR = s(0.85, 0, 0, nil, nil)

local Surfaces = {}

function Surfaces.get(material: Enum.Material?): Surface
	if material == nil then
		return AIR
	end
	return byMaterial[material] or DEFAULT
end

-- Особые поверхности деталей (атрибут "Surface" у детали): мокрая каменная плита на уступе
local byName: { [string]: Surface } = {
	wetRock = s(0.22, 0.0, 0, nil, nil),
}

-- Поверхность под колесом с учётом атрибута детали
function Surfaces.forHit(hit: RaycastResult?): Surface
	if hit == nil then
		return AIR
	end
	local name = hit.Instance:GetAttribute("Surface")
	if typeof(name) == "string" and byName[name] then
		return byName[name]
	end
	return Surfaces.get(hit.Material)
end

-- Насколько шина держит, если она "свежая" (апгрейд шин добавляет tireBonus).
function Surfaces.wheelFriction(surface: Surface, tireBonus: number, wetness: number): number
	local wet = 0
	if wetness > 0 then
		-- мокро: песок держит лучше, остальное хуже (как в оригинале)
		if surface.dust == SAND then
			wet = 0.06 * wetness
		else
			wet = -0.08 * wetness
		end
	end
	return math.clamp(surface.grip + tireBonus + wet, 0.05, 1.6)
end

return Surfaces
