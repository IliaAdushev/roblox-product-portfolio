-- Новые движения в забеге:
--   Скольжение  C / Ctrl (на телефоне SLIDE): присел и едешь вперёд Config.Slide.Seconds,
--               в начале чуть быстрее. Только под лампами можно пройти. Прыжок отменяет.
--   Удар        ЛКМ / E (PUNCH): панч вперёд. Рядом стекло портала: оно разлетается от кулака
--               (иначе влетаешь в стекло телом и теряешь комбо). Ещё ломает стены и бьёт демонов
--               (Hazards). Попал = короткое замедление времени, промах = нет
--   Рывок       R (SURGE): каждый портал даёт один, копятся до Config.Surge.Max; сильное ускорение
-- Скорость и комбо считает сервер (ремоут Ability), тут ввод, движение и эффекты.
-- Позы рисует Pose, камеру CameraFx.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local UserInputService = game:GetService("UserInputService")

local State = require(script.Parent.Parent.State)
local Sfx = require(script.Parent.Parent.Sfx)
local Fx = require(script.Parent.Parent.Fx)
local WallRun = require(script.Parent.WallRun)
local Scenery = require(script.Parent.Scenery)
local Hazards = require(script.Parent.Hazards)
local Pose = require(script.Parent.Pose)
local Viewmodel = require(script.Parent.Viewmodel)
local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Net = require(Shared.Net)

local Moves = {}

local player = Players.LocalPlayer
local SL = Config.Slide
local PU = Config.Punch

local slideReady = 0
local punchReady = 0
local surgeSeenAt = 0

local function parts(): (Humanoid?, BasePart?)
	local c = player.Character
	if not c then
		return nil, nil
	end
	return c:FindFirstChildOfClass("Humanoid"), c:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function canAct(): boolean
	return State.canMove() and not State.stunned() and not WallRun.isActive()
end

-- ближайшее целое стекло портала впереди не дальше reach
local function glassAhead(reach: number): BasePart?
	local track = State.track()
	if not track then
		return nil
	end
	local pp = State.progress()
	for _, t in track:GetChildren() do
		local g = t:FindFirstChild("PortalGlass")
		if g and g:IsA("BasePart") and not Scenery.isBroken(g) then
			local d = (g:GetAttribute("P") or 0) - pp
			if d > -1.5 and d < reach then
				return g
			end
		end
	end
	return nil
end

-- ветер от удара: пока кулак летит, вокруг него вперёд срываются струи воздуха,
-- а там, где рука выпрямилась, расходится кольцо ударной волны. Только у себя на экране
local windFolder: Folder? = nil
local function windFx()
	local c = player.Character
	local hand = c and c:FindFirstChild("RightHand") :: BasePart?
	local cam = workspace.CurrentCamera
	if not hand or not cam then
		return
	end
	local handPos = Viewmodel.fistPosition() or hand.Position
	if not windFolder or not windFolder.Parent then
		local f = Instance.new("Folder")
		f.Name = "TR_PunchWind"
		f.Parent = workspace
		windFolder = f
	end
	local rng = Random.new()
	-- эффекты стоят в мире, а игрок бежит: добавляем его скорость, иначе ветер «отстаёт»
	local root = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
	local vel = if root then root.AssemblyLinearVelocity else Vector3.zero
	local look = cam.CFrame.LookVector
	local right = cam.CFrame.RightVector
	local up = cam.CFrame.UpVector
	local function part(size: Vector3, cf: CFrame, transparency: number): BasePart
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = Enum.Material.Neon
		p.Color = Color3.fromRGB(235, 245, 255)
		p.Size = size
		p.CFrame = cf
		p.Transparency = transparency
		p.Parent = windFolder
		Debris:AddItem(p, 0.5)
		return p
	end
	-- струи: тонкие белые штрихи вдоль удара, обгоняют кулак и тают
	local fist = handPos + look * 0.6
	for _ = 1, 9 do
		local a = rng:NextNumber(0, math.pi * 2)
		local r = rng:NextNumber(0.35, 1.1)
		local off = right * math.cos(a) * r + up * math.sin(a) * r
		local len = rng:NextNumber(1.6, 3.2)
		local start = fist + off + look * rng:NextNumber(-0.5, 0.8)
		local p = part(Vector3.new(0.05, 0.05, len), CFrame.lookAt(start, start + look), 0.25)
		local dist = rng:NextNumber(5, 9)
		local fin = start + look * dist + off * 0.6 + vel * 0.2
		TweenService:Create(p, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			CFrame = CFrame.lookAt(fin, fin + look),
			Size = Vector3.new(0.02, 0.02, len * 1.6),
			Transparency = 1,
		}):Play()
	end
	-- кольцо ударной волны чуть впереди кулака, растёт и тает (из 10 плоских дощечек)
	task.delay(Pose.PUNCH_HIT - 0.07, function()
		local center = (Viewmodel.fistPosition() or fist) + look * 2.2
		local basis = CFrame.lookAt(center, center + look)
		for k = 0, 9 do
			local ang = k / 10 * math.pi * 2
			local seg = part(Vector3.new(0.5, 0.08, 0.08), basis * CFrame.Angles(0, 0, ang) * CFrame.new(0, 0.5, 0), 0.15)
			TweenService:Create(seg, TweenInfo.new(0.24, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				CFrame = CFrame.new(vel * 0.24) * basis * CFrame.new(0, 0, -2.5) * CFrame.Angles(0, 0, ang) * CFrame.new(0, 2.4, 0),
				Size = Vector3.new(1.6, 0.05, 0.05),
				Transparency = 1,
			}):Play()
		end
	end)
