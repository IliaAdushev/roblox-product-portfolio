--!strict
-- Лебёдка. К дереву/якорю/метеориту (неподвижные, тег WinchPoint) — настоящий RopeConstraint к раме.
-- К другой машине — "виртуальный трос" (shared/Vehicle/TowRope): атрибуты на обеих машинах,
-- каждый владелец тянет свою. Сервер решает, кто к чему прицеплен, и меняет длину троса.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Units = require(Shared.Config.Units)
local Tools = require(Shared.Config.Tools)
local VehiclesConfig = require(Shared.Config.Vehicles)
local TowRope = require(Shared.Vehicle.TowRope)

local M = Units.METER
local ROPE_COLOR = Color3.fromRGB(52, 44, 38)

type Link = {
	car: Model,
	endName: string,
	mode: string, -- "idle" | "pull" | "extend"
	rope: RopeConstraint?, -- к неподвижной точке
	anchor: Attachment?,
	partner: Model?, -- к машине
	beam: Beam?,
	maxLength: number,
	force: number,
}

local links: { [Player]: Link } = {}
local lastAction: { [Player]: number } = {}

local function carOf(player: Player): Model?
	local name = player:GetAttribute("CarName")
	local vehicles = workspace:FindFirstChild("Vehicles")
	if typeof(name) ~= "string" or not vehicles then
		return nil
	end
	local car = vehicles:FindFirstChild(name)
	return if car and car:IsA("Model") then car else nil
end

local function rangeStuds(car: Model): number
	local meters = car:GetAttribute("WinchRangeM")
	return (if typeof(meters) == "number" then meters else Tools.winch.baseRange) * M
end

local function pullForce(car: Model): number
	local cls = VehiclesConfig.classes[tostring(car:GetAttribute("Class"))]
	local kn = if cls then cls.winchPullKn else 25
	return Units.force(kn * 1000)
end

local function clearTowAttributes(car: Model?)
	if car then
		for _, a in { "TowLink", "TowEnd", "TowPartnerEnd", "TowLength", "TowForce", "TowTension" } do
			car:SetAttribute(a, nil)
		end
	end
end

local function release(player: Player)
	local link = links[player]
	if not link then
		return
	end
	links[player] = nil
	if link.rope then
		link.rope:Destroy()
	end
	if link.anchor then
		local target = link.anchor.Parent
		link.anchor:Destroy()
		if target and target:GetAttribute("TempHook") then
			target:Destroy() -- крюк в скале больше не нужен
		end
		if target and target:IsA("BasePart") and not target.Anchored and target:CanSetNetworkOwnership() then
			target:SetNetworkOwnershipAuto()
		end
	end
	if link.beam then
		link.beam:Destroy()
	end
	if link.partner then
		clearTowAttributes(link.partner)
		local vf = link.partner.PrimaryPart and link.partner.PrimaryPart:FindFirstChild("ServerTowForce")
		if vf then
			vf:Destroy()
		end
	end
	clearTowAttributes(link.car)
	link.car:SetAttribute("WinchState", nil)
	link.car:SetAttribute("WinchLoose", nil)
	player:SetAttribute("WinchMode", nil)
end

-- Ближайшая к точке рама другой машины (если цель — машина)
local function carFromPart(part: Instance): Model?
	local vehicles = workspace:FindFirstChild("Vehicles")
	local model = part:FindFirstAncestorOfClass("Model")
	if vehicles and model and model.Parent == vehicles then
		return model
	end
	return nil
end

local function closestEnd(car: Model, point: Vector3): Attachment?
	local root = car.PrimaryPart
	if not root then
		return nil
	end
	local front = root:FindFirstChild("WinchFront") :: Attachment?
	local rear = root:FindFirstChild("WinchRear") :: Attachment?
	if not front or not rear then
		return nil
	end
	if (front.WorldPosition - point).Magnitude <= (rear.WorldPosition - point).Magnitude then
		return front
	end
	return rear
end

