--!strict
-- Журналы серверов в DataStore (задачи Р2, Р3), чтобы прочитать их из Studio, даже если игрок до сервера не дошёл.
--
-- 1) Журнал сервера забега (DataStore Config.BootLog.Store). Включается сам при первом require этого модуля
--    на зарезервированном сервере (или в Studio при Config.Test.ForceMode = "Run"). Поэтому каждый серверный
--    скрипт первой строкой делает require(BootLog): какой бы скрипт ни запустился первым, журнал начнётся с него.
--    Первая строка уходит в DataStore сразу, до всего остального. Первые FastSeconds каждая новая строка
--    тоже сразу. Потом раз в FlushEvery, до WatchSeconds, и при закрытии сервера. Плюс «пульс» раз в PulseEvery.
-- 2) Журнал телепорта в лобби (Config.BootLog.TeleportStore): BootLog.New(...) на каждую попытку телепорта.
-- 3) Р4: журнал входа в лобби (тот же DataStore Config.BootLog.Store, ключ с «_lobby»). Включается сам на
--    любом сервере, который не забег. Каждая строка сразу в DataStore первые Lobby.WatchSeconds после старта
--    сервера и после входа каждого игрока, но не чаще раза в Lobby.MinWriteGap. Пульс в это же время.
-- На обоих серверах клиент шлёт свои строки через ReplicatedStorage.BootLogClient (скрипт ReplicatedFirst
-- BootClient): «клиент запущен», game.Loaded, персонаж, пауза загрузки, ошибки. Сервер кладёт их в журнал.
--
-- Ключи: «время UTC_начало JobId_номер записи». Каждая запись хранит ВСЕ строки журнала до этого момента,
-- поэтому достаточно прочитать запись с самым большим номером. Разные ключи, потому что один ключ DataStore
-- нельзя писать чаще раза в 6 секунд. Как читать: pm/reports/R3.md.

