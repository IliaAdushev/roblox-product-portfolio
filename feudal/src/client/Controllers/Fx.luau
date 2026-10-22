--!strict
-- Эффекты боя: звуки, кровь (брызги и лужи на земле), искры, цифры урона на манекенах,
-- тряска камеры и отброс своего персонажа при попадании.

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Signal = require(Shared.Util.Signal)
local Sounds = require(Shared.Config.Sounds)
local State = require(Shared.Combat.State)
local Weapons = require(Shared.Config.Weapons)

local CameraController = require(script.Parent.CameraController)

local Fx = {}

-- (тип, данные) для HUD: хитмаркер, подсказки
Fx.Event = Signal.new() :: Signal.Signal<string, { [string]: any }>
Fx.ShowDamageOnPlayers = false

local player = Players.LocalPlayer
local folder: Folder
local BLOOD = Color3.fromRGB(110, 8, 8)

local function playAt(name: string, pos: Vector3, volumeMul: number?)
	local def = Sounds[name]
	if not def then
		return
	end
	local att = Instance.new("Attachment")
	att.WorldPosition = pos
	att.Parent = workspace.Terrain
	local s = Instance.new("Sound")
	s.SoundId = def.id
	s.Volume = def.volume * (volumeMul or 1)
	s.PlaybackSpeed = def.pitch * (0.94 + math.random() * 0.12)
	s.RollOffMinDistance = 8
	s.RollOffMaxDistance = 120
	s.Parent = att
	s:Play()
	Debris:AddItem(att, 3)
end

local function burst(pos: Vector3, color: Color3, count: number, speed: number, size: number, lightColor: Color3?)
	local att = Instance.new("Attachment")
	att.WorldPosition = pos
	att.Parent = workspace.Terrain
	local p = Instance.new("ParticleEmitter")
	p.Color = ColorSequence.new(color)
	p.LightEmission = if lightColor then 1 else 0
	p.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size), NumberSequenceKeypoint.new(1, 0) })
	p.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 0.6) })
	p.Lifetime = NumberRange.new(0.2, 0.5)
	p.Speed = NumberRange.new(speed * 0.5, speed)
	p.SpreadAngle = Vector2.new(180, 180)
	p.Acceleration = Vector3.new(0, if lightColor then -20 else -60, 0)
	p.Drag = 2
	p.Enabled = false
	p.Parent = att
	p:Emit(count)
	if lightColor then
		local l = Instance.new("PointLight")
		l.Color = lightColor
		l.Brightness = 4
		l.Range = 10
		l.Parent = att
		TweenService:Create(l, TweenInfo.new(0.2), { Brightness = 0 }):Play()
	end
	Debris:AddItem(att, 1.5)
end

-- Лужа крови на земле под точкой.
local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Exclude

local function bloodPool(pos: Vector3, size: number)
	local ignore: { Instance } = { folder }
	for _, m in CollectionService:GetTagged(State.Tag) do
		table.insert(ignore, m)
	end
	local rigs = workspace:FindFirstChild("F_LocalRigs")
	if rigs then
		table.insert(ignore, rigs)
	end
	groundParams.FilterDescendantsInstances = ignore
	local res = workspace:Raycast(pos + Vector3.new(math.random() - 0.5, 0, math.random() - 0.5) * 2, Vector3.new(0, -12, 0), groundParams)
	if not res then
		return
	end
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Cylinder
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.SmoothPlastic
	p.Color = Color3.fromRGB(78, 4, 4)
	p.Reflectance = 0.12
	p.Transparency = 0.05
	p.Size = Vector3.new(0.06, 0.2, 0.2)
	p.CFrame = CFrame.new(res.Position + res.Normal * 0.03) * CFrame.lookAt(Vector3.zero, res.Normal) * CFrame.Angles(0, math.rad(90), 0)
	p.Parent = folder
	local d = size * (0.7 + math.random() * 0.6)
	TweenService:Create(p, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.new(0.06, d, d * (0.8 + math.random() * 0.4)) }):Play()
	task.delay(40, function()
		if p.Parent then
			TweenService:Create(p, TweenInfo.new(3), { Transparency = 1 }):Play()
			Debris:AddItem(p, 3.2)
		end
	end)
	-- не больше 60 луж
	local pools = folder:GetChildren()
	if #pools > 60 then
		pools[1]:Destroy()
	end
end

