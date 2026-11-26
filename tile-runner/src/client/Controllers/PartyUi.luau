-- Окно пати в лобби (кнопка PARTY справа) и всплывающие приглашения.
--  * YOUR PARTY: кто в пати, кто лидер; лидер может убрать игрока; LEAVE = выйти
--  * INVITE PLAYERS: все игроки сервера, кнопка INVITE
--  * приглашение тебе: сверху по центру ACCEPT / DECLINE
--  * в пати кнопка BEGIN у лидера запускает всех, у остальных «WAITING FOR LEADER»
-- Данные шлёт сервер (ремоут PartyInfo), действия уходят ремоутом Party.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local State = require(script.Parent.Parent.State)
local Ui = require(script.Parent.Parent.Ui)
local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Net = require(Shared.Net)

local PartyUi = {}

local player = Players.LocalPlayer
local C = Ui.Colors
local BLUE = Color3.fromRGB(120, 200, 255)

type Info = { leader: number, members: { number }, invites: { { from: number, name: string, left: number } } }
local info: Info = { leader = 0, members = {}, invites = {} }
local invitesAt = os.clock()

local gui: Frame
local partyButton: TextButton
local panel: Frame
local membersList: Frame
local playersList: ScrollingFrame
local leaveButton: TextButton
local invitesBox: Frame
local sent: { [number]: number } = {}

local function button(props: { [string]: any }, color: Color3): TextButton
	local b = Ui.new("TextButton", {
		AutoButtonColor = true,
		BackgroundColor3 = color,
		Font = Enum.Font.GothamBlack,
		TextColor3 = Color3.fromRGB(25, 25, 30),
		TextScaled = true,
	})
	for k, v in props do
		(b :: any)[k] = v
	end
	Ui.corner(b, 10)
	Ui.stroke(b, 2)
	Ui.new("UIPadding", {
		PaddingTop = UDim.new(0.2, 0),
		PaddingBottom = UDim.new(0.2, 0),
		PaddingLeft = UDim.new(0, 6),
		PaddingRight = UDim.new(0, 6),
		Parent = b,
	})
	return b
end

local function inParty(): boolean
	return #info.members > 1
end

local function clear(f: Instance)
	for _, c in f:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
end

local function row(parent: Instance, order: number): Frame
	local r = Ui.new("Frame", {
		Size = UDim2.new(1, -8, 0, 48),
		LayoutOrder = order,
		BackgroundColor3 = Color3.fromRGB(34, 37, 50),
		ZIndex = 22,
		Parent = parent,
	})
	Ui.corner(r, 10)
	return r
end

local function nameLabel(r: Frame, text: string, color: Color3?)
	Ui.label({
		Position = UDim2.fromOffset(14, 8),
		Size = UDim2.new(1, -170, 1, -16),
		TextXAlignment = Enum.TextXAlignment.Left,
		Font = Enum.Font.GothamBold,
		TextColor3 = color or C.Text,
		Text = text,
		ZIndex = 23,
		Parent = r,
	})
end

