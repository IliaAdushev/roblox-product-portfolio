--!strict
-- Где находится игрок: меню, матч или тест зона. Выбор класса, появление и возрождение.
-- Персонажи не появляются сами (CharacterAutoLoads = false): только после выбора в меню.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Classes = require(Shared.Config.Classes)
local RoundsConfig = require(Shared.Config.Rounds)
local Attr = require(Shared.Combat.Attr)
local Net = require(Shared.Net)

local PlayerCombat = require(script.Parent.Parent.Combat.PlayerCombat)
local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)

export type Mode = "Menu" | "Match" | "TestZone"

local Lobby = {}

-- Подставляются из Main: куда ставить игрока в матче и в тест зоне, что делать при входе в матч.
Lobby.matchSpawn = function(_player: Player): CFrame
	return CFrame.new(0, 5, 0)
end
Lobby.testZoneSpawn = CFrame.new(0, 5, 0)
Lobby.onJoinMatch = function(_player: Player) end
Lobby.onLeaveMatch = function(_player: Player) end

local limiter = RateLimiter.new(2, 4)
local spawnToken: { [Player]: number } = {}
local diedAt: { [Player]: number } = {}

function Lobby.mode(player: Player): Mode
	local mode = player:GetAttribute(Attr.Mode)
	return if mode == "Match" or mode == "TestZone" then mode else "Menu"
end

local function setMode(player: Player, mode: Mode)
	local old = Lobby.mode(player)
	player:SetAttribute(Attr.Mode, mode)
	if old == "Match" and mode ~= "Match" then
		Lobby.onLeaveMatch(player)
	end
	if mode == "Match" and old ~= "Match" then
		Lobby.onJoinMatch(player)
	end
end

-- Поставить игрока в мир (новый персонаж) по его режиму.
function Lobby.spawn(player: Player)
	local mode = Lobby.mode(player)
	if mode == "Menu" or player.Parent == nil then
		return
	end
	spawnToken[player] = (spawnToken[player] or 0) + 1
	diedAt[player] = nil
	player:LoadCharacterAsync()
	local character = player.Character
	if not character then
		return
	end
	local cf = if mode == "Match" then Lobby.matchSpawn(player) else Lobby.testZoneSpawn
	character:PivotTo(cf * CFrame.new(0, 4, 0))
end

-- После смерти игрок сам выбирает: "Возродиться" (не раньше чем через RespawnTime) или "В меню".
local function requestRespawn(player: Player)
	local died = diedAt[player]
	if not died or Lobby.mode(player) == "Menu" then
		return
	end
	local token = spawnToken[player] or 0
	local delay = math.max(0, RoundsConfig.RespawnTime - (os.clock() - died))
	task.delay(delay, function()
		-- игрок мог уйти в меню или уже появиться заново
		if player.Parent and spawnToken[player] == token and Lobby.mode(player) ~= "Menu" then
			Lobby.spawn(player)
		end
	end)
end

local function chooseClass(player: Player, classId: any): boolean
	if type(classId) ~= "string" then
		return false
	end
	local class = Classes.List[classId]
	if not class or not class.enabled then
		return false
	end
	player:SetAttribute(Attr.Class, classId)
	PlayerCombat.clearGear(player)
	if classId == "Custom" then
		-- свой набор: всё уже проверено при сохранении (куплено, щит только с одноручным)
		local loadout: { [string]: string } = PlayerData.getLoadout(player) or {}
		local primary = loadout.primary
		PlayerCombat.setWeapon(player, if primary and PlayerData.owns(player, primary) then primary else class.weapon)
		if loadout.ranged and PlayerData.owns(player, loadout.ranged) then
			PlayerCombat.setGear(player, loadout.ranged)
		end
		if loadout.sap and PlayerData.owns(player, loadout.sap) then
			PlayerCombat.setGear(player, loadout.sap)
		end
	else
		PlayerCombat.setWeapon(player, class.weapon)
	end
	return true
end

local function onLobby(player: Player, action: any, classId: any)
	if not limiter:allow(player) then
		return
	end
	if action == "Play" or action == "TestZone" then
		if not chooseClass(player, classId) then
			return
		end
		setMode(player, if action == "Play" then "Match" else "TestZone")
		Lobby.spawn(player)
	elseif action == "Respawn" then
		requestRespawn(player)
	elseif action == "Menu" then
		setMode(player, "Menu")
		spawnToken[player] = (spawnToken[player] or 0) + 1
		local character = player.Character
		player.Character = nil
		if character then
			character:Destroy()
		end
	end
end

-- Тот же путь, что у ремоута (для автотестов в Studio).
Lobby.handle = onLobby

function Lobby.start()
	Players.CharacterAutoLoads = false
	Net.lobby().OnServerEvent:Connect(onLobby)

	local function onPlayer(player: Player)
		player:SetAttribute(Attr.Mode, "Menu")
		-- если персонаж успел появиться до запуска лобби, убираем: в меню персонажа нет
		local early = player.Character
		if early then
			player.Character = nil
			early:Destroy()
		end
		player:SetAttribute(Attr.Class, Classes.Default)
		player.CharacterAdded:Connect(function(character)
			local humanoid = character:WaitForChild("Humanoid", 10)
			if humanoid and humanoid:IsA("Humanoid") then
				humanoid.Died:Connect(function()
					diedAt[player] = os.clock()
				end)
			end
		end)
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		if Lobby.mode(player) == "Match" then
			Lobby.onLeaveMatch(player)
		end
		spawnToken[player] = nil
		diedAt[player] = nil
		limiter:forget(player)
	end)
end

return Lobby
