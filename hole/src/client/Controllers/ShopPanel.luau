-- Магазин: вкладки Скины, Следы, Пропуски, Бусты, Коды. Плюс окна Подарок (ежедневный) и Рейтинги.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Growth = require(Shared.Growth)
local Lang = require(Shared.Lang)
local Net = require(Shared.Net)
local UiKit = require(script.Parent.Parent.Ui.UiKit)

local ShopPanel = {}

local C = UiKit.colors
local player = Players.LocalPlayer
local Hud, ClientData

-- цены Robux-товаров берём с сайта Roblox (в фоне), чтобы на кнопке была настоящая цена
local prices: { [number]: number } = {}
task.spawn(function()
	local list = {}
	for _, id in Config.GamePasses do
		table.insert(list, { id, Enum.InfoType.GamePass })
	end
	for _, id in Config.Products do
		table.insert(list, { id, Enum.InfoType.Product })
	end
	for _, x in list do
		if x[1] ~= 0 then
			local ok, info = pcall(MarketplaceService.GetProductInfo, MarketplaceService, x[1], x[2])
			if ok and info and info.PriceInRobux then
				prices[x[1]] = info.PriceInRobux
			end
		end
	end
end)

function ShopPanel.init(_, controllers)
	Hud = controllers.Hud
	ClientData = controllers.ClientData
end

local function clear(f: Instance)
	for _, c in f:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
end

local function row(parent: Instance, order: number, h: number?): Frame
	local r = Instance.new("Frame")
	r.LayoutOrder = order
	r.Size = UDim2.new(1, -10, 0, h or 60)
	r.BackgroundColor3 = C.panel2
	UiKit.corner(r, 10)
	r.Parent = parent
	return r
end

local function rightButton(r: Frame, text: string, color: Color3, fn: () -> ()): TextButton
	local b = UiKit.button(r, text, color, fn)
	b.AnchorPoint = Vector2.new(1, 0.5)
	b.Position = UDim2.new(1, -10, 0.5, 0)
	b.Size = UDim2.fromOffset(170, 44)
	b.TextSize = 19
	return b
end

