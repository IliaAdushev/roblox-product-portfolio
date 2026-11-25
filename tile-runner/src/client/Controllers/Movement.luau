-- Движение в забеге:
--  * автобег (настройка): игрок сам бежит вперёд по дорожке, A/D стрейфят
--  * приземление на новую плитку: сообщаем серверу её номер (он проверит и даст скорость и стиль)
--  * автопилот для тестов в Studio (атрибут TR_DevAuto): сам бежит и прыгает у края плитки

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local State = require(script.Parent.Parent.State)
local Shared = game:GetService("ReplicatedStorage").Shared
local Net = require(Shared.Net)
local Config = require(Shared.Config)

local Movement = {}

local player = Players.LocalPlayer
local FORWARD = Vector3.new(0, 0, -1)

local lastSent = 0
local currentTile: BasePart? = nil

local function humanoid(): Humanoid?
	local c = player.Character
	return c and c:FindFirstChildOfClass("Humanoid")
end

local function hrp(): BasePart?
	local c = player.Character
	return c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function autoRunOn(): boolean
	return player:GetAttribute("TR_AutoRun") == true
		or player:GetAttribute("TR_DevAuto") == true
		or State.touchMode
end

-- плитка с номером i на своей дорожке
local function tileByIndex(i: number): BasePart?
	local track = State.track()
	return track and track:FindFirstChild("Tile" .. i) :: BasePart?
end

-- автопилот: направление к следующей плитке
local function autopilotDir(): Vector3?
	if player:GetAttribute("TR_DevAuto") ~= true then
		return nil
	end
	local root = hrp()
	local nextTile = tileByIndex(lastSent + 1)
	if not root or not nextTile then
		return nil
	end
	-- впереди пропасть со стеной: бежим вдоль края плитки у стены, дальше стена сама
	local wallSide = currentTile and currentTile:GetAttribute("WallSide")
	if wallSide then
		local wx = State.origin().X
			+ (currentTile :: BasePart):GetAttribute("WallX")
			- wallSide * 1.8
		local d = Vector3.new(wx - root.Position.X, 0, -6)
		return d.Unit
	end
	-- в воздухе: на ближний край следующей плитки, в ближайшую по ширине точку (не в центр)
	local nhalf = nextTile.Size.X / 2 - 2
	local nx = math.clamp(root.Position.X, nextTile.Position.X - nhalf, nextTile.Position.X + nhalf)
	local target = Vector3.new(nx, root.Position.Y, nextTile.Position.Z + nextTile.Size.Z / 2 - 3)
	local h = humanoid()
	local cur = currentTile
	if cur and h and h.FloorMaterial ~= Enum.Material.Air then
		-- на плитке: к переднему краю, в угол ближе к следующей плитке (она может быть сбоку)
		local half = cur.Size.X / 2 - 1.5
		local tx = math.clamp(nextTile.Position.X, cur.Position.X - half, cur.Position.X + half)
		target = Vector3.new(tx, root.Position.Y, cur.Position.Z - cur.Size.Z / 2)
		-- сталактит на этой плитке: сначала мимо него по другой половине
		if cur:GetAttribute("HazKind") == "Stalactite" then
			local o = State.origin()
			local hp = cur:GetAttribute("HazP") or 0
			local R = Config.Hazards.StalactiteRadius
			if o.Z - root.Position.Z < hp + R + 2 then
				local side = cur:GetAttribute("HazSide") or 1
				local hx = o.X + (cur:GetAttribute("HazX") or 0)
				local ax = math.clamp(hx - side * (R + 3), cur.Position.X - half, cur.Position.X + half)
				local pp = o.Z - root.Position.Z
				-- ещё на его полосе и он впереди: резко вбок до него, потом прямо мимо
				local aheadP = if math.abs(root.Position.X - hx) < R + 1.5 and pp < hp - R then hp - R - 0.5 else hp + R + 4
				target = Vector3.new(ax, root.Position.Y, o.Z - aheadP)
			end
		end
	end
	local d = (target - root.Position) * Vector3.new(1, 0, 1)
	if d.Magnitude < 0.1 then
		return FORWARD
	end
	return d.Unit
end

local function autopilotJump()
	if player:GetAttribute("TR_DevAuto") ~= true then
		return
	end
	local h = humanoid()
	local root = hrp()
	local tile = currentTile
	if not h or not root or not tile or h.FloorMaterial == Enum.Material.Air then
		return
	end
	local frontEdge = tile.Position.Z - tile.Size.Z / 2 -- бежим в сторону -Z
	local toEdge = root.Position.Z - frontEdge
	if toEdge < 1.5 + h.WalkSpeed * 0.05 then
		h.Jump = true
	end
end

-- стрейф с клавиатуры для автобега: -1 влево, 1 вправо
local function strafeInput(): number
	local x = 0
	if
		UserInputService:IsKeyDown(Enum.KeyCode.A) or UserInputService:IsKeyDown(Enum.KeyCode.Left)
	then
		x -= 1
	end
	if
		UserInputService:IsKeyDown(Enum.KeyCode.D) or UserInputService:IsKeyDown(Enum.KeyCode.Right)
	then
		x += 1
	end
	return math.clamp(x + State.touchStrafe, -1, 1)
end

-- Автобег не трогает стандартное управление Roblox (его модуль теперь скрыт):
-- после него, в самом конце кадра, задаём направление сами.
local function overrideMove()
	if not State.running() then
		return
	end
	local h = humanoid()
	if not h then
		return
	end
	-- стан: стоим, даже если держишь W
	if State.stunned() then
		h:Move(Vector3.zero, false)
		return
	end
	if not autoRunOn() then
		return
	end
	local auto = autopilotDir()
	if auto then
		h:Move(auto, false)
		autopilotJump()
		return
	end
	local cam = workspace.CurrentCamera
	local right = cam.CFrame.RightVector * Vector3.new(1, 0, 1)
	if right.Magnitude > 0.01 then
		right = right.Unit
	end
	h:Move((FORWARD + right * strafeInput()).Unit, false)
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include

local function detectLanding()
	local h = humanoid()
	local root = hrp()
	local track = State.track()
	if not h or not root or not track then
		return
	end
	if h.FloorMaterial == Enum.Material.Air then
		return
	end
	rayParams.FilterDescendantsInstances = { track }
	local hit = workspace:Raycast(root.Position, Vector3.new(0, -6, 0), rayParams)
	local part = hit and hit.Instance
	local i = part and part:GetAttribute("I")
	if typeof(i) ~= "number" then
		return
	end
	currentTile = part :: BasePart
	if i > lastSent then
		lastSent = i
		Net.event("Landed"):FireServer(i)
	end
end

function Movement.start()
	RunService:BindToRenderStep("TR_AutoRun", Enum.RenderPriority.Last.Value, overrideMove)
	player:GetAttributeChangedSignal("TR_State"):Connect(function()
		if State.get() == "countdown" then
			lastSent = 0
			currentTile = nil
		end
	end)
	RunService.Heartbeat:Connect(function()
		if not State.running() then
			return
		end
		detectLanding()
	end)
end

return Movement
