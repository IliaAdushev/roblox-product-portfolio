-- Аналитика Tile Runner. Сам модуль общий: Lib/Analytics (скопирован из Hungry Hole).
-- Смотреть: Creator Hub > игра > Analytics > Funnels / Economy / Custom.
--
-- Воронка новичка (по разу за жизнь, только у новых игроков):
--   Loaded (клиент загрузился) > Begin (нажал Begin) > FirstJump > Jump10 > FirstWallRun > Survive30 (30 с в забеге)
--   > FirstPortal (прошёл первый портал) > FirstDeath > SecondRun > Survive60 > Survive120
-- Экономика: валюта Money (доход за забеги, причина Gameplay / Run)
-- События: RunEnd_fall / _fog / _lava / _asphalt / _river (значение = секунды забега), Portal_<локация>, Stun_<опасность>, Revive, Robux_Revive; траты Money в магазине (Shop, id предмета)

local An = require(script.Parent.Parent.Lib.Analytics)

local Metrics = {}

local PlayerData, Runs

function Metrics.init(_, services)
	PlayerData = services.PlayerData
	Runs = services.Runs
	An.setup({
		onboarding = {
			"Loaded",
			"Begin",
			"FirstJump",
			"Jump10",
			"FirstWallRun",
			"Survive30",
			"FirstPortal",
			"FirstDeath",
			"SecondRun",
			"Survive60",
			"Survive120",
		},
		funnels = {},
		currencies = { TR_Money = "Money" },
		clientSteps = { Loaded = true },
		store = function(p)
			local d = PlayerData.get(p)
			return if d and typeof(d.Onboard) == "table" then d.Onboard else nil
		end,
	})
	Runs.moneyHook = function(p: Player, amount: number)
		An.add(p, "TR_Money", amount, "Gameplay", "Run")
	end
end

function Metrics.start()
	An.start()
	local Net = require(game:GetService("ReplicatedStorage").Shared.Net)
	Net.event("An").OnServerEvent:Connect(function(p, name)
		if not An.isClientStep(name) then
			return
		end
		-- клиент может успеть раньше сохранения: подождём его
		task.spawn(function()
			for _ = 1, 60 do
				if PlayerData.get(p) or not p.Parent then
					break
				end
				task.wait(0.5)
			end
			An.step(p, name)
		end)
	end)
	PlayerData.loaded:Connect(function(p: Player)
		local d = PlayerData.get(p)
		if d and d.Onboard == nil then
			d.Onboard = if d.Runs == 0 then {} else false
		end
	end)
	Runs.started:Connect(function(p: Player)
		An.step(p, "Begin")
		local d = PlayerData.get(p)
		if d and d.Runs >= 1 then
			An.step(p, "SecondRun")
		end
	end)
	Runs.landed:Connect(function(p: Player, jumps: number)
		An.step(p, "FirstJump")
		if jumps >= 10 then
			An.step(p, "Jump10")
		end
	end)
	Runs.revived:Connect(function(p: Player, n: number)
		An.event(p, "Revive", n)
	end)
	Runs.stunned:Connect(function(p: Player, kind: string)
		An.event(p, "Stun_" .. kind)
	end)
	Runs.wallRun:Connect(function(p: Player)
		An.step(p, "FirstWallRun")
	end)
	Runs.portal:Connect(function(p: Player, loc: string)
		An.step(p, "FirstPortal")
		An.event(p, "Portal_" .. loc)
	end)
	Runs.ended:Connect(function(p: Player, result)
		local deaths = { fall = true, fog = true, lava = true, asphalt = true, river = true }
		if not deaths[result.reason] then
			return
		end
		An.step(p, "FirstDeath")
		for _, s in { 30, 60, 120 } do
			if result.time >= s then
				An.step(p, "Survive" .. s)
			end
		end
		An.event(p, "RunEnd_" .. result.reason, math.floor(result.time))
	end)
end

return Metrics
