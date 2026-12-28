--!strict
-- Картинка: свет, дымка, цвета. Сервер ставит это при запуске (Lighting сам доходит до игроков).
-- Технологию света (Future) скриптом поменять нельзя: Lighting > Technology > Future в Studio вручную.

return {
	Lighting = {
		ClockTime = 15.3, -- послеобеденное солнце: длинные мягкие тени
		GeographicLatitude = 41,
		Brightness = 3,
		Ambient = Color3.fromRGB(40, 40, 46), -- тень в помещениях
		OutdoorAmbient = Color3.fromRGB(108, 112, 122), -- тень на улице (темнее = объёмнее картинка)
		ColorShift_Top = Color3.fromRGB(255, 236, 210), -- тёплый солнечный свет
		ColorShift_Bottom = Color3.fromRGB(120, 140, 170), -- холодный отсвет неба снизу
		EnvironmentDiffuseScale = 1,
		EnvironmentSpecularScale = 1, -- металл отражает небо
		ShadowSoftness = 0.08,
		ExposureCompensation = 0,
	},
	Atmosphere = {
		Density = 0.32,
		Offset = 0.05,
		Color = Color3.fromRGB(199, 205, 215),
		Decay = Color3.fromRGB(92, 110, 135),
		Glare = 0.35,
		Haze = 1.6,
	},
	ColorCorrection = {
		Brightness = 0,
		Contrast = 0.08,
		Saturation = 0.05,
		TintColor = Color3.fromRGB(255, 248, 238),
	},
	Bloom = { Intensity = 0.35, Size = 30, Threshold = 1.4 },
	SunRays = { Intensity = 0.06, Spread = 0.5 },
	-- Облака на небе
	Clouds = { Cover = 0.55, Density = 0.55, Color = Color3.fromRGB(250, 250, 255) },
	-- Поле травы вокруг арен (вместо серой плиты из шаблона Studio)
	Ground = {
		Size = Vector3.new(4000, 2, 4000),
		TopY = -3, -- ниже пола карт: арены стоят чуть выше поля, а море на Пляже не закрывается
		Color = Color3.fromRGB(86, 140, 70),
		Material = Enum.Material.Grass,
	},
}
