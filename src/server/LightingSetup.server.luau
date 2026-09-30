-- Свет и атмосфера всей карты: солнечный день, лёгкая дымка вдали, мягкое свечение
-- у неоновых деталей и аур редкости, чуть сочнее цвета.
-- Все числа в CONFIG: если картинка слишком яркая или мутная, правь их здесь.

local Lighting = game:GetService("Lighting")

local CONFIG = {
	ClockTime = 14, -- время суток (14 = день)
	Brightness = 2.5,
	Ambient = Color3.fromRGB(105, 105, 105),
	OutdoorAmbient = Color3.fromRGB(135, 135, 135),
	ShadowSoftness = 0.3,

	-- Дымка: далёкий лес становится голубоватым, ближнее остаётся чётким.
	AtmosphereDensity = 0.28,
	AtmosphereHaze = 1.2,
	AtmosphereColor = Color3.fromRGB(200, 215, 235),
	AtmosphereDecay = Color3.fromRGB(110, 140, 170),
	AtmosphereGlare = 0.2,

	-- Свечение неона и аур. Больше Intensity = сильнее светятся.
	BloomIntensity = 0.35,
	BloomSize = 24,
	BloomThreshold = 1.6,

	SunRaysIntensity = 0.06,
	SunRaysSpread = 0.7,

	-- Цвета: немного сочнее и контрастнее, лёгкий тёплый оттенок.
	Saturation = 0.12,
	Contrast = 0.06,
	TintColor = Color3.fromRGB(255, 250, 240),
}

Lighting.ClockTime = CONFIG.ClockTime
Lighting.Brightness = CONFIG.Brightness
Lighting.Ambient = CONFIG.Ambient
Lighting.OutdoorAmbient = CONFIG.OutdoorAmbient
Lighting.ShadowSoftness = CONFIG.ShadowSoftness
Lighting.GlobalShadows = true

-- Эффект создаётся один раз; если он уже есть (например, сделан в Studio), просто настраиваем его.
local function effect(className)
	local obj = Lighting:FindFirstChildOfClass(className)
	if not obj then
		obj = Instance.new(className)
		obj.Parent = Lighting
	end
	return obj
end

local atmosphere = effect("Atmosphere")
atmosphere.Density = CONFIG.AtmosphereDensity
atmosphere.Haze = CONFIG.AtmosphereHaze
atmosphere.Color = CONFIG.AtmosphereColor
atmosphere.Decay = CONFIG.AtmosphereDecay
atmosphere.Glare = CONFIG.AtmosphereGlare
atmosphere.Offset = 0.1

local bloom = effect("BloomEffect")
bloom.Intensity = CONFIG.BloomIntensity
bloom.Size = CONFIG.BloomSize
bloom.Threshold = CONFIG.BloomThreshold

local rays = effect("SunRaysEffect")
rays.Intensity = CONFIG.SunRaysIntensity
rays.Spread = CONFIG.SunRaysSpread

local cc = effect("ColorCorrectionEffect")
cc.Saturation = CONFIG.Saturation
cc.Contrast = CONFIG.Contrast
cc.TintColor = CONFIG.TintColor
