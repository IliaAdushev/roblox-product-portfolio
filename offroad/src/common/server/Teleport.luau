--!strict
-- Телепорты между плейс (guides.md, этап 4). ReserveServerAsync + TeleportAsync с повторами.
-- Данные группы для сервера экспедиции кладём в MemoryStore по PrivateServerId (не в TeleportData:
-- её видит и может подменить клиент). В Studio телепорт не работает: функции возвращают false.

local TeleportService = game:GetService("TeleportService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Places = require(ReplicatedStorage:WaitForChild("Shared").Config.Places)

local Teleport = {}

-- MemoryStore нельзя трогать в неопубликованной плейс (ошибка при загрузке), берём лениво
local partyMapCache: MemoryStoreHashMap? = nil
local function partyMap(): MemoryStoreHashMap
	if not partyMapCache then
		partyMapCache = MemoryStoreService:GetHashMap("OffroadParties")
	end
	return partyMapCache :: MemoryStoreHashMap
end

export type Party = {
	players: { number },
	map: string,
	seed: number,
	size: number,
	createdAt: number,
}

function Teleport.available(placeId: number): boolean
	return placeId ~= 0 and not RunService:IsStudio()
end

local function retry<T>(attempts: number, fn: () -> T): (boolean, T | string)
	local lastErr: any = nil
	for i = 1, attempts do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		lastErr = result
		task.wait(i)
	end
	return false, tostring(lastErr)
end

-- Отправить группу на новый закрытый сервер плейс placeId. Возвращает успех и текст ошибки.
function Teleport.toReserved(placeId: number, players: { Player }, party: Party): (boolean, string?)
	if not Teleport.available(placeId) then
		return false, "studio"
	end
	local okReserve, reserved = retry(3, function()
		local code, privateId = TeleportService:ReserveServerAsync(placeId)
		return { code = code, privateId = privateId }
	end)
	if not okReserve or typeof(reserved) ~= "table" then
		return false, "reserve: " .. tostring(reserved)
	end
	local okStore, storeErr = retry(3, function()
		partyMap():SetAsync(reserved.privateId, party, Places.partyTtl)
		return true
	end)
	if not okStore then
		return false, "memorystore: " .. tostring(storeErr)
	end
	local options = Instance.new("TeleportOptions")
	options.ReservedServerAccessCode = reserved.code
	local okTp, tpErr = retry(3, function()
		return TeleportService:TeleportAsync(placeId, players, options)
	end)
	if not okTp then
		return false, "teleport: " .. tostring(tpErr)
	end
	return true, nil
end

-- Обычный телепорт (например, назад в лобби): вся группа попадает на один сервер.
function Teleport.toPlace(placeId: number, players: { Player }): (boolean, string?)
	if not Teleport.available(placeId) then
		return false, "studio"
	end
	local ok, err = retry(3, function()
		return TeleportService:TeleportAsync(placeId, players)
	end)
	return ok, if ok then nil else tostring(err)
end

-- На сервере экспедиции: кто должен здесь быть
function Teleport.readParty(): Party?
	local privateId = game.PrivateServerId
	if privateId == "" or game.PrivateServerOwnerId ~= 0 then
		return nil
	end
	local ok, party = retry(3, function()
		return partyMap():GetAsync(privateId)
	end)
	if ok and typeof(party) == "table" then
		return party :: any
	end
	return nil
end

return Teleport
