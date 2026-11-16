-- Табло лидеров в лобби (стенд LEADERBOARD): две вкладки, GLOBAL и FRIENDS, рейтинг по времени забега.
-- Рисуется у каждого своё (друзья у всех разные): SurfaceGui в PlayerGui, прикреплённый к стенду,
-- поэтому вкладки можно нажимать мышкой. Данные присылает сервер (ремоут Board).

local Players = game:GetService("Players")

local Ui = require(script.Parent.Parent.Ui)
local Shared = game:GetService("ReplicatedStorage").Shared
local Net = require(Shared.Net)
local Rules = require(Shared.Rules)

local LeaderboardUi = {}

local player = Players.LocalPlayer
local C = Ui.Colors

local data = { global = {}, friends = {}, me = nil, offline = false }
local tab = "global"

local list: ScrollingFrame
local meLabel: TextLabel
local note: TextLabel
local tabs: { [string]: TextButton } = {}

local MEDAL = {
	Color3.fromRGB(255, 205, 50),
	Color3.fromRGB(200, 205, 215),
	Color3.fromRGB(215, 140, 70),
}

local function render()
	if not list then
		return
	end
	for _, c in list:GetChildren() do
		if c:IsA("Frame") then
			c:Destroy()
		end
	end
	for name, b in tabs do
		b.BackgroundColor3 = if name == tab then C.Gold else Color3.fromRGB(70, 75, 92)
	end
	local rows = data[tab] or {}
	for i, r in rows do
		local mine = r.id == player.UserId
		local f = Ui.new("Frame", {
			Size = UDim2.new(1, -12, 0, 46),
			LayoutOrder = i,
			BackgroundColor3 = if mine
				then Color3.fromRGB(60, 80, 50)
				else Color3.fromRGB(34, 37, 50),
			Parent = list,
		})
		Ui.corner(f, 8)
		Ui.label({
			Position = UDim2.fromOffset(12, 6),
			Size = UDim2.fromOffset(70, 34),
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = "#" .. r.rank,
			TextColor3 = MEDAL[r.rank] or C.Dim,
			Parent = f,
		})
		Ui.label({
			Position = UDim2.fromOffset(90, 8),
			Size = UDim2.new(1, -230, 0, 30),
			TextXAlignment = Enum.TextXAlignment.Left,
			Font = Enum.Font.GothamBold,
			Text = r.name,
			Parent = f,
		})
		Ui.label({
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -14, 0, 6),
			Size = UDim2.fromOffset(120, 34),
			TextXAlignment = Enum.TextXAlignment.Right,
			Text = Rules.formatTime(r.time),
			TextColor3 = C.Gold,
			Parent = f,
		})
	end
	if #rows == 0 then
		local f = Ui.new(
			"Frame",
			{ Size = UDim2.new(1, -12, 0, 60), BackgroundTransparency = 1, Parent = list }
		)
		Ui.label({
			Size = UDim2.fromScale(1, 1),
			Font = Enum.Font.GothamBold,
			TextColor3 = C.Dim,
			Text = if tab == "friends" then "No friends on the board yet" else "No records yet",
			Parent = f,
		})
	end
	local me = data.me
	meLabel.Text = if me
		then string.format("You: #%d   %s", me.rank, Rules.formatTime(me.time))
		else "You: no record yet. Run!"
	note.Visible = data.offline == true
end

local function build(stand: BasePart)
	local gui = Ui.new("SurfaceGui", {
		Name = "TR_Leaderboard",
		Adornee = stand,
		Face = Enum.NormalId.Back,
		SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud,
		PixelsPerStud = 30,
		LightInfluence = 0,
		ResetOnSpawn = false,
		Parent = player:WaitForChild("PlayerGui"),
	})
	local bg = Ui.new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = C.Panel,
		Parent = gui,
	})
	Ui.label({
		Position = UDim2.fromOffset(20, 14),
		Size = UDim2.new(1, -40, 0, 60),
		Text = "LEADERBOARD",
		TextColor3 = C.Gold,
		Parent = bg,
	})
	Ui.label({
		Position = UDim2.fromOffset(20, 76),
		Size = UDim2.new(1, -40, 0, 26),
		Font = Enum.Font.GothamBold,
		TextColor3 = C.Dim,
		Text = "longest time survived",
		Parent = bg,
	})
	for i, name in { "global", "friends" } do
		local b = Ui.new("TextButton", {
			Position = UDim2.new((i - 1) * 0.5, if i == 1 then 20 else 6, 0, 112),
			Size = UDim2.new(0.5, -26, 0, 56),
			Font = Enum.Font.GothamBlack,
			TextScaled = true,
			Text = string.upper(name),
			TextColor3 = Color3.fromRGB(25, 25, 30),
			AutoButtonColor = true,
			Parent = bg,
		})
		Ui.corner(b, 10)
		Ui.new(
			"UIPadding",
			{ PaddingTop = UDim.new(0.18, 0), PaddingBottom = UDim.new(0.18, 0), Parent = b }
		)
		b.Activated:Connect(function()
			tab = name
			render()
		end)
		tabs[name] = b
	end
	list = Ui.new("ScrollingFrame", {
		Position = UDim2.fromOffset(20, 182),
		Size = UDim2.new(1, -40, 1, -270),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 8,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		Parent = bg,
	})
	Ui.new(
		"UIListLayout",
		{ SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6), Parent = list }
	)
	meLabel = Ui.label({
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 20, 1, -40),
		Size = UDim2.new(1, -40, 0, 40),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
		Parent = bg,
	})
	note = Ui.label({
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 20, 1, -10),
		Size = UDim2.new(1, -40, 0, 24),
		TextXAlignment = Enum.TextXAlignment.Left,
		Font = Enum.Font.GothamBold,
		TextColor3 = C.Dim,
		Text = "Offline (Studio): only players on this server",
		Visible = false,
		Parent = bg,
	})
	render()
end

function LeaderboardUi.start()
	Net.event("Board").OnClientEvent:Connect(function(d)
		data = d
		render()
	end)
	local lobby = workspace:WaitForChild("Lobby", 30)
	local stand = lobby and lobby:WaitForChild("LEADERBOARD", 10)
	if stand then
		build(stand :: BasePart)
	end
end

return LeaderboardUi
