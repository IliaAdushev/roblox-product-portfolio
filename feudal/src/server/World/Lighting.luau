--!strict
-- Свет и атмосфера: яркий день как на скринах Mordhau (тёплое солнце, лёгкая дымка, мягкие тени).
-- Technology = Future задаётся в default.project.json (из скрипта не меняется).

local Lighting = game:GetService("Lighting")

local LightingSetup = {}

local function ensure<T>(className: string, name: string): T
	local inst = Lighting:FindFirstChild(name)
	if not inst then
		inst = Instance.new(className)
		inst.Name = name
		inst.Parent = Lighting
	end
	return inst :: any
end

function LightingSetup.apply()
	Lighting.Brightness = 3.2
	Lighting.ClockTime = 14.6
	Lighting.GeographicLatitude = 35
	Lighting.EnvironmentDiffuseScale = 1
	Lighting.EnvironmentSpecularScale = 1
	Lighting.OutdoorAmbient = Color3.fromRGB(128, 128, 134)
	Lighting.Ambient = Color3.fromRGB(70, 70, 78)
	Lighting.ShadowSoftness = 0.15
	Lighting.ExposureCompensation = 0.1

	local atmosphere = ensure("Atmosphere", "Atmosphere") :: Atmosphere
	atmosphere.Density = 0.32
	atmosphere.Offset = 0.12
	atmosphere.Color = Color3.fromRGB(199, 210, 222)
	atmosphere.Decay = Color3.fromRGB(110, 122, 140)
	atmosphere.Glare = 0.2
	atmosphere.Haze = 1.4

	local bloom = ensure("BloomEffect", "Bloom") :: BloomEffect
	bloom.Intensity = 0.35
	bloom.Size = 22
	bloom.Threshold = 1.6

	local cc = ensure("ColorCorrectionEffect", "Grade") :: ColorCorrectionEffect
	cc.Brightness = 0.02
	cc.Contrast = 0.12
	cc.Saturation = -0.05
	cc.TintColor = Color3.fromRGB(255, 249, 240)

	local rays = ensure("SunRaysEffect", "SunRays") :: SunRaysEffect
	rays.Intensity = 0.06
	rays.Spread = 0.6

	local sky = ensure("Sky", "Sky") :: Sky
	sky.SunAngularSize = 14
	sky.MoonAngularSize = 8

	local clouds = workspace.Terrain:FindFirstChildOfClass("Clouds") or Instance.new("Clouds")
	clouds.Cover = 0.55
	clouds.Density = 0.6
	clouds.Color = Color3.fromRGB(245, 245, 250)
	clouds.Parent = workspace.Terrain
end

return LightingSetup
