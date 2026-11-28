-- Позы для других игроков. Свои позы каждый клиент рисует сам (Pose), а чужие персонажи на твоём
-- экране позируются у тебя (OthersPose). Бег и прыжок видно по скорости персонажа, а скольжение,
-- бег по стене и удар нет: о них клиент сообщает сюда (ремоут Pose), а мы пишем атрибуты на его
-- персонажа, они приходят всем:
--   TR_PSlide  до какого времени сервера скользит
--   TR_PWall   сторона стены (-1 слева, 1 справа, 0 не на стене)
--   TR_PPunch  когда ударил (время сервера)
-- Это только картинка: на очки, скорость и стан не влияет, поэтому проверяем лишь типы и частоту.

local Players = game:GetService("Players")

local Net = require(game:GetService("ReplicatedStorage").Shared.Net)

local PoseRelay = {}

local last: { [Player]: number } = {}
local count: { [Player]: number } = {}

function PoseRelay.start()
	Net.event("Pose").OnServerEvent:Connect(function(player: Player, kind: any, arg: any)
		-- не чаще ~20 сообщений в секунду
		local now = os.clock()
		if now - (last[player] or 0) > 1 then
			last[player] = now
			count[player] = 0
		end
		count[player] = (count[player] or 0) + 1
		if count[player] > 20 then
			return
		end
		local c = player.Character
		if not c or type(kind) ~= "string" then
			return
		end
		local t = workspace:GetServerTimeNow()
		if kind == "slide" and type(arg) == "number" then
			c:SetAttribute("TR_PSlide", t + math.clamp(arg, 0, 1.5))
		elseif kind == "wall" and type(arg) == "number" then
			c:SetAttribute("TR_PWall", math.clamp(math.round(arg), -1, 1))
		elseif kind == "punch" then
			c:SetAttribute("TR_PPunch", t)
		end
	end)
	Players.PlayerRemoving:Connect(function(p)
		last[p] = nil
		count[p] = nil
	end)
end

return PoseRelay
