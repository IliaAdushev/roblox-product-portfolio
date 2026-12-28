--!strict
-- Все сетевые события в одном месте. Сервер создаёт их при первом обращении, клиент ждёт.

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EVENTS = {
	"VehicleCommand", -- клиент -> сервер: { action = "flip" | "class", value = ... }
	"Notify", -- сервер -> клиент: текст уведомления
	"Winch", -- клиент -> сервер: { action = "attach" | "pull" | "extend" | "release", ... }
	"ToolUse", -- клиент -> сервер: { tool = "planks" | "anchor" | "jack" | "repair", ... }
	"DamageReport", -- клиент -> сервер: скорость удара, м/с
	"SinkReport", -- клиент -> сервер: насколько колёса ушли в грязь, м (для вида у всех)
	"MudContact", -- клиент -> сервер: где колёса прошли/буксуют по грязи { {pos, moved, dig} } (колея в рельефе)
	"ReturnToLobby", -- клиент -> сервер: вернуться в лобби
	"QueueChooseMap", -- клиент -> сервер: первый в кружке выбирает карту
	"QueueHost", -- клиент -> сервер: хозяин кружка { action = "capacity" | "friends" | "go", value }
	"CaseOpen", -- клиент -> сервер: открыть кейс за монеты / купить за Robux { pay = "coins" | "robux" }
	"CaseResult", -- сервер -> клиент: что выпало { car, duplicate, coins }
	"ShopBuyPass", -- клиент -> сервер: купить стартер-пак / VIP / набор { item }
	"TutorialDone", -- клиент -> сервер: обучение пройдено (больше не показывать)
	"GarageAction", -- клиент -> сервер: { action = "select" | "upgrade", id = ... }
	"FastTravel", -- клиент -> сервер: id хижины (отключено: быстрого перемещения нет)
	"ShopBuy", -- клиент -> сервер: { tool = id } купить штуку снаряжения у прилавка
	"ExpeditionComplete", -- сервер -> клиент: итоги заезда
	"ExpeditionDefeat", -- сервер -> клиент: все выбыли, итоги и ранг { items, coins, rank, percent, minutes }
	"RetryVote", -- клиент -> сервер: голос "Попробовать снова" (счётчик в атрибутах Workspace RetryVotes/RetryNeed)
}

local FUNCTIONS = {}

local Net = {}

local folder: Folder
if RunService:IsServer() then
	local existing = ReplicatedStorage:FindFirstChild("Remotes")
	if existing and existing:IsA("Folder") then
		folder = existing
	else
		folder = Instance.new("Folder")
		folder.Name = "Remotes"
		folder.Parent = ReplicatedStorage
	end
	for _, name in EVENTS do
		if not folder:FindFirstChild(name) then
			local e = Instance.new("RemoteEvent")
			e.Name = name
			e.Parent = folder
		end
	end
	for _, name in FUNCTIONS do
		if not folder:FindFirstChild(name) then
			local f = Instance.new("RemoteFunction")
			f.Name = name
			f.Parent = folder
		end
	end
else
	folder = ReplicatedStorage:WaitForChild("Remotes") :: Folder
end

function Net.event(name: string): RemoteEvent
	return folder:WaitForChild(name) :: RemoteEvent
end

function Net.func(name: string): RemoteFunction
	return folder:WaitForChild(name) :: RemoteFunction
end

return Net
