--!strict
-- Подключает игроков к боевой системе и принимает их намерения через ремоуты.
-- Всё, что пришло от клиента, проверяется: тип, допустимые значения, частота.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local CombatConfig = require(Shared.Config.Combat)
local GearConfig = require(Shared.Config.Gear)
local Types = require(Shared.Combat.Types)
local WeaponStats = require(Shared.Combat.WeaponStats)
local Net = require(Shared.Net)

local CombatService = require(script.Parent.CombatService)
local Gear = require(script.Parent.Gear)
local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)

local PlayerCombat = {}

-- Набор игрока (сохраняется между смертями): основное оружие, дальнее (слот 2), сап (слот 3).
local selectedWeapon: { [Player]: string } = {}
local selectedRanged: { [Player]: string } = {}
local selectedSap: { [Player]: string } = {}

local intentLimiter = RateLimiter.new(CombatConfig.RateLimit.IntentsPerSecond, CombatConfig.RateLimit.IntentBurst)
local aimLimiter = RateLimiter.new(CombatConfig.RateLimit.AimPerSecond, CombatConfig.RateLimit.AimPerSecond)

local function applyGear(player: Player)
	local c = CombatService.getByPlayer(player)
	if c then
		Gear.setLoadout(c, selectedRanged[player], selectedSap[player])
	end
end

function PlayerCombat.setWeapon(player: Player, weaponId: string)
	if not WeaponStats.exists(weaponId) then
		return
	end
	selectedWeapon[player] = weaponId
	local c = CombatService.getByPlayer(player)
	if c then
		CombatService.setWeapon(c, weaponId)
		Gear.setLoadout(c, selectedRanged[player], selectedSap[player])
	end
end

-- Взять дальнее оружие или сап-предмет (стойки тест зоны, позже Custom набор).
function PlayerCombat.setGear(player: Player, gearId: string)
	local def = GearConfig[gearId]
	if not def then
		return
	end
	if def.category == "Ranged" then
		selectedRanged[player] = gearId
	else
		selectedSap[player] = gearId
	end
	applyGear(player)
end

function PlayerCombat.clearGear(player: Player)
	selectedRanged[player] = nil
	selectedSap[player] = nil
	applyGear(player)
end

-- Взять со стойки что угодно: оружие или снаряжение.
function PlayerCombat.take(player: Player, id: string)
	if WeaponStats.exists(id) then
		PlayerCombat.setWeapon(player, id)
	elseif GearConfig[id] then
		PlayerCombat.setGear(player, id)
	elseif id == "ClearGear" then
		PlayerCombat.clearGear(player)
	end
end

local function onCharacter(player: Player, character: Model)
	character:WaitForChild("HumanoidRootPart", 10)
	character:WaitForChild("Head", 10)
	-- ждём внешность, чтобы хитбоксы встали по реальному размеру тела
	local deadline = os.clock() + 3
	while not player:HasAppearanceLoaded() and os.clock() < deadline and character.Parent do
		task.wait(0.1)
	end
	if character.Parent == nil or player.Character ~= character then
		return
	end
	local c = CombatService.register(character, {
		player = player,
		weaponId = selectedWeapon[player] or WeaponStats.DefaultWeapon,
	})
	if c then
		Gear.setLoadout(c, selectedRanged[player], selectedSap[player])
	end
end

local function onIntent(player: Player, action: any, arg: any)
	if not intentLimiter:allow(player) then
		return
	end
	if type(action) ~= "string" or not Net.Intents[action] then
		return
	end
	local c = CombatService.getByPlayer(player)
	if not c then
		return
	end

	if action == "Attack" then
		if Types.isDirection(arg) then
			CombatService.attack(c, arg)
		end
	elseif action == "Feint" then
		CombatService.feint(c)
	elseif action == "Morph" then
		if Types.isDirection(arg) then
			CombatService.morph(c, arg)
		end
	elseif action == "BlockStart" then
		if Types.isDirection(arg) then
			CombatService.blockStart(c, arg)
		end
	elseif action == "BlockEnd" then
		CombatService.blockEnd(c)
	elseif action == "BlockDir" then
		if Types.isDirection(arg) then
			CombatService.blockDir(c, arg)
		end
	elseif action == "Sprint" then
		if type(arg) == "boolean" then
			CombatService.setSprint(c, arg)
		end
	elseif action == "Crouch" then
		if type(arg) == "boolean" then
			CombatService.setCrouch(c, arg)
		end
	elseif action == "Slide" then
		CombatService.slideStart(c)
	elseif action == "Slot" then
		if arg == 1 or arg == 2 or arg == 3 then
			Gear.selectSlot(c, arg)
		end
	elseif action == "Cast" then
		Gear.cast(c)
	elseif action == "Release" then
		Gear.release(c)
	elseif action == "Ability" then
		Gear.ability(c)
	elseif action == "Kick" then
		CombatService.kick(c)
	end
end

local function onAim(player: Player, pitch: any)
	if not aimLimiter:allow(player) then
		return
	end
	-- pitch == pitch отсекает NaN
	if type(pitch) ~= "number" or pitch ~= pitch or math.abs(pitch) > math.pi then
		return
	end
	local c = CombatService.getByPlayer(player)
	if c then
		CombatService.setPitch(c, pitch)
	end
end

function PlayerCombat.start()
	Gear.start()
	Net.combatIntent().OnServerEvent:Connect(onIntent)
	Net.aim().OnServerEvent:Connect(onAim)

	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(function(character)
			onCharacter(player, character)
		end)
		if player.Character then
			task.spawn(onCharacter, player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		selectedWeapon[player] = nil
		selectedRanged[player] = nil
		selectedSap[player] = nil
		intentLimiter:forget(player)
		aimLimiter:forget(player)
	end)
end

return PlayerCombat
