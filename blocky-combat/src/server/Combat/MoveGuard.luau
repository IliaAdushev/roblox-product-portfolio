--!strict
-- Защита от спидхака. Движение своего персонажа считает клиент (так в Roblox), поэтому сервер
-- только проверяет: раз в секунду смотрит, сколько игрок прошёл по земле. Если больше, чем можно
-- даже скольжением, возвращает его туда, где он был в начале этой секунды.
-- Высоту не проверяем (падение и прыжки), заякоренных и мёртвых пропускаем.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local MovementConfig = require(ReplicatedStorage.Shared.Config.Movement)
local CombatService = require(script.Parent.CombatService)

local MoveGuard = {}

type Track = { position: Vector3, since: number }

local tracks: { [Model]: Track } = {}

local function maxSpeed(): number
	return math.max(MovementConfig.SprintSpeed, MovementConfig.Slide.Speed)
end

-- Сколько раз игрока вернули назад (для проверки в Studio).
MoveGuard.corrections = 0

local function check(c: CombatService.Combatant, t: number)
	local guard = MovementConfig.Guard
	local root = c.root
	local track = tracks[c.model]
	if not track then
		-- новый персонаж: сервер может сразу перенести его на точку появления, первые 2 с не проверяем
		tracks[c.model] = { position = root.Position, since = t + 2 }
		return
	end
	if t < track.since or root.Anchored or c.state == "Dead" then
		track.position = root.Position
		track.since = math.max(track.since, t)
		return
	end
	if t - track.since < guard.Window then
		return
	end
	local delta = root.Position - track.position
	local flat = Vector3.new(delta.X, 0, delta.Z).Magnitude
	local allowed = maxSpeed() * (t - track.since) * guard.Slack + guard.Extra
	if flat > allowed then
		MoveGuard.corrections += 1
		local back = Vector3.new(track.position.X, root.Position.Y, track.position.Z)
		c.model:PivotTo(CFrame.new(back) * root.CFrame.Rotation)
		root.AssemblyLinearVelocity = Vector3.zero
		tracks[c.model] = { position = back, since = t }
	else
		tracks[c.model] = { position = root.Position, since = t }
	end
end

function MoveGuard.start()
	RunService.Heartbeat:Connect(function()
		local t = os.clock()
		for model, c in CombatService.all() do
			if c.player and Players:GetPlayerFromCharacter(model) then
				check(c, t)
			end
		end
		for model in tracks do
			if not CombatService.get(model) then
				tracks[model] = nil
			end
		end
	end)
end

return MoveGuard
