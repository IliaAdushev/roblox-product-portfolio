-- Окно апгрейдов: рост, скорость, притяжение, удача. Цена в Материи.

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Lang = require(Shared.Lang)
local UiKit = require(script.Parent.Parent.Ui.UiKit)

local UpgradesPanel = {}

local player = Players.LocalPlayer
local C = UiKit.colors
local Hud, ClientData

local INFO = {
	growth = { "Growth", "grow faster", "🌱", "%" },
	speed = { "Speed", "move faster", "💨", "%" },
	magnet = { "Magnet", "pull small things from further", "🧲", "%" },
	luck = { "Luck", "golden items more often", "🍀", "%" },
}

local function cost(name: string, lv: number): number
	local u = Config.Upgrades[name]
	return math.floor(u.cost * Config.UpgradeCostGrowth ^ lv + 0.5)
end

function UpgradesPanel.init(_, controllers)
	Hud = controllers.Hud
	ClientData = controllers.ClientData
end

function UpgradesPanel.start()
	local win, body = UiKit.window("Upgrades", "⬆️", C.green)
	local hint = UiKit.label(body, Lang.t("Spend Matter to grow faster. Collapsing keeps upgrades and Matter."), 18, C.dim)
	hint.Size = UDim2.new(1, 0, 0, 24)
	hint.TextXAlignment = Enum.TextXAlignment.Left
	local listHolder = Instance.new("Frame")
	listHolder.BackgroundTransparency = 1
	listHolder.Position = UDim2.fromOffset(0, 30)
	listHolder.Size = UDim2.new(1, 0, 1, -30)
	listHolder.Parent = body
	local list = UiKit.list(listHolder, 8)

	local rows = {}
	local names = {}
	for name in Config.Upgrades do
		table.insert(names, name)
	end
	table.sort(names, function(a, b)
		return Config.Upgrades[a].order < Config.Upgrades[b].order
	end)
	for i, name in names do
		local info = INFO[name]
		local row = Instance.new("Frame")
		row.LayoutOrder = i
		row.Size = UDim2.new(1, -10, 0, 74)
		row.BackgroundColor3 = C.panel2
		UiKit.corner(row, 12)
		local icon = UiKit.label(row, info[3], 34)
		icon.Size = UDim2.fromOffset(60, 74)
		local title = UiKit.label(row, "", 24)
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.Position = UDim2.fromOffset(64, 8)
		title.Size = UDim2.new(1, -260, 0, 30)
		local desc = UiKit.label(row, "", 17, Color3.fromRGB(140, 240, 140))
		desc.TextXAlignment = Enum.TextXAlignment.Left
		desc.Position = UDim2.fromOffset(64, 40)
		desc.Size = UDim2.new(1, -260, 0, 24)
		local btn = UiKit.button(row, "", C.green, function()
			ClientData.action("upgrade", name)
		end)
		btn.AnchorPoint = Vector2.new(1, 0.5)
		btn.Position = UDim2.new(1, -12, 0.5, 0)
		btn.Size = UDim2.fromOffset(170, 52)
		row.Parent = list
		rows[name] = { title = title, desc = desc, btn = btn }
	end

	local function refresh()
		local matter = player:GetAttribute("Matter") or 0
		local canAny = false
		for name, r in rows do
			local u = Config.Upgrades[name]
			local lv = player:GetAttribute("Upg_" .. name) or 0
			local info = INFO[name]
			r.title.Text = string.format("%s  %s %d/%d", Lang.t(info[1]), Lang.t("Level"), lv, u.max)
			r.desc.Text = string.format("+%d%% → +%d%%  %s", math.floor(lv * u.step * 100 + 0.5), math.floor((lv + 1) * u.step * 100 + 0.5), Lang.t(info[2]))
			if lv >= u.max then
				r.btn.Text = Lang.t("Max")
				r.btn.BackgroundColor3 = C.gray
			else
				local c = cost(name, lv)
				r.btn.Text = "✨ " .. UiKit.short(c)
				local ok = matter >= c
				r.btn.BackgroundColor3 = if ok then C.green else C.gray
				canAny = canAny or ok
			end
		end
		Hud.setDot("Upgrades", canAny)
	end
	refresh()
	player:GetAttributeChangedSignal("Matter"):Connect(refresh)
	for name in Config.Upgrades do
		player:GetAttributeChangedSignal("Upg_" .. name):Connect(refresh)
	end

	Hud.addButton("Upgrades", "⬆️", C.green, 50, function()
		UiKit.openWindow(win)
	end)
end

return UpgradesPanel
