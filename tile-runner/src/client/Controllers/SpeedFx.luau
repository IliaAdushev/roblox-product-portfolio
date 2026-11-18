-- Ощущение скорости: на большой скорости от центра к краям экрана летят белые линии,
-- а даль слегка размывается (как в Mirror's Edge). Чем быстрее, тем сильнее.
-- Выключается вместе с настройкой «Speed effects» (TR_Set_SpeedFov).

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local State = require(script.Parent.Parent.State)
local Ui = require(script.Parent.Parent.Ui)

local SpeedFx = {}

local player = Players.LocalPlayer

local FROM_SPEED = 24 -- с этой скорости эффект начинается
local FULL_SPEED = 44 -- тут он в полную силу
local LINES = 28

type Line = { frame: Frame, angle: number, t: number, speed: number, len: number }

local lines: { Line } = {}
local root: Frame
local dof: DepthOfFieldEffect

local rng = Random.new()

local function reset(l: Line)
	l.angle = rng:NextNumber(0, math.pi * 2)
	l.t = rng:NextNumber(0, 1)
	l.speed = rng:NextNumber(2.5, 4.5)
	l.len = rng:NextNumber(90, 240)
	l.frame.Size = UDim2.fromOffset(l.len, rng:NextInteger(2, 4))
	l.frame.Rotation = math.deg(l.angle)
end

local function intensity(): number
	if not State.running() or player:GetAttribute("TR_Set_SpeedFov") == false then
		return 0
	end
	-- рывок после портала: линии в полную силу
	if (player:GetAttribute("TR_SurgeUntil") or 0) > workspace:GetServerTimeNow() then
		return 1
	end
	local speed = player:GetAttribute("TR_Speed") or 16
	return math.clamp((speed - FROM_SPEED) / (FULL_SPEED - FROM_SPEED), 0, 1)
end

function SpeedFx.start()
	root = Ui.screen({
		Name = "TR_SpeedFx",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = -1,
		Parent = player:WaitForChild("PlayerGui"),
	})
	for _ = 1, LINES do
		local f = Ui.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundColor3 = Color3.new(1, 1, 1),
			BorderSizePixel = 0,
			BackgroundTransparency = 1,
			Parent = root,
		})
		local l: Line = { frame = f, angle = 0, t = 0, speed = 3, len = 100 }
		reset(l)
		table.insert(lines, l)
	end
	dof = Instance.new("DepthOfFieldEffect")
	dof.Name = "TR_SpeedBlur"
	dof.FarIntensity = 0
	dof.NearIntensity = 0
	dof.FocusDistance = 70
	dof.InFocusRadius = 60
	dof.Enabled = false
	dof.Parent = Lighting

	local smooth = 0
	RunService.RenderStepped:Connect(function(dt)
		smooth += (intensity() - smooth) * math.min(1, dt * 4)
		local k = smooth
		root.Visible = k > 0.01
		dof.Enabled = k > 0.01
		dof.FarIntensity = k * 0.35
		if k <= 0.01 then
			return
		end
		local size = root.AbsoluteSize / (root:FindFirstChildOfClass("UIScale") :: UIScale).Scale
		local half = size / 2
		local reach = half.Magnitude
		for _, l in lines do
			l.t += dt * l.speed * (0.6 + k)
			if l.t >= 1 then
				reset(l)
				l.t = 0
			end
			-- от кольца вокруг центра (там прицел) к краям экрана
			local r = reach * (0.45 + 0.6 * l.t)
			local dir = Vector2.new(math.cos(l.angle), math.sin(l.angle))
			local p = half + dir * r
			l.frame.Position = UDim2.fromOffset(p.X, p.Y)
			-- ярче в середине пути, гаснет у края
			local fade = math.sin(l.t * math.pi)
			l.frame.BackgroundTransparency = 1 - k * 0.55 * fade
		end
	end)
end

return SpeedFx
