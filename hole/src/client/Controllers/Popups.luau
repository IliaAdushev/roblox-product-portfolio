-- Всплывающие "+0.19" над дырой и большая надпись нового уровня.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Growth = require(Shared.Growth)
local Items = require(Shared.Items)
local Lang = require(Shared.Lang)
local Net = require(Shared.Net)

local Popups = {}

local Hole, View, EatController
local player = Players.LocalPlayer
local gui: ScreenGui

local COLORS = {
	Color3.fromRGB(255, 120, 120),
	Color3.fromRGB(255, 190, 90),
	Color3.fromRGB(255, 240, 110),
	Color3.fromRGB(140, 240, 130),
	Color3.fromRGB(120, 210, 255),
	Color3.fromRGB(200, 150, 255),
}

type Float = { label: TextLabel, t: number, ox: number, oy: number }
local floats: { Float } = {}
local acc, accT = 0, 0

local function holeScreen(): Vector2
	local p = Hole.pos
	local v = workspace.CurrentCamera:WorldToViewportPoint(View.toRender(p.X, Config.GroundY, p.Y))
	return Vector2.new(v.X, v.Y)
end

local function floatText(text: string, color: Color3, big: boolean)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.FredokaOne
	l.Text = text
	l.TextColor3 = color
	l.TextStrokeTransparency = 0.2
	l.TextStrokeColor3 = Color3.fromRGB(40, 20, 60)
	l.TextSize = if big then 34 else 26
	l.Size = UDim2.fromOffset(if big then 420 else 160, 40)
	l.AnchorPoint = Vector2.new(0.5, 0.5)
	l.Parent = gui
	table.insert(floats, { label = l, t = 0, ox = math.random(-70, 70), oy = math.random(-30, 10) })
end

-- кто что открыл на уровне: виды, которые раньше не влезали, а теперь влезают
local function newKinds(fromSize: number, toSize: number): string
	local names = {}
	for _, k in Items.forWorld(workspace:GetAttribute("H_World") or "City") do
		if k.size > fromSize * Config.EatFit and k.size <= toSize * Config.EatFit then
			table.insert(names, Items.displayName(k))
		end
	end
	if #names > 3 then
		names = { names[#names - 2], names[#names - 1], names[#names] }
	end
	return table.concat(names, ", ")
end

local function levelBanner(lv: number, fromSize: number, toSize: number)
	local frame = Instance.new("Frame")
	frame.BackgroundTransparency = 1
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.26)
	frame.Size = UDim2.fromOffset(700, 110)
	frame.Parent = gui
	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.FredokaOne
	title.TextScaled = true
	title.Size = UDim2.fromScale(1, 0.6)
	title.Text = Lang.t("Level %d!", lv)
	title.TextColor3 = Color3.fromRGB(190, 120, 255)
	title.TextStrokeTransparency = 0
	title.TextStrokeColor3 = Color3.fromRGB(255, 255, 255)
	title.Parent = frame
	local kinds = newKinds(fromSize, toSize)
	if kinds ~= "" then
		local sub = title:Clone()
		sub.Size = UDim2.fromScale(1, 0.32)
		sub.Position = UDim2.fromScale(0, 0.64)
		sub.TextColor3 = Color3.new(1, 1, 1)
		sub.TextStrokeColor3 = Color3.fromRGB(60, 30, 90)
		sub.Text = Lang.t("Now you can eat: %s", kinds)
		sub.Parent = frame
	end
	local scale = Instance.new("UIScale")
	scale.Scale = 0.3
	scale.Parent = frame
	TweenService:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	task.delay(2.4, function()
		TweenService:Create(scale, TweenInfo.new(0.3), { Scale = 0 }):Play()
		task.wait(0.3)
		frame:Destroy()
	end)
end

function Popups.init(_, controllers)
	Hole = controllers.HoleController
	View = controllers.View
	EatController = controllers.EatController
end

function Popups.start()
	gui = Instance.new("ScreenGui")
	gui.Name = "Popups"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 5
	gui.Parent = player:WaitForChild("PlayerGui")

	Net.event("Fx").OnClientEvent:Connect(function(kind, a, b)
		if kind == "newKind" then
			local k = Items.byId[a]
			if k then
				floatText("NEW! " .. Items.displayName(k) .. "  ✨" .. b, Color3.fromRGB(255, 230, 90), true)
			end
		elseif kind == "reward" then
			floatText("✨ +" .. a, Color3.fromRGB(255, 230, 90), true)
		end
	end)

	EatController.ate.Event:Connect(function(_, itemSize)
		-- прибавка в настоящих единицах (мм, см, м...)
		local size = Hole.size()
		local scale = Growth.world(workspace:GetAttribute("H_World")).scale
		local after = Growth.grow(size, itemSize, player:GetAttribute("GrowthMult") or 1)
		acc += Growth.realMeters(after * scale) - Growth.realMeters(size * scale)
	end)

	local lastSize = Hole.size()
	local lastLevel = Growth.level(lastSize)
	player:GetAttributeChangedSignal("HoleSize"):Connect(function()
		local size = Hole.size()
		local lv = Growth.level(size)
		if lv > lastLevel then
			levelBanner(lv, lastSize, size)
		end
		lastLevel = lv
		lastSize = size
	end)

	RunService.RenderStepped:Connect(function(dt)
		accT += dt
		if accT > 0.22 and acc > 0 then
			accT = 0
			local scale = Growth.world(workspace:GetAttribute("H_World")).scale
			local big = acc > Growth.realMeters(Hole.size() * scale) * 0.03
			local n, u = Growth.realParts(acc)
			floatText("+" .. n .. " " .. u, COLORS[math.random(1, #COLORS)], big)
			acc = 0
		end
		local base = holeScreen()
		for i = #floats, 1, -1 do
			local f = floats[i]
			f.t += dt
			local a = f.t / 1.1
			f.label.Position = UDim2.fromOffset(base.X + f.ox, base.Y - 40 + f.oy - a * 70)
			f.label.TextTransparency = math.max(0, (a - 0.6) / 0.4)
			f.label.TextStrokeTransparency = 0.2 + 0.8 * math.max(0, (a - 0.6) / 0.4)
			if a >= 1 then
				f.label:Destroy()
				table.remove(floats, i)
			end
		end
	end)
end

return Popups
