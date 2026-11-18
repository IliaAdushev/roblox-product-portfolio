-- Общие «толчки» камеры, чтобы любой контроллер мог их дать, а CameraFx их показывал.
-- Подход из доклада GDC «Juicing Your Cameras With Math» (Squirrel Eiserloh):
--   trauma 0..1 копится от ударов и гаснет сама; тряска = trauma², плавный шум, а не случайные рывки.
-- Плюс пружины: просадка камеры (dip) и кивок (pitch) возвращаются на место сами.

local Fx = {}

Fx.trauma = 0
Fx.dipVel = 0 -- скорость просадки камеры вниз (stud/с), её гасит пружина
Fx.pitchVel = 0 -- скорость кивка (рад/с)

function Fx.addTrauma(x: number)
	Fx.trauma = math.clamp(Fx.trauma + x, 0, 1)
end

-- толкнуть камеру вниз (приземление, удар)
function Fx.dip(v: number)
	Fx.dipVel -= v
end

-- кивнуть камерой (минус = вниз)
function Fx.pitch(v: number)
	Fx.pitchVel += v
end

-- мгновенно расширить обзор на d градусов; Camera плавно вернёт обратно
function Fx.fov(d: number)
	local cam = workspace.CurrentCamera
	cam.FieldOfView = math.clamp(cam.FieldOfView + d, 40, 120)
end

return Fx