local function buildShop()
	local win, body = UiKit.window("Shop", "🛒", C.orange)
	win.Size = UDim2.fromOffset(760, 480)
	local tabs = Instance.new("Frame")
	tabs.BackgroundTransparency = 1
	tabs.Size = UDim2.new(0, 160, 1, 0)
	tabs.Parent = body
	local tl = Instance.new("UIListLayout")
	tl.Padding = UDim.new(0, 6)
	tl.SortOrder = Enum.SortOrder.LayoutOrder
	tl.Parent = tabs
	local content = Instance.new("Frame")
	content.BackgroundTransparency = 1
	content.Position = UDim2.fromOffset(172, 0)
	content.Size = UDim2.new(1, -172, 1, 0)
	content.Parent = body
	local list = UiKit.list(content, 6)

	local current = "Skins"
	local render

	local function skinRows(kind: string)
		local skins = ClientData.get("Skins") or { owned = { default = true }, trails = {}, rim = "default", trail = "" }
		local src = if kind == "trail" then Config.Trails else Config.Skins
		local owned = if kind == "trail" then (skins.trails or {}) else skins.owned
		local wearing = if kind == "trail" then skins.trail else skins.rim
		for i, s in src do
			local r = row(list, i)
			local sw = Instance.new("Frame")
			sw.Size = UDim2.fromOffset(40, 40)
			sw.Position = UDim2.fromOffset(10, 10)
			sw.BackgroundColor3 = s.color
			UiKit.corner(sw, 20)
			UiKit.stroke(sw, Color3.new(0, 0, 0), 3)
			sw.Parent = r
			local name = UiKit.label(r, s.name, 22)
			name.TextXAlignment = Enum.TextXAlignment.Left
			name.Position = UDim2.fromOffset(62, 0)
			name.Size = UDim2.new(1, -250, 1, 0)
			local has = s.price == 0 or owned[s.id]
			if wearing == s.id then
				rightButton(r, Lang.t("Wearing"), C.gray, function() end)
			elseif has then
				rightButton(r, Lang.t("Wear"), C.blue, function()
					ClientData.action("wearSkin", kind, s.id)
				end)
			elseif s.price > 0 then
				local ok = (player:GetAttribute("Matter") or 0) >= s.price
				rightButton(r, "✨ " .. UiKit.short(s.price), if ok then C.green else C.gray, function()
					ClientData.action("buySkin", kind, s.id)
				end)
			else
				rightButton(r, if s.price == -1 then "📖 100%" else "👑 VIP", C.gray, function() end)
			end
		end
	end

	local function robux(i: number, title: string, id: number, isPass: boolean, passName: string?)
		local r = row(list, i, 70)
		local l = UiKit.label(r, title, 22)
		l.TextXAlignment = Enum.TextXAlignment.Left
		l.Position = UDim2.fromOffset(14, 0)
		l.Size = UDim2.new(1, -220, 1, 0)
		l.TextWrapped = true
		local owned = passName ~= nil and player:GetAttribute("Pass_" .. passName) == true
		local price = if id ~= 0 then prices[id] else nil
		local text = if owned then "✅" elseif id == 0 then "⏳" elseif price then "R$ " .. price else "R$"
		rightButton(r, text, if id == 0 or owned then C.gray else C.green, function()
			if owned then
				return
			elseif id == 0 then
				Hud.banner(Lang.t("Coming soon (after publishing)"), C.gray, 3)
				return
			end
			ClientData.action("an", "Prompt")
			if isPass then
				MarketplaceService:PromptGamePassPurchase(player, id)
			else
				MarketplaceService:PromptProductPurchase(player, id)
			end
		end)
	end

	render = function()
		clear(list)
		local l = Instance.new("UIListLayout")
		l.Padding = UDim.new(0, 6)
		l.SortOrder = Enum.SortOrder.LayoutOrder
		l.Parent = list
		if current == "Skins" then
			skinRows("rim")
		elseif current == "Trails" then
			skinRows("trail")
		elseif current == "Passes" then
			local G = Config.GamePasses
			robux(1, "🎁 " .. Lang.t("Starter Pack: Matter, Sparks trail, growth boost"), G.Starter, true, "Starter")
			robux(2, "💜 " .. Lang.t("x2 Matter forever"), G.x2Matter, true, "x2Matter")
			robux(3, "🧲 " .. Lang.t("Magnet: pulls small items in"), G.Magnet, true, "Magnet")
			robux(4, "👑 " .. Lang.t("VIP: +15% Matter, rainbow rim"), G.VIP, true, "VIP")
		elseif current == "Boosts" then
			local P = Config.Products
			robux(1, "🚀 " .. Lang.t("Growth x2 for 15 min"), P.boost15, false)
			robux(2, "🚀 " .. Lang.t("Growth x2 for 1 hour"), P.boost60, false)
			robux(3, "⚡ " .. Lang.t("Instant grow"), P.instantGrow, false)
			robux(4, "✨ " .. Lang.t("Matter pack") .. " 2K", P.matterS, false)
			robux(5, "✨ " .. Lang.t("Matter pack") .. " 10K", P.matterM, false)
			robux(6, "✨ " .. Lang.t("Matter pack") .. " 40K", P.matterL, false)
		elseif current == "Codes" then
			local r = row(list, 1, 70)
			local box = Instance.new("TextBox")
			box.PlaceholderText = Lang.t("Enter code")
			box.Text = ""
			box.Font = UiKit.FONT
			box.TextSize = 24
			box.TextColor3 = Color3.new(1, 1, 1)
			box.BackgroundColor3 = C.panel
			box.Position = UDim2.fromOffset(10, 12)
			box.Size = UDim2.new(1, -210, 0, 46)
			UiKit.corner(box, 8)
			box.Parent = r
			rightButton(r, Lang.t("Redeem"), C.green, function()
				ClientData.action("redeem", box.Text)
			end)
		end
	end

	for i, name in { "Skins", "Trails", "Passes", "Boosts", "Codes" } do
		local b = UiKit.button(tabs, Lang.t(name), C.panel2, function()
			current = name
			render()
			if name == "Passes" or name == "Boosts" then
				ClientData.action("an", "RobuxTab")
			end
		end)
		b.LayoutOrder = i
		b.Size = UDim2.new(1, 0, 0, 46)
	end
	render()
	ClientData.changed:Connect(function(key)
		if key == "Skins" and win.Visible then
			render()
		end
	end)
	player:GetAttributeChangedSignal("Matter"):Connect(function()
		if win.Visible and (current == "Skins" or current == "Trails") then
			render()
		end
	end)
	Net.event("Fx").OnClientEvent:Connect(function(kind, ok)
		if kind == "bought" then
			Hud.banner(Lang.t("Thanks for your purchase!"), C.green, 3)
			if win.Visible then
				render()
			end
		elseif kind == "code" then
			Hud.banner(Lang.t(if ok then "Code accepted!" else "Wrong or used code"), if ok then C.green else C.red, 3)
		end
	end)
	Hud.addButton("Shop", "🛒", C.orange, 20, function()
		ClientData.action("an", "Open")
		render()
		UiKit.openWindow(win)
	end)
end

