-- Визуал выстрелов ружья-сетки и транквилизатора (задача 7.8).
-- Обычную сетку-бросок рисует NetAnimation, здесь только новое оружие.
--   Ружьё-сетка: отдача, вспышка у дула, сетка летит прямо и быстро.
--   Транквилизатор: рука подносит духовую трубку ко рту, "выдох" (облачко), летит дротик.
--   Попавший моб засыпает (позу и "Zzz" делает сервер).
-- Накрытие оглушённого моба сеткой по-прежнему рисует NetAnimation (по атрибуту Stunned).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local NetModel = require(ReplicatedStorage:WaitForChild("NetModel"))
local fxEvent = ReplicatedStorage:WaitForChild("WeaponFX")

local folder = Instance.new("Folder")
folder.Name = "WeaponFXLocal"
folder.Parent = Workspace

local function fxPart(name, shape, size, color, material)
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = shape
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Parent = folder
	return p
end

local function fadeAndDestroy(model, delay, time)
	task.delay(delay, function()
		if not model.Parent then return end
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") then
				TweenService:Create(d, TweenInfo.new(time), { Transparency = 1 }):Play()
			end
		end
		if model:IsA("BasePart") then
			TweenService:Create(model, TweenInfo.new(time), { Transparency = 1 }):Play()
		end
		task.delay(time + 0.05, function()
			model:Destroy()
		end)
	end)
end

-- Облачко дыхания или дыма.
local function puff(pos, color, size)
	local p = fxPart("Puff", Enum.PartType.Ball, Vector3.one * size * 0.4, color, Enum.Material.SmoothPlastic)
	p.Transparency = 0.3
	p.CFrame = CFrame.new(pos)
	TweenService:Create(p, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.one * size, Transparency = 1 }):Play()
	task.delay(0.5, function()
		p:Destroy()
	end)
end

local function findTool(char, kind)
	for _, c in ipairs(char:GetChildren()) do
		if c:IsA("Tool") and c:GetAttribute("Kind") == kind then
			return c
		end
	end
	return nil
end

-- Точка вылета: дуло ружья или конец трубки, иначе перед персонажем.
local function muzzleOf(char, tool, kind)
	if tool then
		local part = tool:FindFirstChild(kind == "Tranq" and "Tube" or "NetBundle")
		if part then
			local hand = tool:FindFirstChild("Handle")
			local forward = hand and hand.CFrame.LookVector or Vector3.zero
			return part.Position + forward * (kind == "Tranq" and 1.7 or 0.3)
		end
	end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	return hrp and (hrp.Position + hrp.CFrame.LookVector * 2 + Vector3.new(0, 1.5, 0)) or Vector3.zero
end

-- Сдвиг оружия в руке (отдача или вдох). Меняем Grip только у себя на экране.
local function kick(tool, offset, outTime, backTime)
	if not tool then return end
	local base = tool:GetAttribute("BaseGrip")
	if not base then
		base = tool.Grip
		tool:SetAttribute("BaseGrip", base)
	end
	local holder = Instance.new("CFrameValue")
	holder.Value = base
	holder.Changed:Connect(function(v)
		if tool.Parent then
			tool.Grip = v
		end
	end)
	local out = TweenService:Create(holder, TweenInfo.new(outTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Value = base * offset })
	out.Completed:Connect(function()
		local back = TweenService:Create(holder, TweenInfo.new(backTime, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), { Value = base })
		back.Completed:Connect(function()
			holder:Destroy()
		end)
		back:Play()
	end)
	out:Play()
end

local function targetPoint(endPos, hitModel)
	if hitModel and hitModel.Parent then
		local cf, size = hitModel:GetBoundingBox()
		return cf.Position + Vector3.new(0, size.Y * 0.2, 0), true
	end
	return endPos, false
end

-- Снаряд летит из from в to за time секунд. step(obj, alpha, pos, dir) двигает модель.
local function fly(obj, from, to, time, step, onArrive)
	local t0 = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local a = math.clamp((os.clock() - t0) / time, 0, 1)
		local pos = from:Lerp(to, a)
		local dir = (to - from).Magnitude > 0.01 and (to - from).Unit or Vector3.new(0, 0, -1)
		step(obj, a, pos, dir)
		if a >= 1 then
			conn:Disconnect()
			onArrive(pos, dir)
		end
	end)
end

local function shootNetGun(char, tool, endPos, releaseDelay, flightTime, hitModel)
	kick(tool, CFrame.new(0, 0, -0.5) * CFrame.Angles(math.rad(-12), 0, 0), 0.05, 0.25)
	task.delay(releaseDelay, function()
		if not char.Parent then return end
		local from = muzzleOf(char, tool, "NetGun")
		local to, hit = targetPoint(endPos, hitModel)
		puff(from, Color3.fromRGB(230, 230, 230), 2.2)

		local net = NetModel.build()
		net:ScaleTo(0.6)
		net.Parent = folder
		fly(net, from, to, flightTime, function(obj, a, pos, dir)
			obj:ScaleTo(0.6 + a * 0.8)
			obj:PivotTo(CFrame.lookAt(pos, pos + dir) * CFrame.Angles(math.rad(90), 0, a * 6))
		end, function(pos)
			if hit then
				net:Destroy()
			else
				net:PivotTo(CFrame.new(pos) * CFrame.Angles(0, 0, math.rad(90)))
				fadeAndDestroy(net, 1, 0.5)
			end
		end)
	end)
end

