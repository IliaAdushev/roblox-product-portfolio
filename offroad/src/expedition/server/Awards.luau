--!strict
-- Награды в миссии (решение автора): монеты за этапы копятся молча и попадают на счёт только
-- в конце заезда (экран итогов) или когда игрок вышел. Во время заезда денег не показываем.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Net = require(ReplicatedStorage:WaitForChild("Shared").Net)
local PlayerData = require(ServerScriptService:WaitForChild("Common"):WaitForChild("PlayerData"))

local notify = Net.event("Notify")

export type Item = { text: string, coins: number }
export type RunStats = {
	coins: number,
	stages: number,
	cabins: number,
	obstacles: number,
	challenges: number,
	goal: boolean,
	items: { Item }, -- пункты для экрана итогов
}

local Awards = {}

local runs: { [Player]: RunStats } = {}

function Awards.stats(player: Player): RunStats
	local s = runs[player]
	if not s then
		s = { coins = 0, stages = 0, cabins = 0, obstacles = 0, challenges = 0, goal = false, items = {} }
		runs[player] = s
	end
	return s
end

-- reason: текст уведомления, stat: какой счётчик заезда увеличить
-- reason = nil: без уведомления; item: строка экрана итогов
function Awards.give(player: Player, coins: number, reason: string?, stat: string?, item: string?)
	local s = Awards.stats(player)
	if coins > 0 then
		s.coins += coins
		if item then
			table.insert(s.items, { text = item, coins = coins })
		end
	end
	if stat and typeof((s :: any)[stat]) == "number" then
		(s :: any)[stat] += 1
	end
	if reason then
		notify:FireClient(player, reason)
	end
end

-- Зачислить накопленное за заезд (один раз). Вызывать в конце миссии и при выходе.
local paid: { [Player]: number } = {}
function Awards.payout(player: Player)
	local s = runs[player]
	if not s then
		return
	end
	local due = s.coins - (paid[player] or 0)
	if due > 0 and PlayerData.addCoins(player, due) then
		paid[player] = s.coins
		PlayerData.addStat(player, "coinsEarned", due) -- лидерборд "монеты за всё время"
	end
end

function Awards.forget(player: Player)
	runs[player] = nil
	paid[player] = nil
end

-- вышел посреди заезда: заработанное остаётся
PlayerData.beforeLeave(function(player)
	Awards.payout(player)
end)

return Awards
