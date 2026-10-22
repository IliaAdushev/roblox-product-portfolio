--!strict
-- Скорости в студах в секунду (обычный Roblox ходит со скоростью 16).

local Movement = {
	Walk = 12,
	Sprint = 19.5,
	Crouch = 8.5,
	BackwardFactor = 0.8, -- назад медленнее
	AttackSpeedCap = 12, -- во время замаха и удара не быстрее шага
	ChaseBonus = 1.08, -- бег прямо на врага чуть быстрее (механика погони)
	ChaseAngle = 20, -- градусы
	ChaseRange = 30,
	JumpPower = 40,
	CrouchHipDrop = 1.1, -- насколько опускается тело в приседе
}

return Movement