local function render()
	if not panel then
		return
	end
	-- состав пати
	clear(membersList)
	local amLeader = info.leader == player.UserId
	if not inParty() then
		local r = row(membersList, 1)
		nameLabel(r, "No party yet. Invite someone below!", C.Dim)
	else
		for i, id in info.members do
			local p = Players:GetPlayerByUserId(id)
			local r = row(membersList, i)
			local name = if p then p.DisplayName else "?"
			if id == player.UserId then
				name ..= " (you)"
			end
			nameLabel(r, name, if id == info.leader then C.Gold else C.Text)
			if id == info.leader then
				Ui.label({
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.new(1, -12, 0.5, 0),
					Size = UDim2.fromOffset(110, 24),
					Text = "LEADER",
					TextColor3 = C.Gold,
					ZIndex = 23,
					Parent = r,
				})
			elseif amLeader then
				local kick = button({
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.new(1, -8, 0.5, 0),
					Size = UDim2.fromOffset(96, 36),
					Text = "KICK",
					ZIndex = 23,
					Parent = r,
				}, C.Red)
				kick.Activated:Connect(function()
					Net.event("Party"):FireServer("kick", id)
				end)
			end
		end
	end
	leaveButton.Visible = inParty()
	-- кого позвать
	clear(playersList)
	local order = 0
	for _, p in Players:GetPlayers() do
		if p ~= player and not table.find(info.members, p.UserId) then
			order += 1
			local r = row(playersList, order)
			nameLabel(r, p.DisplayName)
			local full = #info.members >= Config.Party.MaxSize
			local wasSent = (sent[p.UserId] or 0) > os.clock()
			local inv = button({
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -8, 0.5, 0),
				Size = UDim2.fromOffset(120, 36),
				Text = if wasSent then "SENT" elseif full then "FULL" else "INVITE",
				ZIndex = 23,
				Parent = r,
			}, if wasSent or full then Color3.fromRGB(150, 155, 170) else C.Green)
			local uid = p.UserId
			inv.Activated:Connect(function()
				if full or (sent[uid] or 0) > os.clock() then
					return
				end
				sent[uid] = os.clock() + 4
				Net.event("Party"):FireServer("invite", uid)
				render()
				task.delay(4.1, render)
			end)
		end
	end
	if order == 0 then
		local r = row(playersList, 1)
		nameLabel(r, "Nobody else on this server yet", C.Dim)
	end
	partyButton.Text = if inParty() then string.format("PARTY (%d)", #info.members) else "PARTY"
end

local function renderInvites()
	clear(invitesBox)
	local elapsed = os.clock() - invitesAt
	for i, inv in info.invites do
		local left = inv.left - elapsed
		if left > 0 then
			local card = Ui.new("Frame", {
				Size = UDim2.new(1, 0, 0, 92),
				LayoutOrder = i,
				BackgroundColor3 = C.Panel,
				BackgroundTransparency = 0.05,
				ZIndex = 40,
				Parent = invitesBox,
			})
			Ui.corner(card, 14)
			Ui.stroke(card, 3, BLUE)
			Ui.label({
				Position = UDim2.fromOffset(16, 10),
				Size = UDim2.new(1, -32, 0, 28),
				TextXAlignment = Enum.TextXAlignment.Left,
				Text = inv.name .. " invites you to run together!",
				ZIndex = 41,
				Parent = card,
			})
			local accept = button({
				Position = UDim2.fromOffset(16, 46),
				Size = UDim2.fromOffset(150, 36),
				Text = "ACCEPT",
				ZIndex = 41,
				Parent = card,
			}, C.Green)
			local decline = button({
				Position = UDim2.fromOffset(176, 46),
				Size = UDim2.fromOffset(150, 36),
				Text = "DECLINE",
				ZIndex = 41,
				Parent = card,
			}, Color3.fromRGB(150, 155, 170))
			local timer = Ui.label({
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -16, 0, 50),
				Size = UDim2.fromOffset(60, 28),
				TextColor3 = C.Dim,
				Text = tostring(math.ceil(left)),
				ZIndex = 41,
				Parent = card,
			})
			timer.Name = "Timer"
			local from = inv.from
			accept.Activated:Connect(function()
				Net.event("Party"):FireServer("accept", from)
			end)
			decline.Activated:Connect(function()
				Net.event("Party"):FireServer("decline", from)
			end)
		end
	end
end

-- кнопка BEGIN из LobbyUi: в пати у не-лидера она ждёт лидера
local function beginButton(): TextButton?
	local pg = player:FindFirstChild("PlayerGui")
	local lobby = pg and pg:FindFirstChild("TR_Lobby")
	local fit = lobby and lobby:FindFirstChild("Fit")
	local root = fit and fit:FindFirstChild("Lobby")
	return root and root:FindFirstChild("Begin") :: TextButton?
end

