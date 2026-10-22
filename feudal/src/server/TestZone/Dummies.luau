--!strict
-- Тестовая зона: манекены и боты. Все они настоящие бойцы (Combatant), бьются и получают урон
-- по тем же правилам, что и игроки. После смерти встают через несколько секунд.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ArmorModels = require(Shared.ArmorModels)
local State = require(Shared.Combat.State)
local Weapons = require(Shared.Config.Weapons)

local Combatant = require(script.Parent.Parent.Combat.Combatant)
local CombatService = require(script.Parent.Parent.Combat.CombatService)
local Map = require(script.Parent.Parent.World.Map)
local BotBrain = require(script.Parent.BotBrain)

type Combatant = Combatant.Combatant

local Dummies = {}

Dummies.RespawnTime = 3

export type Spec = {
	id: string,
	label: string,
	mode: string,
	level: number?,
	weapon: string,
	armor: { Head: number, Torso: number, Legs: number },
	cf: CFrame,
	straw: boolean?, -- соломенный манекен
	fixedAngle: number?,
	walk: { Vector3 }?,
	leash: Vector3?,
	leashRadius: number?,
}

local folder: Folder
local brains: { [Combatant]: BotBrain.Brain } = {}
local specs: { Spec } = {}

local STRAW = Color3.fromRGB(204, 172, 112)

local function description(straw: boolean): HumanoidDescription
	local d = Instance.new("HumanoidDescription")
	local skin = if straw then STRAW else Color3.fromRGB(214, 168, 132)
	d.HeadColor = skin
	d.TorsoColor = if straw then STRAW else Color3.fromRGB(90, 70, 52)
	d.LeftArmColor = skin
	d.RightArmColor = skin
	d.LeftLegColor = if straw then STRAW else Color3.fromRGB(60, 48, 40)
	d.RightLegColor = if straw then STRAW else Color3.fromRGB(60, 48, 40)
	return d
end

local function label(c: Combatant, text: string)
	c.model:SetAttribute(State.Attr.Dummy, text)
end

local function spawnDummy(spec: Spec)
	local model = Players:CreateHumanoidModelFromDescription(description(spec.straw == true), Enum.HumanoidRigType.R15)
	model.Name = spec.id
	model:PivotTo(spec.cf * CFrame.new(0, 3.2, 0))
	model.Parent = folder
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.WalkSpeed = 11
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
	root:SetNetworkOwner(nil)
	ArmorModels.apply(model, spec.armor, Color3.fromRGB(120, 100, 60))
	local c = Combatant.new(model, {
		player = nil,
		team = "Dummies",
		weapon = spec.weapon,
		armor = spec.armor,
	})
	model:SetAttribute(State.Attr.Name, spec.label)
	CombatService.register(c)
	local brain = BotBrain.new(spec.mode, spec.cf, spec.level)
	brain.fixedAngle = spec.fixedAngle
	if spec.walk then
		brain.walkA = spec.walk[1]
		brain.walkB = spec.walk[2]
	end
	brain.leash = spec.leash
	brain.leashRadius = spec.leashRadius or 30
	brains[c] = brain
	c.ai = brain
	label(c, spec.label)
	return c
end

local function find(id: string): Spec?
	for _, s in specs do
		if s.id == id then
			return s
		end
	end
	return nil
end

local function armor(h: number, t: number, l: number)
	return { Head = h, Torso = t, Legs = l }
end

