--!strict
-- Имена атрибутов на модели персонажа. Сервер их пишет, клиенты читают каждый кадр
-- (анимации, HUD, красные глаза). Так поздно зашедший игрок сразу видит актуальное состояние.

return {
	Combatant = "BC_Combatant", -- true: модель участвует в бою (игрок или манекен)
	Weapon = "BC_Weapon", -- id оружия из Config/Weapons
	State = "BC_State", -- Types.CombatState
	Reason = "BC_Reason", -- почему Stagger/Recovery: Parry / Bounce / Flinch / Blocked / Feint
	Dir = "BC_Dir", -- направление удара или блока
	T0 = "BC_T0", -- серверное время начала состояния (workspace:GetServerTimeNow())
	Dur = "BC_Dur", -- длительность состояния (0 = пока не отпустит, например блок)
	Seq = "BC_Seq", -- счётчик смен состояния, чтобы клиент заметил переход Windup -> Windup
	Pitch = "BC_Pitch", -- наклон взгляда (радианы), для траектории и анимации со стороны
	AimHeight = "BC_AimHeight", -- высота центра замаха над HumanoidRootPart
	PerfectUntil = "BC_PerfectUntil", -- до этого времени идёт окно парирования (красные глаза)
	PerfectCooldownUntil = "BC_PerfectCd", -- до этого времени парирование недоступно
	RiposteUntil = "BC_RiposteUntil", -- до этого времени можно сделать рипост
	Stamina = "Stamina",
	MaxStamina = "MaxStamina",
	Mana = "Mana",
	MaxMana = "MaxMana",
	Sprinting = "BC_Sprinting",
	DisplayName = "BC_Name", -- имя над манекеном
	Crouching = "BC_Crouch",
	LimpUntil = "BC_LimpUntil", -- до этого времени хромает (ударили по ногам)
	SlideCooldownUntil = "BC_SlideCd",
	Slot = "BC_Slot", -- активный слот: 1 основное, 2 дальнее, 3 сап
	Ranged = "BC_Ranged", -- id дальнего оружия (Config/Gear) или ""
	Sap = "BC_Sap", -- id сап-предмета или ""
	Ammo = "BC_Ammo", -- стрел/болтов осталось
	Loaded = "BC_Loaded", -- арбалет заряжен
	SapCount = "BC_SapCount", -- ножей осталось / аптечка 1 или 0 / заряды камня
	Reflect = "BC_Reflect", -- зарядов отражения у рунного щита
	SpellReadyAt = "BC_SpellReady", -- серверное время, когда заклинание снова готово
	LifeKills = "BC_LifeKills", -- убийств за эту жизнь (легендарка)
	Charged = "BC_Charged", -- оружие заряжено способностью
	Mode = "BC_Mode", -- на Player: Menu / Match / TestZone
	Class = "BC_Class", -- на Player: выбранный класс
}
