--!strict
-- Кровотечение легендарных ножей (задача Лг1, Б31). Попадание ножа вешает на врага кровотечение: Share от урона ножа
-- каждые Tick секунд в течение Time секунд. Не складывается: новое попадание обновляет время (и урон до текущего).
-- Урон идёт как урон со временем (EnemyService.Damage, без отлёта). Время идёт только в Step: на паузе стоит.
-- Клиентам: Bleed (id врага, секунд осталось), мелкие тёмно-красные искры рисует LegendFx.

local ServerScriptService = game:GetService("ServerScriptService")

local EnemyService = require(ServerScriptService:WaitForChild("EnemyService"))

type Bleed = { damage: number, left: number, tick: number, sinceTick: number, src: EnemyService.Src? }

local BleedService = {}

local bleeds: { [number]: Bleed } = {}
local remote: RemoteEvent? = nil

function BleedService.SetRemote(ev: RemoteEvent)
	remote = ev
end

function BleedService.Apply(id: number, damage: number, tick: number, time: number, src: EnemyService.Src?)
	local b = bleeds[id]
	if b then
		b.damage = damage
		b.src = src
		b.left = time -- не складывается: обновляем 5 секунд
	else
		bleeds[id] = { damage = damage, left = time, tick = tick, sinceTick = 0, src = src }
	end
	if remote then
		remote:FireAllClients(id, time)
	end
end

function BleedService.Count(): number
	local n = 0
	for _ in bleeds do
		n += 1
	end
	return n
end

function BleedService.Step(dt: number)
	for id, b in bleeds do
		if not EnemyService.Get(id) then
			bleeds[id] = nil
			continue
		end
		b.left -= dt
		b.sinceTick += dt
		while b.sinceTick >= b.tick and b.left > -1e-6 do
			b.sinceTick -= b.tick
			EnemyService.Damage(id, b.damage, nil, true, b.src)
			if not EnemyService.Get(id) then
				break
			end
		end
		if b.left <= 0 then
			bleeds[id] = nil
		end
	end
end

function BleedService.Clear()
	table.clear(bleeds)
end

return BleedService
