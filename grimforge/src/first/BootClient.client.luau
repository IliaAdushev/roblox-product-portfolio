--!strict
-- Р4: журнал входа со стороны клиента. Самый первый клиентский скрипт (ReplicatedFirst): пишет, когда клиент
-- запустился, на каком устройстве, когда game.Loaded, когда появился персонаж, паузы загрузки (GameplayPaused)
-- и ошибки клиентских скриптов. Строки уходят серверу через ReplicatedStorage.BootLogClient, сервер кладёт
-- их в свой журнал (BootLog). Пока канала нет (он приходит вместе с ReplicatedStorage), строки ждут в очереди.
-- Здесь ничего не меняется в игре: только чтение и отправка строк.

local t0 = os.clock()

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ScriptContext = game:GetService("ScriptContext")
local UserInputService = game:GetService("UserInputService")

-- числа из Config.BootLog.Client; Config приходит позже этого скрипта, поэтому до него запасные такие же
local C = { RetryEvery = 1, RetrySeconds = 60, ErrorSeconds = 120, MaxLineLength = 300 }
local function readConfig()
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	local mod = shared and shared:FindFirstChild("Config")
	if mod and mod:IsA("ModuleScript") then
		local ok, cfg = pcall(require, mod)
		if ok and typeof(cfg) == "table" and cfg.BootLog and cfg.BootLog.Client then
			local c = cfg.BootLog.Client
			C.RetryEvery = c.RetryEvery
			C.RetrySeconds = c.RetrySeconds
			C.ErrorSeconds = c.ErrorSeconds
			C.MaxLineLength = cfg.BootLog.MaxLineLength
			return true
		end
	end
	return false
end

-- каждая строка с серверным временем события: сервер пишет, сколько секунд назад это было
local queue: { { line: string, at: number } } = {}
local remote: RemoteEvent? = nil

local function send(text: string)
	local line = string.sub(string.format("+%.2f %s", os.clock() - t0, text), 1, C.MaxLineLength)
	local at = workspace:GetServerTimeNow()
	if remote then
		remote:FireServer(line, at)
	else
		table.insert(queue, { line = line, at = at })
	end
end

-- канал: ищем раз в RetryEvery первые RetrySeconds, потом отправляем очередь
task.spawn(function()
	local gotConfig = false
	while os.clock() - t0 < C.RetrySeconds do
		if not gotConfig then
			gotConfig = readConfig()
		end
		local r = ReplicatedStorage:FindFirstChild("BootLogClient")
		if r and r:IsA("RemoteEvent") then
			remote = r
			for _, item in queue do
				r:FireServer(item.line, item.at)
			end
			table.clear(queue)
			return
		end
		task.wait(C.RetryEvery)
	end
end)

local function device(): string
	local kind = if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
		then "телефон или планшет"
		elseif UserInputService.GamepadEnabled and not UserInputService.KeyboardEnabled then "консоль"
		else "ПК"
	local okPref, pref = pcall(function()
		return tostring((UserInputService :: any).PreferredInput)
	end)
	return kind .. (if okPref then ", ввод " .. pref else "")
end

local camera = workspace.CurrentCamera
local size = if camera then camera.ViewportSize else Vector2.zero
send(string.format(
	"клиент запущен: %s, экран %dx%d (в самом начале бывает 1x1), game:IsLoaded %s",
	device(),
	math.floor(size.X),
	math.floor(size.Y),
	tostring(game:IsLoaded())
))

-- ошибки клиентских скриптов первые ErrorSeconds
ScriptContext.Error:Connect(function(message, trace, scriptInst)
	if os.clock() - t0 > C.ErrorSeconds then
		return
	end
	local where = scriptInst and scriptInst:GetFullName() or "?"
	send("ОШИБКА в " .. where .. ": " .. tostring(message) .. " | " .. (string.gsub(tostring(trace), "\n", " / ")))
end)

local me = Players.LocalPlayer

me:GetPropertyChangedSignal("GameplayPaused"):Connect(function()
	send(if me.GameplayPaused then "пауза загрузки началась" else "пауза загрузки кончилась")
end)
if me.GameplayPaused then
	send("пауза загрузки уже идёт")
end

local function onCharacter(character: Model)
	local root = character:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	if root then
		local p = root.Position
		local cam = workspace.CurrentCamera
		local view = if cam then cam.ViewportSize else Vector2.zero
		send(string.format(
			"персонаж появился у клиента в (%.1f, %.1f, %.1f), экран %dx%d",
			p.X,
			p.Y,
			p.Z,
			math.floor(view.X),
			math.floor(view.Y)
		))
	else
		send("персонаж появился у клиента, но HumanoidRootPart нет 10 с")
	end
end
me.CharacterAdded:Connect(onCharacter)
if me.Character then
	task.spawn(onCharacter, me.Character)
end

if not game:IsLoaded() then
	game.Loaded:Wait()
end
local cam = workspace.CurrentCamera
local view = if cam then cam.ViewportSize else Vector2.zero
send(string.format("game.Loaded, экран %dx%d", math.floor(view.X), math.floor(view.Y)))
