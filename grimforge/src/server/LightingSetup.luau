--!strict
-- Ставит общий свет лобби из Config.Lighting (задача 1.2), на сервере забега свет карты (Ф2). Других чисел света в коде нет.
-- Apply() можно звать и на сервере, и из Studio (тогда значения сохранятся в месте).
-- Возвращает список свойств, которые поставить не удалось.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local LightingSetup = {}

local function rgb(t: { number }): Color3
	return Color3.fromRGB(t[1], t[2], t[3])
end

local function setProp(target: Instance, prop: string, value: any, failed: { string })
	-- LightingStyle и PrioritizeLightingQuality во время игры не ставятся скриптом,
	-- только в Studio. Если значение уже нужное (сохранено в месте), ничего не трогаем.
	local okRead, current = pcall(function()
		return (target :: any)[prop]
	end)
	if okRead and current == value then
		return
	end
	local ok = pcall(function()
		(target :: any)[prop] = value
	end)
	if not ok then
		table.insert(failed, target.Name .. "." .. prop)
	end
end

local function getOrCreate(className: string, name: string): Instance
	local found = Lighting:FindFirstChildOfClass(className :: any)
	if found then
		found.Name = name
		return found
	end
	local inst = Instance.new(className :: any)
	inst.Name = name
	inst.Parent = Lighting
	return inst
end

-- preset: набор поверх света лобби (например Config.Lighting.Forest); чего в нём нет, берётся из лобби
function LightingSetup.Apply(preset: { [string]: any }?): { string }
	local base: any = Config.Lighting
	local c: any = if preset
		then setmetatable({}, {
			__index = function(_, k)
				local v = preset[k]
				if v ~= nil then
					return v
				end
				return base[k]
			end,
		})
		else base
	local failed: { string } = {}

	setProp(Lighting, "LightingStyle", (Enum.LightingStyle :: any)[c.LightingStyle], failed)
	setProp(Lighting, "PrioritizeLightingQuality", c.PrioritizeLightingQuality, failed)
	setProp(Lighting, "ClockTime", c.ClockTime, failed)
	setProp(Lighting, "Brightness", c.Brightness, failed)
	setProp(Lighting, "Ambient", rgb(c.Ambient), failed)
	setProp(Lighting, "OutdoorAmbient", rgb(c.OutdoorAmbient), failed)
	setProp(Lighting, "EnvironmentDiffuseScale", c.EnvironmentDiffuseScale, failed)
	setProp(Lighting, "EnvironmentSpecularScale", c.EnvironmentSpecularScale, failed)
	setProp(Lighting, "ExposureCompensation", c.ExposureCompensation, failed)
	-- Ф3: цвет света солнца и луны и высота луны над горизонтом (у лобби этих полей нет, там не трогаем)
	if c.ColorShiftTop then
		setProp(Lighting, "ColorShift_Top", rgb(c.ColorShiftTop), failed)
	end
	if c.GeographicLatitude then
		setProp(Lighting, "GeographicLatitude", c.GeographicLatitude, failed)
	end

	if c.ShadowSoftness then
		setProp(Lighting, "ShadowSoftness", c.ShadowSoftness, failed)
	end
	-- П2: небо (солнце, звёзды) и облака; у лобби этих полей нет, там не трогаем
	if c.Sky then
		local sky = getOrCreate("Sky", "Sky")
		setProp(sky, "CelestialBodiesShown", c.Sky.CelestialBodiesShown, failed)
		setProp(sky, "StarCount", c.Sky.StarCount, failed)
	end
	if c.Clouds then
		local clouds = workspace.Terrain:FindFirstChildOfClass("Clouds")
		if not clouds then
			clouds = Instance.new("Clouds")
			clouds.Parent = workspace.Terrain
		end
		local cl = clouds :: Clouds
		setProp(cl, "Cover", c.Clouds.Cover, failed)
		setProp(cl, "Density", c.Clouds.Density, failed)
		setProp(cl, "Color", rgb(c.Clouds.Color), failed)
		cl.Enabled = c.Clouds.Cover > 0
	end

	local atmo = getOrCreate("Atmosphere", "Atmosphere")
	setProp(atmo, "Density", c.Atmosphere.Density, failed)
	setProp(atmo, "Offset", c.Atmosphere.Offset, failed)
	setProp(atmo, "Color", rgb(c.Atmosphere.Color), failed)
	setProp(atmo, "Decay", rgb(c.Atmosphere.Decay), failed)
	setProp(atmo, "Glare", c.Atmosphere.Glare, failed)
	setProp(atmo, "Haze", c.Atmosphere.Haze, failed)

	local cc = getOrCreate("ColorCorrectionEffect", "ColorCorrection")
	setProp(cc, "Saturation", c.ColorCorrection.Saturation, failed)
	setProp(cc, "Contrast", c.ColorCorrection.Contrast, failed)
	setProp(cc, "Brightness", c.ColorCorrection.Brightness or 0, failed) -- Св1: nil = 0 (у лобби поля нет)
	setProp(cc, "TintColor", rgb(c.ColorCorrection.TintColor), failed)

	local bloom = getOrCreate("BloomEffect", "Bloom")
	setProp(bloom, "Intensity", c.Bloom.Intensity, failed)
	setProp(bloom, "Size", c.Bloom.Size, failed)
	setProp(bloom, "Threshold", c.Bloom.Threshold, failed)

	for _, name in c.RemoveEffects do
		local extra = Lighting:FindFirstChild(name)
		if extra then
			extra:Destroy()
		end
	end

	return failed
end

-- П2: свет леса на этот забег: в Studio Config.Test.ForestLight, иначе случайно по Config.Lighting.ForestPick.
-- Возвращает имя пресета и сам пресет
function LightingSetup.PickForest(rng: Random?): (string, { [string]: any })
	local all = Config.Lighting.Forest
	local forced = if RunService:IsStudio() then Config.Test.ForestLight else nil
	if typeof(forced) == "string" and all[forced] then
		return forced, all[forced]
	end
	-- зерно из случайного GUID: у Random.new() без зерна и с зерном от часов первое число на соседних запусках
	-- почти одинаковое (7 запусков подряд выпал один свет)
	local r = rng or Random.new(tonumber(string.sub(HttpService:GenerateGUID(false), 1, 8), 16))
	local names: { string } = {}
	local total = 0
	for name, w in Config.Lighting.ForestPick do
		if all[name] and w > 0 then
			table.insert(names, name)
			total += w
		end
	end
	table.sort(names) -- порядок обхода таблицы не постоянный, а шанс должен зависеть только от весов
	local roll = r:NextNumber(0, total)
	for _, name in names do
		roll -= Config.Lighting.ForestPick[name]
		if roll <= 0 then
			return name, all[name]
		end
	end
	local last = names[#names]
	return last, all[last]
end

return LightingSetup