-- подарки за время в игре подряд: 8 ячеек, у каждой таймер, потом кнопка "Забрать"
local function buildGift()
	local win, body = UiKit.window("Gifts", "🎁", C.red)
	win.Size = UDim2.fromOffset(660, 420)
	local cells = {}
	for i, g in Config.PlayGifts do
		local col, rowN = (i - 1) % 4, math.floor((i - 1) / 4)
		local c = Instance.new("Frame")
		c.Size = UDim2.fromOffset(150, 160)
		c.Position = UDim2.fromOffset(col * 160, rowN * 170)
		c.BackgroundColor3 = C.panel2
		UiKit.corner(c, 12)
		local icon = UiKit.label(c, if g.boost then "🚀" else "🎁", 34)
		icon.Size = UDim2.new(1, 0, 0, 44)
		icon.Position = UDim2.fromOffset(0, 4)
		local r = UiKit.label(c, "✨ " .. UiKit.short(g.matter) .. (if g.boost then "\n🚀 " .. math.floor(g.boost / 60) .. " min" else ""), 20, C.yellow)
		r.Position = UDim2.fromOffset(0, 48)
		r.Size = UDim2.new(1, 0, 0, 50)
		local btn = UiKit.button(c, "", C.gray, function()
			ClientData.action("claimPlay", i)
		end)
		btn.AnchorPoint = Vector2.new(0.5, 1)
		btn.Position = UDim2.new(0.5, 0, 1, -8)
		btn.Size = UDim2.new(1, -16, 0, 44)
		btn.TextSize = 22
		c.Parent = body
		cells[i] = { frame = c, btn = btn }
	end

	local function claimed(i: number): boolean
		local s = player:GetAttribute("PlayClaims") or ""
		return string.find("," .. s .. ",", "," .. i .. ",", 1, true) ~= nil
	end
	local function refresh()
		local joined = player:GetAttribute("JoinedAt")
		local played = if joined then workspace:GetServerTimeNow() - joined else 0
		local any = false
		local nextLeft = math.huge
		for i, g in Config.PlayGifts do
			local cell = cells[i]
			local left = g.min * 60 - played
			if not claimed(i) and left > 0 then
				nextLeft = math.min(nextLeft, left)
			end
			if claimed(i) then
				cell.btn.Text = "✅"
				cell.btn.BackgroundColor3 = C.gray
				cell.frame.BackgroundColor3 = C.green
			elseif left <= 0 then
				any = true
				cell.btn.Text = Lang.t("Claim")
				cell.btn.BackgroundColor3 = C.green
				cell.frame.BackgroundColor3 = C.yellow
			else
				local m = math.floor(left / 60)
				cell.btn.Text = string.format("%02d:%02d", m, math.floor(left % 60))
				cell.btn.BackgroundColor3 = C.gray
				cell.frame.BackgroundColor3 = C.panel2
			end
		end
		Hud.setDot("Gift", any)
		-- под кнопкой видно, сколько до следующего подарка: есть ради чего остаться
		if any then
			Hud.setCaption("Gift", string.lower(Lang.t("Claim")) .. "!")
		elseif nextLeft < math.huge then
			Hud.setCaption("Gift", string.format("%d:%02d", nextLeft // 60, math.floor(nextLeft % 60)))
		else
			Hud.setCaption("Gift", nil)
		end
	end
	task.spawn(function()
		while true do
			refresh()
			task.wait(1)
		end
	end)
	Hud.addButton("Gift", "🎁", C.red, 10, function()
		refresh()
		UiKit.openWindow(win)
	end)
end

local function buildBoards()
	local win, body = UiKit.window("Boards", "📊", C.yellow)
	win.Size = UDim2.fromOffset(700, 480)
	local tabs = Instance.new("Frame")
	tabs.BackgroundTransparency = 1
	tabs.Size = UDim2.new(1, 0, 0, 44)
	tabs.Parent = body
	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.Position = UDim2.fromOffset(0, 52)
	holder.Size = UDim2.new(1, 0, 1, -52)
	holder.Parent = body
	local list = UiKit.list(holder, 4)
	local current = "biggest"
	local TITLES = { biggest = "Biggest ever", singularity = "Most Singularities", collection = "Most kinds eaten" }
	local function render()
		for _, c in list:GetChildren() do
			if c:IsA("Frame") then
				c:Destroy()
			end
		end
		local data = ClientData.get("Boards") or {}
		for i, e in data[current] or {} do
			local r = row(list, i, 40)
			local value = e[2]
			if current == "biggest" then
				value = Growth.formatReal(10 ^ ((e[2] - 3000) / 1000))
			end
			local l = UiKit.label(r, string.format("#%d   %s", i, e[1]), 20, if i <= 3 then C.yellow else Color3.new(1, 1, 1))
			l.TextXAlignment = Enum.TextXAlignment.Left
			l.Position = UDim2.fromOffset(12, 0)
			l.Size = UDim2.fromScale(0.7, 1)
			local v = UiKit.label(r, tostring(value), 20)
			v.TextXAlignment = Enum.TextXAlignment.Right
			v.Position = UDim2.fromScale(0.7, 0)
			v.Size = UDim2.new(0.3, -12, 1, 0)
		end
	end
	local x = 0
	for _, key in { "biggest", "singularity", "collection" } do
		local b = UiKit.button(tabs, Lang.t(TITLES[key]), C.panel2, function()
			current = key
			render()
		end)
		b.Position = UDim2.fromOffset(x, 0)
		b.Size = UDim2.fromOffset(216, 40)
		b.TextSize = 17
		x += 222
	end
	ClientData.changed:Connect(function(key)
		if key == "Boards" then
			render()
		end
	end)
	Hud.addButton("Boards", "📊", C.yellow, 60, function()
		render()
		UiKit.openWindow(win)
	end)
end

function ShopPanel.start()
	buildShop()
	buildGift()
	buildBoards()
end

return ShopPanel