local function refreshBegin()
	local b = beginButton()
	if not b then
		return
	end
	if not inParty() then
		b.Text = "BEGIN"
		b.BackgroundColor3 = C.Gold
	elseif info.leader == player.UserId then
		b.Text = string.format("BEGIN x%d", #info.members)
		b.BackgroundColor3 = C.Gold
	else
		b.Text = "WAITING..."
		b.BackgroundColor3 = Color3.fromRGB(150, 155, 170)
	end
end

local function build()
	gui = Ui.screen({
		Name = "TR_Party",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 9,
		Parent = player:WaitForChild("PlayerGui"),
	})
	partyButton = button({
		Name = "PartyButton",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -20, 0, 190),
		Size = UDim2.fromOffset(220, 50),
		Text = "PARTY",
		Parent = gui,
	}, BLUE)
	Ui.icon(partyButton, "👥")
	local dim = Ui.new("TextButton", {
		Name = "PartyDim",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.45,
		AutoButtonColor = false,
		Text = "",
		Visible = false,
		ZIndex = 19,
		Parent = gui,
	})
	panel = Ui.new("Frame", {
		Name = "Party",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(560, 560),
		BackgroundColor3 = C.Panel,
		ZIndex = 20,
		Parent = dim,
	})
	Ui.corner(panel, 18)
	Ui.stroke(panel, 3, BLUE)
	Ui.label({
		Position = UDim2.fromOffset(24, 14),
		Size = UDim2.new(0.6, 0, 0, 42),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "PARTY",
		TextColor3 = BLUE,
		ZIndex = 21,
		Parent = panel,
	})
	Ui.label({
		Position = UDim2.fromOffset(24, 56),
		Size = UDim2.new(1, -48, 0, 20),
		TextXAlignment = Enum.TextXAlignment.Left,
		Font = Enum.Font.GothamBold,
		TextColor3 = C.Dim,
		Text = "Run the same road together. You see each other, but can't get in each other's way.",
		ZIndex = 21,
		Parent = panel,
	})
	local close = button({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 0, 14),
		Size = UDim2.fromOffset(42, 42),
		Text = "X",
		ZIndex = 21,
		Parent = panel,
	}, C.Red)
	close.Activated:Connect(function()
		dim.Visible = false
	end)
	local function section(y: number, text: string)
		Ui.label({
			Position = UDim2.fromOffset(24, y),
			Size = UDim2.new(1, -48, 0, 24),
			TextXAlignment = Enum.TextXAlignment.Left,
			Font = Enum.Font.GothamBlack,
			TextColor3 = C.Dim,
			Text = text,
			ZIndex = 21,
			Parent = panel,
		})
	end
	section(88, string.format("YOUR PARTY (up to %d)", Config.Party.MaxSize))
	membersList = Ui.new("Frame", {
		Position = UDim2.fromOffset(20, 116),
		Size = UDim2.new(1, -40, 0, 4 * 54),
		BackgroundTransparency = 1,
		ZIndex = 21,
		Parent = panel,
	})
	Ui.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6), Parent = membersList })
	section(340, "INVITE PLAYERS")
	playersList = Ui.new("ScrollingFrame", {
		Position = UDim2.fromOffset(20, 368),
		Size = UDim2.new(1, -40, 0, 120),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ZIndex = 21,
		Parent = panel,
	})
	Ui.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6), Parent = playersList })
	leaveButton = button({
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -14),
		Size = UDim2.fromOffset(220, 46),
		Text = "LEAVE PARTY",
		ZIndex = 21,
		Parent = panel,
	}, C.Red)
	leaveButton.Activated:Connect(function()
		Net.event("Party"):FireServer("leave")
	end)
	partyButton.Activated:Connect(function()
		dim.Visible = true
		render()
		local s = panel:FindFirstChildOfClass("UIScale") or Ui.new("UIScale", { Parent = panel })
		s.Scale = 0.7
		TweenService:Create(s, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	end)
	invitesBox = Ui.new("Frame", {
		Name = "Invites",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 70),
		Size = UDim2.fromOffset(440, 300),
		BackgroundTransparency = 1,
		ZIndex = 40,
		Parent = gui,
	})
	Ui.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8), Parent = invitesBox })

	local function onState()
		local lobby = not State.onTrack()
		partyButton.Visible = lobby
		if not lobby then
			dim.Visible = false
		end
	end
	player:GetAttributeChangedSignal("TR_State"):Connect(onState)
	onState()
end

function PartyUi.start()
	build()
	Net.event("PartyInfo").OnClientEvent:Connect(function(i)
		if typeof(i) == "table" then
			info = i
			invitesAt = os.clock()
			render()
			renderInvites()
			refreshBegin()
		end
	end)
	Players.PlayerAdded:Connect(render)
	Players.PlayerRemoving:Connect(function()
		task.defer(render)
	end)
	-- таймеры приглашений
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.5 then
			return
		end
		acc = 0
		-- перерисовка раз в полсекунды: отсчёт и пропавшие приглашения
		if #info.invites > 0 then
			renderInvites()
		end
		refreshBegin()
	end)
	Net.event("Party"):FireServer("get")
	render()
end

return PartyUi