local function damageNumber(model: Model, pos: Vector3, text: string, color: Color3)
	local att = Instance.new("Attachment")
	att.WorldPosition = pos
	att.Parent = workspace.Terrain
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(160, 40)
	gui.AlwaysOnTop = true
	gui.StudsOffset = Vector3.new(0, 0.5, 0)
	gui.Parent = att
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.3
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.Parent = gui
	TweenService:Create(gui, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { StudsOffset = Vector3.new(0, 2.5, 0) }):Play()
	TweenService:Create(label, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	Debris:AddItem(att, 1)
	local _ = model
end

local ZONE_RU = { Head = "голова", Torso = "торс", Legs = "ноги" }

local function myChar(): Model?
	return player.Character
end

local function push(model: Instance?, velocity: Vector3?)
	if model ~= myChar() or not velocity then
		return
	end
	local root = (model :: Model):FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.AssemblyLinearVelocity += velocity + Vector3.new(0, 4, 0)
	end
end

local handlers: { [string]: (data: { [string]: any }) -> () } = {
	Hit = function(d)
		local pos = d.pos :: Vector3
		playAt(if d.blunt then "HitBlunt" else "Hit", pos)
		burst(pos, BLOOD, if d.blunt then 10 else 22, 18, 0.25, nil)
		bloodPool(pos, 0.8 + (d.dmg :: number) / 110)
		local target = d.target :: Model?
		local showNumber = target and (target:GetAttribute(State.Attr.Dummy) ~= nil or Fx.ShowDamageOnPlayers)
		if target and showNumber then
			local zone = ZONE_RU[d.zone] or d.zone
			damageNumber(target, pos, string.format("-%d %s", d.dmg, zone), if d.zone == "Head" then Color3.fromRGB(255, 80, 60) else Color3.fromRGB(255, 220, 200))
		end
		if target == myChar() then
			CameraController.addShake(0.7)
			push(target, d.push)
			Fx.Event:fire("Hurt", d)
		elseif d.attacker == myChar() then
			CameraController.addShake(0.25)
			Fx.Event:fire("HitMarker", d)
		end
	end,
	Parry = function(d)
		local pos = d.pos :: Vector3
		playAt("Parry", pos)
		burst(pos, Color3.fromRGB(255, 220, 140), 18, 26, 0.18, Color3.fromRGB(255, 200, 120))
		if d.defender == myChar() or d.attacker == myChar() then
			CameraController.addShake(0.3)
			Fx.Event:fire(if d.defender == myChar() then "Parried" else "GotParried", d)
		end
	end,
	Chamber = function(d)
		local pos = d.pos :: Vector3
		playAt("Chamber", pos)
		burst(pos, Color3.fromRGB(255, 240, 180), 24, 30, 0.2, Color3.fromRGB(255, 230, 160))
		if d.defender == myChar() then
			Fx.Event:fire("Chambered", d)
		end
	end,
	Clash = function(d)
		local pos = d.pos :: Vector3
		playAt("Clash", pos)
		burst(pos, Color3.fromRGB(255, 255, 220), 26, 30, 0.22, Color3.fromRGB(255, 255, 200))
		Fx.Event:fire("Clash", d)
	end,
	Bounce = function(d)
		local pos = d.pos :: Vector3
		playAt("Bounce", pos)
		burst(pos, Color3.fromRGB(230, 220, 200), 12, 16, 0.15, Color3.fromRGB(255, 220, 160))
	end,
	Kick = function(d)
		playAt("Kick", d.pos :: Vector3)
		if d.target == myChar() then
			CameraController.addShake(0.8)
			push(d.target, d.push)
			Fx.Event:fire("Kicked", d)
		end
	end,
	KickMiss = function(_d) end,
	Disarm = function(d)
		local m = d.model :: Model?
		local root = m and m:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			playAt("Disarm", root.Position)
		end
		if m == myChar() then
			Fx.Event:fire("Disarmed", d)
		end
	end,
	Death = function(d)
		local m = d.model :: Model?
		local head = m and m:FindFirstChild("Head") :: BasePart?
		if head then
			playAt("Death", head.Position, 0.8)
			if d.decap then
				burst(head.Position, BLOOD, 40, 24, 0.3, nil)
				for _ = 1, 3 do
					bloodPool(head.Position, 1.6)
				end
			end
		end
	end,
	Feint = function(d)
		local m = d.model :: Model?
		local root = m and m:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			playAt("Feint", root.Position)
		end
	end,
	Morph = function(_d) end,
}

-- Свист оружия в начале каждого удара (для всех бойцов).
local lastPhase: { [Model]: string } = {}
local function watchSwings()
	for _, m in CollectionService:GetTagged(State.Tag) do
		if m:IsA("Model") then
			local phase = m:GetAttribute(State.Attr.Phase)
			if phase ~= lastPhase[m] then
				lastPhase[m] = phase :: string
				if phase == "Release" then
					local root = m:FindFirstChild("HumanoidRootPart") :: BasePart?
					local w = Weapons[m:GetAttribute(State.Attr.Weapon) :: string] or Weapons.Fists
					if root then
						local kind = m:GetAttribute(State.Attr.Kind)
						local snd = if kind == "Stab" then "Stab" elseif w.blunt or w.category == "Axe" then "SwingHeavy" else "Swing"
						playAt(snd, root.Position + Vector3.new(0, 1.5, 0), if m == myChar() then 0.8 else 1)
					end
				end
			end
		end
	end
	for m in lastPhase do
		if not m.Parent then
			lastPhase[m] = nil
		end
	end
end

function Fx.start()
	folder = Instance.new("Folder")
	folder.Name = "F_Blood"
	folder.Parent = workspace
	Net.event("Fx").OnClientEvent:Connect(function(kind: string, data: { [string]: any })
		local h = handlers[kind]
		if h then
			h(data)
		end
	end)
	RunService.Heartbeat:Connect(watchSwings)
end

return Fx
