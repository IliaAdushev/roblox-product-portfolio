--!strict
-- Только в Studio: BindableFunction ServerStorage.F_DevHook для автотестов через Studio MCP.
-- Код из execute_luau живёт в своём require-кэше, поэтому до живого боя дотягиваемся через неё.
-- Пример: game.ServerStorage.F_DevHook:Invoke("state")

local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Combatant = require(script.Parent.Parent.Combat.Combatant)
local CombatService = require(script.Parent.Parent.Combat.CombatService)
local Dummies = require(script.Parent.Parent.TestZone.Dummies)

local DevHook = {}

local log: { string } = {}

local function push(line: string)
	table.insert(log, string.format("%.3f %s", workspace:GetServerTimeNow() % 1000, line))
	if #log > 200 then
		table.remove(log, 1)
	end
end

local function byName(name: string): Combatant.Combatant?
	for model, c in Combatant.all() do
		if model.Name == name or (c.player and c.player.Name == name) then
			return c
		end
	end
	return nil
end

local commands: { [string]: (...any) -> any } = {
	state = function()
		local out = {}
		for model, c in Combatant.all() do
			table.insert(out, {
				name = model.Name,
				phase = c.phase,
				hp = math.floor(c.humanoid.Health),
				stamina = math.floor(c.stamina),
				weapon = c.weapon.id,
				pos = c.root.Position,
				yaw = math.deg(c.yaw),
				dead = c.dead,
			})
		end
		return out
	end,
	log = function(clear: boolean?)
		local copy = table.clone(log)
		if clear then
			table.clear(log)
		end
		return copy
	end,
	attack = function(name: string, kind: string, angle: number)
		local c = byName(name)
		if not c then
			return "no " .. name
		end
		return CombatService.attack(c, if kind == "Stab" then "Stab" else "Strike", angle, c.seq + 1, nil)
	end,
	parry = function(name: string)
		local c = byName(name)
		return c and CombatService.parry(c, nil)
	end,
	feint = function(name: string)
		local c = byName(name)
		return c and CombatService.feint(c)
	end,
	kick = function(name: string)
		local c = byName(name)
		return c and CombatService.kick(c, c.seq + 1, nil)
	end,
	-- поставить бойца в точку лицом по yaw (градусы), pitch (градусы)
	place = function(name: string, x: number, y: number, z: number, yawDeg: number, pitchDeg: number?)
		local c = byName(name)
		if not c then
			return false
		end
		local yaw = math.rad(yawDeg)
		c.model:PivotTo(CFrame.new(x, y, z) * CFrame.Angles(0, yaw, 0))
		c.targetYaw = yaw
		c.yaw = yaw
		c.targetPitch = math.rad(pitchDeg or 0)
		c.pitch = c.targetPitch
		if c.ai and c.ai.align then
			c.ai.align.CFrame = CFrame.Angles(0, yaw, 0)
		end
		return true
	end,
	brain = function(name: string, mode: string)
		local c = byName(name)
		if c and c.ai then
			c.ai.mode = mode
			return true
		end
		return false
	end,
	heal = function(name: string)
		local c = byName(name)
		if c then
			c.humanoid.Health = c.humanoid.MaxHealth
			Combatant.setStamina(c, 100)
			return true
		end
		return false
	end,
	stamina = function(name: string, v: number)
		local c = byName(name)
		if c then
			Combatant.setStamina(c, v)
			return true
		end
		return false
	end,
	weapon = function(name: string, id: string)
		local c = byName(name)
		if c then
			Combatant.setWeapon(c, id)
			return true
		end
		return false
	end,
	-- сменить команду бойца (боты одной команды друг друга не бьют)
	team = function(name: string, team: string)
		local c = byName(name)
		if c then
			c.team = team
			c.model:SetAttribute("FTeam", team)
			return true
		end
		return false
	end,
	reset = function()
		Dummies.respawnAll()
		return true
	end,
}

function DevHook.start()
	if not RunService:IsStudio() then
		return
	end
	local fn = Instance.new("BindableFunction")
	fn.Name = "F_DevHook"
	fn.OnInvoke = function(cmd: string, ...)
		local f = commands[cmd]
		if not f then
			return "unknown command " .. tostring(cmd)
		end
		return f(...)
	end
	fn.Parent = ServerStorage
	CombatService.Hit:connect(function(victim, attacker, dmg, zone, desc)
		push(string.format("HIT %s <- %s %s %d %s", victim.model.Name, if attacker then attacker.model.Name else "?", zone, dmg, desc))
	end)
	CombatService.Died:connect(function(victim, killer, zone)
		push(string.format("DIED %s by %s (%s)", victim.model.Name, if killer then killer.model.Name else "?", tostring(zone)))
	end)
	CombatService.Disarmed:connect(function(c, id)
		push(string.format("DISARM %s %s", c.model.Name, id))
	end)
	-- переходы фаз
	RunService.Heartbeat:Connect(function()
		for model, c in Combatant.all() do
			local last = model:GetAttribute("F_DevLastPhase")
			if last ~= c.phase then
				model:SetAttribute("F_DevLastPhase", c.phase)
				push(string.format("PHASE %s %s dur=%.3f st=%.0f", model.Name, c.phase, c.dur, c.stamina))
			end
		end
	end)
end

return DevHook
