--!strict
-- Донат: владение Game Pass и правила Roblox для платных случайных предметов (кейсы за Robux).
-- Всё с кэшем и pcall: в Studio и без id товаров просто "нет".
-- Тест в Studio: атрибуты игрока OR_TestVIP / OR_TestStarter / OR_TestRestricted = true.

local MarketplaceService = game:GetService("MarketplaceService")
local PolicyService = game:GetService("PolicyService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Monetization = {}

local passCache: { [Player]: { [number]: boolean } } = {}
local restrictedCache: { [Player]: boolean } = {}

function Monetization.hasPass(player: Player, passId: number, testAttr: string?): boolean
	if RunService:IsStudio() and testAttr and player:GetAttribute(testAttr) == true then
		return true
	end
	if passId == 0 then
		return false
	end
	local cache = passCache[player] or {}
	passCache[player] = cache
	if cache[passId] ~= nil then
		return cache[passId]
	end
	local ok, owns = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, passId)
	cache[passId] = ok and owns == true
	return cache[passId]
end

-- купил пасс прямо сейчас (в лобби): обновить кэш
function Monetization.markPass(player: Player, passId: number)
	local cache = passCache[player] or {}
	passCache[player] = cache
	cache[passId] = true
end

-- В стране игрока запрещены платные случайные предметы: кейс за Robux не показываем,
-- бонус VIP к монетам заменяем снаряжением.
function Monetization.paidRandomRestricted(player: Player): boolean
	if RunService:IsStudio() then
		return player:GetAttribute("OR_TestRestricted") == true
	end
	if restrictedCache[player] ~= nil then
		return restrictedCache[player]
	end
	local ok, info = pcall(PolicyService.GetPolicyInfoForPlayerAsync, PolicyService, player)
	-- не узнали: безопасно считаем, что запрещено
	local restricted = not ok or (typeof(info) == "table" and info.ArePaidRandomItemsRestricted == true)
	restrictedCache[player] = restricted
	return restricted
end

Players.PlayerRemoving:Connect(function(player)
	passCache[player] = nil
	restrictedCache[player] = nil
end)

return Monetization
