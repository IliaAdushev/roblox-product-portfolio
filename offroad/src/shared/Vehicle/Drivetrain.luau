--!strict
-- Логика трансмиссии без объектов Roblox: мотор, автомат, раздатка H/L, тормоз, задний ход,
-- руль с Аккерманом и "электронный дифференциал" (в повороте внешние колёса крутятся быстрее).
-- Все величины здесь в СИ (м, с, рад, Н·м). Перевод в Roblox делает тот, кто вызывает.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VehiclesConfig = require(ReplicatedStorage:WaitForChild("Shared").Config.Vehicles)

type VehicleClass = VehiclesConfig.VehicleClass

local TWO_PI_60 = 2 * math.pi / 60

export type Modifiers = {
	torqueMul: number, -- апгрейд двигателя и урон
	powerMul: number,
	speedMul: number, -- урон режет максимальную скорость
}

export type State = {
	cls: VehicleClass,
	gear: number, -- 1..n вперёд, -1 задний
	low: boolean, -- пониженная (L)
	rpm: number,
	shiftCooldown: number,
	reverseHold: number,
	steerAngle: number, -- текущий угол руля, рад (+ влево)
	finalDrive: number,
	mods: Modifiers,
}

export type Input = {
	throttle: number, -- 0..1
	brake: number, -- 0..1
	steer: number, -- -1 (влево) .. 1 (вправо)
	towed: boolean?, -- машина на тросе: без ручника, чтобы её можно было тянуть
	stalled: boolean?, -- мотор заглох (затопило): газ не работает, тормоз работает
	hold: boolean?, -- держать на ручнике (тянем лебёдкой груз)
}

export type WheelCommand = {
	targetOmega: number, -- рад/с, + = вперёд
	maxTorque: number, -- Н·м на это колесо
	steerDeg: number, -- угол поворота колеса (только перед), + = влево
}

export type Output = {
	wheels: { [string]: WheelCommand },
	rpm: number,
	gear: number,
	low: boolean,
	braking: boolean,
}

local Drivetrain = {}

