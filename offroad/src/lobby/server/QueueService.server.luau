--!strict
-- Кружки в лобби как лифт в DOORS (launch-plan.md 2, решение автора):
--   * встал в круг = в группе, вышел = вышел из группы;
--   * первый в круге хозяин: выбирает число мест (1-4, по умолчанию 4) и "только друзья";
--     ушёл хозяин = хозяином становится следующий;
--   * отсчёт 20 с, как только в круге кто-то есть; круг полный или хозяин нажал "Поехали" = 5 с;
--   * полный круг больше никого не пускает;
--   * отсчёт кончился = все, кто в круге, летят на новый закрытый сервер горы.
-- Атрибуты игрока для интерфейса: QueuePad, QueueHost, QueueCapacity, QueueFriends, QueueCount,
-- QueueCountdown, QueueState ("launching" | "failed").

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Places = require(Shared.Config.Places)
local Teleport = require(ServerScriptService:WaitForChild("Common"):WaitForChild("Teleport"))

local notify = Net.event("Notify")

type PadState = {
	pad: BasePart,
	radius: number,
	capacity: number,
	friendsOnly: boolean,
	members: { Player },
	countdown: number?,
	locked: boolean,
	warned: { [Player]: boolean },
	blocked: { [Player]: boolean },
}

local pads: { PadState } = {}
local busy: { [Player]: boolean } = {}

-- дружба: запрос долгий, держим в кэше
local friendCache: { [string]: boolean } = {}
local function isFriend(a: Player, b: Player): boolean
	if a == b then
		return true
	end
	local key = math.min(a.UserId, b.UserId) .. ":" .. math.max(a.UserId, b.UserId)
	if friendCache[key] == nil then
		local ok, res = pcall(a.IsFriendsWith, a, b.UserId)
		friendCache[key] = ok and res == true
	end
	return friendCache[key]
end

local function padText(state: PadState, name: string, text: string)
	local post = state.pad:FindFirstChild("Post")
	local gui = post and post:FindFirstChild(name)
	local label = gui and gui:FindFirstChild("Text")
	if label and label:IsA("TextLabel") then
		label.Text = text
		if gui:IsA("BillboardGui") then
			gui.Enabled = text ~= ""
		end
	end
end

local function refresh(state: PadState)
	local n = #state.members
	padText(state, "Title", string.format("Группа %d/%d%s", n, state.capacity, if state.friendsOnly then " · только друзья" else ""))
	local status
	if state.locked then
		status = "Отправляемся..."
	elseif state.countdown then
		status = string.format("Старт через %d", math.ceil(state.countdown))
	else
		status = "Встань в круг"
	end
	padText(state, "Status", status)
	local names = {}
	for i, p in state.members do
		table.insert(names, (if i == 1 then "★ " else "") .. p.DisplayName)
	end
	padText(state, "Members", table.concat(names, ", "))
	for i, p in state.members do
		p:SetAttribute("QueueHost", i == 1)
		p:SetAttribute("QueueCapacity", state.capacity)
		p:SetAttribute("QueueFriends", state.friendsOnly)
		p:SetAttribute("QueueCount", n)
		p:SetAttribute("QueueCountdown", if state.countdown then math.ceil(state.countdown) else nil)
	end
end

local function clearAttrs(p: Player)
	for _, a in { "QueuePad", "QueueHost", "QueueCapacity", "QueueFriends", "QueueCount", "QueueCountdown" } do
		p:SetAttribute(a, nil)
	end
end

local function inside(state: PadState, player: Player): boolean
	if busy[player] then
		return false
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or humanoid.Health <= 0 then
		return false
	end
	local delta = root.Position - state.pad.Position
	return Vector2.new(delta.X, delta.Z).Magnitude <= state.radius and math.abs(delta.Y) < 8
end

local function memberPad(player: Player): PadState?
	for _, state in pads do
		if table.find(state.members, player) then
			return state
		end
	end
	return nil
end

-- полный круг выталкивает чужих наружу (невидимая стенка)
local function pushOut(state: PadState, player: Player)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local d = root.Position - state.pad.Position
	local flat = Vector3.new(d.X, 0, d.Z)
	local dir = if flat.Magnitude > 0.1 then flat.Unit else Vector3.new(0, 0, 1)
	local target = state.pad.Position + dir * (state.radius + 3)
	root.CFrame = CFrame.new(Vector3.new(target.X, root.Position.Y, target.Z)) * (root.CFrame - root.Position)
end

