-- Аналитика Hungry Hole: что считаем и где. Сам модуль общий: Lib/Analytics (его копировать в новые режимы).
-- Смотреть: Creator Hub > игра > Analytics > Funnels / Economy / Progression.
--
-- Воронка новичка (только для новых игроков, по разу за жизнь):
--   Loaded (мир нарисован) > Moved (поехал) > FirstEat > Eat25 > LevelUp (первый новый уровень)
--   > Upgrade (первое улучшение) > Gift (первый подарок за время) > WorldDone (Город доеден) > World2
-- Воронка магазина: Open > RobuxTab (вкладка за Robux) > Prompt (нажал купить) > Bought
-- Экономика: Matter и Singularity (доходы раз в минуту, траты сразу, с причиной)
-- Прогресс: путь "Worlds", Start при входе в мир, Complete когда мир доеден

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Growth = require(Shared.Growth)
local An = require(script.Parent.Parent.Lib.Analytics)

local Metrics = {}

local PlayerData

function Metrics.init(_, services)
	PlayerData = services.PlayerData
	An.setup({
		onboarding = { "Loaded", "Moved", "FirstEat", "Eat25", "LevelUp", "Upgrade", "Gift", "WorldDone", "World2" },
		funnels = { Shop = { "Open", "RobuxTab", "Prompt", "Bought" } },
		currencies = { Matter = "Matter", Singularity = "Singularity" },
		clientSteps = { Loaded = true, Moved = true, Open = true, RobuxTab = true, Prompt = true },
		store = function(p)
			local d = PlayerData.get(p)
			return if d and typeof(d.Onboard) == "table" then d.Onboard else nil
		end,
	})
	-- шаги, которые видит только клиент (мир нарисован, игрок поехал, окна магазина)
	services.ActionService.on("an", function(p: Player, name: any)
		if not An.isClientStep(name) then
			return
		end
		if name == "Loaded" or name == "Moved" then
			-- клиент может успеть раньше, чем загрузилось сохранение: подождём его
			task.spawn(function()
				for _ = 1, 60 do
					local d = PlayerData.get(p)
					if d and d.Onboard ~= nil or not p.Parent then
						break
					end
					task.wait(0.5)
				end
				An.step(p, name)
			end)
		else
			An.funnel(p, "Shop", name)
		end
	end)
	services.EatService.onEat(function(p: Player)
		local eaten = p:GetAttribute("Eaten") or 0
		An.step(p, "FirstEat")
		if eaten >= 25 then
			An.step(p, "Eat25")
		end
	end)
end

local function worldIndex(id: string): number
	for i, w in Config.Worlds do
		if w.id == id then
			return i
		end
	end
	return 1
end

function Metrics.start()
	An.start()
	PlayerData.loaded:Connect(function(p: Player)
		-- BindableEvent передаёт копию таблицы: берём настоящее сохранение
		local d = PlayerData.get(p)
		if not d then
			return
		end
		-- воронку новичка ведём только у новых: у старых игроков шаги уже пройдены давно
		if d.Onboard == nil then
			-- новый = ещё ничего не съел (Материю мог дать Starter Pack, поэтому по ней не судим)
			d.Onboard = if (d.Stats.eaten or 0) == 0 and (d.Singularity or 0) == 0 then {} else false
		end
		local w = Growth.world(workspace:GetAttribute("H_World"))
		local wi = worldIndex(w.id)
		An.progress(p, "Worlds", "Start", wi, w.id)
		if wi >= 2 then
			An.step(p, "World2")
		end
		p:GetAttributeChangedSignal("HoleSize"):Connect(function()
			if Growth.level(p:GetAttribute("HoleSize") or 0) >= 2 then
				An.step(p, "LevelUp")
			end
		end)
		p:GetAttributeChangedSignal("WorldDone"):Connect(function()
			if p:GetAttribute("WorldDone") then
				An.step(p, "WorldDone")
				An.progress(p, "Worlds", "Complete", wi, w.id)
			end
		end)
	end)
end

return Metrics
