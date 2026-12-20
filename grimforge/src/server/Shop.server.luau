--!strict
-- Запуск данных игрока и магазина оружия (задача Мг1).
-- На любом сервере (лобби и забег): данные игрока (PlayerData: монеты, купленное, стартовое).
-- Только в лобби: каналы ShopRemotes (Buy, SetStart, BuyUpgrade, Result) и подсказка «Магазин» у стола ShopTable.
-- Клиент только просит; проверки (деньги, своё ли оружие, частота просьб) делает сервер.

require(game:GetService("ServerScriptService"):WaitForChild("BootLog")) -- Р3: журнал забега начинается с первого запущенного скрипта

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local ServerMode = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ServerMode"))
if ServerMode.IsSafe() then
	return -- Р3: SafeMode, ничего не запускаем
end

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local PlayerData = require(ServerScriptService:WaitForChild("PlayerData"))

local S = Config.Shop

PlayerData.Start()

if not ServerMode.IsLobby() then
	return -- в забеге магазина нет, только данные (монеты забега идут на аккаунт)
end

local folder = Instance.new("Folder")
folder.Name = "ShopRemotes"
local remotes: { [string]: RemoteEvent } = {}
for _, name in { "Buy", "SetStart", "BuyUpgrade", "Result" } do
	local ev = Instance.new("RemoteEvent")
	ev.Name = name
	ev.Parent = folder
	remotes[name] = ev
end
folder.Parent = ReplicatedStorage

-- просьбы чаще ActionCooldown не слушаем (защита от спама; двойной клик и так не спишет дважды)
local lastAction: { [Player]: number } = {}
local function allowed(player: Player): boolean
	local now = os.clock()
	local t = lastAction[player]
	if t and now - t < S.ActionCooldown then
		return false
	end
	lastAction[player] = now
	return true
end
Players.PlayerRemoving:Connect(function(p)
	lastAction[p] = nil
end)

remotes.Buy.OnServerEvent:Connect(function(player, id)
	if not allowed(player) then
		return
	end
	local ok, code = PlayerData.Buy(player, id)
	remotes.Result:FireClient(player, "Buy", if typeof(id) == "string" then id else "", ok, code)
end)

remotes.SetStart.OnServerEvent:Connect(function(player, id)
	if not allowed(player) then
		return
	end
	local ok, code = PlayerData.SetStart(player, id)
	remotes.Result:FireClient(player, "SetStart", if typeof(id) == "string" then id else "", ok, code)
end)

-- Мт1: покупка уровня постоянного улучшения
remotes.BuyUpgrade.OnServerEvent:Connect(function(player, id)
	if not allowed(player) then
		return
	end
	local ok, code = PlayerData.BuyUpgrade(player, id)
	remotes.Result:FireClient(player, "Upgrade", if typeof(id) == "string" then id else "", ok, code)
end)

-- подсказка у стола в нише магазина (стол строит LobbyTestBuilder; зал может появиться позже)
local function addPrompt(t: Instance)
	if not t:IsA("BasePart") or t:FindFirstChild("ShopPrompt") then
		return
	end
	local pr = Instance.new("ProximityPrompt")
	pr.Name = "ShopPrompt"
	pr.ObjectText = S.Texts.Prompt
	pr.ActionText = S.Texts.PromptAction
	pr.MaxActivationDistance = S.PromptDistance
	pr.RequiresLineOfSight = false
	pr.HoldDuration = 0
	pr.Parent = t
end

for _, d in workspace:GetDescendants() do
	if d.Name == "ShopTable" then
		addPrompt(d)
	end
end
workspace.DescendantAdded:Connect(function(d)
	if d.Name == "ShopTable" then
		addPrompt(d)
	end
end)
