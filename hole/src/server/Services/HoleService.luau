-- Дыры игроков на сервере: позиция (проверка скорости), размер, рассылка позиций всем.
-- Размер хранится в атрибуте игрока HoleSize, позиция в таблице и в атрибутах HoleX/HoleZ.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Growth = require(Shared.Growth)
local Net = require(Shared.Net)
local WorldGen = require(Shared.WorldGen)

local HoleService = {}

type Hole = { x: number, z: number, t: number }
local holes: { [Player]: Hole } = {}

local function world()
	return Growth.world(workspace:GetAttribute("H_World"))
end

local function clampPos(x: number, z: number): (number, number)
	local h = Config.WorldHalf
	return math.clamp(x, -h, h), math.clamp(z, -h, h)
end

function HoleService.get(player: Player): Hole?
	return holes[player]
end

function HoleService.size(player: Player): number
	return player:GetAttribute("HoleSize") or Config.StartSize
end

function HoleService.setSize(player: Player, size: number)
	local w = world()
	player:SetAttribute("HoleSize", math.clamp(size, w.startSize, w.maxSize))
end

function HoleService.teleport(player: Player, x: number, z: number)
	local h = holes[player]
	if not h then
		return
	end
	h.x, h.z = clampPos(x, z)
	h.t = os.clock()
	Net.event("Correct"):FireClient(player, h.x, h.z)
end

function HoleService.init(_, services)
	if workspace:GetAttribute("H_World") == nil then
		workspace:SetAttribute("H_World", "City")
	end
	local data = WorldGen.get(workspace:GetAttribute("H_World"))
	workspace:SetAttribute("H_WorldHash", data.hash)
	HoleService.spawn = data.spawn

	local dev = services.DevHook
	local function pick(name: string?): Player?
		if name then
			return Players:FindFirstChild(name) :: Player?
		end
		return Players:GetPlayers()[1]
	end
	dev.register("setSize", function(size: number, name: string?)
		local p = pick(name)
		if p then
			HoleService.setSize(p, size)
			return p:GetAttribute("HoleSize")
		end
		return "no player"
	end)
	dev.register("teleport", function(x: number, z: number, name: string?)
		local p = pick(name)
		if p then
			HoleService.teleport(p, x, z)
		end
		return "ok"
	end)
	dev.register("holes", function()
		local out = {}
		for p, h in holes do
			table.insert(out, string.format("%s size=%.3f x=%.2f z=%.2f", p.Name, HoleService.size(p), h.x, h.z))
		end
		return table.concat(out, "\n")
	end)
end

function HoleService.start()
	local function onJoin(player: Player)
		player:SetAttribute("HoleSize", world().startSize)
		local sp = HoleService.spawn
		holes[player] = { x = sp.X, z = sp.Y, t = os.clock() }
	end
	Players.PlayerAdded:Connect(onJoin)
	for _, p in Players:GetPlayers() do
		onJoin(p)
	end
	Players.PlayerRemoving:Connect(function(player)
		holes[player] = nil
	end)

	-- позиция от клиента: принимаем, если не быстрее допустимого
	Net.unreliable("HolePos").OnServerEvent:Connect(function(player, x, z)
		local h = holes[player]
		if not h or typeof(x) ~= "number" or typeof(z) ~= "number" or x ~= x or z ~= z then
			return
		end
		if player:GetAttribute("Dead") then
			h.t = os.clock()
			return
		end
		local now = os.clock()
		local dt = math.min(now - h.t, 1)
		local size = HoleService.size(player)
		local speed = Growth.speed(size, world()) * (player:GetAttribute("SpeedMult") or 1)
		local maxDist = speed * dt * Config.MoveTolerance + size * 0.5
		local dx, dz = x - h.x, z - h.z
		if dx * dx + dz * dz > maxDist * maxDist then
			Net.event("Correct"):FireClient(player, h.x, h.z)
			h.t = now
			return
		end
		h.x, h.z = clampPos(x, z)
		h.t = now
	end)

	-- рассылка позиций всех дыр
	local snapshot = Net.unreliable("HoleSnapshot")
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 1 / Config.SnapshotRate then
			return
		end
		acc = 0
		local list = {}
		for p, h in holes do
			table.insert(list, { p.UserId, h.x, h.z })
		end
		snapshot:FireAllClients(list)
	end)
end

return HoleService
