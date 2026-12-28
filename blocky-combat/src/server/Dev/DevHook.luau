--!strict
-- Тестовый вход для автопроверок в Studio (только Studio, в опубликованной игре не создаётся).
-- ServerStorage.BC_DevHook:Invoke(command, ...) управляет бойцами через тот же CombatService.

local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Players = game:GetService("Players")

local CombatService = require(script.Parent.Parent.Combat.CombatService)
local Gear = require(script.Parent.Parent.Combat.Gear)
local Lobby = require(script.Parent.Parent.Game.Lobby)
local RoundService = require(script.Parent.Parent.Game.RoundService)
local PlayerData = require(script.Parent.Parent.Data.PlayerData)

local DevHook = {}

local function find(name: string): CombatService.Combatant?
	for _, inst in workspace:GetDescendants() do
		if inst:IsA("Model") and inst.Name == name then
			local c = CombatService.get(inst)
			if c then
				return c
			end
		end
	end
	return nil
end

local commands: { [string]: (...any) -> any } = {
	-- place(name, x, z, lookX, lookZ): поставить бойца и повернуть к точке (корень заякорен)
	place = function(name: string, x: number, z: number, lookX: number, lookZ: number)
		local c = find(name)
		if not c then
			return "no " .. name
		end
		c.root.Anchored = true
		local y = c.root.Size.Y / 2 + c.humanoid.HipHeight -- стоит на полу (y = 0)
		c.root.CFrame = CFrame.lookAt(Vector3.new(x, y, z), Vector3.new(lookX, y, lookZ))
		return "ok"
	end,
	attack = function(name: string, dir: any)
		local c = find(name)
		return c and CombatService.attack(c, dir)
	end,
	kick = function(name: string)
		local c = find(name)
		return if c then CombatService.kick(c) else "no " .. name
	end,
	feint = function(name: string)
		local c = find(name)
		return c and CombatService.feint(c)
	end,
	morph = function(name: string, dir: any)
		local c = find(name)
		return c and CombatService.morph(c, dir)
	end,
	block = function(name: string, dir: any)
		local c = find(name)
		return c and CombatService.blockStart(c, dir)
	end,
	unblock = function(name: string)
		local c = find(name)
		return c and CombatService.blockEnd(c)
	end,
	pitch = function(name: string, value: number)
		local c = find(name)
		if c then
			CombatService.setPitch(c, value)
		end
		return true
	end,
	weapon = function(name: string, id: string)
		local c = find(name)
		return c and CombatService.setWeapon(c, id)
	end,
	stamina = function(name: string, value: number)
		local c = find(name)
		if c then
			c.stamina = value
			c.lastStaminaSpend = workspace:GetServerTimeNow()
		end
		return true
	end,
	-- lobby(playerName, "Play" | "TestZone" | "Menu", classId)
	lobby = function(name: string, action: string, classId: string?)
		local player = Players:FindFirstChild(name)
		if player and player:IsA("Player") then
			Lobby.handle(player, action, classId)
			return Lobby.mode(player)
		end
		return "no player"
	end,
	-- gear(name, rangedId?, sapId?): выдать снаряжение
	gear = function(name: string, ranged: string?, sap: string?)
		local c = find(name)
		if c then
			Gear.setLoadout(c, ranged, sap)
		end
		return true
	end,
	slot = function(name: string, n: number)
		local c = find(name)
		return c and Gear.selectSlot(c, n)
	end,
	cast = function(name: string)
		local c = find(name)
		return c and Gear.cast(c)
	end,
	release = function(name: string)
		local c = find(name)
		return c and Gear.release(c)
	end,
	mana = function(name: string, value: number)
		local c = find(name)
		if c then
			c.mana = value
		end
		return true
	end,
	extra = function(name: string)
		local c = find(name)
		if not c then
			return "no " .. name
		end
		return string.format("slot=%d ammo=%d loaded=%s sap=%d reflect=%d mana=%.0f", c.slot, c.ammo, tostring(c.loaded), c.sapCount, c.reflect, c.mana)
	end,
	-- деньги игроку (для проверки магазина)
	money = function(name: string, amount: number)
		local player = Players:FindFirstChild(name)
		if player and player:IsA("Player") then
			PlayerData.addCurrency(player, amount)
		end
		return true
	end,
	ability = function(name: string)
		local c = find(name)
		return c and Gear.ability(c)
	end,
	lifeKills = function(name: string, n: number)
		local c = find(name)
		if c then
			c.lifeKills = n
		end
		return true
	end,
	endRound = function()
		RoundService.endNow()
		return true
	end,
	creditKill = function(name: string)
		local player = Players:FindFirstChild(name)
		if player and player:IsA("Player") then
			RoundService.debugCreditKill(player)
		end
		return true
	end,
	crouch = function(name: string, on: boolean)
		local c = find(name)
		if c then
			CombatService.setCrouch(c, on)
		end
		return true
	end,
	sprint = function(name: string, on: boolean)
		local c = find(name)
		if c then
			CombatService.setSprint(c, on)
		end
		return true
	end,
	slide = function(name: string)
		local c = find(name)
		return c and CombatService.slideStart(c)
	end,
	state = function(name: string)
		local c = find(name)
		if not c then
			return "no " .. name
		end
		return string.format(
			"%s %s/%s dir=%s st=%.1f hp=%.0f cd=%.2f",
			name,
			c.state,
			c.reason,
			c.dir,
			c.stamina,
			c.humanoid.Health,
			math.max(0, c.perfectCooldownUntil - workspace:GetServerTimeNow())
		)
	end,
}

function DevHook.start()
	if not RunService:IsStudio() then
		return
	end
	local hook = Instance.new("BindableFunction")
	hook.Name = "BC_DevHook"
	hook.OnInvoke = function(command: string, ...)
		local fn = commands[command]
		if not fn then
			return "unknown command"
		end
		return fn(...)
	end
	hook.Parent = ServerStorage
end

return DevHook
