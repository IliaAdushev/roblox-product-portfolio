-- Мутант-спутник: игрок берёт одного своего мутанта с собой (окно "База", вкладка "Мутанты").
-- Спутник уходит с базы (не приносит доход), ходит за игроком и даёт способность
-- (справочник MutantAbilities). Пассивные бонусы читают другие скрипты через атрибут
-- игрока CompanionType. Здесь: выбор спутника, его модель рядом с игроком и активные
-- способности легендарных мутантов (приманка и болото).
--
-- Атрибуты игрока: CompanionId, CompanionType, AbilityReadyAt (время сервера, когда способность готова).
-- Атрибуты мобов от способностей: LureX/LureZ/LureUntil (бегут к приманке), SlowMult/SlowUntil (болото).

local Shapes = require(game:GetService("ReplicatedStorage"):WaitForChild("Shapes"))
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local MutantTypes = require(ReplicatedStorage:WaitForChild("MutantTypes"))
local MutantModels = require(ReplicatedStorage:WaitForChild("MutantModels"))
local MutantAbilities = require(ReplicatedStorage:WaitForChild("MutantAbilities"))

local CONFIG = {
	FollowOffset = Vector3.new(3.5, 0, 4), -- где идёт спутник: справа и чуть позади игрока
	FollowSmooth = 8, -- чем больше, тем плотнее держится за игроком
	TeleportDistance = 60, -- отстал дальше: просто появляется рядом
	RequestCooldown = 0.4,
	ThrowTime = 0.45, -- сколько летит снаряд способности
}

local mapFolder = Workspace:WaitForChild("Map")
local mobsFolder = mapFolder:WaitForChild("Mobs")
local bossesFolder = mapFolder:WaitForChild("Bosses")

local folder = Instance.new("Folder")
folder.Name = "Companions"
folder.Parent = Workspace

local fxFolder = Instance.new("Folder")
fxFolder.Name = "CompanionFX"
fxFolder.Parent = Workspace

local remote = Instance.new("RemoteEvent")
remote.Name = "CompanionRemote"
remote.Parent = ReplicatedStorage

local followers = {} -- [player] = { model, pos, yaw, t }
local lastRequest = {}

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Exclude

local function findMutant(player, mutantId)
	for _, m in ipairs(_G.Money.GetMutants(player)) do
		if m.Id == mutantId then
			return m
		end
	end
	return nil
end

local function removeFollower(player)
	local f = followers[player]
	if f then
		f.model:Destroy()
		followers[player] = nil
	end
end

local function spawnFollower(player, typeId)
	removeFollower(player)
	local model = MutantModels.Build(typeId)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
		end
	end
	model:SetAttribute("OwnerUserId", player.UserId)
	model.Parent = folder
	followers[player] = { model = model, pos = nil, yaw = 0, t = math.random() * 10 }
end

-- Сверяет спутника с сохранением: ставит атрибуты и модель (или убирает их).
local function apply(player)
	if not _G.Money or not player:GetAttribute("DataLoaded") then return end
	local id = _G.Money.GetCompanion(player)
	local mutant = id and findMutant(player, id)
	if id and not mutant then
		_G.Money.SetCompanion(player, nil)
	end
	if mutant then
		if mutant.Placed then
			_G.Money.SetMutantPlaced(player, mutant.Id, false)
		end
		local changed = player:GetAttribute("CompanionType") ~= mutant.Type or not followers[player]
		player:SetAttribute("CompanionId", mutant.Id)
		player:SetAttribute("CompanionType", mutant.Type)
		if changed then
			spawnFollower(player, mutant.Type)
		end
	else
		player:SetAttribute("CompanionId", nil)
		player:SetAttribute("CompanionType", nil)
		removeFollower(player)
	end
end

local function watchPlayer(player)
	if player:GetAttribute("DataLoaded") then
		task.defer(apply, player)
	end
	player:GetAttributeChangedSignal("DataLoaded"):Connect(function()
		apply(player)
	end)
	-- Мутанта продали или список поменялся: проверить, жив ли спутник.
	player:GetAttributeChangedSignal("Mutants"):Connect(function()
		apply(player)
	end)
end

