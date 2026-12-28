--!strict
-- Лебёдка на клиенте: выбор цели (дерево/якорь/машина, на которую смотрит камера, в радиусе троса;
-- если смотришь в скалу или землю в радиусе, трос цепляется прямо туда), подсветка, кнопки E/F/X, сила "виртуального троса" к другой машине для своей машины,
-- провис троса-Beam.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Units = require(Shared.Config.Units)
local Tools = require(Shared.Config.Tools)
local TowRope = require(Shared.Vehicle.TowRope)

local Controls = require(script.Parent:WaitForChild("Controls"))
local DriverState = require(script.Parent:WaitForChild("DriverState"))
local Hud = require(script.Parent:WaitForChild("Hud"))

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local M = Units.METER
local winchEvent = Net.event("Winch")

local highlight = Instance.new("Highlight")
highlight.Name = "WinchTarget"
highlight.FillTransparency = 0.7
highlight.FillColor = Color3.fromRGB(255, 214, 120)
highlight.OutlineColor = Color3.fromRGB(255, 240, 200)
highlight.DepthMode = Enum.HighlightDepthMode.Occluded
highlight.Enabled = false
highlight.Parent = player:WaitForChild("PlayerGui")

type Candidate = { part: BasePart, point: Vector3, any: boolean? }
local stuckFor = 0 -- сколько секунд жмёт газ, а машина стоит

-- метка точки на скале/земле (подсветить рельеф нельзя)
local marker = Instance.new("Part")
marker.Name = "WinchPointMarker"
marker.Anchored = true
marker.CanCollide = false
marker.CanQuery = false
marker.CanTouch = false
marker.CastShadow = false
marker.Shape = Enum.PartType.Ball
marker.Size = Vector3.new(1.4, 1.4, 1.4)
marker.Material = Enum.Material.Neon
marker.Color = Color3.fromRGB(255, 214, 120)
marker.Transparency = 0.2

local aimParams = RaycastParams.new()
aimParams.FilterType = Enum.RaycastFilterType.Exclude
aimParams.IgnoreWater = true
local candidate: Candidate? = nil

local function myCar(): Model?
	local name = player:GetAttribute("CarName")
	local vehicles = workspace:FindFirstChild("Vehicles")
	if typeof(name) ~= "string" or not vehicles then
		return nil
	end
	local car = vehicles:FindFirstChild(name)
	return if car and car:IsA("Model") then car else nil
end

local function seated(car: Model): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.SeatPart ~= nil and humanoid.SeatPart:IsDescendantOf(car)
end

local function range(car: Model): number
	local meters = car:GetAttribute("WinchRangeM")
	return (if typeof(meters) == "number" then meters else Tools.winch.baseRange) * M
end

-- Цель: в радиусе троса от передней или задней точки, ближе всего к направлению взгляда камеры
local function findCandidate(car: Model): Candidate?
	local root = car.PrimaryPart
	if not root then
		return nil
	end
	local ends = { root:FindFirstChild("WinchFront") :: Attachment?, root:FindFirstChild("WinchRear") :: Attachment? }
	local r = range(car)
	local camPos = camera.CFrame.Position
	local camLook = camera.CFrame.LookVector
	local best: Candidate? = nil
	local bestScore = -math.huge

	local function consider(part: BasePart, point: Vector3)
		local near = math.huge
		for _, e in ends do
			if e then
				near = math.min(near, (e.WorldPosition - point).Magnitude)
			end
		end
		if near > r then
			return
		end
		local toPoint = point - camPos
		local alignment = camLook:Dot(toPoint.Unit) -- 1 = прямо по центру экрана
		local score = alignment * 2 - near / r * 0.5
		if score > bestScore then
			bestScore = score
			best = { part = part, point = point }
		end
	end

	-- куда смотрит камера: дерево, камень, машина или просто скала/земля
	local ignore: { Instance } = { car, marker }
	if player.Character then
		table.insert(ignore, player.Character)
	end
	aimParams.FilterDescendantsInstances = ignore
	local aim = workspace:Raycast(camPos, camLook * (r + 80), aimParams)
	if aim then
		local hitPart = aim.Instance
		local near = math.huge
		for _, e in ends do
			if e then
				near = math.min(near, (e.WorldPosition - aim.Position).Magnitude)
			end
		end
		local tagged = CollectionService:HasTag(hitPart, "WinchPoint")
		local vehicles = workspace:FindFirstChild("Vehicles")
		local isCar = vehicles ~= nil and hitPart:IsDescendantOf(vehicles)
		-- рельеф: крутой склон и скала, а ровная земля только когда застрял (газ жмёшь, а машина
		-- стоит больше 1.5 с; решение автора), иначе подсказка висела бы всю дорогу
		local solid = if hitPart:IsA("Terrain") then (aim.Normal.Y < 0.7 or stuckFor > 1.5) else hitPart.Anchored
		if near <= r and not tagged and not isCar and solid then
			return { part = hitPart, point = aim.Position, any = true }
		end
	end

	for _, part in CollectionService:GetTagged("WinchPoint") do
		if part:IsA("BasePart") then
			-- точка на стволе на высоте машины
			local localY = math.clamp(root.Position.Y - part.Position.Y, -part.Size.Y / 2 + 1, part.Size.Y / 2)
			consider(part, part.CFrame:PointToWorldSpace(Vector3.new(0, localY, 0)))
		end
	end
	local vehicles = workspace:FindFirstChild("Vehicles")
	if vehicles then
		for _, other in vehicles:GetChildren() do
			if other ~= car and other:IsA("Model") and other.PrimaryPart and other:GetAttribute("TowLink") == nil then
				consider(other.PrimaryPart, other.PrimaryPart.Position)
			end
		end
	end
	return best
