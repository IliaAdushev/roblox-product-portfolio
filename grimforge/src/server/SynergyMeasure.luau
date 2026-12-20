--!strict
-- Замер урона в секунду (задача Сн1, как в Лг1), только для проверок в Studio (LevelTest "Measure", имя набора).
-- 30 элитных гнилых зомби стоят кольцами на 5.5, 9 и 13 студах вокруг игрока (враги заморожены, убитый сразу появляется на
-- том же месте, HP не растёт), игрок не двигается, 60 секунд считается урон только по этим зомби (перебор при смерти не
-- считается). Остальные враги забега и кристаллы на время замера убираются, чтобы не мешали и не открывали экран прокачки.
-- Набор: оружие на 10-м уровне, у синергии ещё слияние (LevelService.TestLoadout).

local ServerScriptService = game:GetService("ServerScriptService")

local EnemyService = require(ServerScriptService:WaitForChild("EnemyService"))
local XpService = require(ServerScriptService:WaitForChild("XpService"))
local LevelService = require(ServerScriptService:WaitForChild("LevelService"))

local SynergyMeasure = {}

local LOADOUTS: { [string]: { ids: { string }, synergy: string? } } = {
	Sword = { ids = { "Sword" } },
	Bow = { ids = { "Bow" } },
	Knives = { ids = { "Knives" } },
	WaterWand = { ids = { "WaterWand" } },
	FireWand = { ids = { "FireWand" } },
	Molotov = { ids = { "Molotov" } },
	SwordBow = { ids = { "Sword", "Bow" }, synergy = "SwordBow" },
	EarthWand = { ids = { "FireWand", "WaterWand" }, synergy = "EarthWand" },
	Hellfire = { ids = { "Knives", "Molotov" }, synergy = "Hellfire" },
}

local running = false
local RINGS = { { 5.5, 10 }, { 9, 10 }, { 13, 10 } }
local SECONDS = 60

function SynergyMeasure.Run(player: Player, fullName: string, seconds: number?)
	-- «Имя:show»: для скриншотов, вместо 30 зомби по 6 в двух кольцах на 12 и 20 студах (видно эффекты)
	local name, show = string.match(fullName, "^(%w+):(show)$")
	if not name then
		name = fullName
	end
	local rings = if show then { { 12, 6 }, { 20, 6 } } else RINGS
	local spec = LOADOUTS[name]
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if running or not spec or not (root and root:IsA("BasePart")) then
		return
	end
	running = true
	LevelService.TestSuppressOffers(true)
	local total = seconds or SECONDS
	EnemyService.Clear()
	EnemyService.SetFrozen(true)
	local origDamage = EnemyService.Damage
	local origDrop = XpService.Drop
	XpService.Drop = function() end
	local tracked: { [number]: Vector3 } = {}
	local dealt = 0
	local function spawnAt(pos: Vector3)
		local id = EnemyService.Spawn("RottenZombie", pos, true)
		if id then
			tracked[id] = pos
		end
	end
	local center = root.Position
	for _, ring in rings do
		for i = 1, ring[2] do
			local a = (i - 1) / ring[2] * math.pi * 2 + ring[1]
			spawnAt(center + Vector3.new(math.cos(a) * ring[1], 0, math.sin(a) * ring[1]))
		end
	end
	local respawn: { Vector3 } = {}
	EnemyService.Damage = function(id: number, amount: number, fromPos: Vector3?, overTime: boolean?)
		local pos = tracked[id]
		local e = EnemyService.Get(id)
		if pos and e then
			dealt += math.min(amount, e.hp)
		end
		origDamage(id, amount, fromPos, overTime)
		if pos and not EnemyService.Get(id) then
			tracked[id] = nil
			table.insert(respawn, pos)
		end
	end
	LevelService.TestLoadout(player, spec.ids, spec.synergy)
	local t0 = os.clock()
	local lastFlow = 0
	while os.clock() - t0 < total do
		task.wait(0.1)
		for _, pos in respawn do
			spawnAt(pos)
		end
		table.clear(respawn)
		if os.clock() - lastFlow > 0.5 then
			lastFlow = os.clock()
			for id in EnemyService.All() do
				if not tracked[id] then
					origDamage(id, 1e9)
				end
			end
			XpService.Clear()
		end
	end
	EnemyService.Damage = origDamage
	XpService.Drop = origDrop
	local dps = dealt / total
	print(string.format("[Сн1-замер] %s: %.0f урона в секунду (%d с)", name, dps, total))
	player:SetAttribute("MeasureResult", name .. "=" .. string.format("%.0f", dps))
	EnemyService.Clear()
	EnemyService.SetFrozen(false)
	LevelService.TestSuppressOffers(false)
	running = false
end

return SynergyMeasure