local function launch(state: PadState)
	state.locked = true
	state.countdown = nil
	local group = table.clone(state.members)
	for _, p in group do
		p:SetAttribute("QueueState", "launching")
		busy[p] = true
	end
	refresh(state)
	task.wait(0.6)
	local mapInfo = Places.maps[Places.defaultMap]
	local ids = {}
	for _, p in group do
		table.insert(ids, p.UserId)
	end
	local ok, err = Teleport.toReserved(if mapInfo then mapInfo.placeId else 0, group, {
		players = ids,
		map = Places.defaultMap,
		seed = Random.new():NextInteger(1, 999999),
		size = #group,
		createdAt = os.time(),
	})
	if not ok then
		local text = if err == "studio"
			then "Тест: здесь группа улетела бы на свой сервер горы (в Studio телепорт не работает)"
			else "Не получилось отправиться, попробуйте ещё раз"
		if err ~= "studio" then
			warn("[Queue] teleport failed: " .. tostring(err))
		end
		for _, p in group do
			busy[p] = nil
			if p.Parent then
				notify:FireClient(p, text)
				p:SetAttribute("QueueState", "failed")
				clearAttrs(p)
				state.blocked[p] = true
			end
		end
		task.wait(2)
		for _, p in group do
			if p.Parent then
				p:SetAttribute("QueueState", nil)
			end
		end
		state.members = {}
		state.capacity = 4
		state.friendsOnly = false
	end
	state.locked = false
	refresh(state)
end

local function tick(dt: number)
	for _, state in pads do
		if state.locked then
			continue
		end
		-- ушедшие
		for i = #state.members, 1, -1 do
			local p = state.members[i]
			if not p.Parent or not inside(state, p) then
				table.remove(state.members, i)
				if p.Parent then
					clearAttrs(p)
				end
			end
		end
		if #state.members == 0 then
			-- пустой круг: настройки по умолчанию
			state.capacity = 4
			state.friendsOnly = false
		end
		-- пришедшие
		for _, p in Players:GetPlayers() do
			local isIn = inside(state, p)
			if isIn and not table.find(state.members, p) and not memberPad(p) and not state.blocked[p] then
				local host = state.members[1]
				local full = #state.members >= state.capacity
				local denied = host ~= nil and state.friendsOnly and not isFriend(host, p)
				if not full and not denied then
					table.insert(state.members, p)
					p:SetAttribute("QueuePad", state.pad.Name)
					state.warned[p] = nil
				else
					if not state.warned[p] then
						state.warned[p] = true
						notify:FireClient(p, if denied then "Этот круг только для друзей хозяина" else "Этот круг полный")
					end
					pushOut(state, p)
				end
			elseif not isIn then
				state.warned[p] = nil
				state.blocked[p] = nil
			end
		end
		-- отсчёт
		if #state.members > 0 then
			if not state.countdown then
				state.countdown = Places.queueCountdown
			end
			if #state.members >= state.capacity then
				state.countdown = math.min(state.countdown :: number, Places.queueCountdownFull)
			end
			state.countdown = (state.countdown :: number) - dt
			if (state.countdown :: number) <= 0 then
				task.spawn(launch, state)
			end
		else
			state.countdown = nil
		end
		refresh(state)
	end
end

local function addPad(pad: Instance)
	if not pad:IsA("BasePart") then
		return
	end
	local radius = pad:GetAttribute("Radius")
	local state: PadState = {
		pad = pad,
		radius = if typeof(radius) == "number" then radius else 9,
		capacity = 4,
		friendsOnly = false,
		members = {},
		countdown = nil,
		locked = false,
		warned = {},
		blocked = {},
	}
	table.insert(pads, state)
	refresh(state)
end

for _, pad in CollectionService:GetTagged("QueuePad") do
	addPad(pad)
end
CollectionService:GetInstanceAddedSignal("QueuePad"):Connect(addPad)

-- Хозяин круга: места, "только друзья", "Поехали сейчас"
Net.event("QueueHost").OnServerEvent:Connect(function(player: Player, payload: any)
	if typeof(payload) ~= "table" or typeof(payload.action) ~= "string" then
		return
	end
	local state = memberPad(player)
	if not state or state.members[1] ~= player or state.locked then
		return
	end
	if payload.action == "capacity" and typeof(payload.value) == "number" then
		local cap = math.clamp(math.floor(payload.value), 1, 4)
		if cap < #state.members then
			notify:FireClient(player, "В круге уже больше людей")
			return
		end
		state.capacity = cap
	elseif payload.action == "friends" and typeof(payload.value) == "boolean" then
		state.friendsOnly = payload.value
		if payload.value then
			-- не друзья выходят из круга
			for i = #state.members, 2, -1 do
				local p = state.members[i]
				if not isFriend(player, p) then
					table.remove(state.members, i)
					clearAttrs(p)
					notify:FireClient(p, "Хозяин сделал круг только для друзей")
					pushOut(state, p)
					state.warned[p] = true
				end
			end
		end
	elseif payload.action == "go" then
		state.countdown = math.min(state.countdown or Places.queueCountdownFull, Places.queueCountdownFull)
	end
	refresh(state)
end)

Players.PlayerRemoving:Connect(function(player)
	busy[player] = nil
end)

local acc = 0
RunService.Heartbeat:Connect(function(dt)
	acc += dt
	if acc >= 0.2 then
		tick(acc)
		acc = 0
	end
end)