Players.PlayerAdded:Connect(watchPlayer)
for _, p in ipairs(Players:GetPlayers()) do
	watchPlayer(p)
end
Players.PlayerRemoving:Connect(function(player)
	removeFollower(player)
	lastRequest[player] = nil
end)

-- Спутник идёт за игроком, слегка подпрыгивая.
RunService.Heartbeat:Connect(function(dt)
	for player, f in pairs(followers) do
		local char = player.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hrp and hum and f.model.Parent then
			local feetY = hrp.Position.Y - hum.HipHeight - hrp.Size.Y / 2
			local target = (hrp.CFrame * CFrame.new(CONFIG.FollowOffset)).Position
			target = Vector3.new(target.X, feetY, target.Z)
			if not f.pos or (f.pos - target).Magnitude > CONFIG.TeleportDistance then
				f.pos = target
			end
			local before = f.pos
			f.pos = f.pos:Lerp(target, math.min(1, dt * CONFIG.FollowSmooth))
			local moved = Vector3.new(f.pos.X - before.X, 0, f.pos.Z - before.Z)
			if moved.Magnitude > 0.02 then
				f.yaw = math.atan2(-moved.X, -moved.Z)
				f.t += dt * 12
			else
				local look = hrp.CFrame.LookVector
				f.yaw = math.atan2(-look.X, -look.Z)
			end
			local bob = math.abs(math.sin(f.t)) * 0.4
			f.model:PivotTo(CFrame.new(f.pos + Vector3.new(0, bob, 0)) * CFrame.Angles(0, f.yaw, 0))
		end
	end
end)

---------------------------------------------------------------- Активные способности

local function allMobs()
	local list = {}
	for _, f in ipairs({ mobsFolder, bossesFolder }) do
		for _, m in ipairs(f:GetChildren()) do
			if m:IsA("Model") then
				table.insert(list, m)
			end
		end
	end
	return list
end

local function groundAt(point, player)
	groundParams.FilterDescendantsInstances = { player.Character, folder, fxFolder, mobsFolder, bossesFolder }
	local hit = Workspace:Raycast(point + Vector3.new(0, 60, 0), Vector3.new(0, -200, 0), groundParams)
	return hit and hit.Position or point
end

local function fxPart(name, shape, size, color, material)
	local p = Instance.new("Part")
	p.Name = name
	Shapes.Apply(p, shape, size)
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Parent = fxFolder
	return p
end

-- Снаряд летит дугой от спутника к точке, потом onLand.
local function throw(from, to, color, onLand)
	local ball = fxPart("Throw", Enum.PartType.Ball, Vector3.new(1.6, 1.6, 1.6), color, Enum.Material.Neon)
	local t0 = os.clock()
	local conn
	conn = RunService.Heartbeat:Connect(function()
		local a = math.clamp((os.clock() - t0) / CONFIG.ThrowTime, 0, 1)
		ball.Position = from:Lerp(to, a) + Vector3.new(0, math.sin(a * math.pi) * 8, 0)
		if a >= 1 then
			conn:Disconnect()
			ball:Destroy()
			onLand()
		end
	end)
end

local function fadeOut(part, after, time)
	task.delay(after, function()
		if part.Parent then
			TweenService:Create(part, TweenInfo.new(time), { Transparency = 1 }):Play()
			task.delay(time, function()
				part:Destroy()
			end)
		end
	end)
end

