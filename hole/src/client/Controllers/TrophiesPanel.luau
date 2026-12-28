-- Трофеи: окно со списком (надеть / снять / замок / продать) и приём событий редкостей:
-- набор золотых id своей группы, легендарный предмет (стрелка на экране), полученный трофей.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Items = require(Shared.Items)
local Lang = require(Shared.Lang)
local Net = require(Shared.Net)
local UiKit = require(script.Parent.Parent.Ui.UiKit)

local TrophiesPanel = {}

local C = UiKit.colors
local Hud, ClientData, WorldRenderer

function TrophiesPanel.init(_, controllers)
	Hud = controllers.Hud
	ClientData = controllers.ClientData
	WorldRenderer = controllers.WorldRenderer
end

local function statName(stat: string): string
	return Lang.t(if stat == "TrophyGrowth" then "growth" else "speed")
end

function TrophiesPanel.start()
	local win, body = UiKit.window("Trophies", "🏆", C.purple)
	local head = UiKit.label(body, "", 20, C.dim)
	head.Size = UDim2.new(1, 0, 0, 26)
	head.TextXAlignment = Enum.TextXAlignment.Left
	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.Position = UDim2.fromOffset(0, 34)
	holder.Size = UDim2.new(1, 0, 1, -34)
	holder.Parent = body
	local list = UiKit.list(holder, 6)

	local function refresh()
		local trophies = ClientData.get("Trophies") or {}
		local worn = 0
		for _, t in trophies do
			if t.equipped then
				worn += 1
			end
		end
		head.Text = Lang.t("Golden items give trophies. Wear up to %d.", Config.TrophySlots)
			.. "   "
			.. Lang.t("Equipped %d / %d", worn, Config.TrophySlots)
		for _, c in list:GetChildren() do
			if c:IsA("Frame") then
				c:Destroy()
			end
		end
		table.sort(trophies, function(a, b)
			if a.equipped ~= b.equipped then
				return a.equipped
			end
			return a.bonus > b.bonus
		end)
		for i, t in trophies do
			local kind = Items.byId[t.kind]
			local row = Instance.new("Frame")
			row.LayoutOrder = i
			row.Size = UDim2.new(1, -10, 0, 60)
			row.BackgroundColor3 = if t.legendary then Color3.fromRGB(90, 70, 20) else C.panel2
			UiKit.corner(row, 10)
			local name = UiKit.label(row, (if t.legendary then "👑 " else "⭐ ") .. "Golden " .. (if kind then Items.displayName(kind) else t.kind), 21, C.yellow)
			if Lang.ru() then
				name.Text = (if t.legendary then "👑 " else "⭐ ") .. "Золотой " .. (if kind then Items.displayName(kind) else t.kind)
			end
			name.TextXAlignment = Enum.TextXAlignment.Left
			name.Position = UDim2.fromOffset(12, 4)
			name.Size = UDim2.new(1, -380, 0, 28)
			local bonus = UiKit.label(row, string.format("+%.1f%% %s", t.bonus * 100, statName(t.stat)), 17, Color3.fromRGB(140, 240, 140))
			bonus.TextXAlignment = Enum.TextXAlignment.Left
			bonus.Position = UDim2.fromOffset(12, 32)
			bonus.Size = UDim2.new(1, -380, 0, 22)
			local x = -10
			local function btn(text: string, color: Color3, w: number, op: string)
				local b = UiKit.button(row, text, color, function()
					ClientData.action("trophy", t.uid, op)
				end)
				b.AnchorPoint = Vector2.new(1, 0.5)
				b.Position = UDim2.new(1, x, 0.5, 0)
				b.Size = UDim2.fromOffset(w, 42)
				b.TextSize = 18
				x -= w + 6
			end
			btn(Lang.t(if t.equipped then "Unequip" else "Equip"), if t.equipped then C.gray else C.blue, 120, if t.equipped then "unequip" else "equip")
			if not t.equipped and not t.locked then
				btn(Lang.t("Sell"), C.pink, 100, "sell")
			end
			btn(if t.locked then "🔒" else "🔓", C.gray, 50, "lock")
			row.Parent = list
		end
	end
	refresh()
	ClientData.changed:Connect(function(key)
		if key == "Trophies" then
			refresh()
		end
	end)

	Net.event("Fx").OnClientEvent:Connect(function(kind, a, b, c)
		if kind == "golden" then
			local set = {}
			for _, id in a do
				set[id] = true
			end
			WorldRenderer.golden = set
			WorldRenderer.legendary = b
			if b then
				local it = WorldRenderer.item(b)
				local k = it and Items.list[it.k]
				if it and k then
					Hud.targets.legendary = { pos = Vector2.new(it.x, it.z), color = C.yellow, label = "👑 " .. Items.displayName(k) }
				end
			else
				Hud.targets.legendary = nil
			end
		elseif kind == "trophy" then
			local k = Items.byId[a]
			Hud.banner("🏆 " .. Lang.t("Trophy: %s +%d%% %s", if k then Items.displayName(k) else a, math.floor(c * 100 + 0.5), statName(b)), C.purple, 4)
			Hud.setDot("Trophies", true)
		end
	end)

	Hud.addButton("Trophies", "🏆", C.purple, 40, function()
		Hud.setDot("Trophies", false)
		UiKit.openWindow(win)
	end)
end

return TrophiesPanel
