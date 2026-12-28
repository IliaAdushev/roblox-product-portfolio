--!strict
-- Режим наблюдателя после смерти: пока ждёшь возрождения, камера от третьего лица летит
-- за тем, кто тебя убил. Сверху карточка: кто убил, чем, сколько у него HP и сколько урона
-- вы нанесли друг другу. Данные присылает сервер (событие "Death" в CombatFx).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Attr = require(Shared.Combat.Attr)
local Net = require(Shared.Net)

local AutoScale = require(script.Parent.AutoScale)
local UiStyle = require(script.Parent.UiStyle)

local Spectate = {}

local player = Players.LocalPlayer

-- Камера за спиной убийцы: вправо, вверх, назад (studs) и плавность (больше = быстрее догоняет).
local CAMERA_OFFSET = Vector3.new(2.5, 3.5, 10)
local CAMERA_SMOOTH = 6

type DeathInfo = {
	killer: Model?,
	name: string,
	weapon: string,
	dealt: number,
	taken: number,
}

local info: DeathInfo? = nil
local spectating = false
local cameraCF: CFrame? = nil

local gui: ScreenGui
local card: Frame
local titleText: TextLabel
local weaponText: TextLabel
local hpFill: Frame
local hpText: TextLabel
local damageText: TextLabel

local function label(parent: Instance, size: UDim2, position: UDim2, textSize: number): TextLabel
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.FontFace = UiStyle.from(Enum.Font.GothamBold)
	t.TextSize = textSize
	t.TextColor3 = Color3.new(1, 1, 1)
	t.Size = size
	t.Position = position
	t.Text = ""
	t.Parent = parent
	return t
end

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "BC_Spectate"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 8
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")
	AutoScale.attach(gui, 900, 600)

	card = Instance.new("Frame")
	card.Size = UDim2.fromOffset(440, 168)
	card.Position = UDim2.new(0.5, 0, 0, 110)
	card.AnchorPoint = Vector2.new(0.5, 0)
	card.BackgroundColor3 = Color3.fromRGB(26, 20, 16)
	card.BackgroundTransparency = 0.15
	card.Parent = gui
	corner(card, 12)

	titleText = label(card, UDim2.new(1, -20, 0, 34), UDim2.fromOffset(10, 8), 24)
	titleText.FontFace = UiStyle.from(Enum.Font.GothamBlack)
	titleText.TextScaled = true
	titleText.TextColor3 = Color3.fromRGB(255, 90, 80)
	weaponText = label(card, UDim2.new(1, -20, 0, 24), UDim2.fromOffset(10, 44), 18)
	weaponText.TextColor3 = Color3.fromRGB(255, 210, 90)

	local hpBack = Instance.new("Frame")
	hpBack.Size = UDim2.new(1, -40, 0, 22)
	hpBack.Position = UDim2.fromOffset(20, 78)
	hpBack.BackgroundColor3 = Color3.fromRGB(50, 38, 30)
	hpBack.BorderSizePixel = 0
	hpBack.Parent = card
	corner(hpBack, 6)
	hpFill = Instance.new("Frame")
	hpFill.Size = UDim2.fromScale(1, 1)
	hpFill.BackgroundColor3 = Color3.fromRGB(220, 60, 60)
	hpFill.BorderSizePixel = 0
	hpFill.Parent = hpBack
	corner(hpFill, 6)
	hpText = label(hpBack, UDim2.fromScale(1, 1), UDim2.new(), 15)
	hpText.ZIndex = 2

	damageText = label(card, UDim2.new(1, -20, 0, 50), UDim2.fromOffset(10, 108), 17)
	damageText.RichText = true
	damageText.TextWrapped = true
end

local function isDead(): boolean
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health <= 0
end

local function inGame(): boolean
	local mode = player:GetAttribute(Attr.Mode)
	return mode == "Match" or mode == "TestZone"
end

local function stopSpectating()
	if not spectating then
		return
	end
	spectating = false
	cameraCF = nil
	local camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Custom
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		camera.CameraSubject = humanoid
	end
end

local function step(dt: number)
	local dead = isDead() and inGame()
	if not dead then
		gui.Enabled = false
		stopSpectating()
		return
	end
	local camera = workspace.CurrentCamera
	local current = info
	local killer = current and current.killer
	local killerRoot = killer and killer.Parent and killer:FindFirstChild("HumanoidRootPart")
	local killerHumanoid = killer and killer:FindFirstChildOfClass("Humanoid")

	-- куда смотрим: на убийцу, а если его нет, на своё тело
	local focus: BasePart? = nil
	if killerRoot and killerRoot:IsA("BasePart") then
		focus = killerRoot
	else
		local own = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		focus = if own and own:IsA("BasePart") then own else nil
	end
	if focus then
		spectating = true
		camera.CameraType = Enum.CameraType.Scriptable
		local look = focus.CFrame.LookVector
		local flat = Vector3.new(look.X, 0, look.Z)
		flat = if flat.Magnitude > 1e-3 then flat.Unit else Vector3.new(0, 0, -1)
		local right = flat:Cross(Vector3.yAxis)
		local head = focus.Position + Vector3.new(0, 1.5, 0)
		local eye = focus.Position + right * CAMERA_OFFSET.X + Vector3.yAxis * CAMERA_OFFSET.Y - flat * CAMERA_OFFSET.Z
		-- если за спиной стена или дерево, камера встаёт перед ними, а не внутрь
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		local ignore: { Instance } = { camera }
		for _, m in { focus.Parent, player.Character } do
			if m then
				table.insert(ignore, m)
			end
		end
		params.FilterDescendantsInstances = ignore
		local hit = workspace:Raycast(head, eye - head, params)
		if hit then
			eye = hit.Position + (head - eye).Unit * 0.6
		end
		local target = CFrame.lookAt(eye, head)
		local previous = cameraCF
		cameraCF = if previous then previous:Lerp(target, math.clamp(dt * CAMERA_SMOOTH, 0, 1)) else target
		camera.CFrame = cameraCF :: CFrame
	end

	-- карточка
	gui.Enabled = current ~= nil
	if current then
		titleText.Text = `Тебя убил: {current.name}`
		weaponText.Text = `Оружие: {current.weapon}`
		if killerHumanoid and killerHumanoid.Health > 0 then
			local hp = killerHumanoid.Health
			hpFill.Size = UDim2.fromScale(math.clamp(hp / killerHumanoid.MaxHealth, 0, 1), 1)
			hpText.Text = `HP {math.ceil(hp)} / {math.ceil(killerHumanoid.MaxHealth)}`
		else
			hpFill.Size = UDim2.fromScale(0, 1)
			hpText.Text = "Погиб"
		end
		damageText.Text = `Он нанёс тебе: <font color="#FF6A5A"><b>{current.dealt}</b></font>     Ты нанёс ему: <font color="#7CE38B"><b>{current.taken}</b></font>`
	end
end

function Spectate.start()
	build()
	Net.combatFx().OnClientEvent:Connect(function(payload)
		if type(payload) == "table" and payload.k == "Death" then
			info = {
				killer = if typeof(payload.killer) == "Instance" and payload.killer:IsA("Model") then payload.killer else nil,
				name = tostring(payload.name or "?"),
				weapon = tostring(payload.weapon or "?"),
				dealt = tonumber(payload.dealt) or 0,
				taken = tonumber(payload.taken) or 0,
			}
		end
	end)
	player.CharacterAdded:Connect(function()
		info = nil
	end)
	RunService:BindToRenderStep("BC_Spectate", Enum.RenderPriority.Camera.Value + 5, step)
end

return Spectate
