-- Сохранение прогресса через ProfileStore (сессионная блокировка, автосохранение).
-- Простые числа живут в атрибутах игрока (HoleSize, Matter, Singularity, Upg_*), их видит клиент;
-- раз в 10 с и при выходе атрибуты переписываются в профиль. Таблицы (коллекция, трофеи, скины)
-- сервисы меняют прямо в PlayerData.get(p) и шлют клиенту через PlayerData.push.
-- В Studio без доступа к API ProfileStore сам работает "понарошку" (mock).

local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Growth = require(Shared.Growth)
local Net = require(Shared.Net)

local ProfileStore = require(ServerStorage:WaitForChild("ServerPackages"):WaitForChild("ProfileStore"))

local PlayerData = {}

local TEMPLATE = {
	World = "City",
	Size = 0, -- 0 = старт мира
	Matter = 0,
	Singularity = 0,
	Upgrades = { growth = 0, speed = 0, magnet = 0, luck = 0 },
	Album = {}, -- [kindId] = сколько съел
	AlbumClaims = {}, -- ["25"] = true
	Trophies = {}, -- { {uid, kind, stat, bonus, equipped, locked} }
	TrophyUid = 0,
	WorldsReached = { City = true },
	BestWorld = 1,
	BestSize = 0,
	Settings = { shadows = true, perf = false, hideOthers = false, sound = true, music = true },
	Skins = { owned = { default = true }, trails = {}, rim = "default", trail = "" },
	Receipts = {},
	StarterGiven = false,
	BoostLeft = 0, -- сколько секунд буста роста осталось (идёт только в игре, не пока игрок вышел)
	Daily = { day = 0, streak = 0 },
	Codes = {},
	Stats = { eaten = 0, collapses = 0, pvpEats = 0 },
	Version = 1,
}

local store = ProfileStore.New("HungryHole_v1", TEMPLATE)
local profiles: { [Player]: any } = {}
local loadedEvent = Instance.new("BindableEvent")
PlayerData.loaded = loadedEvent.Event -- (player, data)

function PlayerData.get(p: Player)
	local prof = profiles[p]
	return prof and prof.Data
end

function PlayerData.isLoaded(p: Player): boolean
	return profiles[p] ~= nil
end

-- отправить клиенту кусок данных для окон
function PlayerData.push(p: Player, key: string)
	local d = PlayerData.get(p)
	if d then
		Net.event("Data"):FireClient(p, key, d[key])
	end
end

local function syncToProfile(p: Player)
	local d = PlayerData.get(p)
	if not d then
		return
	end
	d.Size = p:GetAttribute("HoleSize") or d.Size
	d.Matter = p:GetAttribute("Matter") or d.Matter
	d.Singularity = p:GetAttribute("Singularity") or d.Singularity
	for name in Config.Upgrades do
		d.Upgrades[name] = p:GetAttribute("Upg_" .. name) or 0
	end
	d.Stats.eaten = p:GetAttribute("Eaten") or d.Stats.eaten
	d.BoostLeft = math.max(0, (p:GetAttribute("BoostUntil") or 0) - os.time())
	local w = Growth.world(d.World)
	d.BestSize = math.max(d.BestSize, d.Size * w.scale)
end

local function applyToPlayer(p: Player, d)
	local w = Growth.world(workspace:GetAttribute("H_World"))
	if d.World ~= w.id or d.Size <= 0 then
		-- другой мир (в Studio) или первый заход: старт мира
		d.Size = w.startSize
	end
	d.World = w.id
	p:SetAttribute("HoleSize", math.clamp(d.Size, w.startSize, w.maxSize))
	p:SetAttribute("Matter", d.Matter)
	p:SetAttribute("Singularity", d.Singularity)
	p:SetAttribute("Eaten", d.Stats.eaten)
	for name in Config.Upgrades do
		p:SetAttribute("Upg_" .. name, d.Upgrades[name] or 0)
	end
	p:SetAttribute("BestWorld", d.BestWorld)
	p:SetAttribute("SkinRim", d.Skins.rim)
	p:SetAttribute("SkinTrail", d.Skins.trail)
	if (d.BoostLeft or 0) > 0 then
		p:SetAttribute("BoostUntil", os.time() + d.BoostLeft)
	end
end

local function onJoin(p: Player)
	local prof = store:StartSessionAsync("Player_" .. p.UserId, {
		Cancel = function()
			return p.Parent ~= Players
		end,
	})
	if not prof then
		p:Kick("Could not load your data, please rejoin.")
		return
	end
	prof:AddUserId(p.UserId)
	prof:Reconcile()
	prof.OnSessionEnd:Connect(function()
		profiles[p] = nil
		p:Kick("Your data was loaded on another server, please rejoin.")
	end)
	if p.Parent ~= Players then
		prof:EndSession()
		return
	end
	profiles[p] = prof
	applyToPlayer(p, prof.Data)
	for _, key in { "Album", "AlbumClaims", "Trophies", "Settings", "Skins", "Daily", "WorldsReached" } do
		PlayerData.push(p, key)
	end
	loadedEvent:Fire(p, prof.Data)
end

function PlayerData.init(_, services)
	services.DevHook.register("data", function(key: string)
		local p = Players:GetPlayers()[1]
		local d = p and PlayerData.get(p)
		if not d then
			return "not loaded"
		end
		syncToProfile(p)
		local v = d[key]
		if typeof(v) == "table" then
			local parts = {}
			for k, x in v do
				table.insert(parts, tostring(k) .. "=" .. tostring(x))
			end
			return table.concat(parts, ", ")
		end
		return tostring(v)
	end)
	services.DevHook.register("giveMatter", function(n: number)
		local p = Players:GetPlayers()[1]
		p:SetAttribute("Matter", (p:GetAttribute("Matter") or 0) + n)
		return p:GetAttribute("Matter")
	end)
end

function PlayerData.start()
	Players.PlayerAdded:Connect(onJoin)
	for _, p in Players:GetPlayers() do
		task.spawn(onJoin, p)
	end
	Players.PlayerRemoving:Connect(function(p)
		local prof = profiles[p]
		if prof then
			syncToProfile(p)
			prof:EndSession()
			profiles[p] = nil
		end
	end)
	-- атрибуты → профиль
	while true do
		task.wait(10)
		for p in profiles do
			syncToProfile(p)
		end
	end
end

-- перед закрытием сервера ProfileStore сам дожидается сохранения сессий,
-- нам нужно только переписать атрибуты
game:BindToClose(function()
	for p in profiles do
		syncToProfile(p)
	end
end)

return PlayerData
