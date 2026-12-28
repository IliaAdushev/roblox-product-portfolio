-- Конец мира: экран "Ты съел весь Город!" с кнопками "В следующий мир" и (с Региона) "Схлопнуться".
-- Переход: вспышка, мир перестраивается, надпись с названием нового мира.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Growth = require(Shared.Growth)
local Lang = require(Shared.Lang)
local Net = require(Shared.Net)
local WorldGen = require(Shared.WorldGen)
local UiKit = require(script.Parent.Parent.Ui.UiKit)

local WorldTravel = {}

local C = UiKit.colors
local player = Players.LocalPlayer
local Hole, WorldRenderer, ClientData, Hud

local WORLD_RU = {
	City = "Город",
	Region = "Регион",
	Continent = "Континент",
	Planet = "Планета",
	SolarSystem = "Солнечная система",
	Galaxy = "Галактика",
	Universe = "Вселенная",
}

function WorldTravel.worldName(id: string): string
	if Lang.ru() then
		return WORLD_RU[id] or id
	end
	return Growth.world(id).name
end

local panel: Frame
local collapseBtn: TextButton
local title: TextLabel

local function flash(color: Color3)
	local f = Instance.new("Frame")
	f.Size = UDim2.fromScale(1, 1)
	f.BackgroundColor3 = color
	f.BackgroundTransparency = 1
	f.ZIndex = 50
	f.Parent = UiKit.screen()
	TweenService:Create(f, TweenInfo.new(0.35), { BackgroundTransparency = 0 }):Play()
	task.delay(0.9, function()
		TweenService:Create(f, TweenInfo.new(0.7), { BackgroundTransparency = 1 }):Play()
		task.wait(0.7)
		f:Destroy()
	end)
end

local function showDone(worldId: string)
	title.Text = Lang.t("You ate the whole %s!", WorldTravel.worldName(worldId))
	local reward = Config.CollapseReward[worldId]
	collapseBtn.Visible = reward ~= nil
	if reward then
		collapseBtn.Text = "💫 " .. Lang.t("Collapse") .. "  ★+" .. reward
	end
	panel.Visible = true
end

function WorldTravel.init(_, controllers)
	Hole = controllers.HoleController
	WorldRenderer = controllers.WorldRenderer
	ClientData = controllers.ClientData
	Hud = controllers.Hud
end

function WorldTravel.start()
	panel = Instance.new("Frame")
	panel.Visible = false
	panel.AnchorPoint = Vector2.new(0.5, 0)
	panel.Position = UDim2.new(0.5, 0, 0, 120)
	panel.Size = UDim2.fromOffset(560, 170)
	panel.BackgroundColor3 = C.panel
	UiKit.corner(panel, 16)
	UiKit.stroke(panel, C.yellow, 4)
	title = UiKit.label(panel, "", 30, C.yellow)
	title.Size = UDim2.new(1, -20, 0, 60)
	title.Position = UDim2.fromOffset(10, 8)
	title.TextWrapped = true
	local nextBtn = UiKit.button(panel, "🚀 " .. Lang.t("Next world"), C.green, function()
		panel.Visible = false
		ClientData.action("nextWorld")
	end)
	nextBtn.Position = UDim2.fromOffset(20, 90)
	nextBtn.Size = UDim2.fromOffset(250, 60)
	collapseBtn = UiKit.button(panel, "", C.purple, function()
		panel.Visible = false
		ClientData.action("collapse")
	end)
	collapseBtn.Position = UDim2.fromOffset(290, 90)
	collapseBtn.Size = UDim2.fromOffset(250, 60)
	panel.Parent = UiKit.screen()

	Net.event("Fx").OnClientEvent:Connect(function(kind, a, _b)
		if kind == "worldDone" then
			showDone(a)
		elseif kind == "worldLoaded" then
			panel.Visible = false
			flash(Color3.new(1, 1, 1))
			task.wait(0.35)
			WorldRenderer.reload(a)
			Hole.pos = WorldGen.get(a).spawn
			Hud.banner("🌍 " .. WorldTravel.worldName(a), C.blue, 4)
		elseif kind == "collapsed" then
			flash(Color3.fromRGB(120, 60, 200))
			Hud.banner("💫 ★ +" .. a, C.purple, 4)
		end
	end)

	-- кнопка остаётся доступной, если панель закрыли
	player:GetAttributeChangedSignal("WorldDone"):Connect(function()
		if not player:GetAttribute("WorldDone") then
			panel.Visible = false
		end
	end)
end

return WorldTravel
