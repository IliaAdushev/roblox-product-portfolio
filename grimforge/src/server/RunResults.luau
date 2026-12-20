--!strict
-- Итоги забега (задача К2, Б43). Считает за забег: убийства и урон по каждому оружию каждого игрока (EnemyService.SetOnDamage),
-- монеты за убийства (+Config.Results.KillCoins.Coins за каждые Per убийств; остальные монеты уже идут в RunCoins:
-- карточки «Монеты», боссы, «Лес пройден»). Монеты забега сразу прибавляются к аккаунту (PlayerData.trackRunCoins),
-- здесь их только показываем, поэтому в аккаунт каждая монета попадает один раз.
-- Когда умерли все (PlayerHealth), Begin: враги убраны, спавн стоит, команда в зале итогов, у каждого своя панель
-- и кнопки «Ещё раз» / «В лобби». «В лобби» уходит сразу, через Config.Results.Time остальные: «Ещё раз» вместе в новый
-- зарезервированный сервер (как круги очереди), не нажавшие в лобби. В Studio телепорта нет: строка в Output, кто куда ушёл бы.
-- Числа: Config.Results.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local TeleportService = game:GetService("TeleportService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local EnemyService = require(ServerScriptService:WaitForChild("EnemyService"))
local ItemService = require(ServerScriptService:WaitForChild("ItemService"))
local RunDirector = require(ServerScriptService:WaitForChild("RunDirector"))
local SceneKit = require(ServerScriptService:WaitForChild("SceneKit"))
local LightingSetup = require(ServerScriptService:WaitForChild("LightingSetup"))

local R = Config.Results
local H = R.Hall

local RunResults = {}

-- урон по оружию: игрок -> id оружия -> сумма
local damage: { [Player]: { [string]: number } } = {}
local kills = 0
local started = false
local over = false
local remotes: { [string]: RemoteEvent } = {}
local choice: { [Player]: string } = {}
local gone: { [Player]: boolean } = {}

local function rgb(t: { number }): Color3
	return Color3.fromRGB(t[1], t[2], t[3])
end

function RunResults.Start()
	if started then
		return
	end
	started = true
	EnemyService.SetOnDamage(function(src, dealt)
		local mine = damage[src.player]
		if not mine then
			mine = {}
			damage[src.player] = mine
		end
		mine[src.weapon] = (mine[src.weapon] or 0) + dealt
	end)
	-- монеты за убийства: каждые Per убийств +Coins всем игрокам забега (даже лежащим: Б42)
	EnemyService.SetOnDeath(function()
		kills += 1
		if kills % R.KillCoins.Per == 0 then
			local attr = Config.Levels.Attr.Coins
			for _, p in Players:GetPlayers() do
				local c = p:GetAttribute(attr)
				p:SetAttribute(attr, (if typeof(c) == "number" then c else 0) + ItemService.Coins(p, R.KillCoins.Coins))
			end
		end
	end)
	local folder = Instance.new("Folder")
	folder.Name = "ResultsRemotes"
	for _, name in { "Show", "Choice" } do
		local ev = Instance.new("RemoteEvent")
		ev.Name = name
		ev.Parent = folder
		remotes[name] = ev
	end
	folder.Parent = ReplicatedStorage
	Players.PlayerRemoving:Connect(function(p)
		gone[p] = true
		damage[p] = nil
	end)
end

function RunResults.Kills(): number
	return kills
end

-- ---------- зал ----------

local function stonePart(name: string, size: Vector3, cf: CFrame, variant: string, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Material = Enum.Material.Slate
	p.MaterialVariant = variant
	p.Color = Color3.new(1, 1, 1)
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function dirAt(a: number): Vector3
	return Vector3.new(math.sin(a), 0, math.cos(a))
end

-- круглый зал: пол, стена кусками, факелы за командой. Возвращает пол (высота верха) и модель
local function buildHall(): (Model, number)
	local old = workspace:FindFirstChild("ResultsHall")
	if old then
		old:Destroy()
	end
	local model = Instance.new("Model")
	model.Name = "ResultsHall"
	local c = Vector3.new(H.Center[1], H.Center[2], H.Center[3])
	local floorTop = c.Y + H.FloorThickness
	local floor = stonePart(
		"Floor",
		Vector3.new(H.FloorThickness, 2 * (H.Radius + H.WallThickness), 2 * (H.Radius + H.WallThickness)),
		CFrame.new(c.X, c.Y + H.FloorThickness / 2, c.Z) * CFrame.Angles(0, 0, math.rad(90)),
		H.FloorVariant,
		model
	)
	floor.Shape = Enum.PartType.Cylinder
	local step = 2 * math.pi / H.WallSegments
	local chord = 2 * H.Radius * math.sin(step / 2)
	for k = 1, H.WallSegments do
		local a = step * (k - 1)
		local pos = c + dirAt(a) * (H.Radius + H.WallThickness / 2) + Vector3.new(0, H.FloorThickness + H.WallHeight / 2, 0)
		stonePart(
			string.format("Segment%02d", k),
			Vector3.new(chord + 0.2, H.WallHeight, H.WallThickness),
			CFrame.lookAt(pos, Vector3.new(c.X, pos.Y, c.Z)),
			H.WallVariant,
			model
		)
	end
	-- факелы на стене за командой (сзади это -Z, угол pi)
	local span = math.rad(H.TorchSpan)
	for i = 1, H.Torches do
		local a = math.pi + (if H.Torches > 1 then (i - 1) / (H.Torches - 1) - 0.5 else 0) * span
		local ac = math.round(a / step) * step
		local dist = H.Radius / math.cos(a - ac)
		local mount = Vector3.new(c.X, floorTop + H.TorchHeight, c.Z) + dirAt(a) * dist
		local torch = SceneKit.newTorch(model, "Torch" .. i, mount, -dirAt(ac), H.TorchFire, false, H.TorchRange, true, true)
		for _, l in torch:GetDescendants() do
			if l:IsA("PointLight") then
				l.Brightness = H.TorchBrightness
				l:SetAttribute("Base", H.TorchBrightness)
			end
		end
	end
	-- тёплый свет над командой
	local lp = Instance.new("Part")
	lp.Name = "HallLight"
	lp.Anchored = true
	lp.CanCollide = false
	lp.CanQuery = false
	lp.Transparency = 1
	lp.Size = Vector3.one
	lp.Position = Vector3.new(c.X, floorTop + H.Light.Height, c.Z)
	lp.Parent = model
	local light = Instance.new("PointLight")
	light.Color = rgb(H.Light.Color)
	light.Brightness = H.Light.Brightness
	light.Range = H.Light.Range
	light.Parent = lp
	model.Parent = workspace
	return model, floorTop
end

-- ---------- телепорты ----------

local function placeId(): number
	local q = Config.Queue
	return if q.RunPlaceId ~= 0 then q.RunPlaceId else game.PlaceId
end

local function names(list: { Player }): string
	local out = {}
	for _, p in list do
		table.insert(out, p.Name)
	end
	return table.concat(out, ", ")
end

local function alive(list: { Player }): { Player }
	local out = {}
	for _, p in list do
		if p.Parent and not gone[p] then
			table.insert(out, p)
		end
	end
	return out
end

local function toLobby(list: { Player }, why: string)
	list = alive(list)
	if #list == 0 then
		return
	end
	print("[Итоги] в лобби: " .. names(list) .. " (" .. why .. ")")
	if RunService:IsStudio() then
		return -- в Studio телепорта нет: считается строкой в Output
	end
	local ok, err = pcall(function()
		TeleportService:TeleportAsync(placeId(), list)
	end)
	if not ok then
		warn("[Итоги] не удалось вернуть в лобби: " .. tostring(err))
	end
end

local function newRun(list: { Player })
	list = alive(list)
	if #list == 0 then
		return
	end
	local map = ReplicatedStorage:GetAttribute("RunMap")
	if typeof(map) ~= "string" then
		map = Config.Run.DefaultMap
	end
	print(("[Итоги] «Ещё раз»: в новый забег уходят вместе %s (карта %s, игроков %d)"):format(names(list), map, #list))
	if RunService:IsStudio() then
		return
	end
	local ok, err = pcall(function()
		local code = TeleportService:ReserveServer(placeId())
		local options = Instance.new("TeleportOptions")
		options.ReservedServerAccessCode = code
		options:SetTeleportData({ Map = map, Size = #list })
		TeleportService:TeleportAsync(placeId(), list, options)
	end)
	if not ok then
		warn("[Итоги] не удалось начать новый забег: " .. tostring(err))
		toLobby(list, "новый забег не вышел")
	end
end

-- ---------- итоги ----------

local function title(id: string): string
	local w = (Config.Weapons :: any)[id]
	if w and w.Title then
		return w.Title
	end
	return (R.Titles :: any)[id] or id
end

-- панель одного игрока: оружие, синергии и предметы по убыванию урона
local function payloadFor(player: Player, deadline: number): any
	local weapons, synergies, items = {}, {}, {}
	-- уровни оружия из атрибута игрока "Sword=3;Bow=10": 10-й уровень показываем легендарной моделью
	local levels: { [string]: number } = {}
	local attr = player:GetAttribute(Config.Levels.Attr.Weapons)
	if typeof(attr) == "string" then
		for id, lv in string.gmatch(attr, "(%w+)=(%d+)") do
			levels[id] = tonumber(lv) or 0
		end
	end
	for id, dmg in damage[player] or {} do
		local row = {
			id = id,
			title = title(id),
			damage = math.floor(dmg + 0.5),
			legend = (levels[id] or 0) >= Config.Levels.WeaponCap,
		}
		if (Config.Synergies :: any)[id] then
			table.insert(synergies, row)
		elseif (R.Titles :: any)[id] then
			row.id = "item:" .. id
			table.insert(items, row)
		else
			table.insert(weapons, row)
		end
	end
	local function byDamage(a: any, b: any)
		return a.damage > b.damage
	end
	table.sort(weapons, byDamage)
	table.sort(synergies, byDamage)
	table.sort(items, byDamage)
	local map = ReplicatedStorage:GetAttribute("RunMap")
	local mapName = "?"
	for _, m in Config.Queue.Maps do
		if m.Id == map then
			mapName = m.Name
		end
	end
	local coins = player:GetAttribute(Config.Levels.Attr.Coins)
	return {
		map = mapName,
		time = ReplicatedStorage:GetAttribute(Config.Waves.TimeAttr) or 0,
		level = ReplicatedStorage:GetAttribute(Config.Xp.Attr.Level) or 1,
		kills = kills,
		weapons = weapons,
		synergies = synergies,
		items = items,
		coins = if typeof(coins) == "number" then coins else 0,
		deadline = deadline,
	}
end

-- extra: манекены-союзники из теста (получают место в ряду, панель им не нужна)
function RunResults.Begin(extra: { Model })
	if over then
		return
	end
	over = true
	-- враги убраны, спавн и боссы стоят
	RunDirector.Stop()
	EnemyService.Clear()
	LightingSetup.Apply(nil)
	-- К3: лучшее время каждому игроку забега (в коопе всем); пишется только если лучше прошлого
	local runners: { Player } = {}
	for _, p in Players:GetPlayers() do
		if not gone[p] then
			table.insert(runners, p)
		end
	end
	local runTime = ReplicatedStorage:GetAttribute(Config.Waves.TimeAttr)
	require(ServerScriptService:WaitForChild("Leaderboard")).Record(runners, if typeof(runTime) == "number" then runTime else 0)
	local hall, floorTop = buildHall()
	local c = Vector3.new(H.Center[1], H.Center[2], H.Center[3])
	-- ряд: все аватары лицом к камере (камера стоит с +Z)
	local models: { Model } = {}
	local real: { Player } = {}
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(models, p.Character)
			table.insert(real, p)
		end
	end
	for _, m in extra do
		table.insert(models, m)
	end
	local rowZ = c.Z - H.Row.Back
	for i, m in models do
		local root = m:FindFirstChild("HumanoidRootPart")
		local hum = m:FindFirstChildOfClass("Humanoid")
		if root and root:IsA("BasePart") and hum then
			local x = c.X + (i - (#models + 1) / 2) * H.Row.Spacing
			local y = floorTop + hum.HipHeight + root.Size.Y / 2
			local pos = Vector3.new(x, y, rowZ)
			m:SetAttribute("Dead", false) -- тело больше не лежит: в зале все стоят
			m:SetAttribute("Revive", 0)
			root.Anchored = true
			m:PivotTo(CFrame.lookAt(pos, pos + Vector3.new(0, 0, 1)))
		end
	end
	local target = Vector3.new(c.X - H.Camera.ShiftLeft, floorTop + H.Camera.LookUp, rowZ)
	ReplicatedStorage:SetAttribute("ResultsCamPos", Vector3.new(target.X, floorTop + H.Camera.Up, rowZ + H.Camera.Back))
	ReplicatedStorage:SetAttribute("ResultsCamLook", target)
	ReplicatedStorage:SetAttribute("ResultsFov", H.Camera.FieldOfView)
	ReplicatedStorage:SetAttribute("RunOver", false) -- тёмный экран смерти снят, виден зал
	ReplicatedStorage:SetAttribute("ResultsOn", true)
	local deadline = workspace:GetServerTimeNow() + R.Time
	for _, p in real do
		remotes.Show:FireClient(p, payloadFor(p, deadline))
	end
	print(("[Итоги] зал готов: в ряду %d (игроков %d), убийств %d, монет у каждого видно на панели"):format(#models, #real, kills))
	remotes.Choice.OnServerEvent:Connect(function(player, value)
		if choice[player] ~= nil or (value ~= "again" and value ~= "lobby") then
			return
		end
		choice[player] = value :: string
		print(("[Итоги] %s выбрал «%s»"):format(player.Name, if value == "again" then "Ещё раз" else "В лобби"))
		if value == "lobby" then
			toLobby({ player }, "сразу, по кнопке")
		end
	end)
	task.delay(R.Time, function()
		local again, lobby = {}, {}
		for _, p in real do
			local ch = choice[p]
			if ch == "again" then
				table.insert(again, p)
			elseif ch == nil then
				table.insert(lobby, p)
			end
		end
		newRun(again)
		toLobby(lobby, "не нажал")
	end)
	hall:SetAttribute("Ready", true)
end

return RunResults
