--!strict
-- Ремоуты. Сервер создаёт их при запуске, клиент ждёт.
--
-- CombatIntent (клиент -> сервер): намерение игрока. Сервер всё проверяет сам.
--   ("Attack", dir) ("Feint") ("Morph", dir) ("BlockStart", dir) ("BlockEnd") ("BlockDir", dir) ("Sprint", bool)
-- Aim (клиент -> сервер, unreliable): наклон взгляда, число в радианах.
-- CombatFx (сервер -> все клиенты): одноразовые эффекты (искры, цифры урона, надписи).

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FOLDER_NAME = "Remotes"

local Net = {}

Net.Intents = {
	Attack = true,
	Feint = true,
	Morph = true,
	BlockStart = true,
	BlockEnd = true,
	BlockDir = true,
	Sprint = true,
	Crouch = true,
	Slide = true,
	Slot = true, -- (1 | 2 | 3)
	Cast = true, -- заклинание посоха (ПКМ)
	Release = true, -- отпустил ЛКМ (выстрел из лука)
	Ability = true, -- способность легендарного оружия (R)
	Kick = true, -- пинок (E)
}

local function folder(): Folder
	if RunService:IsServer() then
		local existing = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
		if existing and existing:IsA("Folder") then
			return existing
		end
		local created = Instance.new("Folder")
		created.Name = FOLDER_NAME
		created.Parent = ReplicatedStorage
		return created
	end
	return ReplicatedStorage:WaitForChild(FOLDER_NAME) :: Folder
end

local function get(name: string, className: string): Instance
	local parent = folder()
	if RunService:IsServer() then
		local existing = parent:FindFirstChild(name)
		if existing then
			return existing
		end
		local remote = Instance.new(className)
		remote.Name = name
		remote.Parent = parent
		return remote
	end
	return parent:WaitForChild(name)
end

function Net.combatIntent(): RemoteEvent
	return get("CombatIntent", "RemoteEvent") :: RemoteEvent
end

function Net.aim(): UnreliableRemoteEvent
	return get("Aim", "UnreliableRemoteEvent") :: UnreliableRemoteEvent
end

-- Lobby (клиент -> сервер): ("Play", classId) ("TestZone", classId) ("Menu") ("Respawn")
function Net.lobby(): RemoteEvent
	return get("Lobby", "RemoteEvent") :: RemoteEvent
end

-- Vote (клиент -> сервер): mapId
function Net.vote(): RemoteEvent
	return get("Vote", "RemoteEvent") :: RemoteEvent
end

-- Settings (клиент -> сервер): таблица настроек, сервер проверяет границы
function Net.settings(): RemoteEvent
	return get("Settings", "RemoteEvent") :: RemoteEvent
end

-- RoundResults (сервер -> клиент): таблица счёта и личная награда
function Net.roundResults(): RemoteEvent
	return get("RoundResults", "RemoteEvent") :: RemoteEvent
end

function Net.combatFx(): RemoteEvent
	return get("CombatFx", "RemoteEvent") :: RemoteEvent
end

-- Shop (клиент -> сервер, с ответом): ("Buy", itemId) ("OpenChest", category) ("SetLoadout", loadout)
function Net.shop(): RemoteFunction
	return get("Shop", "RemoteFunction") :: RemoteFunction
end

-- ShopResult (сервер -> клиент): результат сундука, купленного за Robux
function Net.shopResult(): RemoteEvent
	return get("ShopResult", "RemoteEvent") :: RemoteEvent
end

-- Сервер создаёт все ремоуты сразу при запуске. Иначе клиент, который ждёт ремоут через WaitForChild,
-- может зависнуть до первого использования (например, RoundResults появился бы только в конце раунда).
if RunService:IsServer() then
	Net.combatIntent()
	Net.aim()
	Net.lobby()
	Net.vote()
	Net.settings()
	Net.roundResults()
	Net.combatFx()
	Net.shop()
	Net.shopResult()
end

return Net