function Dummies.layout(): { Spec }
	local list: { Spec } = {}
	local face = CFrame.Angles(0, math.pi, 0) -- смотрят на +Z (к лагерю)
	local row1 = Map.Rows.Armor
	for i, x in row1.xs do
		local tier = i - 1
		table.insert(list, {
			id = "Armor" .. tier,
			label = "Броня " .. tier .. " (" .. ({ "без брони", "лёгкая", "средняя", "тяжёлая" })[i] .. ")",
			mode = "Static",
			weapon = "Fists",
			armor = armor(tier, tier, tier),
			cf = CFrame.new(x, 0, row1.z) * face,
			straw = tier == 0,
		})
	end
	local row2 = Map.Rows.Special
	table.insert(list, {
		id = "Parry",
		label = "Парирует всё (обмани финтом)",
		mode = "Parry",
		weapon = "Longsword",
		armor = armor(0, 1, 0),
		cf = CFrame.new(row2.xs[1], 0, row2.z) * face,
	})
	table.insert(list, {
		id = "Attacker",
		label = "Бьёт случайно (парируй)",
		mode = "Attacker",
		weapon = "Messer",
		armor = armor(0, 1, 0),
		cf = CFrame.new(row2.xs[2], 0, row2.z) * face,
	})
	table.insert(list, {
		id = "Chamber",
		label = "Бьёт только сверху (чамбер)",
		mode = "Chamber",
		weapon = "Longsword",
		armor = armor(0, 1, 0),
		cf = CFrame.new(row2.xs[3], 0, row2.z) * face,
		fixedAngle = 0,
	})
	table.insert(list, {
		id = "Walker",
		label = "Ходячий (accel/drag)",
		mode = "Walker",
		weapon = "Fists",
		armor = armor(0, 0, 0),
		cf = CFrame.new(row2.xs[4], 0, row2.z) * face,
		straw = true,
		walk = { Vector3.new(row2.xs[4] - 6, 3, row2.z), Vector3.new(row2.xs[4] + 6, 3, row2.z) },
	})
	-- дуэлянты на арене
	local center = Map.ArenaCenter
	local duelists = {
		{ id = "DuelEasy", label = "Дуэлянт: лёгкий", level = 1, weapon = "ArmingSword", x = -12 },
		{ id = "DuelMid", label = "Дуэлянт: средний", level = 2, weapon = "Longsword", x = 0 },
		{ id = "DuelHard", label = "Дуэлянт: сложный", level = 3, weapon = "Messer", x = 12 },
	}
	for _, d in duelists do
		table.insert(list, {
			id = d.id,
			label = d.label,
			mode = "Duelist",
			level = d.level,
			weapon = d.weapon,
			armor = armor(1, 1, 1),
			cf = CFrame.new(center + Vector3.new(d.x, 0, -10)) * face,
			leash = center,
			leashRadius = 24,
		})
	end
	return list
end

-- Оружейная стойка: подойти и нажать E, чтобы взять оружие.
local function buildRack()
	local list = {}
	for id, def in Weapons do
		if id ~= "Fists" then
			table.insert(list, def)
		end
	end
	table.sort(list, function(a, b)
		return a.order < b.order
	end)
	local WeaponModels = require(Shared.WeaponModels)
	for i, def in list do
		local x = -9 + (i - 1) * (18 / math.max(#list - 1, 1))
		local m = WeaponModels.build(def.id)
		m.Name = "Rack_" .. def.id
		m:PivotTo(Map.WeaponRack * CFrame.new(x, 0.6, -0.6) * CFrame.Angles(math.rad(-12), 0, 0))
		local handle = m.PrimaryPart :: BasePart
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Взять"
		prompt.ObjectText = def.name
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.MaxActivationDistance = 5
		prompt.RequiresLineOfSight = false
		prompt.Parent = handle
		prompt.Triggered:Connect(function(player)
			local c = Combatant.forPlayer(player)
			if c and not c.dead and c.phase == "Idle" then
				Combatant.setWeapon(c, def.id)
				c.primary = def.id
			end
		end)
		m.Parent = folder
	end
end

function Dummies.start()
	folder = Instance.new("Folder")
	folder.Name = "TestZone"
	folder.Parent = workspace
	specs = Dummies.layout()
	for _, spec in specs do
		spawnDummy(spec)
	end
	buildRack()

	-- подписи последнего удара над манекеном
	CombatService.Hit:connect(function(victim, _attacker, dmg, zone, desc)
		local brain = brains[victim]
		if not brain then
			return
		end
		local spec = find(victim.model.Name)
		local base = if spec then spec.label else victim.model.Name
		if zone == "Parry" then
			label(victim, base .. "\n" .. desc)
		else
			label(victim, string.format("%s\n-%d (%s)", base, dmg, zone))
		end
	end)

	CombatService.Died:connect(function(c)
		local brain = brains[c]
		if not brain then
			return
		end
		brains[c] = nil
		local spec = find(c.model.Name)
		task.delay(Dummies.RespawnTime, function()
			Combatant.remove(c)
			c.model:Destroy()
			if spec then
				spawnDummy(spec)
			end
		end)
	end)

	-- неподвижные манекены быстро лечатся, чтобы было удобно бить
	RunService.Heartbeat:Connect(function()
		local n = workspace:GetServerTimeNow()
		for c, brain in brains do
			if c.model.Parent then
				BotBrain.step(c, brain)
				if brain.mode == "Static" and not c.dead and n - c.lastDamage > 2.5 then
					c.humanoid.Health = c.humanoid.MaxHealth
				end
			end
		end
	end)
end

function Dummies.brains(): { [Combatant]: BotBrain.Brain }
	return brains
end

function Dummies.respawnAll()
	for c in brains do
		Combatant.remove(c)
		c.model:Destroy()
	end
	table.clear(brains)
	for _, spec in specs do
		spawnDummy(spec)
	end
end

return Dummies
