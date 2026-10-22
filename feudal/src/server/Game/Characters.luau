--!strict
-- Спавн игроков: аватар игрока с обычными пропорциями (честные хитбоксы), без лишних аксессуаров,
-- броня по сборке наёмника, регистрация бойца. Респаун после смерти.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ArmorModels = require(Shared.ArmorModels)
local Mercenaries = require(Shared.Config.Mercenaries)
local Net = require(Shared.Net)

local Combatant = require(script.Parent.Parent.Combat.Combatant)
local CombatService = require(script.Parent.Parent.Combat.CombatService)

local Characters = {}

Characters.RespawnTime = 4
Characters.SpawnPoint = CFrame.new(0, 5, 40)
Characters.Team = "FFA"
Characters.TeamColor = Color3.fromRGB(130, 30, 30)

local loadouts: { [Player]: Mercenaries.Loadout } = {}
local descriptions: { [Player]: HumanoidDescription } = {}

-- Аватар с обычными пропорциями: у всех одинаковые хитбоксы.
local function descriptionFor(player: Player): HumanoidDescription
	local cached = descriptions[player]
	if cached then
		return cached:Clone()
	end
	local desc: HumanoidDescription
	local ok, result = pcall(function()
		return Players:GetHumanoidDescriptionFromUserId(math.max(1, player.UserId))
	end)
	if ok and result then
		desc = result
	else
		desc = Instance.new("HumanoidDescription")
	end
	desc.HeightScale = 1
	desc.WidthScale = 1
	desc.DepthScale = 1
	desc.HeadScale = 1
	desc.BodyTypeScale = 0
	desc.ProportionScale = 0
	-- оставляем только волосы и лицо: остальное торчит сквозь броню
	desc.HatAccessory = ""
	desc.BackAccessory = ""
	desc.FrontAccessory = ""
	desc.ShouldersAccessory = ""
	desc.WaistAccessory = ""
	desc.NeckAccessory = ""
	pcall(function()
		local keep = {}
		for _, a in desc:GetAccessories(true) do
			if a.AccessoryType == Enum.AccessoryType.Hair and not a.IsLayered then
				table.insert(keep, a)
			end
		end
		desc:SetAccessories(keep, true)
	end)
	descriptions[player] = desc
	return desc:Clone()
end

function Characters.loadoutOf(player: Player): Mercenaries.Loadout
	local l = loadouts[player]
	if l then
		return l
	end
	local preset = Mercenaries.find(Mercenaries.Default)
	assert(preset, "нет пресета по умолчанию")
	return preset.loadout
end

function Characters.setLoadout(player: Player, loadout: Mercenaries.Loadout)
	loadouts[player] = loadout
end

local function setupCharacter(player: Player, char: Model)
	local humanoid = char:WaitForChild("Humanoid") :: Humanoid
	char:WaitForChild("HumanoidRootPart")
	local loadout = Characters.loadoutOf(player)
	ArmorModels.apply(char, loadout.armor, Characters.TeamColor)
	humanoid.WalkSpeed = 12
	humanoid.UseJumpPower = true
	humanoid.JumpPower = 40
	local c = Combatant.new(char, {
		player = player,
		team = Characters.Team,
		weapon = loadout.primary,
		armor = loadout.armor,
	})
	CombatService.register(c)
	table.insert(
		c.connections,
		char.AncestryChanged:Connect(function(_, parent)
			if not parent then
				Combatant.remove(c)
			end
		end)
	)
end

function Characters.spawn(player: Player)
	if not player.Parent then
		return
	end
	local old = player.Character
	if old then
		local c = Combatant.get(old)
		if c then
			Combatant.remove(c)
		end
	end
	local desc = descriptionFor(player)
	local ok = pcall(function()
		player:LoadCharacterWithHumanoidDescription(desc)
	end)
	if not ok then
		player:LoadCharacter()
	end
	local char = player.Character
	if char then
		char:PivotTo(Characters.SpawnPoint * CFrame.new(math.random(-6, 6), 0, math.random(-3, 3)))
	end
end

function Characters.start()
	Players.PlayerAdded:Connect(function(player)
		player.CharacterAdded:Connect(function(char)
			setupCharacter(player, char)
		end)
		Characters.spawn(player)
	end)
	for _, p in Players:GetPlayers() do
		task.spawn(function()
			p.CharacterAdded:Connect(function(char)
				setupCharacter(p, char)
			end)
			Characters.spawn(p)
		end)
	end
	Players.PlayerRemoving:Connect(function(p)
		loadouts[p] = nil
		descriptions[p] = nil
	end)

	CombatService.Died:connect(function(c)
		local player = c.player
		if not player then
			return
		end
		task.delay(Characters.RespawnTime, function()
			if player.Parent and player.Character == c.model then
				Characters.spawn(player)
			end
		end)
	end)

	-- выбор наёмника
	Net.event("Loadout").OnServerEvent:Connect(function(player, data)
		local allowOver = RunService:IsStudio() or Characters.AllowOverBudget
		local l = Mercenaries.validate(data, allowOver)
		if not l then
			return
		end
		loadouts[player] = l
		-- в тестовой зоне меняем сразу, без смерти
		local c = Combatant.forPlayer(player)
		if c and not c.dead then
			if c.phase == "Idle" then
				Characters.spawn(player)
			end
		end
	end)
end

Characters.AllowOverBudget = true -- в MVP можно собирать что угодно (тестовая зона)

return Characters
