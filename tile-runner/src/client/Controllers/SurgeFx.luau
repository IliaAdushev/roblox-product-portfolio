-- Рывок после портала (Surge) на экране и подсказки действий.
-- Рывок: сразу резко шире обзор и толчок камеры, вспышка размытия, ударная волна кольцом
-- от центра, края экрана светятся, цвета ярче и холоднее, линии скорости в полную силу
-- (их рисует SpeedFx), порыв ветра. Всё время рывка края мерцают, в конце плавно гаснет.
-- Подсказки снизу по центру: «PUNCH THE GLASS» перед порталом и «SURGE», пока рывок не потрачен.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local State = require(script.Parent.Parent.State)
local Ui = require(script.Parent.Parent.Ui)
local Sfx = require(script.Parent.Parent.Sfx)
local Fx = require(script.Parent.Parent.Fx)

local SurgeFx = {}

local player = Players.LocalPlayer
local CYAN = Color3.fromRGB(120, 230, 255)

local gui: Frame
local edges: { Frame } = {}
local prompt: TextLabel
local cc: ColorCorrectionEffect
local blur: BlurEffect

local function tween(o: Instance, t: number, props: { [string]: any }, style: Enum.EasingStyle?)
	local tw = TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end

local function ring(delay: number)
	task.delay(delay, function()
		local r = Ui.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(40, 40),
			BackgroundTransparency = 1,
			Parent = gui,
		})
		Ui.new("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = r })
		local st = Ui.new("UIStroke", { Color = CYAN, Thickness = 22, Transparency = 0.2, Parent = r })
		tween(r, 0.5, { Size = UDim2.fromOffset(1900, 1900) })
		tween(st, 0.5, { Thickness = 1, Transparency = 1 })
		task.delay(0.55, function()
			r:Destroy()
		end)
	end)
end

local function startSurge()
	Fx.kick(12, 1.3)
	Fx.addTrauma(0.55)
	Fx.pitch(0.9)
	Sfx.play("Whoosh", { pitch = 0.55, volume = 0.32 })
	Sfx.play("Whoosh", { pitch = 0.95, volume = 0.16 })
	blur.Size = 14
	tween(blur, 0.45, { Size = 0 })
	cc.Brightness = 0.18
	cc.Contrast = 0.3
	cc.Saturation = 0.35
	cc.TintColor = Color3.fromRGB(215, 240, 255)
	tween(cc, 0.6, { Brightness = 0.04, Contrast = 0.15, Saturation = 0.2 })
	ring(0)
	ring(0.09)
end

local function endSurge()
	tween(cc, 0.5, { Brightness = 0, Contrast = 0, Saturation = 0, TintColor = Color3.new(1, 1, 1) })
end

local function edgeFrame(anchor: Vector2, pos: UDim2, size: UDim2, rot: number)
	local f = Ui.new("Frame", {
		AnchorPoint = anchor,
		Position = pos,
		Size = size,
		BackgroundColor3 = CYAN,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Parent = gui,
	})
	-- светится у края, к центру прозрачно
	Ui.new("UIGradient", {
		Rotation = rot,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = f,
	})
	table.insert(edges, f)
end

local function glassAhead(): boolean
	local track = State.track()
	if not track then
		return false
	end
	local pp = State.progress()
	for _, t in track:GetChildren() do
		local g = t:FindFirstChild("PortalGlass")
		if g and g:IsA("BasePart") and g.Transparency < 1 then
			local d = (g:GetAttribute("P") or 0) - pp
			if d > 0 and d < 45 then
				return true
			end
		end
	end
	return false
end

local readyUntil = 0
local lastSurges = 0

function SurgeFx.start()
	gui = Ui.screen({
		Name = "TR_Surge",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 3,
		Parent = player:WaitForChild("PlayerGui"),
	})
	edgeFrame(Vector2.new(0, 0), UDim2.fromScale(0, 0), UDim2.fromScale(0.22, 1), 0)
	edgeFrame(Vector2.new(1, 0), UDim2.fromScale(1, 0), UDim2.fromScale(0.22, 1), 180)
	edgeFrame(Vector2.new(0, 0), UDim2.fromScale(0, 0), UDim2.fromScale(1, 0.2), 90)
	edgeFrame(Vector2.new(0, 1), UDim2.fromScale(0, 1), UDim2.fromScale(1, 0.2), 270)
	prompt = Ui.label({
		Name = "ActionPrompt",
		AnchorPoint = Vector2.new(0.5, 0.5),
		-- выше комбо и цепочки (они у спидометра внизу): не ложится на них
		Position = UDim2.fromScale(0.5, 0.64),
		Size = UDim2.fromOffset(560, 46),
		Text = "",
		Visible = false,
		Parent = gui,
	})
	Ui.stroke(prompt, 3)
	cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "TR_SurgeColor"
	cc.Parent = Lighting
	blur = Instance.new("BlurEffect")
	blur.Name = "TR_SurgeBlur"
	blur.Size = 0
	blur.Enabled = false -- размытие дорогое: включаем только на время рывка
	blur.Parent = Lighting

	local wasSurging = false
	RunService.RenderStepped:Connect(function()
		local now = workspace:GetServerTimeNow()
		local untilT = player:GetAttribute("TR_SurgeUntil") or 0
		local surging = State.running() and untilT > now
		if surging and not wasSurging then
			startSurge()
		elseif wasSurging and not surging then
			endSurge()
		end
		wasSurging = surging
		blur.Enabled = blur.Size > 0.2
		local glow = if surging then 0.55 + 0.15 * math.sin(os.clock() * 20) else 1
		for _, e in edges do
			e.BackgroundTransparency += (glow - e.BackgroundTransparency) * 0.25
		end
		-- подсказки. «Рывок готов» мигает 3 секунды после нового рывка, дальше их видно в углу (Hud)
		local n = player:GetAttribute("TR_Surge") or 0
		if n > lastSurges then
			readyUntil = os.clock() + 3
		end
		lastSurges = n
		local text = nil
		local touch = State.touchMode
		if State.running() and State.hints() then -- без настройки: мерцание стекла и значок R в углу
			if glassAhead() then
				text = if touch then "PUNCH THE GLASS!" else "PUNCH THE GLASS!  (Click / E)"
				prompt.TextColor3 = Color3.fromRGB(255, 230, 120)
			elseif os.clock() < readyUntil then
				local word = if n > 1 then "SURGE x" .. n .. " ready!" else "SURGE ready!"
				text = if touch then word else "R  " .. word
				prompt.TextColor3 = CYAN
			end
		end
		prompt.Visible = text ~= nil and math.floor(os.clock() * 4) % 4 ~= 0
		if text then
			prompt.Text = text
		end
	end)
end

return SurgeFx
