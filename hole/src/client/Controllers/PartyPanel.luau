-- Пати: окно со списком игроков сервера (кнопка "Позвать"), участники, "Выйти из пати".
-- Всплывающее приглашение с "Принять / Отказаться". При смене группы сервер присылает
-- полный список съеденного ("sync"), прячем эти предметы.

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Lang = require(Shared.Lang)
local Net = require(Shared.Net)
local UiKit = require(script.Parent.Parent.Ui.UiKit)

local PartyPanel = {}

local C = UiKit.colors
local player = Players.LocalPlayer
local WorldRenderer

function PartyPanel.init(_, controllers)
	WorldRenderer = controllers.WorldRenderer
end

local function invitePopup(fromId: number)
	local from = Players:GetPlayerByUserId(fromId)
	if not from then
		return
	end
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0)
	f.Position = UDim2.new(0.5, 0, 0, 130)
	f.Size = UDim2.fromOffset(460, 120)
	f.BackgroundColor3 = C.panel
	UiKit.corner(f, 14)
	UiKit.stroke(f, C.green, 4)
	local l = UiKit.label(f, "👥 " .. Lang.t("%s invites you to a party", from.DisplayName), 22)
	l.Size = UDim2.new(1, -20, 0, 50)
	l.Position = UDim2.fromOffset(10, 6)
	l.TextWrapped = true
	local remote = Net.event("Party")
	local yes = UiKit.button(f, Lang.t("Accept"), C.green, function()
		remote:FireServer("accept", fromId)
		f:Destroy()
	end)
	yes.Position = UDim2.fromOffset(20, 62)
	yes.Size = UDim2.fromOffset(200, 46)
	local no = UiKit.button(f, Lang.t("Decline"), C.gray, function()
		f:Destroy()
	end)
	no.Position = UDim2.fromOffset(240, 62)
	no.Size = UDim2.fromOffset(200, 46)
	f.Parent = UiKit.screen()
	task.delay(20, function()
		if f.Parent then
			f:Destroy()
		end
	end)
end

function PartyPanel.start()
	local remote = Net.event("Party")
	local win, body = UiKit.window("Team", "👥", C.green)
	local hint = UiKit.label(body, Lang.t("Party: food is shared, growth x2"), 20, C.dim)
	hint.Size = UDim2.new(1, 0, 0, 26)
	hint.TextXAlignment = Enum.TextXAlignment.Left
	local leave = UiKit.button(body, Lang.t("Leave party"), C.red, function()
		remote:FireServer("leave")
	end)
	leave.AnchorPoint = Vector2.new(1, 0)
	leave.Position = UDim2.new(1, -4, 0, 0)
	leave.Size = UDim2.fromOffset(190, 36)
	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.Position = UDim2.fromOffset(0, 46)
	holder.Size = UDim2.new(1, 0, 1, -46)
	holder.Parent = body
	local list = UiKit.list(holder, 6)

	local function refresh()
		for _, c in list:GetChildren() do
			if c:IsA("Frame") then
				c:Destroy()
			end
		end
		local myParty = player:GetAttribute("PartyId")
		leave.Visible = myParty ~= nil
		for i, p in Players:GetPlayers() do
			if p == player then
				continue
			end
			local row = Instance.new("Frame")
			row.LayoutOrder = i
			row.Size = UDim2.new(1, -10, 0, 54)
			row.BackgroundColor3 = C.panel2
			UiKit.corner(row, 10)
			local inParty = myParty ~= nil and p:GetAttribute("PartyId") == myParty
			local name = UiKit.label(row, (if inParty then "👥 " else "") .. p.DisplayName, 22)
			name.TextXAlignment = Enum.TextXAlignment.Left
			name.Position = UDim2.fromOffset(14, 0)
			name.Size = UDim2.new(1, -200, 1, 0)
			if not inParty then
				local b = UiKit.button(row, Lang.t("Invite"), C.green, function()
					remote:FireServer("invite", p.UserId)
				end)
				b.AnchorPoint = Vector2.new(1, 0.5)
				b.Position = UDim2.new(1, -10, 0.5, 0)
				b.Size = UDim2.fromOffset(150, 40)
			end
			row.Parent = list
		end
	end
	refresh()
	Players.PlayerAdded:Connect(refresh)
	Players.PlayerRemoving:Connect(refresh)
	player:GetAttributeChangedSignal("PartyId"):Connect(refresh)

	remote.OnClientEvent:Connect(function(kind, arg)
		if kind == "invited" then
			invitePopup(arg)
		elseif kind == "sync" then
			for _, id in arg do
				local it = WorldRenderer.item(id)
				if it and not WorldRenderer.hidden[id] then
					local m = WorldRenderer.take(it)
					if m then
						WorldRenderer.give(m)
					end
				end
			end
		end
	end)

	-- слева: надпись "Тима", зелёный плюс (открывает список игроков) и ники участников под твоим
	local panel = Instance.new("Frame")
	panel.Name = "TeamPanel"
	panel.BackgroundTransparency = 1
	panel.AnchorPoint = Vector2.new(0, 0.5)
	panel.Position = UDim2.new(0, 16, 0.42, 0)
	panel.Size = UDim2.fromOffset(240, 220)
	panel.Parent = UiKit.screen()
	local title = UiKit.label(panel, Lang.t("Team"), 28, Color3.fromRGB(140, 240, 120))
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Size = UDim2.fromOffset(120, 44)
	local plus = UiKit.button(panel, "+", C.green, function()
		refresh()
		UiKit.openWindow(win)
	end)
	plus.Position = UDim2.fromOffset(110, 2)
	plus.Size = UDim2.fromOffset(44, 40)
	plus.TextSize = 34
	local names = Instance.new("Frame")
	names.BackgroundTransparency = 1
	names.Position = UDim2.fromOffset(0, 50)
	names.Size = UDim2.new(1, 0, 1, -50)
	names.Parent = panel
	local nl = Instance.new("UIListLayout")
	nl.Padding = UDim.new(0, 4)
	nl.SortOrder = Enum.SortOrder.LayoutOrder
	nl.Parent = names

	local function members()
		for _, c in names:GetChildren() do
			if c:IsA("TextLabel") then
				c:Destroy()
			end
		end
		local myParty = player:GetAttribute("PartyId")
		local team = { player }
		if myParty then
			for _, p in Players:GetPlayers() do
				if p ~= player and p:GetAttribute("PartyId") == myParty then
					table.insert(team, p)
				end
			end
		end
		for i, p in team do
			local l = UiKit.label(names, (if i == 1 then "★ " else "• ") .. p.DisplayName, 20, if i == 1 then Color3.new(1, 1, 1) else Color3.fromRGB(170, 240, 160))
			l.LayoutOrder = i
			l.TextXAlignment = Enum.TextXAlignment.Left
			l.Size = UDim2.new(1, 0, 0, 24)
		end
		plus.Visible = #team < 4
	end
	members()
	Players.PlayerAdded:Connect(members)
	Players.PlayerRemoving:Connect(members)
	player:GetAttributeChangedSignal("PartyId"):Connect(members)
	local function hookOther(p: Player)
		p:GetAttributeChangedSignal("PartyId"):Connect(members)
	end
	Players.PlayerAdded:Connect(hookOther)
	for _, p in Players:GetPlayers() do
		hookOther(p)
	end
end

return PartyPanel
