--!strict
-- Общие числа боя. Время в секундах, если не сказано иное.
-- Значения по Mordhau там, где они известны (docs/research.md), остальное подобрано.

local Combat = {
	-- Ресурсы
	MaxHealth = 100,
	MaxStamina = 100,
	KillHeal = 25, -- HP за убийство
	KillStamina = 25,
	HitStamina = 10, -- стамина за попадание
	JumpStamina = 10,
	FeintCost = 10,
	MorphCost = 7,
	ChamberCost = 5, -- сверх стоимости парирования
	ParryIntoParryRefund = 20,
	ParryIntoParryWindow = 1.0, -- второе парирование в течение этого времени = возврат стамины

	StaminaRegenDelay = 2.0,
	StaminaRegenRate = 9, -- в секунду
	HealthRegenDelay = 5.0,
	HealthRegenRate = 4,

	-- Окна
	FeintLockout = 0.05, -- последние 50 мс замаха финт нельзя
	MorphLockout = 0.15, -- окно морфа меньше, чем финта
	ParryActive = 0.4, -- в Mordhau 325 мс; на Roblox шире из-за пинга
	ParryGrace = 0.05, -- запас на сетевую задержку при проверке
	ParryRecoveryMiss = 0.4, -- если парирование ничего не поймало
	ParryViewTolerance = 62, -- градусы: насколько точно надо смотреть на удар
	ParryFrontAngle = 80, -- удар по телу парируется, если атакующий в этом конусе перед защитником
	ParryBuffer = 0.2, -- ПКМ, нажатая чуть раньше конца восстановления, сработает сама
	ParryRadius = 3.2, -- студы от груди: клинок в этой зоне перед защитником = парирован
	RiposteWindow = 0.45, -- после парирования удар в это окно = рипост
	ParriedNoAttack = 0.62, -- после того как тебя парировали, атаковать нельзя
	ParriedNoParry = 0.18, -- и парировать нельзя первые столько
	ChamberWindow = 0.32, -- первые столько замаха работают как чамбер
	ChamberAngle = 40, -- градусы: насколько похожим должен быть угол
	ClashDistance = 0.45, -- студы между клинками
	ClashStun = 0.3,
	HitStun = 0.28, -- тебя ударили: атаковать нельзя (парировать можно)
	WallBounceStun = 0.45,
	FeintToIdle = 0.22, -- сколько оружие возвращается в стойку после финта
	HitRecoveryFactor = 0.6, -- восстановление после попадания короче
	ComboInputWindow = 1.0, -- доля release, когда принимается комбо (весь release)

	-- Пинок
	KickWindup = 0.32,
	KickRelease = 0.16,
	KickRecovery = 0.45,
	KickRange = 3.6,
	KickAngle = 50,
	KickStaminaDrain = 10,
	KickStaminaGain = 10,
	KickMissCost = 10,
	KickDamage = 6,
	KickStun = 0.55,
	KickPush = 28,

	-- Обезоруживание
	DisarmStun = 0.6,

	-- Рывок вперёд при начале удара на ходу
	LungeSpeed = 9,
	LungeTime = 0.18,

	-- Геометрия
	CmPerStud = 30, -- 1 студ = 30 см: длинный меч (105 см) достаёт на ~3.5 студа от рук
	TracerPoints = 6,

	-- Сеть
	MaxClientLead = 0.15, -- насколько раньше сервера клиент может заявить начало действия
	AimSendRate = 30, -- раз в секунду клиент шлёт взгляд
}

return Combat
