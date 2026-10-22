--!strict
-- Предсказание своих действий: клик сразу начинает замах на экране, не дожидаясь сервера.
-- Как только сервер подтвердил (атрибуты с тем же seq или новее), берём серверное состояние.
-- Если сервер отказал (не подтвердил за PredictTimeout), предсказание сбрасывается.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local State = require(Shared.Combat.State)

local LocalState = {}

local PredictTimeout = 0.35

type Pred = { snap: State.Snapshot, made: number, kind: string }

local pred: Pred? = nil
LocalState.seq = 0

function LocalState.nextSeq(): number
	LocalState.seq += 1
	return LocalState.seq
end

function LocalState.character(): Model?
	return Players.LocalPlayer.Character
end

-- Предсказать новую фазу. kind: что за действие ("Attack", "Parry", "Feint").
function LocalState.predict(snap: State.Snapshot, kind: string)
	pred = { snap = snap, made = workspace:GetServerTimeNow(), kind = kind }
end

function LocalState.clear()
	pred = nil
end

-- Состояние бойца для отрисовки: для своего персонажа с учётом предсказания.
function LocalState.snapshot(model: Model): State.Snapshot
	local server = State.read(model)
	if model ~= LocalState.character() or not pred then
		return server
	end
	local p = pred :: Pred
	local n = workspace:GetServerTimeNow()
	-- сервер подтвердил: его состояние новее предсказания
	if server.t0 >= p.snap.t0 - 0.05 and (server.seq >= p.snap.seq or p.kind ~= "Attack") and server.phase ~= "Idle" then
		pred = nil
		return server
	end
	if n - p.made > PredictTimeout then
		pred = nil
		return server
	end
	-- серверное событие важнее (нас ударили, отпарировали, убили)
	if server.t0 > p.made + 0.02 then
		pred = nil
		return server
	end
	local s = table.clone(p.snap)
	s.weapon = server.weapon
	s.pitch = server.pitch
	-- предсказанный замах сам переходит в release (до подтверждения сервера)
	return s
end

return LocalState