-- Поза духовой трубки: правая рука поднимается и уходит к лицу, мундштук у рта,
-- а сама трубка смотрит вперёд. Числа можно подкрутить, если трубка не у рта.
local TRANQ_POSE = {
	ArmUp = 25, -- на сколько градусов рука поднимается
	ArmIn = 40, -- на сколько градусов рука уходит к центру (к лицу)
	PipeBack = 0.3, -- на сколько трубка сдвигается к лицу вдоль себя
	RaiseTime = 0.18,
	LowerTime = 0.3,
}

local function rightShoulder(char)
	local arm = char:FindFirstChild("RightUpperArm")
	local motor = arm and arm:FindFirstChild("RightShoulder")
	if not motor then
		local torso = char:FindFirstChild("Torso")
		motor = torso and torso:FindFirstChild("Right Shoulder")
	end
	return motor
end

-- Поднимает трубку ко рту на holdTime секунд (только у себя на экране, но так делает каждый клиент).
local function blowpipePose(char, tool, holdTime)
	local motor = rightShoulder(char)
	if not motor or not tool then return end
	local baseC0 = motor:GetAttribute("BaseC0") or motor.C0
	motor:SetAttribute("BaseC0", baseC0)
	local baseGrip = tool:GetAttribute("BaseGrip") or tool.Grip
	tool:SetAttribute("BaseGrip", baseGrip)

	local R = CFrame.Angles(math.rad(TRANQ_POSE.ArmUp), math.rad(TRANQ_POSE.ArmIn), 0)
	-- Поворот руки в осях туловища вокруг плечевого сустава.
	local aimC0 = CFrame.new(baseC0.Position) * R * baseC0.Rotation
	-- Трубку поворачиваем обратно на тот же угол, чтобы она смотрела вперёд, и двигаем к лицу.
	local aimGrip = R * CFrame.new(0, 0, -TRANQ_POSE.PipeBack) * baseGrip

	local value = Instance.new("NumberValue")
	value.Changed:Connect(function(a)
		if motor.Parent then
			motor.C0 = baseC0:Lerp(aimC0, a)
		end
		if tool.Parent then
			tool.Grip = baseGrip:Lerp(aimGrip, a)
		end
	end)
	local up = TweenService:Create(value, TweenInfo.new(TRANQ_POSE.RaiseTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Value = 1 })
	up:Play()
	task.delay(holdTime, function()
		local down = TweenService:Create(value, TweenInfo.new(TRANQ_POSE.LowerTime, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), { Value = 0 })
		down.Completed:Connect(function()
			value:Destroy()
		end)
		down:Play()
	end)
end

local function shootTranq(char, tool, endPos, releaseDelay, flightTime, hitModel)
	-- Трубка ко рту, вдох, выдох (облачко у мундштука), дротик летит.
	blowpipePose(char, tool, releaseDelay + 0.35)
	task.delay(releaseDelay, function()
		if not char.Parent then return end
		local from = muzzleOf(char, tool, "Tranq")
		local to, hit = targetPoint(endPos, hitModel)
		local mouth = tool and tool:FindFirstChild("Mouthpiece")
		puff(mouth and mouth.Position or from, Color3.fromRGB(230, 240, 255), 1.2)
		puff(from, Color3.fromRGB(200, 255, 220), 1.6)

		local dart = Instance.new("Model")
		dart.Name = "Dart"
		local shaft = fxPart("Shaft", Enum.PartType.Cylinder, Vector3.new(1.1, 0.12, 0.12), Color3.fromRGB(200, 200, 210), Enum.Material.Metal)
		shaft.Parent = dart
		local tip = fxPart("Tip", Enum.PartType.Ball, Vector3.new(0.2, 0.2, 0.2), Color3.fromRGB(120, 255, 160), Enum.Material.Neon)
		tip.Parent = dart
		local tuft = fxPart("Tuft", Enum.PartType.Ball, Vector3.new(0.4, 0.4, 0.4), Color3.fromRGB(230, 80, 90), Enum.Material.Fabric)
		tuft.Parent = dart
		dart.PrimaryPart = shaft
		dart.Parent = folder

		fly(dart, from, to, flightTime, function(_, _, pos, dir)
			local cf = CFrame.lookAt(pos, pos + dir)
			shaft.CFrame = cf * CFrame.Angles(0, math.rad(90), 0)
			tip.CFrame = cf * CFrame.new(0, 0, -0.6)
			tuft.CFrame = cf * CFrame.new(0, 0, 0.6)
		end, function(pos)
			if hit then
				-- Дротик торчит в цели и исчезает, когда моб приходит в себя.
				fadeAndDestroy(dart, 1.5, 0.4)
			else
				local res = Workspace:Raycast(pos + Vector3.new(0, 3, 0), Vector3.new(0, -40, 0))
				if res then
					dart:PivotTo(CFrame.new(res.Position + Vector3.new(0, 0.4, 0)) * CFrame.Angles(math.rad(70), 0, 0))
				end
				fadeAndDestroy(dart, 1, 0.5)
			end
		end)
	end)
end

fxEvent.OnClientEvent:Connect(function(userId, kind, endPos, releaseDelay, flightTime, hitModel)
	local plr = Players:GetPlayerByUserId(userId)
	local char = plr and plr.Character
	if not char then return end
	local tool = findTool(char, kind)
	if kind == "NetGun" then
		shootNetGun(char, tool, endPos, releaseDelay, flightTime, hitModel)
	elseif kind == "Tranq" then
		shootTranq(char, tool, endPos, releaseDelay, flightTime, hitModel)
	end
end)