function Drivetrain.new(cls: VehicleClass, mods: Modifiers?): State
	local g = cls.gears
	local omegaEngineMax = cls.maxRpm * TWO_PI_60
	local omegaWheelTop = (g.topSpeedKmh / 3.6) / cls.tireRadius
	local topRatio = omegaEngineMax / omegaWheelTop
	return {
		cls = cls,
		gear = 1,
		low = false,
		rpm = cls.idleRpm,
		shiftCooldown = 0,
		reverseHold = 0,
		steerAngle = 0,
		finalDrive = topRatio / g.ratios[#g.ratios],
		mods = mods or { torqueMul = 1, powerMul = 1, speedMul = 1 },
	}
end

function Drivetrain.ratio(state: State, gear: number): number
	local g = state.cls.gears
	local r = if gear < 0 then g.reverse else g.ratios[gear]
	return r * state.finalDrive * (if state.low then g.lowRange else 1)
end

-- Момент мотора на оборотах rpm (Н·м): плавная кривая с пиком посередине + ограничение мощности.
function Drivetrain.engineTorque(state: State, rpm: number): number
	local cls = state.cls
	local t = math.clamp((rpm - cls.idleRpm) / (cls.maxRpm - cls.idleRpm), 0, 1)
	local curve = 0.72 + 0.28 * math.sin(math.pi * math.min(t * 1.25, 1))
	local torque = cls.peakTorqueNm * state.mods.torqueMul * curve
	local omega = math.max(rpm, cls.idleRpm) * TWO_PI_60
	local powerLimited = cls.powerKw * 1000 * state.mods.powerMul / omega
	return math.min(torque, powerLimited)
end

function Drivetrain.toggleRange(state: State)
	state.low = not state.low
	state.shiftCooldown = 0.4
end

-- dt: шаг, speed: скорость вперёд м/с (знак: + вперёд), wheelOmega: средняя угловая скорость
-- колёс рад/с (+ вперёд), geometry: { [name] = {x, z, front} } в метрах.
function Drivetrain.step(
	state: State,
	input: Input,
	dt: number,
	speed: number,
	wheelOmega: number,
	geometry: { [string]: { x: number, z: number, front: boolean } }
): Output
	local cls = state.cls
	local gearsN = #cls.gears.ratios
	state.shiftCooldown = math.max(0, state.shiftCooldown - dt)

	local throttle = math.clamp(input.throttle, 0, 1)
	local brake = math.clamp(input.brake, 0, 1)

	-- Задний ход: стоим, держим тормоз, газ отпущен -> через 0.25 с включаем R.
	-- В R педали меняются местами: "тормоз" едет назад, "газ" тормозит.
	if state.gear > 0 then
		if brake > 0.1 and throttle < 0.05 and math.abs(speed) < 0.6 then
			state.reverseHold += dt
			if state.reverseHold > 0.25 then
				state.gear = -1
				state.reverseHold = 0
			end
		else
			state.reverseHold = 0
		end
	else
		if throttle > 0.1 and brake < 0.05 and speed > -0.6 then
			state.gear = 1
		end
	end

	local drive, stop
	if state.gear < 0 then
		drive, stop = brake, throttle
	else
		drive, stop = throttle, brake
	end
	if input.stalled then
		drive = 0
	end

	-- Обороты из скорости колёс
	local ratio = Drivetrain.ratio(state, state.gear)
	local rpm = math.abs(wheelOmega) * ratio / TWO_PI_60
	rpm = math.max(cls.idleRpm, rpm)
	state.rpm = state.rpm + (rpm - state.rpm) * math.min(1, dt * 12)

	-- Автомат
	if state.gear > 0 and state.shiftCooldown <= 0 then
		local upAt = cls.maxRpm * 0.88
		local downAt = cls.idleRpm + (cls.maxRpm - cls.idleRpm) * 0.32
		if state.rpm > upAt and state.gear < gearsN and drive > 0.2 then
			state.gear += 1
			state.shiftCooldown = 0.7
		elseif state.rpm < downAt and state.gear > 1 then
			state.gear -= 1
			state.shiftCooldown = 0.5
		end
		ratio = Drivetrain.ratio(state, state.gear)
	end

	local dir = if state.gear < 0 then -1 else 1
	local omegaEngineMax = cls.maxRpm * TWO_PI_60 * state.mods.speedMul
	local targetBase: number
	local torqueTotal: number
	local braking = false

	if input.hold and drive < 0.02 then
		-- упираемся: тянем лебёдкой незакреплённый груз
		targetBase = 0
		torqueTotal = cls.brakeTorqueNm
		braking = true
	elseif stop > 0.05 and math.abs(speed) > 0.3 then
		-- Тормоз (в любую сторону: и когда машина катится назад со склона)
		targetBase = 0
		torqueTotal = cls.brakeTorqueNm * stop
		braking = true
	elseif drive > 0.02 then
		targetBase = dir * omegaEngineMax / ratio
		torqueTotal = Drivetrain.engineTorque(state, state.rpm) * ratio * cls.gears.efficiency * drive
	elseif (math.abs(speed) < 0.4 or speed * dir < 0) and not input.towed then
		-- Стоим без педалей или катимся против передачи (назад со склона на "вперёд"):
		-- держим, как машина на передаче с ручником
		targetBase = 0
		torqueTotal = cls.brakeTorqueNm * 0.5
		braking = true
	else
		-- Накат: торможение двигателем до холостых оборотов в текущей передаче
		local sign = if speed >= 0 then 1 else -1
		targetBase = sign * cls.idleRpm * TWO_PI_60 / ratio
		torqueTotal = cls.engineBrakeNm * ratio
	end

	-- Руль: меньше угол на скорости, плавный поворот
	local speedFactor = 1 - 0.5 * math.clamp((math.abs(speed) - 4) / 14, 0, 1)
	local targetSteer = -math.clamp(input.steer, -1, 1) * math.rad(cls.maxSteerDeg) * speedFactor
	local maxDelta = math.rad(cls.steerSpeedDeg) * dt
	state.steerAngle += math.clamp(targetSteer - state.steerAngle, -maxDelta, maxDelta)

	-- Геометрия поворота (Аккерман) и коэффициенты скорости колёс
	local wheelbase, track = cls.wheelbase, cls.track
	local delta = state.steerAngle
	local wheels: { [string]: WheelCommand } = {}
	local perWheelTorque = torqueTotal / 4
	if math.abs(delta) < 0.002 then
		for name in geometry do
			wheels[name] = { targetOmega = targetBase, maxTorque = perWheelTorque, steerDeg = 0 }
		end
	else
		local turnRadius = wheelbase / math.tan(math.abs(delta)) -- от центра задней оси
		local leftTurn = delta > 0
		for name, geo in geometry do
			-- x < 0 левый борт. Внутренний борт ближе к центру поворота.
			local inner = (geo.x < 0) == leftTurn
			local lateral = turnRadius + (if inner then -track / 2 else track / 2)
			local factor, steer
			if geo.front then
				factor = math.sqrt(lateral * lateral + wheelbase * wheelbase) / turnRadius
				steer = math.atan(wheelbase / math.max(lateral, 0.1))
				steer = if leftTurn then steer else -steer
			else
				factor = lateral / turnRadius
				steer = 0
			end
			wheels[name] = {
				targetOmega = targetBase * factor,
				maxTorque = perWheelTorque,
				steerDeg = math.deg(steer),
			}
		end
	end

	return { wheels = wheels, rpm = state.rpm, gear = state.gear, low = state.low, braking = braking }
end

return Drivetrain