end

function Moves.slide()
	local h = parts()
	local now = os.clock()
	if not h or not canAct() or now < slideReady then
		return
	end
	if h.FloorMaterial == Enum.Material.Air then
		return
	end
	State.slideStart = now
	State.slideUntil = now + SL.Seconds
	slideReady = State.slideUntil + SL.Cooldown
	Sfx.play("Whoosh", { pitch = 0.65, volume = 0.14 })
	Fx.dip(6)
	Fx.fov(5)
end

function Moves.punch()
	local now = os.clock()
	if not State.canMove() or State.stunned() or now < punchReady then
		return
	end
	punchReady = now + PU.Cooldown
	State.punchAt = now
	Sfx.play("Whoosh", { pitch = 1.7, volume = 0.16 })
	Fx.pitch(-0.8)
	-- ветер срывается, когда рука пошла вперёд (после замаха)
	task.delay(0.07, windFx)
	-- стена или демон рядом: удар по ним (сервер запишет трюк по номеру опасности)
	local target = Hazards.target()
	Net.event("Ability"):FireServer("Punch", if target then target.index else nil)
	if target then
		Hazards.punch(target)
	end
	local glass = glassAhead(PU.PortalReach)
	if glass then
		-- кулак долетает до стекла чуть позже нажатия (по позе руки)
		task.delay(Pose.PUNCH_HIT - 0.02, function()
			if glass.Parent and not Scenery.isBroken(glass) then
				Scenery.punchShatter(glass)
				Scenery.hitStop()
				Sfx.play("Hit", { pitch = 1.35, volume = 0.18 })
				Fx.addTrauma(0.35)
				Fx.dip(4)
			end
		end)
	end
end

function Moves.surge()
	if not State.running() or State.stunned() or (player:GetAttribute("TR_Surge") or 0) <= 0 then
		return
	end
	Net.event("Ability"):FireServer("Surge")
end

local function endSlide()
	State.slideUntil = 0
end

-- Slide Jump: прыжок во время скольжения или в JumpWindow после него = +10% скорости
-- (сервер прибавляет и пишет «Slide Jump» в цепочку). Не вовремя = обычный прыжок
local lastSlidingAt = -1e9
local lastSlideJump = -1e9
local function onJumped()
	local now = os.clock()
	if not State.running() or State.stunned() then
		return
	end
	if now - lastSlidingAt > SL.JumpWindow or now - lastSlideJump < SL.JumpCooldown then
		return
	end
	lastSlideJump = now
	Net.event("Ability"):FireServer("SlideJump")
	Fx.fov(12)
	Fx.pitch(0.7)
	Fx.addTrauma(0.2)
	Sfx.play("Whoosh", { pitch = 1.4, volume = 0.22 })
	-- толчок сразу, не дожидаясь сервера: прибавка чувствуется в момент прыжка
	local h, root = parts()
	if h and root then
		local v = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = v + Vector3.new(0, 0, -h.WalkSpeed * SL.JumpBoost)
	end