-- Невидимый крюк в точке на земле/скале. Сервер проверяет сам: луч от машины к точке
-- упирается в твёрдое (рельеф или закреплённую деталь) рядом с присланной точкой.
local hooksFolder = Instance.new("Folder")
hooksFolder.Name = "WinchHooks"
hooksFolder.Parent = workspace
local function makeHook(car: Model, target: BasePart, point: Vector3): BasePart?
	local root = car.PrimaryPart
	if not root then
		return nil
	end
	if not (target:IsA("Terrain") or target.Anchored) then
		return nil
	end
	local vehicles = workspace:FindFirstChild("Vehicles")
	if vehicles and target:IsDescendantOf(vehicles) then
		return nil
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = { vehicles :: Instance, hooksFolder }
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(ignore, p.Character)
		end
	end
	params.FilterDescendantsInstances = ignore
	-- точка должна лежать на твёрдом: луч в неё от машины, а если по касательной промахнулся
	-- (далеко по ровной земле), то луч вниз через точку
	local from = root.Position + Vector3.new(0, 2, 0)
	local dir = point - from
	local hit = workspace:Raycast(from, dir.Unit * (dir.Magnitude + 3), params)
	if not hit or (hit.Position - point).Magnitude > 4 then
		hit = workspace:Raycast(point + Vector3.new(0, 3, 0), Vector3.new(0, -6, 0), params)
		if not hit then
			return nil
		end
	end
	if not (hit.Instance:IsA("Terrain") or (hit.Instance:IsA("BasePart") and hit.Instance.Anchored)) then
		return nil
	end
	local hook = Instance.new("Part")
	hook.Name = "Hook"
	hook.Anchored = true
	hook.CanCollide = false
	hook.CanQuery = false
	hook.CanTouch = false
	hook.Size = Vector3.new(0.6, 0.6, 0.6)
	hook.Shape = Enum.PartType.Ball
	hook.Color = Color3.fromRGB(80, 80, 85)
	hook.Material = Enum.Material.Metal
	hook.CFrame = CFrame.new(hit.Position + hit.Normal * 0.2)
	hook:SetAttribute("TempHook", true)
	hook.Parent = hooksFolder
	return hook
end

