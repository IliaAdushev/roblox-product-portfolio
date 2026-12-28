-- Кнопка PvP внизу по центру и экран "Тебя съел ... / Возрождение через 3".

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Lang = require(Shared.Lang)
local Net = require(Shared.Net)
local UiKit = require(script.Parent.Parent.Ui.UiKit)

local PvpClient = {}

local C = UiKit.colors
local player = Players.LocalPlayer
local ClientData

function PvpClient.init(_, controllers)
	ClientData = controllers.ClientData
end

local function deathScreen(name: string, seconds: number)
	local f = Instance.new("Frame")
	f.Size = UDim2.fromScale(1, 1)
	f.BackgroundColor3 = Color3.fromRGB(40, 0, 20)
	f.BackgroundTransparency = 0.45
	local who = UiKit.label(f, Lang.t("Eaten by %s", name), 54, Color3.fromRGB(255, 80, 80))
	who.AnchorPoint = Vector2.new(0.5, 0.5)
	who.Position = UDim2.fromScale(0.5, 0.42)
	who.Size = UDim2.fromOffset(800, 70)
	who.TextStrokeTransparency = 0
	local timer = UiKit.label(f, "", 34)
	timer.AnchorPoint = Vector2.new(0.5, 0.5)
	timer.Position = UDim2.fromScale(0.5, 0.54)
	timer.Size = UDim2.fromOffset(600, 50)
	f.Parent = UiKit.screen()
	for t = seconds, 1, -1 do
		timer.Text = Lang.t("Respawn in %d", t)
		task.wait(1)
	end
	f:Destroy()
end

function PvpClient.start()
	local btn = UiKit.button(UiKit.screen(), "", C.gray, function()
		local on = player:GetAttribute("Pvp") and not player:GetAttribute("PvpOffAt")
		ClientData.action("pvp", not on)
	end)
	btn.AnchorPoint = Vector2.new(0.5, 1)
	btn.Position = UDim2.new(0.5, 0, 1, -16)
	btn.Size = UDim2.fromOffset(190, 52)
	btn.TextSize = 24

	RunService.Heartbeat:Connect(function()
		local on = player:GetAttribute("Pvp")
		local offAt = player:GetAttribute("PvpOffAt")
		if on and offAt then
			btn.Text = "⚔️ " .. Lang.t("PvP off in %d", math.max(0, offAt - os.time()))
			btn.BackgroundColor3 = C.orange
		elseif on then
			btn.Text = "⚔️ " .. Lang.t("PvP: ON")
			btn.BackgroundColor3 = C.red
		else
			btn.Text = "🛡️ " .. Lang.t("PvP: OFF")
			btn.BackgroundColor3 = C.gray
		end
	end)

	Net.event("Fx").OnClientEvent:Connect(function(kind, a, b)
		if kind == "eatenBy" then
			deathScreen(a, b)
		end
	end)
end

return PvpClient