end

local function hookJump(c: Model)
	local h = c:WaitForChild("Humanoid", 10) :: Humanoid?
	if h then
		h.StateChanged:Connect(function(_, new)
			if new == Enum.HumanoidStateType.Jumping then
				onJumped()
			end
		end)
	end
end

local function step()
	local h, root = parts()
	if not h or not root then
		return
	end
	local now = os.clock()
	if State.sliding() then
		lastSlidingAt = now
	end
	-- тест: атрибут TR_DevSlideHold (ставит только MCP) держит скольжение, чтобы снять кадр
	if player:GetAttribute("TR_DevSlideHold") == true and State.running() then
		if not State.sliding() then
			Moves.slide()
		end
		State.slideUntil = math.max(State.slideUntil, now + 0.3)
	end
	if player:GetAttribute("TR_DevPunchHold") == true then
		State.punchAt = now - 0.18 -- кулак в крайней точке удара
	end
	if State.sliding() then
		local airborne = h.FloorMaterial == Enum.Material.Air and now - State.slideStart > 0.12
		if not State.canMove() or State.stunned() or WallRun.isActive() or airborne then
			endSlide()
			return
		end
		local k = (now - State.slideStart) / SL.Seconds
		local want = h.WalkSpeed + SL.Push * (1 - k)
		local v = root.AssemblyLinearVelocity
		if -v.Z < want then
			root.AssemblyLinearVelocity = Vector3.new(v.X, v.Y, -want)
		end
	end
end

-- автопилот для тестов: бьёт стекло, скользит под лампами, прыгает через шкафчики, делает рывок
local function autopilot()
	if player:GetAttribute("TR_DevAuto") ~= true or not State.running() then
		return
	end
	local h, root = parts()
	local track = State.track()
	if not h or not root or not track then
		return
	end
	if glassAhead(8) or Hazards.target() then
		Moves.punch()
	end
	local pp = State.progress()
	local speed = math.max(h.WalkSpeed, 10)
	for _, t in track:GetChildren() do
		local kind = t:GetAttribute("HazKind")
		if kind and t:GetAttribute("HazT0") then
			local d = (t:GetAttribute("HazP") or 0) - pp
			if (kind == "Lamp" or kind == "Bats") and d > 0 and d < speed * 0.3 + 1.5 then
				Moves.slide()
			elseif (kind == "Locker" or kind == "Tree") and d > 0 and d < speed * 0.22 + 2.5 then
				h.Jump = true
			end
		end
	end
	if (player:GetAttribute("TR_Surge") or 0) > 0 then
		if surgeSeenAt == 0 then
			surgeSeenAt = os.clock()
		elseif os.clock() - surgeSeenAt > 1 then
			Moves.surge()
		end
	else
		surgeSeenAt = 0
	end
end

function Moves.start()
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		local k = input.KeyCode
		if k == Enum.KeyCode.C or k == Enum.KeyCode.LeftControl or k == Enum.KeyCode.ButtonB then
			Moves.slide()
		elseif
			k == Enum.KeyCode.E
			or k == Enum.KeyCode.ButtonR2
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			Moves.punch()
		elseif k == Enum.KeyCode.R or k == Enum.KeyCode.ButtonL1 then
			Moves.surge()
		end
	end)
	RunService.PreSimulation:Connect(step)
	if player.Character then
		task.spawn(hookJump, player.Character)
	end
	player.CharacterAdded:Connect(hookJump)
	-- в самом конце кадра, после стандартного управления (оно сбрасывает Jump)
	RunService:BindToRenderStep("TR_MovesAuto", Enum.RenderPriority.Last.Value + 1, autopilot)
	player:GetAttributeChangedSignal("TR_State"):Connect(function()
		endSlide()
		slideReady = 0
		punchReady = 0
	end)
end

return Moves