local DataStoreService = game:GetService("DataStoreService")
local LogService = game:GetService("LogService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ScriptContext = game:GetService("ScriptContext")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Stats = game:GetService("Stats")

local startClock = os.clock()

-- Config читаем осторожно: если он сломан, журнал всё равно должен записать, что случилось
local configOk, configRes = pcall(function()
	return require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")) :: any
end)
local cfg = if configOk then configRes.BootLog else nil
if not cfg then
	-- запасные значения только на случай, если Config не загрузился (основные числа в Config.BootLog)
	cfg = {
		Store = "GrimforgeBootLog",
		TeleportStore = "GrimforgeTeleportLog",
		TeleportFastSeconds = 90,
		FastSeconds = 15,
		FlushEvery = 7,
		WatchSeconds = 120,
		PulseEvery = 5,
		MaxEntries = 150,
		MaxLineLength = 300,
		MaxWriteFailures = 3,
		StuckWarn = 10,
		Lobby = { WatchSeconds = 120, MinWriteGap = 1, MaxEntries = 400, FloorProbe = 50 },
		Client = { MaxMessages = 80 },
	}
end

export type Logger = {
	Step: (self: Logger, text: string) -> (),
	Flush: (self: Logger) -> (),
	key: string,
}

local function newBase(suffix: string?): string
	local job = if game.JobId ~= "" then string.sub(game.JobId, 1, 8) else "studio"
	return os.date("!%Y-%m-%d_%H-%M-%S") .. "_" .. job .. (if suffix then "_" .. suffix else "")
end

-- журнал в DataStore storeName; fastSeconds: сколько секунд после создания каждая строка пишется сразу.
-- Р4: isFast (если есть) решает вместо fastSeconds; minGap: пауза между записями; maxEntries: сколько строк хранить
local function makeLogger(
	storeName: string,
	base: string,
	prefix: string,
	fastSeconds: number,
	isFast: (() -> boolean)?,
	minGap: number?,
	maxEntries: number?
): Logger
	local t0 = os.clock()
	local gap = minGap or 0
	local cap = maxEntries or cfg.MaxEntries
	local lines: { string } = {}
	local seq = 0
	local dirty = false
	local writing = false
	local failures = 0
	local store: DataStore? = nil
	local ok, res = pcall(function()
		return DataStoreService:GetDataStore(storeName)
	end)
	if ok then
		store = res
	else
		failures = cfg.MaxWriteFailures
		warn("[Grimforge] журнал " .. storeName .. ": DataStore недоступен: " .. tostring(res))
	end

	local logger = { key = base } :: any

	logger.Flush = function(_self)
		if not store or failures >= cfg.MaxWriteFailures or not dirty then
			return
		end
		if writing then
			return -- запись уже идёт; она увидит dirty и запишет ещё раз
		end
		writing = true
		task.spawn(function()
			while dirty and failures < cfg.MaxWriteFailures do
				if gap > 0 then
					task.wait(gap) -- Р4: строки за это время уйдут одной записью (лимит записей DataStore)
				end
				dirty = false
				seq += 1
				local k = string.format("%s_%03d", base, seq)
				local copy = table.clone(lines)
				local okSet, err = pcall(function()
					(store :: DataStore):SetAsync(k, copy)
				end)
				if not okSet then
					failures += 1
					dirty = true
					warn("[Grimforge] журнал " .. storeName .. ": не получилось записать в DataStore: " .. tostring(err))
					if failures < cfg.MaxWriteFailures then
						task.wait(1)
					end
				end
			end
			writing = false
		end)
	end

	logger.Step = function(_self, text: string)
		local line = string.format("+%.2f %s", os.clock() - t0, string.sub(text, 1, cfg.MaxLineLength))
		print("[Grimforge] " .. prefix .. " " .. line)
		if #lines < cap then
			table.insert(lines, line)
			dirty = true
		end
		local fast = if isFast then isFast() else os.clock() - t0 < fastSeconds
		if fast then
			logger:Flush()
		end
	end

	return logger :: Logger
end

local BootLog = {}

-- новый журнал (например на одну попытку телепорта в лобби): каждая строка сразу в DataStore первые fastSeconds
function BootLog.New(storeName: string, suffix: string?, prefix: string, fastSeconds: number): Logger
	return makeLogger(storeName, newBase(suffix), prefix, fastSeconds)
end

-- журнал этого сервера: забега или (Р4) лобби
local runLog: Logger? = nil

function BootLog.Step(text: string)
	if runLog then
		runLog:Step(text)
	else
		print("[Grimforge] старт " .. text)
	end
end

-- Р4: общее для журналов забега и лобби: ошибки, предупреждения, уход игрока, строки от клиентов
local function watchServer(log: Logger)
	ScriptContext.Error:Connect(function(message, trace, scriptInst)
		local where = scriptInst and scriptInst:GetFullName() or "?"
		log:Step("ОШИБКА в " .. where .. ": " .. tostring(message) .. " | " .. string.gsub(tostring(trace), "\n", " / "))
	end)
	LogService.MessageOut:Connect(function(message, kind)
		if kind == Enum.MessageType.MessageWarning and not string.find(message, "[Grimforge] журнал", 1, true) then
			log:Step("предупреждение: " .. message)
		end
	end)
	Players.PlayerRemoving:Connect(function(p)
		log:Step("игрок " .. p.Name .. " ушёл с сервера")
	end)

	-- Р4: строки от клиента (скрипт ReplicatedFirst.BootClient). Клиенту не верим: только строка,
	-- длина до MaxLineLength, не больше Client.MaxMessages от игрока
	local remote = Instance.new("RemoteEvent")
	remote.Name = "BootLogClient"
	remote.Parent = ReplicatedStorage
	local counts: { [Player]: number } = {}
	remote.OnServerEvent:Connect(function(player, text, at)
		if typeof(text) ~= "string" then
			return
		end
		local n = (counts[player] or 0) + 1
		counts[player] = n
		if n > cfg.Client.MaxMessages then
			return
		end
		-- at: серверное время события у клиента; «назад» = насколько раньше этой строки журнала оно было
		local ago = ""
		if typeof(at) == "number" and at == at then
			local d = workspace:GetServerTimeNow() - at
			if d >= 0 and d < cfg.WatchSeconds then
				ago = string.format(" [%.2f с назад]", d)
			end
		end
		log:Step("клиент " .. player.Name .. ago .. ": " .. string.sub(text, 1, cfg.MaxLineLength))
	end)
	Players.PlayerRemoving:Connect(function(p)
		counts[p] = nil
	end)
end

local function isRunServer(): boolean
	if RunService:IsStudio() then
		return configOk and configRes.Test and configRes.Test.ForceMode == "Run"
	end
	return game.PrivateServerId ~= "" and game.PrivateServerOwnerId == 0
end

local function startRunLog()
	local log = makeLogger(cfg.Store, newBase(nil), "старт", cfg.FastSeconds)
	runLog = log
	log:Step(string.format(
		"сервер забега, место %d, версия места %d, Studio=%s, PrivateServerId=%s, JobId=%s",
		game.PlaceId,
		game.PlaceVersion,
		tostring(RunService:IsStudio()),
		game.PrivateServerId,
		game.JobId
	))
	if not configOk then
		log:Step("ОШИБКА: Config не загрузился: " .. tostring(configRes))
	elseif configRes.Run and configRes.Run.SafeMode then
		log:Step("SafeMode включён: сервер ничего не строит и не запускает")
	end

	watchServer(log)

	-- пульс: видно, что сервер жив и не завис (и сколько памяти)
	task.spawn(function()
		local last = os.clock()
		while os.clock() - startClock < cfg.WatchSeconds do
			task.wait(cfg.PulseEvery)
			local now = os.clock()
			log:Step(string.format(
				"пульс: игроков %d, память %.0f МБ, пауза %.1f с",
				#Players:GetPlayers(),
				Stats:GetTotalMemoryUsageMb(),
				now - last
			))
			last = now
		end
	end)
	-- после быстрого начала: раз в FlushEvery
	task.spawn(function()
		while os.clock() - startClock < cfg.WatchSeconds do
			task.wait(cfg.FlushEvery)
			log:Flush()
		end
	end)
	game:BindToClose(function()
		log:Step("сервер закрывается")
		log:Flush()
		task.wait(2) -- дать записи уйти
	end)
end


-- Р4: журнал входа в лобби
local function startLobbyLog()
	local L = cfg.Lobby
	local openUntil = os.clock() + L.WatchSeconds -- окно «каждая строка сразу»: старт сервера и вход игрока
	local function isOpen(): boolean
		return os.clock() < openUntil
	end
	local log = makeLogger(cfg.Store, newBase("lobby"), "лобби", 0, isOpen, L.MinWriteGap, L.MaxEntries)
	runLog = log
	log:Step(string.format(
		"сервер лобби, место %d, версия места %d, Studio=%s, JobId=%s, Streaming=%s",
		game.PlaceId,
		game.PlaceVersion,
		tostring(RunService:IsStudio()),
		game.JobId,
		tostring(workspace.StreamingEnabled)
	))
	if not configOk then
		log:Step("ОШИБКА: Config не загрузился: " .. tostring(configRes))
	end
	watchServer(log)

	-- что под точкой: луч вниз (только то, на чём можно стоять) на FloorProbe студов мимо персонажа
	local function floorUnder(pos: Vector3, ignore: Instance?): string
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = if ignore then { ignore } else {}
		params.RespectCanCollide = true -- невидимая точка появления без столкновений полом не считается
		local hit = workspace:Raycast(pos, Vector3.new(0, -L.FloorProbe, 0), params)
		if not hit then
			return "пола нет в " .. L.FloorProbe .. " студах"
		end
		return string.format("пол %s в %.1f", hit.Instance:GetFullName(), pos.Y - hit.Position.Y)
	end

	local function paused(p: Player): string
		local ok, v = pcall(function()
			return (p :: any).GameplayPaused
		end)
		return if ok then (if v then "да" else "нет") else "?"
	end

	local function onCharacter(p: Player, character: Model)
		local root = character:WaitForChild("HumanoidRootPart", 5) :: BasePart?
		if not root then
			log:Step("персонаж " .. p.Name .. " появился, но без HumanoidRootPart 5 с")
			return
		end
		task.wait() -- точку появления ставят после CharacterAdded
		local pos = root.Position
		log:Step(string.format(
			"персонаж %s появился в (%.1f, %.1f, %.1f), %s",
			p.Name,
			pos.X,
			pos.Y,
			pos.Z,
			floorUnder(pos, character)
		))
		local hum = character:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.Died:Connect(function()
				local at = if root.Parent then root.Position else pos
				log:Step(string.format("персонаж %s умер, y = %.1f", p.Name, at.Y))
			end)
		end
	end

	local function onPlayer(p: Player)
		openUntil = math.max(openUntil, os.clock() + L.WatchSeconds)
		log:Step(string.format("игрок %s зашёл, UserId %d", p.Name, p.UserId))
		p.CharacterAdded:Connect(function(c)
			onCharacter(p, c)
		end)
		if p.Character then
			task.spawn(onCharacter, p, p.Character)
		end
		task.delay(cfg.StuckWarn, function()
			if p.Parent and not p.Character then
				log:Step("ВНИМАНИЕ: у игрока " .. p.Name .. " нет персонажа через " .. cfg.StuckWarn .. " с")
			end
		end)
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, p in Players:GetPlayers() do
		task.spawn(onPlayer, p)
	end

	-- пульс, пока окно открыто: игроки, персонаж, пауза загрузки
	task.spawn(function()
		while true do
			task.wait(cfg.PulseEvery)
			if isOpen() then
				local parts = {}
				for _, p in Players:GetPlayers() do
					local c = p.Character
					local root = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
					local where = if root then string.format("y %.1f", root.Position.Y) else "нет"
					table.insert(parts, string.format("%s: персонаж %s, пауза %s", p.Name, where, paused(p)))
				end
				log:Step(string.format(
					"пульс: игроков %d, память %.0f МБ | %s",
					#Players:GetPlayers(),
					Stats:GetTotalMemoryUsageMb(),
					table.concat(parts, " | ")
				))
			end
		end
	end)
	-- после окна строки уходят раз в FlushEvery
	task.spawn(function()
		while true do
			task.wait(cfg.FlushEvery)
			log:Flush()
		end
	end)
	game:BindToClose(function()
		log:Step("сервер закрывается")
		log:Flush()
		task.wait(2)
	end)
end

-- совместимость с Р2: раньше журнал включал LobbyTest; теперь он включается сам при require
function BootLog.Start(_mode: string) end

if RunService:IsServer() then
	if isRunServer() then
		startRunLog()
	else
		startLobbyLog() -- Р4
	end
end

return BootLog
