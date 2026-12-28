--!strict
-- Общее состояние своей машины для других клиентских скриптов (звук, эффекты).
local DriverState = {
	car = nil :: Model?,
	rpm = 0,
	maxRpm = 5000,
	idleRpm = 800,
	throttle = 0,
	braking = false, -- жмёт тормоз на ходу (стоп-сигналы)
	reversing = false, -- задний ход (белые фонари)
	stalled = false,
}
return DriverState
