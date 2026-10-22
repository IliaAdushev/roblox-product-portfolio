--!strict
-- Выпавшее оружие (после обезоруживания или смерти) лежит на земле, его можно подобрать (E).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local WeaponModels = require(Shared.WeaponModels)
local Weapons = require(Shared.Config.Weapons)

local Combatant = require(script.Parent.Parent.Combat.Combatant)
local CombatService = require(script.Parent.Parent.Combat.CombatService)

local Pickups = {}

Pickups.Lifetime = 60
Pickups.MaxCount = 30

local folder = Instance.new("Folder")
folder.Name = "Pickups"
folder.Parent = workspace

-- Положить оружие физическим предметом.
function Pickups.drop(id: string, position: Vector3, velocity: Vector3?)
	local def = Weapons[id]
	if not def or id == "Fists" then
		return
	end
	if #folder:GetChildren() >= Pickups.MaxCount then
		local oldest = folder:GetChildren()[1]
		oldest:Destroy()
	end
	local model = WeaponModels.build(id)
	model.Name = "Pickup_" .. id
	local handle = model.PrimaryPart :: BasePart
	-- физика: одна сборка, сталкивается с землёй
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = false
			d.CanCollide = true
			d.Massless = false
			if d ~= handle then
				local w = Instance.new("WeldConstraint")
				w.Part0 = handle
				w.Part1 = d
				w.Parent = d
			end
		end
	end
	handle.Transparency = 1
	model:PivotTo(CFrame.new(position) * CFrame.Angles(math.rad(90), math.random() * 6.28, 0))
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Подобрать"
	prompt.ObjectText = def.name
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0.2
	prompt.MaxActivationDistance = 7
	prompt.RequiresLineOfSight = false
	prompt.Parent = handle
	prompt.Triggered:Connect(function(player)
		local c = Combatant.forPlayer(player)
		if not c or c.dead or not model.Parent then
			return
		end
		if c.phase ~= "Idle" then
			return
		end
		local old = c.weapon.id
		Combatant.setWeapon(c, id)
		model:Destroy()
		if old ~= "Fists" then
			Pickups.drop(old, c.root.Position + c.root.CFrame.LookVector * 1.5 + Vector3.new(0, 1, 0))
		end
	end)
	model.Parent = folder
	if velocity then
		handle.AssemblyLinearVelocity = velocity
	end
	task.delay(Pickups.Lifetime, function()
		if model.Parent then
			model:Destroy()
		end
	end)
end

function Pickups.start()
	CombatService.ignoreForWalls(folder)
	CombatService.Disarmed:connect(function(c, id, pos)
		local v = c.root.CFrame.LookVector * 6 + Vector3.new(0, 10, 0)
		Pickups.drop(id, pos, v)
	end)
end

return Pickups
