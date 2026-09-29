-- Торговец мутантов (задача 7.7). Прилавок "MutantTrader" на площади.
-- В окне три вкладки: продать мензурки, продать мутантов, донат ("скоро").
-- Цены продажи берутся из справочников BeakerTypes и MutantTypes (SellPrice).
-- Мутант, стоящий на базе, при продаже исчезает с базы: MutantBase следит за списком.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BeakerTypes = require(ReplicatedStorage:WaitForChild("BeakerTypes"))
local MutantTypes = require(ReplicatedStorage:WaitForChild("MutantTypes"))

local CONFIG = {
	Reach = 25, -- продавать можно только стоя у прилавка
	RequestCooldown = 0.25,
	MaxSellAtOnce = 999,
}

local mapFolder = Workspace:WaitForChild("Map")
local stall = mapFolder:WaitForChild("Stations"):WaitForChild("MutantTrader")
local counter = stall:WaitForChild("Counter")

local remote = ReplicatedStorage:FindFirstChild("MutantTraderRemote")
if not remote then
	remote = Instance.new("RemoteEvent")
	remote.Name = "MutantTraderRemote"
	remote.Parent = ReplicatedStorage
end

local lastRequest = {}

local function isNear(player)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	return root ~= nil and (root.Position - counter.Position).Magnitude <= CONFIG.Reach
end

-- Всё, что нужно окну: мензурки с ценами и мутанты с ценами.
local function sendData(player)
	local beakers = {}
	for _, typeId in ipairs(BeakerTypes.Order) do
		table.insert(beakers, {
			Id = typeId,
			Count = _G.Money.GetBeakers(player, typeId),
			Price = BeakerTypes.Types[typeId].SellPrice,
		})
	end
	local mutants = {}
	for _, m in ipairs(_G.Money.GetMutants(player)) do
		m.Price = MutantTypes.SellPrice(m.Type, m.Golden)
		table.insert(mutants, m)
	end
	remote:FireClient(player, "Data", beakers, mutants)
end

remote.OnServerEvent:Connect(function(player, action, a, b)
	if not _G.Money then return end
	local now = os.clock()
	if lastRequest[player] and now - lastRequest[player] < CONFIG.RequestCooldown then return end
	lastRequest[player] = now

	if action == "RequestData" then
		sendData(player)
		return
	end

	if not isNear(player) then
		remote:FireClient(player, "Result", false, "Подойди к прилавку торговца")
		return
	end

	if action == "SellBeaker" then
		local typeId, count = a, b
		if not BeakerTypes.IsValid(typeId) then return end
		if type(count) ~= "number" or count ~= math.floor(count) or count < 1 or count > CONFIG.MaxSellAtOnce then return end
		if _G.Money.GetBeakers(player, typeId) < count then
			remote:FireClient(player, "Result", false, "Столько мензурок нет")
			return
		end
		local total = BeakerTypes.Types[typeId].SellPrice * count
		_G.Money.AddBeakers(player, -count, typeId)
		_G.Money.Add(player, total)
		remote:FireClient(player, "Result", true, "Продано за $" .. total)
		sendData(player)
	elseif action == "SellMutant" then
		local mutantId = a
		if type(mutantId) ~= "string" or #mutantId > 64 then return end
		local found
		for _, m in ipairs(_G.Money.GetMutants(player)) do
			if m.Id == mutantId then
				found = m
				break
			end
		end
		if not found then return end
		local price = MutantTypes.SellPrice(found.Type, found.Golden)
		if _G.Money.RemoveMutant(player, mutantId) then
			_G.Money.Add(player, price)
			remote:FireClient(player, "Result", true, MutantTypes.DisplayName(found.Type, found.Golden) .. " продан за $" .. price)
		end
		sendData(player)
	end
end)

Players.PlayerRemoving:Connect(function(player)
	lastRequest[player] = nil
end)

local prompt = Instance.new("ProximityPrompt")
prompt.ActionText = "Открыть прилавок"
prompt.ObjectText = "Торговец мутантов"
prompt.HoldDuration = 0.2
prompt.MaxActivationDistance = 12
prompt.RequiresLineOfSight = false
prompt.Parent = counter

prompt.Triggered:Connect(function(player)
	remote:FireClient(player, "Open")
end)
