-- Глобальные рейтинги (OrderedDataStore): самый большой размер, дальше всех по мирам, больше всех Сингулярностей.
-- Обновление раз в 2 минуты, топ-50 рассылается клиентам ("Boards"). В неопубликованном месте
-- DataStore недоступен: тогда рейтинг строится по игрокам этого сервера.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local Net = require(Shared.Net)

local BoardService = {}

local PlayerData
local BOARDS = { "biggest", "singularity", "collection" }
local stores = {}
local cache = {}

local function score(p: Player, board: string): number
	local d = PlayerData.get(p)
	if not d then
		return 0
	end
	if board == "biggest" then
		-- логарифм, чтобы огромные числа влезли в целое
		return math.floor(math.log10(math.max(d.BestSize, 0.01)) * 1000 + 3000)
	elseif board == "singularity" then
		return p:GetAttribute("Singularity") or 0
	end
	local n = 0
	for _ in d.Album do
		n += 1
	end
	return n
end

local function refresh()
	for _, b in BOARDS do
		local list = {}
		local store = stores[b]
		if store then
			for _, p in Players:GetPlayers() do
				pcall(function()
					store:SetAsync(tostring(p.UserId), score(p, b))
				end)
			end
			local ok, pages = pcall(function()
				return store:GetSortedAsync(false, 50)
			end)
			if ok then
				for _, e in pages:GetCurrentPage() do
					local name = "?"
					pcall(function()
						name = Players:GetNameFromUserIdAsync(tonumber(e.key))
					end)
					table.insert(list, { name, e.value })
				end
			end
		end
		if #list == 0 then
			for _, p in Players:GetPlayers() do
				table.insert(list, { p.DisplayName, score(p, b) })
			end
			table.sort(list, function(x, y)
				return x[2] > y[2]
			end)
		end
		cache[b] = list
	end
	Net.event("Data"):FireAllClients("Boards", cache)
end

function BoardService.init(_, services)
	PlayerData = services.PlayerData
	for _, b in BOARDS do
		local ok, store = pcall(function()
			return DataStoreService:GetOrderedDataStore("HH_" .. b)
		end)
		if ok and game.PlaceId ~= 0 then
			stores[b] = store
		end
	end
end

function BoardService.start()
	PlayerData.loaded:Connect(function(p)
		if cache.biggest then
			Net.event("Data"):FireClient(p, "Boards", cache)
		end
	end)
	task.wait(5)
	while true do
		local ok, err = pcall(refresh)
		if not ok then
			warn("[Hole] boards: " .. tostring(err))
		end
		task.wait(120)
	end
end

return BoardService