-- Золотая приманка: мобы рядом, которые за кем-то гонятся, бегут к тыкве.
local function lure(point, ability)
	local pumpkin = fxPart("GoldenLure", Enum.PartType.Ball, Vector3.new(3, 2.6, 3), Color3.fromRGB(255, 190, 40), Enum.Material.Neon)
	pumpkin.Position = point + Vector3.new(0, 1.3, 0)
	local stem = fxPart("LureStem", Enum.PartType.Cylinder, Vector3.new(0.8, 0.35, 0.35), Color3.fromRGB(90, 140, 50))
	stem.CFrame = CFrame.new(point + Vector3.new(0, 2.9, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 200, 80)
	light.Range = 20
	light.Brightness = 2
	light.Parent = pumpkin
	local untilTime = Workspace:GetServerTimeNow() + ability.Time
	for _, mob in ipairs(allMobs()) do
		if mob:GetAttribute("Angry") and (mob:GetPivot().Position - point).Magnitude <= ability.Radius then
			mob:SetAttribute("LureX", point.X)
			mob:SetAttribute("LureZ", point.Z)
			mob:SetAttribute("LureUntil", untilTime)
		end
	end
	fadeOut(pumpkin, ability.Time, 0.4)
	fadeOut(stem, ability.Time, 0.4)
end

-- Болото: лужа, в которой мобы медленнее.
local function swamp(point, ability)
	local puddle = fxPart("Swamp", Enum.PartType.Cylinder, Vector3.new(0.3, ability.Radius * 2, ability.Radius * 2),
		Color3.fromRGB(70, 95, 40), Enum.Material.Mud)
	puddle.CFrame = CFrame.new(point + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	puddle.Transparency = 0.15
	local bubbles = Instance.new("ParticleEmitter")
	bubbles.Color = ColorSequence.new(Color3.fromRGB(140, 170, 80))
	bubbles.Size = NumberSequence.new(0.6, 0)
	bubbles.Rate = 25
	bubbles.Lifetime = NumberRange.new(0.6, 1.2)
	bubbles.Speed = NumberRange.new(1, 3)
	bubbles.SpreadAngle = Vector2.new(60, 60)
	bubbles.EmissionDirection = Enum.NormalId.Right
	bubbles.Parent = puddle
	local endAt = os.clock() + ability.Time
	task.spawn(function()
		while os.clock() < endAt do
			local now = Workspace:GetServerTimeNow()
			for _, mob in ipairs(allMobs()) do
				local p = mob:GetPivot().Position
				if Vector3.new(p.X - point.X, 0, p.Z - point.Z).Magnitude <= ability.Radius then
					mob:SetAttribute("SlowMult", ability.Slow)
					mob:SetAttribute("SlowUntil", now + 0.4)
				end
			end
			task.wait(0.2)
		end
	end)
	fadeOut(puddle, ability.Time, 0.5)
end

local function useAbility(player, aimPoint)
	local ability = MutantAbilities.Active(player)
	local f = followers[player]
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not ability or not f or not hrp then return end
	local now = Workspace:GetServerTimeNow()
	if (player:GetAttribute("AbilityReadyAt") or 0) > now then return end
	-- Дальше Range не бросить: точка подтягивается к игроку.
	local offset = Vector3.new(aimPoint.X - hrp.Position.X, 0, aimPoint.Z - hrp.Position.Z)
	if offset.Magnitude > ability.Range then
		offset = offset.Unit * ability.Range
	end
	local point = groundAt(hrp.Position + offset, player)
	player:SetAttribute("AbilityReadyAt", now + ability.Cooldown)
	local from = f.model:GetPivot().Position + Vector3.new(0, 2, 0)
	if ability.Id == "Lure" then
		throw(from, point, Color3.fromRGB(255, 190, 40), function()
			lure(point, ability)
		end)
	elseif ability.Id == "Swamp" then
		throw(from, point, Color3.fromRGB(90, 120, 50), function()
			swamp(point, ability)
		end)
	end
end

remote.OnServerEvent:Connect(function(player, action, arg)
	if not _G.Money or not player:GetAttribute("DataLoaded") then return end
	local now = os.clock()
	if lastRequest[player] and now - lastRequest[player] < CONFIG.RequestCooldown then return end
	lastRequest[player] = now

	if action == "Take" then
		if type(arg) ~= "string" or #arg > 64 then return end
		local mutant = findMutant(player, arg)
		if not mutant then return end
		_G.Money.SetCompanion(player, mutant.Id)
		apply(player)
		remote:FireClient(player, "Result", true, MutantTypes.DisplayName(mutant.Type) .. " теперь с тобой")
	elseif action == "Release" then
		_G.Money.SetCompanion(player, nil)
		apply(player)
		remote:FireClient(player, "Result", true, "Спутник вернулся в инвентарь")
	elseif action == "Ability" then
		if typeof(arg) ~= "Vector3" or arg.X ~= arg.X or arg.Y ~= arg.Y or arg.Z ~= arg.Z or arg.Magnitude > 1e5 then return end
		useAbility(player, arg)
	end
end)
