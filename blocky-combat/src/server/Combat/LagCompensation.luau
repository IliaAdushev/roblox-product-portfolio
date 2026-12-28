--!strict
-- Компенсация пинга для ударов ближнего боя.
-- Сервер помнит, где стоял каждый боец последнюю секунду. Когда бьёт игрок, клинок проверяется
-- по тем позициям целей, которые этот игрок видел у себя на экране (с поправкой на его пинг).
-- В Studio пинга нет: для проверки можно задать игроку атрибут BC_TestPing (секунды, туда-обратно).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CombatConfig = require(ReplicatedStorage.Shared.Config.Combat)

local LagCompensation = {}

type Sample = { t: number, cf: CFrame }
type Track = { root: BasePart, samples: { Sample } }

local tracks: { [Model]: Track } = {}

function LagCompensation.track(model: Model, root: BasePart)
	tracks[model] = { root = root, samples = {} }
end

function LagCompensation.untrack(model: Model)
	tracks[model] = nil
end

-- Насколько откатывать для этого атакующего (секунды).
function LagCompensation.rewindFor(player: Player?): number
	local cfg = CombatConfig.LagCompensation
	if not cfg.Enabled or not player or player.Parent ~= Players then
		return 0
	end
	local ping = player:GetNetworkPing()
	if RunService:IsStudio() then
		local test = player:GetAttribute("BC_TestPing")
		if type(test) == "number" then
			ping = test
		end
	end
	return math.clamp(ping * 0.5 + cfg.InterpDelay, 0, cfg.MaxRewind)
end

-- Где был корень модели в момент t (между двумя записями берётся середина).
local function sample(track: Track, t: number): CFrame?
	local samples = track.samples
	local n = #samples
	if n == 0 then
		return nil
	end
	if t >= samples[n].t then
		return samples[n].cf
	end
	for i = n - 1, 1, -1 do
		local a = samples[i]
		if a.t <= t then
			local b = samples[i + 1]
			local alpha = (t - a.t) / math.max(b.t - a.t, 1e-4)
			return a.cf:Lerp(b.cf, alpha)
		end
	end
	return samples[1].cf
end

-- Для удара в момент t: как сдвинуть клинок, чтобы проверить его по нынешним хитбоксам цели,
-- стоявшей тогда в другом месте. Возвращает { [модель цели] = CFrame } только для тех, кто сдвинулся.
function LagCompensation.shifts(attacker: Model, player: Player?, t: number): { [Model]: CFrame }?
	local rewind = LagCompensation.rewindFor(player)
	if rewind <= 0 then
		return nil
	end
	local result: { [Model]: CFrame } = {}
	local any = false
	for model, track in tracks do
		if model ~= attacker then
			local past = sample(track, t - rewind)
			if past then
				local current = track.root.CFrame
				local shift = current * past:Inverse()
				if shift.Position.Magnitude > 0.05 or past.LookVector:Dot(current.LookVector) < 0.999 then
					result[model] = shift
					any = true
				end
			end
		end
	end
	return if any then result else nil
end

function LagCompensation.start()
	RunService.Heartbeat:Connect(function()
		local t = workspace:GetServerTimeNow()
		local keep = CombatConfig.LagCompensation.History
		for model, track in tracks do
			if model.Parent == nil then
				tracks[model] = nil
				continue
			end
			local samples = track.samples
			table.insert(samples, { t = t, cf = track.root.CFrame })
			while #samples > 2 and samples[1].t < t - keep do
				table.remove(samples, 1)
			end
		end
	end)
end

return LagCompensation
