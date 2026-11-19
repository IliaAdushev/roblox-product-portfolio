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
local UserInputService = game:GetService("UserInputService")

local State = require(script.Parent.Parent.State)
local Sfx = require(script.Parent.Parent.Sfx)
local Fx = require(script.Parent.Parent.Fx)
local WallRun = require(script.Parent.WallRun)
local Scenery = require(script.Parent.Scenery)
local Hazards = require(script.Parent.Hazards)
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
	return State.running() and not State.stunned() and not WallRun.isActive()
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
	if not State.running() or State.stunned() or now < punchReady then
		return
	end
	punchReady = now + PU.Cooldown
	State.punchAt = now
	Sfx.play("Whoosh", { pitch = 1.7, volume = 0.1 })
	Fx.pitch(-0.8)
	-- стена или демон рядом: удар по ним (сервер запишет трюк по номеру опасности)
	local target = Hazards.target()
	Net.event("Ability"):FireServer("Punch", if target then target.index else nil)
	if target then
		Hazards.punch(target)
	end
	local glass = glassAhead(PU.PortalReach)
	if glass then
		-- кулак долетает до стекла чуть позже нажатия (по позе руки)
		task.delay(0.09, function()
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

local function step()
	local h, root = parts()
	if not h or not root then
		return
	end
	local now = os.clock()
	if State.sliding() then
		local airborne = h.FloorMaterial == Enum.Material.Air and now - State.slideStart > 0.12
		if not State.running() or State.stunned() or WallRun.isActive() or airborne then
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
			if kind == "Lamp" and d > 0 and d < speed * 0.3 + 1.5 then
				Moves.slide()
			elseif kind == "Locker" and d > 0 and d < speed * 0.22 + 2.5 then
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
	-- в самом конце кадра, после стандартного управления (оно сбрасывает Jump)
	RunService:BindToRenderStep("TR_MovesAuto", Enum.RenderPriority.Last.Value + 1, autopilot)
	player:GetAttributeChangedSignal("TR_State"):Connect(function()
		endSlide()
		slideReady = 0
		punchReady = 0
	end)
end

return Moves