local function attach(player: Player, target: Instance, point: Vector3)
	local car = carOf(player)
	if not car or not car.PrimaryPart then
		return
	end
	release(player)
	local root = car.PrimaryPart :: BasePart
	local range = rangeStuds(car)
	local force = pullForce(car)

	local partner = carFromPart(target)
	if partner then
		if partner == car or not partner.PrimaryPart then
			return
		end
		-- машина партнёра уже на чужом тросе? Один трос на машину.
		if partner:GetAttribute("TowLink") ~= nil then
			return
		end
		local theirEnd = closestEnd(partner, root.Position)
		if not theirEnd then
			return
		end
		local myEnd = closestEnd(car, theirEnd.WorldPosition)
		if not myEnd then
			return
		end
		local dist = (myEnd.WorldPosition - theirEnd.WorldPosition).Magnitude
		if dist > range + 2 then
			return
		end
		local length = math.max(dist, 2)
		player:SetAttribute("OR_Helped", true) -- взял друга на трос (для итогов)
		car:SetAttribute("TowLink", partner.Name)
		car:SetAttribute("TowEnd", myEnd.Name)
		car:SetAttribute("TowPartnerEnd", theirEnd.Name)
		car:SetAttribute("TowLength", length)
		car:SetAttribute("TowForce", force)
		partner:SetAttribute("TowLink", car.Name)
		partner:SetAttribute("TowEnd", theirEnd.Name)
		partner:SetAttribute("TowPartnerEnd", myEnd.Name)
		partner:SetAttribute("TowLength", length)
		partner:SetAttribute("TowForce", force)
		local beam = Instance.new("Beam")
		beam.Name = "TowBeam"
		beam.Attachment0 = myEnd
		beam.Attachment1 = theirEnd
		beam.Width0 = 0.35
		beam.Width1 = 0.35
		beam.Segments = 12
		beam.Color = ColorSequence.new(ROPE_COLOR)
		beam.LightInfluence = 1
		beam.FaceCamera = true
		beam.Parent = root
		links[player] = {
			car = car,
			endName = myEnd.Name,
			mode = "idle",
			partner = partner,
			beam = beam,
			maxLength = range * 1.3,
			force = force,
		}
	else
		if not target:IsA("BasePart") then
			return
		end
		local part = target :: BasePart
		if not CollectionService:HasTag(part, "WinchPoint") then
			-- трос к любой твёрдой точке (скала, земля, закреплённая деталь): ставим невидимый крюк
			local hook = makeHook(car, part, point)
			if not hook then
				return
			end
			part = hook
		end
		-- спящий камень завала просыпается, как только на него цепляют трос
		if part:GetAttribute("Sleeping") then
			part:SetAttribute("Sleeping", nil)
			part.Anchored = false
			if part.Shape == Enum.PartType.Ball then
				-- круглый камень не катится сам по склону: "трение качения" (тянуть тросом можно)
				local att = Instance.new("Attachment")
				att.Parent = part
				local roll = Instance.new("AngularVelocity")
				roll.Attachment0 = att
				roll.AngularVelocity = Vector3.zero
				roll.RelativeTo = Enum.ActuatorRelativeTo.World
				roll.MaxTorque = part.AssemblyMass * workspace.Gravity * part.Size.X * 0.03
				roll.Parent = part
			end
		end
		-- точка на цели: ближе к присланной, но не дальше размеров детали
		local localPoint = part.CFrame:PointToObjectSpace(point)
		local half = part.Size / 2
		localPoint = Vector3.new(
			math.clamp(localPoint.X, -half.X, half.X),
			math.clamp(localPoint.Y, -half.Y, half.Y),
			math.clamp(localPoint.Z, -half.Z, half.Z)
		)
		local worldPoint = part.CFrame:PointToWorldSpace(localPoint)
		local myEnd = closestEnd(car, worldPoint)
		local delta = if myEnd then worldPoint - myEnd.WorldPosition else Vector3.zero
		if not myEnd or delta.Magnitude > range + 2 or math.abs(delta.Y) > Tools.winch.verticalReach * M then
			if part:GetAttribute("TempHook") then
				part:Destroy()
			end
			return
		end
		local anchor = Instance.new("Attachment")
		anchor.Name = "WinchAnchor_" .. player.UserId
		anchor.Position = localPoint
		anchor.Parent = part
		local rope = Instance.new("RopeConstraint")
		rope.Name = "WinchRope"
		rope.Attachment0 = myEnd
		rope.Attachment1 = anchor
		rope.Length = math.max(delta.Magnitude, 1)
		rope.WinchEnabled = true
		rope.WinchTarget = rope.Length
		rope.WinchSpeed = Tools.winch.speed * M
		rope.WinchForce = force
		-- мягче: трос подтягивает машину плавно, без "отдачи"; груз (камень, бревно) резвее
		rope.WinchResponsiveness = if part.Anchored then 10 else 35
		rope.Visible = true
		rope.Thickness = 0.35
		rope.Color = BrickColor.new(ROPE_COLOR)
		rope.Restitution = 0
		rope:SetAttribute("OwnerUserId", player.UserId)
		rope:SetAttribute("Mode", "idle")
		CollectionService:AddTag(rope, "WinchRope")
		rope.Parent = root
		links[player] = {
			car = car,
			endName = myEnd.Name,
			mode = "idle",
			rope = rope,
			anchor = anchor,
			maxLength = math.max(range * 1.3, rope.Length + 2),
			force = force,
		}
		-- После троса Roblox может сбросить владение — вернуть водителю. Незакреплённую цель
		-- (бревно, камень завала) тоже отдаём ему, иначе на его клиенте она стоит как вкопанная.
		task.defer(function()
			if root:CanSetNetworkOwnership() then
				root:SetNetworkOwner(player)
			end
			if not part.Anchored and part:CanSetNetworkOwnership() then
				part:SetNetworkOwner(player)
			end
		end)
	end
	car:SetAttribute("WinchState", "idle")
	-- трос к незакреплённому грузу: машина должна упереться, клиент ставит её на ручник
	local loose = false
	local l = links[player]
	if l and l.anchor and l.anchor.Parent and l.anchor.Parent:IsA("BasePart") then
		loose = not (l.anchor.Parent :: BasePart).Anchored
	end
	car:SetAttribute("WinchLoose", loose)
	player:SetAttribute("WinchMode", "idle")
end

local function setMode(player: Player, mode: string)
	local link = links[player]
	if not link then
		return
	end
	link.mode = mode
	link.car:SetAttribute("WinchState", mode)
	player:SetAttribute("WinchMode", mode)
	local rope = link.rope
	if rope then
		rope:SetAttribute("Mode", mode)
		if mode == "pull" then
			-- мягкий старт: мотор лебёдки разгоняется ~1.5 с (как настоящая лебёдка под нагрузкой)
			local full = Tools.winch.speed * M
			rope.WinchSpeed = full * 0.25
			task.spawn(function()
				for k = 1, 6 do
					task.wait(0.25)
					if rope.Parent == nil or link.mode ~= "pull" then
						return
					end
					rope.WinchSpeed = full * (0.25 + 0.75 * k / 6)
				end
			end)
			rope.WinchTarget = 0.5
		elseif mode == "extend" then
			rope.WinchTarget = link.maxLength
		else
			-- Длину считает клиент-владелец, на сервере rope.Length устаревает: берём расстояние
			local a0, a1 = rope.Attachment0, rope.Attachment1
			if a0 and a1 then
				rope.WinchTarget = math.max(0.5, (a0.WorldPosition - a1.WorldPosition).Magnitude)
			end
		end
	end