end

local function hasLink(): boolean
	return player:GetAttribute("WinchMode") ~= nil
end

Controls.actions.Winch.Pressed:Connect(function()
	local car = myCar()
	if not car or not seated(car) then
		return
	end
	if hasLink() then
		winchEvent:FireServer({ action = "pull", on = true })
	elseif candidate then
		winchEvent:FireServer({ action = "attach", target = candidate.part, point = candidate.point })
	end
end)
Controls.actions.Winch.Released:Connect(function()
	if hasLink() then
		winchEvent:FireServer({ action = "pull", on = false })
	end
end)
Controls.actions.WinchExtend.Pressed:Connect(function()
	if hasLink() then
		winchEvent:FireServer({ action = "extend", on = true })
	end
end)
Controls.actions.WinchExtend.Released:Connect(function()
	if hasLink() then
		winchEvent:FireServer({ action = "extend", on = false })
	end
end)
Controls.actions.WinchRelease.Pressed:Connect(function()
	if hasLink() then
		winchEvent:FireServer({ action = "release" })
	end
end)

-- Подсказки и подсветка цели (10 раз в секунду хватает)
task.spawn(function()
	while true do
		task.wait(0.1)
		local car = myCar()
		local root = car and car.PrimaryPart
		if root and DriverState.throttle > 0.3 and root.AssemblyLinearVelocity.Magnitude < 1 * M then
			stuckFor += 0.1
		else
			stuckFor = 0
		end
		if not car or not seated(car) then
			highlight.Enabled = false
			marker.Parent = nil
			candidate = nil
			Hud.setPrompt(nil)
			continue
		end
		if hasLink() then
			highlight.Enabled = false
			marker.Parent = nil
			candidate = nil
			local mode = player:GetAttribute("WinchMode")
			local text = "E держать: тянуть · F держать: отпустить трос · X: отцепить"
			if mode == "pull" then
				text = "Тяну... · X: отцепить"
			elseif mode == "extend" then
				text = "Отпускаю трос... · X: отцепить"
			end
			Hud.setPrompt(text)
		else
			candidate = findCandidate(car)
			local c = candidate
			if c and c.any then
				highlight.Enabled = false
				marker.CFrame = CFrame.new(c.point)
				marker.Parent = workspace.CurrentCamera
				Hud.setPrompt("E: зацепить трос сюда (наведи камеру)")
			elseif c then
				marker.Parent = nil
				local model = c.part:FindFirstAncestorOfClass("Model")
				highlight.Adornee = if model and model ~= workspace then model else c.part
				highlight.Enabled = true
				Hud.setPrompt("E: прицепить трос (поверни камеру, чтобы выбрать)")
			else
				marker.Parent = nil
				highlight.Enabled = false
				Hud.setPrompt(nil)
			end
		end
	end
end)

-- Сила виртуального троса на свою машину + провис всех тросов-Beam
local towForce: VectorForce? = nil
RunService.PreSimulation:Connect(function()
	local car = myCar()
	local link = car and TowRope.read(car)
	if car and link and car.PrimaryPart and link.otherAttachment.Parent and link.otherAttachment.Parent:IsA("BasePart") then
		local root = car.PrimaryPart :: BasePart
		local vf = towForce
		if not vf or vf.Parent ~= root then
			if vf then
				vf:Destroy()
			end
			local f = Instance.new("VectorForce")
			f.Name = "TowForce"
			f.RelativeTo = Enum.ActuatorRelativeTo.World
			f.Parent = root
			vf = f
			towForce = f
		end
		local force = vf :: VectorForce
		force.Attachment0 = link.selfAttachment
		local tension = car:GetAttribute("TowTension")
		force.Force = TowRope.forceFromTension(link, if typeof(tension) == "number" then tension else 0)
	elseif towForce then
		towForce:Destroy()
		towForce = nil
	end

	local vehicles = workspace:FindFirstChild("Vehicles")
	if vehicles then
		for _, other in vehicles:GetChildren() do
			local root = other:IsA("Model") and other.PrimaryPart
			local beam = root and root:FindFirstChild("TowBeam") :: Beam?
			if beam and beam.Attachment0 and beam.Attachment1 then
				local length = other:GetAttribute("TowLength")
				local dist = (beam.Attachment0.WorldPosition - beam.Attachment1.WorldPosition).Magnitude
				local slack = if typeof(length) == "number" then math.max(0, length - dist) else 0
				local sag = math.min(slack * 0.6, 6)
				beam.CurveSize0 = sag
				beam.CurveSize1 = -sag
			end
		end
	end
end)
