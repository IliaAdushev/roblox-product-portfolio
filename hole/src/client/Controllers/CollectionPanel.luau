-- Окно коллекции: карточки всех видов мира. Неоткрытые "???", открытые: имя, нужный размер, сколько съел.
-- Сверху прогресс "найдено X / Y" и кнопки наград за 25/50/75/100%.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Growth = require(Shared.Growth)
local Items = require(Shared.Items)
local ItemModels = require(Shared.ItemModels)
local Lang = require(Shared.Lang)
local UiKit = require(script.Parent.Parent.Ui.UiKit)

local CollectionPanel = {}

local C = UiKit.colors
local Hud, ClientData
local MILESTONES = { 25, 50, 75, 100 }
local REWARD = { [25] = 500, [50] = 2500, [75] = 10000, [100] = 50000 }

-- 3D-превью предмета в ViewportFrame
local function preview(parent: Instance, kindId: string)
	local vf = Instance.new("ViewportFrame")
	vf.BackgroundTransparency = 1
	vf.Size = UDim2.new(1, 0, 1, -38)
	vf.Ambient = Color3.fromRGB(200, 200, 210)
	vf.LightColor = Color3.new(1, 1, 1)
	vf.LightDirection = Vector3.new(-1, -2, -1)
	local m = ItemModels.template(kindId, 1):Clone()
	m:PivotTo(CFrame.new())
	m.Parent = vf
	local cf, size = m:GetBoundingBox()
	local cam = Instance.new("Camera")
	cam.FieldOfView = 30
	local r = size.Magnitude
	cam.CFrame = CFrame.lookAt(cf.Position + Vector3.new(r * 1.2, r * 1.1, r * 1.6), cf.Position)
	cam.Parent = vf
	vf.CurrentCamera = cam
	vf.Parent = parent
end

function CollectionPanel.init(_, controllers)
	Hud = controllers.Hud
	ClientData = controllers.ClientData
end

function CollectionPanel.start()
	local win, body = UiKit.window("Collection", "📖", C.blue)
	win.Size = UDim2.fromOffset(760, 500)

	local top = Instance.new("Frame")
	top.BackgroundTransparency = 1
	top.Size = UDim2.new(1, 0, 0, 44)
	top.Parent = body
	local progress = UiKit.label(top, "", 22)
	progress.TextXAlignment = Enum.TextXAlignment.Left
	progress.Size = UDim2.fromScale(0.4, 1)
	local claimBtns = {}
	for i, pct in MILESTONES do
		local b = UiKit.button(top, "", C.purple, function()
			ClientData.action("claimAlbum", pct)
		end)
		b.TextSize = 16
		b.AnchorPoint = Vector2.new(1, 0)
		b.Position = UDim2.new(1, -(4 - i) * 112, 0, 2)
		b.Size = UDim2.fromOffset(106, 40)
		claimBtns[pct] = b
	end

	local gridHolder = Instance.new("Frame")
	gridHolder.BackgroundTransparency = 1
	gridHolder.Position = UDim2.fromOffset(0, 52)
	gridHolder.Size = UDim2.new(1, 0, 1, -52)
	gridHolder.Parent = body
	local scroll = UiKit.list(gridHolder)
	scroll:FindFirstChildOfClass("UIListLayout"):Destroy()
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromOffset(132, 150)
	grid.CellPadding = UDim2.fromOffset(8, 8)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = scroll

	local cards = {}
	local world = workspace:GetAttribute("H_World") or "City"
	local kinds = Items.forWorld(world)
	for i, k in kinds do
		local card = Instance.new("Frame")
		card.LayoutOrder = i
		card.BackgroundColor3 = C.panel2
		UiKit.corner(card, 10)
		local name = UiKit.label(card, "???", 15)
		name.AnchorPoint = Vector2.new(0, 1)
		name.Position = UDim2.new(0, 4, 1, -18)
		name.Size = UDim2.new(1, -8, 0, 18)
		name.TextScaled = true
		local sub = UiKit.label(card, "", 13, C.dim)
		sub.AnchorPoint = Vector2.new(0, 1)
		sub.Position = UDim2.new(0, 4, 1, -2)
		sub.Size = UDim2.new(1, -8, 0, 16)
		local q = UiKit.label(card, "?", 60, Color3.fromRGB(90, 90, 120))
		q.Size = UDim2.new(1, 0, 1, -38)
		card.Parent = scroll
		cards[k.id] = { card = card, name = name, sub = sub, q = q, kind = k, shown = false }
	end

	local function refresh()
		local album = ClientData.get("Album") or {}
		local claims = ClientData.get("AlbumClaims") or {}
		local found = 0
		for id, c in cards do
			local n = album[id] or 0
			if n > 0 then
				found += 1
				if not c.shown then
					c.shown = true
					c.q:Destroy()
					preview(c.card, id)
				end
				c.name.Text = Items.displayName(c.kind)
				c.sub.Text = Lang.t("eaten %d", n) .. " · " .. Growth.formatReal(c.kind.size * Growth.world(workspace:GetAttribute("H_World")).scale)
			else
				c.name.Text = "???"
				c.sub.Text = Lang.t("need size %s", Growth.formatReal(c.kind.size / 0.9 * Growth.world(workspace:GetAttribute("H_World")).scale))
			end
		end
		local pct = math.floor(found / #kinds * 100)
		progress.Text = Lang.t("%d / %d found", found, #kinds) .. string.format(" (%d%%)", pct)
		local dot = false
		for _, m in MILESTONES do
			local b = claimBtns[m]
			if claims[tostring(m)] then
				b.Text = m .. "% ✓"
				b.BackgroundColor3 = C.gray
			elseif pct >= m then
				b.Text = m .. "% ✨" .. UiKit.short(REWARD[m])
				b.BackgroundColor3 = C.green
				dot = true
			else
				b.Text = m .. "% ✨" .. UiKit.short(REWARD[m])
				b.BackgroundColor3 = C.purple
			end
		end
		Hud.setDot("Collection", dot)
	end
	refresh()
	ClientData.changed:Connect(function(key)
		if key == "Album" or key == "AlbumClaims" then
			refresh()
		end
	end)

	Hud.addButton("Collection", "📖", C.blue, 30, function()
		UiKit.openWindow(win)
	end)
end

return CollectionPanel
