-- Поедание на клиенте: каждый кадр ищем предметы, которые влезают в дыру, сразу роняем их,
-- а id для сервера копим, только когда предмет провалился глубоко (застрявший очков не даёт) (отправка 10 раз в секунду). Обрабатываем ответы сервера:
-- Restore (отказ, вернуть), Eaten (съела группа),
-- ItemBack (вернулись).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Growth = require(Shared.Growth)
local Net = require(Shared.Net)

local EatController = {}
EatController.ate = Instance.new("BindableEvent") -- (item, itemSize) съели мы сами

local Hole, WorldRenderer, SwallowFX
local player = Players.LocalPlayer
local pending: { number } = {}
local MIN_EAT = 0.025 -- мельче этой доли от дыры не проверяем (ничего не даёт)

function EatController.init(_, controllers)
	Hole = controllers.HoleController
	WorldRenderer = controllers.WorldRenderer
	SwallowFX = controllers.SwallowFX
end

local MAX_LEAN = math.rad(22) -- влезающий предмет кренится к дыре, когда центр тяжести у самого края
local BIG_LEAN = math.rad(6) -- слишком большой только чуть клюёт краем
local leaning: { [number]: boolean } = {}

local function scan()
	local size = Hole.size()
	local magnet = player:GetAttribute("Magnet") or Config.MagnetBase
	local p = Hole.pos
	local r0 = size / 2
	local r = r0 * math.max(magnet, 1)
	local found = {}
	local nowLean = {}
	WorldRenderer.near(p.X, p.Y, r + size * 2, size * 3, size * MIN_EAT, function(it)
		local s = WorldRenderer.itemSize(it)
		local ix, iz = WorldRenderer.posOf(it)
		local dist = math.sqrt((ix - p.X) ^ 2 + (iz - p.Y) ^ 2)
		if Growth.canEat(size, s, dist, magnet) then
			table.insert(found, it)
			return
		end
		-- крупное (не мелочь): если часть предмета над дырой, там нет пола, и он кренится к ней
		if s < size * Config.MagnetSmall then
			return
		end
		local ir = s * 0.5
		local over = r0 + ir - dist -- насколько предмет заходит за край
		if over <= 0 or dist < 1e-6 then
			return
		end
		local fits = s <= size * Config.EatFit
		-- опоры всё меньше: крен растёт быстрее к моменту, когда центр тяжести дойдёт до края
		local k = math.clamp(over / ir, 0, 1) ^ 2
		local ux, uz = (ix - p.X) / dist, (iz - p.Y) / dist
		WorldRenderer.lean[it.id] = {
			hx = p.X + ux * r0,
			hz = p.Y + uz * r0,
			ax = -uz,
			az = ux,
			angle = k * (if fits then MAX_LEAN else BIG_LEAN),
		}
		nowLean[it.id] = true
	end)
	-- кто перестал свисать, встаёт обратно
	for id in leaning do
		if not nowLean[id] then
			WorldRenderer.lean[id] = nil
			WorldRenderer.repose(id)
		end
	end
	leaning = nowLean
	-- предмет падает в яму по физике; очки только когда он провалился глубоко
	for _, it in found do
		local s = WorldRenderer.itemSize(it)
		local m = WorldRenderer.take(it)
		SwallowFX.swallow(m, it, s, player.UserId, nil, function()
			table.insert(pending, it.id)
			EatController.ate:Fire(it, s)
		end, function()
			-- застрял и не провалился: вылезает обратно на своё место
			WorldRenderer.show(it.id, true)
		end)
	end
end

function EatController.start()
	local eat = Net.event("Eat")

	Net.event("Restore").OnClientEvent:Connect(function(ids)
		for _, id in ids do
			WorldRenderer.show(id)
		end
	end)

	Net.event("Eaten").OnClientEvent:Connect(function(ids, userId)
		if userId == player.UserId then
			return -- свои уже уронили
		end
		-- съел участник пати: у нас тоже пропадает, падает в его дыру
		for _, id in ids do
			local it = WorldRenderer.item(id)
			local m = WorldRenderer.take(it)
			SwallowFX.swallow(m, it, WorldRenderer.itemSize(it), userId)
		end
	end)

	Net.event("ItemBack").OnClientEvent:Connect(function(ids)
		for _, id in ids do
			WorldRenderer.show(id, true)
		end
	end)

	RunService.RenderStepped:Connect(scan)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.1 or #pending == 0 then
			return
		end
		acc = 0
		local batch = pending
		pending = {}
		-- по 80 за раз (лимит сервера)
		for i = 1, #batch, 80 do
			eat:FireServer(table.move(batch, i, math.min(i + 79, #batch), 1, {}))
		end
	end)
end

return EatController
