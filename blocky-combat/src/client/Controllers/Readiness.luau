--!strict
-- Боевая готовность бойца (0 = несёт оружие на марше, 1 = в боевой стойке).
-- Считается на каждом клиенте одинаково из того, что и так видно всем:
--   * боец бил, блокировал, получал урон и т.п. за последние ACTIVE_TIME секунд;
--   * рядом (ближе ENEMY_RANGE) есть другой боец.
-- Переход плавный (SMOOTH в секунду).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Attr = require(ReplicatedStorage.Shared.Combat.Attr)

local Readiness = {}

local ACTIVE_TIME = 5
local ENEMY_RANGE = 14
local SMOOTH = 3

type Track = { lastActive: number, lastHealth: number, value: number }

local tracks: { [Model]: Track } = setmetatable({}, { __mode = "k" }) :: any

local function enemyNear(model: Model, root: BasePart): boolean
	for _, other in CollectionService:GetTagged(Attr.Combatant) do
		if other ~= model and other:IsA("Model") then
			local otherRoot = other:FindFirstChild("HumanoidRootPart")
			local humanoid = other:FindFirstChildOfClass("Humanoid")
			if otherRoot and otherRoot:IsA("BasePart") and humanoid and humanoid.Health > 0 then
				if (otherRoot.Position - root.Position).Magnitude <= ENEMY_RANGE then
					return true
				end
			end
		end
	end
	return false
end

-- state: боевое состояние бойца (Idle, Windup, Block...). Возвращает сглаженную готовность 0..1.
function Readiness.update(model: Model, state: string, dt: number): number
	local now = os.clock()
	local track = tracks[model]
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local health = if humanoid then humanoid.Health else 0
	if not track then
		track = { lastActive = -math.huge, lastHealth = health, value = 0 }
		tracks[model] = track
	end
	if state ~= "Idle" or health < track.lastHealth then
		track.lastActive = now
	end
	track.lastHealth = health

	local root = model:FindFirstChild("HumanoidRootPart")
	local ready = now - track.lastActive < ACTIVE_TIME or (root ~= nil and root:IsA("BasePart") and enemyNear(model, root))
	local target = if ready then 1 else 0
	track.value += (target - track.value) * math.clamp(dt * SMOOTH, 0, 1)
	return track.value
end

return Readiness