end

Net.event("Winch").OnServerEvent:Connect(function(player: Player, payload: any)
	if typeof(payload) ~= "table" or typeof(payload.action) ~= "string" then
		return
	end
	local now = os.clock()
	if payload.action == "attach" then
		if lastAction[player] and now - lastAction[player] < 0.5 then
			return
		end
		lastAction[player] = now
		if typeof(payload.target) ~= "Instance" or typeof(payload.point) ~= "Vector3" then
			return
		end
		attach(player, payload.target, payload.point)
	elseif payload.action == "pull" or payload.action == "extend" then
		setMode(player, if payload.on == true then payload.action else "idle")
	elseif payload.action == "release" then
		release(player)
	end
end)

Players.PlayerRemoving:Connect(release)

-- Длина виртуального троса меняется на сервере; машины без водителя тянет сервер.
RunService.Heartbeat:Connect(function(dt)
	for player, link in links do
		if
			not link.car.Parent
			or (link.partner and not link.partner.Parent)
			or (link.rope and not link.rope.Parent)
			or (link.anchor and not link.anchor:IsDescendantOf(workspace))
		then
			release(player)
			continue
		end
		local partner = link.partner
		if partner then
			local length = link.car:GetAttribute("TowLength")
			if typeof(length) == "number" then
				local speed = Tools.winch.speed * M * dt
				local newLength = length
				if link.mode == "pull" then
					newLength = math.max(2, length - speed)
				elseif link.mode == "extend" then
					newLength = math.min(link.maxLength, length + speed)
				end
				if newLength ~= length then
					link.car:SetAttribute("TowLength", newLength)
					partner:SetAttribute("TowLength", newLength)
				end
			end
			-- Натяжение считает сервер (одно на обе машины): обе стороны получают равную силу.
			local towA = TowRope.read(link.car)
			local rootA, rootB = link.car.PrimaryPart, partner.PrimaryPart
			if towA and rootA and rootB then
				local tension = TowRope.force(towA, rootA, rootB, 0).Magnitude
				link.car:SetAttribute("TowTension", tension)
				partner:SetAttribute("TowTension", tension)
			end
			-- Машины без владельца-игрока (брошенные, эвакуация) тянет сервер
			for _, car in { link.car, partner } do
				local root = car.PrimaryPart
				if root and car:GetAttribute("OwnerUserId") == nil then
					-- машина без хозяина: физику держит сервер (иначе Roblox отдаст её ближайшему игроку)
					if root:CanSetNetworkOwnership() and root:GetNetworkOwner() ~= nil then
						root:SetNetworkOwner(nil)
					end
					local tow = TowRope.read(car)
					local otherRoot = if car == partner then link.car.PrimaryPart else partner.PrimaryPart
					local vf = root:FindFirstChild("ServerTowForce") :: VectorForce?
					if not vf then
						local att = root:FindFirstChild("WinchFront") :: Attachment
						local f = Instance.new("VectorForce")
						f.Name = "ServerTowForce"
						f.RelativeTo = Enum.ActuatorRelativeTo.World
						f.Attachment0 = att
						f.Parent = root
						vf = f
					end
					if tow and otherRoot and vf then
						vf.Attachment0 = tow.selfAttachment
						local tension = car:GetAttribute("TowTension")
						vf.Force = TowRope.forceFromTension(tow, if typeof(tension) == "number" then tension else 0)
					end
				end
			end
		end
	end
end)

-- Для автотестов в Studio
if RunService:IsStudio() then
	local hook = Instance.new("BindableFunction")
	hook.Name = "OR_WinchHook"
	hook.OnInvoke = function(command: string, a: any, b: any)
		local player = Players:GetPlayers()[1]
		if command == "attach" then
			attach(player, a, b)
			return links[player] ~= nil
		elseif command == "mode" then
			setMode(player, a)
			return true
		elseif command == "release" then
			release(player)
			return true
		elseif command == "state" then
			local l = links[player]
			if not l then
				return "none"
			end
			if l.rope then
				return string.format("rope len=%.1f target=%.1f mode=%s", l.rope.Length, l.rope.WinchTarget, l.mode)
			end
			return string.format("tow len=%s mode=%s", tostring(l.car:GetAttribute("TowLength")), l.mode)
		end
		return nil
	end
	hook.Parent = game:GetService("ServerStorage")
end
