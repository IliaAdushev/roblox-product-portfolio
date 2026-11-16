-- Бег по стене у пропасти.
--  * в прыжке оказался рядом со стеной (Config.WallRun.Reach) и над пропастью: прилипаешь
--  * на стене бежишь вперёд со своей скоростью и медленно сползаешь, камера наклоняется от стены
--  * в конце стены маленький подскок на следующую плитку, сервер даёт «Wall Run» и ускорение
--  * пробел на стене: прыжок от стены (вверх и вбок)
-- Стены отмечены атрибутами плитки перед пропастью: WallSide, WallX, WallP0, WallP1 (координаты дорожки).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local State = require(script.Parent.Parent.State)
local Sfx = require(script.Parent.Parent.Sfx)
local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Net = require(Shared.Net)

local WallRun = {}

local player = Players.LocalPlayer
local W = Config.WallRun

type Wall = { index: number, side: number, x: number, p0: number, p1: number }

local active: Wall? = nil
local attachedAt = 0
local used: { [number]: boolean } = {}
local roll = 0

local function parts(): (Humanoid?, BasePart?)
	local c = player.Character
	if not c then
		return nil, nil
	end
	return c:FindFirstChildOfClass("Humanoid"), c:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- стена, рядом с которой сейчас игрок
local function findWall(pp: number, lx: number): Wall?
	local track = State.track()
	if not track then
		return nil
	end
	for _, t in track:GetChildren() do
		local side = t:GetAttribute("WallSide")
		if side then
			local i = t:GetAttribute("I") :: number
			local p0, p1 = t:GetAttribute("WallP0") :: number, t:GetAttribute("WallP1") :: number
			local x = t:GetAttribute("WallX") :: number
			if not used[i] and pp >= p0 and pp <= p1 - 3 then
				local dist = (x - lx) * side -- сколько до стены со стороны дороги
				if dist > -0.5 and dist < W.Reach then
					return { index = i, side = side, x = x, p0 = p0, p1 = p1 }
				end
			end
		end
	end
	return nil
end

WallRun.lastJumpOff = 0 -- когда прыгнул от стены (чтобы тот же пробел не стал двойным прыжком)

function WallRun.isActive(): boolean
	return active ~= nil
end

local function detach()
	active = nil
end

local function step()
	if not State.running() then
		if active then
			detach()
		end
		return
	end
	local h, root = parts()
	if not h or not root then
		return
	end
	local o = State.origin()
	local pp = o.Z - root.Position.Z
	local lx = root.Position.X - o.X

	if not active then
		if h.FloorMaterial ~= Enum.Material.Air or root.Position.Y < o.Y - 2 then
			return
		end
		local wall = findWall(pp, lx)
		if wall then
			active = wall
			attachedAt = os.clock()
			Sfx.play("Whoosh", { pitch = 0.8, volume = 0.35 })
		else
			return
		end
	end

	local wall = active :: Wall
	local speed = h.WalkSpeed
	-- конец стены: подскок на следующую плитку и сообщить серверу
	-- (стена заходит на следующую плитку на 3 stud: p1 - 3 = начало плитки)
	local landed = h.FloorMaterial ~= Enum.Material.Air and os.clock() - attachedAt > 0.2
	if pp >= wall.p1 - 2 or (landed and pp >= wall.p1 - 6) then
		if not landed then
			root.AssemblyLinearVelocity = Vector3.new(0, W.ExitUp, -speed)
		end
		used[wall.index] = true
		Net.event("WallRun"):FireServer(wall.index)
		detach()
		return
	end
	-- приземлился раньше пропасти (например, обратно на свою плитку): отпускаем без трюка
	if landed then
		detach()
		return
	end
	local standY = o.Y + 3
	local vy = if root.Position.Y > standY then -W.DropSpeed else (standY - root.Position.Y) * 6
	local targetX = o.X + wall.x - wall.side * 1.6
	local vx = (targetX - root.Position.X) * 8
	root.AssemblyLinearVelocity = Vector3.new(vx, vy, -speed)
end

local function jumpOff()
	local wall = active
	if not wall or os.clock() - attachedAt < 0.2 then
		return
	end
	local h, root = parts()
	if not h or not root then
		return
	end
	used[wall.index] = true
	WallRun.lastJumpOff = os.clock()
	root.AssemblyLinearVelocity = Vector3.new(-wall.side * W.JumpOffSide, W.JumpOffUp, -h.WalkSpeed)
	detach()
end

-- камера наклоняется от стены, плавно
local function cameraRoll(dt: number)
	local tilt = player:GetAttribute("TR_Set_WallTilt") ~= false -- настройка «наклон камеры»
	local target = if active and tilt then active.side * math.rad(W.CameraRoll) else 0
	roll += (target - roll) * math.min(1, dt * 10)
	if math.abs(roll) > 0.001 then
		local cam = workspace.CurrentCamera
		cam.CFrame = cam.CFrame * CFrame.Angles(0, 0, roll)
	end
end

WallRun.jumpOff = jumpOff -- для сенсорной кнопки прыжка

function WallRun.start()
	RunService.PreSimulation:Connect(step)
	RunService:BindToRenderStep("TR_WallRoll", Enum.RenderPriority.Camera.Value + 1, cameraRoll)
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.ButtonA then
			jumpOff()
		end
	end)
	player:GetAttributeChangedSignal("TR_State"):Connect(function()
		if State.get() == "countdown" then
			table.clear(used)
			detach()
		end
	end)
end

return WallRun
