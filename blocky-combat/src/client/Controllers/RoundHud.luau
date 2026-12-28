--!strict
-- HUD раунда:
--   * табло: счёт команд (TDM) или лидер и твои убийства (FFA), таймер;
--   * лента убийств;
--   * панель смерти: "Возродиться" (через 5 с) или "В меню";
--   * экран результатов: таблица и разбивка награды;
--   * голосование за следующую карту.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage.Shared
local RoundsConfig = require(Shared.Config.Rounds)
local Attr = require(Shared.Combat.Attr)
local Net = require(Shared.Net)

local AutoScale = require(script.Parent.AutoScale)
local UiStyle = require(script.Parent.UiStyle)
local Sounds = require(script.Parent.Sounds)

local RoundHud = {}

local player = Players.LocalPlayer
local lobbyRemote = Net.lobby()
local voteRemote = Net.vote()

local gui: ScreenGui
local panel: Frame
local scoreLeft: TextLabel
local scoreRight: TextLabel
local timer: TextLabel
local subline: TextLabel
local banner: TextLabel
local feed: Frame
local deathPanel: TextButton
local deathText: TextLabel
local respawnButton: TextButton
local resultsPanel: TextButton
local resultsTitle: TextLabel
local resultsList: Frame
local rewardText: TextLabel
local votePanel: Frame
local voteButtons: { [string]: TextButton } = {}
local myVote: string? = nil
local diedAt = 0
local respawnRequested = false

local TEAM_COLORS: { [string]: Color3 } = {}
for _, team in RoundsConfig.Teams do
	TEAM_COLORS[team.name] = team.color.Color
end

local DARK = Color3.fromRGB(26, 20, 16)

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function label(parent: Instance, size: UDim2, position: UDim2, textSize: number): TextLabel
	local t = Instance.new("TextLabel")
	t.Size = size
	t.Position = position
	t.BackgroundTransparency = 1
	t.FontFace = UiStyle.from(Enum.Font.GothamBlack)
	t.TextSize = textSize
	t.TextColor3 = Color3.new(1, 1, 1)
	t.TextStrokeTransparency = 0.4
	t.Text = ""
	t.Parent = parent
	return t
end

local function button(parent: Instance, text: string, color: Color3, size: UDim2, position: UDim2): TextButton
	local b = Instance.new("TextButton")
	b.Size = size
	b.Position = position
	b.BackgroundColor3 = color
	b.FontFace = UiStyle.from(Enum.Font.GothamBlack)
	b.TextSize = 20
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Text = text
	b.Parent = parent
	corner(b, 10)
	return b
end

-- Полупрозрачная подложка-кнопка с Modal: освобождает мышь, пока панель открыта.
local function modalPanel(size: UDim2, position: UDim2): TextButton
	local p = Instance.new("TextButton")
	p.Text = ""
	p.AutoButtonColor = false
	p.Modal = true
	p.Size = size
	p.Position = position
	p.AnchorPoint = Vector2.new(0.5, 0.5)
	p.BackgroundColor3 = DARK
	p.BackgroundTransparency = 0.2
	p.Visible = false
	p.Parent = gui
	corner(p, 14)
	return p
end

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "BC_RoundHud"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 5
	gui.Parent = player:WaitForChild("PlayerGui")
	AutoScale.attach(gui, 900, 600)

	panel = Instance.new("Frame")
	panel.Size = UDim2.fromOffset(340, 56)
	panel.Position = UDim2.new(0.5, -170, 0, 10)
	panel.BackgroundColor3 = DARK
	panel.BackgroundTransparency = 0.35
	panel.Parent = gui
	corner(panel, 10)

	local first, second = RoundsConfig.Teams[1], RoundsConfig.Teams[2]
	scoreLeft = label(panel, UDim2.fromOffset(120, 34), UDim2.fromOffset(4, 2), 26)
	scoreLeft.TextColor3 = first.color.Color
	scoreRight = label(panel, UDim2.fromOffset(120, 34), UDim2.new(1, -124, 0, 2), 26)
	scoreRight.TextColor3 = second.color.Color
	timer = label(panel, UDim2.fromOffset(100, 34), UDim2.new(0.5, -50, 0, 2), 24)
	subline = label(panel, UDim2.new(1, 0, 0, 16), UDim2.fromOffset(0, 36), 12)
	subline.FontFace = UiStyle.from(Enum.Font.GothamBold)

	banner = label(gui, UDim2.new(1, 0, 0, 60), UDim2.fromScale(0, 0.14), 44)

	feed = Instance.new("Frame")
	feed.BackgroundTransparency = 1
	feed.Size = UDim2.fromOffset(360, 200)
	feed.Position = UDim2.new(1, -370, 0, 76)
	feed.Parent = gui
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	layout.Padding = UDim.new(0, 4)
	layout.Parent = feed

	-- панель смерти
	-- внизу экрана, чтобы не закрывать того, за кем следит камера после смерти
	deathPanel = modalPanel(UDim2.fromOffset(440, 150), UDim2.fromScale(0.5, 0.8))
	deathText = label(deathPanel, UDim2.new(1, 0, 0, 50), UDim2.fromOffset(0, 8), 30)
	deathText.Text = "Ты погиб"
	respawnButton = button(deathPanel, "Возродиться", Color3.fromRGB(128, 26, 26), UDim2.fromOffset(200, 54), UDim2.fromOffset(14, 80))
	local menuButton = button(deathPanel, "В меню", Color3.fromRGB(44, 34, 26), UDim2.fromOffset(200, 54), UDim2.new(1, -214, 0, 80))
	respawnButton.Activated:Connect(function()
		respawnRequested = true
		lobbyRemote:FireServer("Respawn")
	end)
	menuButton.Activated:Connect(function()
		lobbyRemote:FireServer("Menu")
	end)

	-- результаты
	resultsPanel = modalPanel(UDim2.fromOffset(560, 420), UDim2.fromScale(0.5, 0.5))
	resultsTitle = label(resultsPanel, UDim2.new(1, 0, 0, 50), UDim2.fromOffset(0, 10), 32)
	resultsList = Instance.new("Frame")
	resultsList.BackgroundTransparency = 1
	resultsList.Size = UDim2.new(1, -40, 0, 270)
	resultsList.Position = UDim2.fromOffset(20, 64)
	resultsList.Parent = resultsPanel
	local listLayout = Instance.new("UIListLayout")
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Padding = UDim.new(0, 3)
	listLayout.Parent = resultsList
	rewardText = label(resultsPanel, UDim2.new(1, -20, 0, 50), UDim2.new(0, 10, 1, -64), 22)
	rewardText.TextColor3 = Color3.fromRGB(255, 220, 90)

	-- голосование
	votePanel = modalPanel(UDim2.fromOffset(520, 220), UDim2.fromScale(0.5, 0.5)) :: any
	local voteTitle = label(votePanel, UDim2.new(1, 0, 0, 44), UDim2.fromOffset(0, 10), 28)
	voteTitle.Text = "Голосуй за следующую карту"
	for i, id in RoundsConfig.Maps do
		local b = button(
			votePanel,
			RoundsConfig.MapNames[id] or id,
			Color3.fromRGB(44, 34, 26),
			UDim2.fromOffset(220, 100),
			UDim2.fromOffset(20 + (i - 1) * 260, 70)
		)
		b.TextWrapped = true
		voteButtons[id] = b
		b.Activated:Connect(function()
			myVote = id
			voteRemote:FireServer(id)
		end)
	end
end

local feedOrder = 0
local function addFeed(payload: { [string]: any })
	feedOrder += 1
	local line = Instance.new("TextLabel")
	line.LayoutOrder = feedOrder
	line.Size = UDim2.fromOffset(360, 24)
	line.BackgroundColor3 = DARK
	line.BackgroundTransparency = 0.4
	line.FontFace = UiStyle.from(Enum.Font.GothamBold)
	line.TextSize = 16
	line.RichText = true
	line.TextColor3 = Color3.new(1, 1, 1)
	line.TextXAlignment = Enum.TextXAlignment.Right
	local function colored(name: string, team: string?): string
		local color = if team then TEAM_COLORS[team] else nil
		if not color then
			return name
		end
		return `<font color="#{color:ToHex()}">{name}</font>`
	end
	local victim = colored(tostring(payload.victim), payload.victimTeam)
	if payload.killer then
		line.Text = `{colored(tostring(payload.killer), payload.killerTeam)}  ⚔  {victim}  `
	else
		line.Text = `{victim} погиб  `
	end
	line.Parent = feed
	task.delay(6, function()
		line:Destroy()
	end)
end

local function showResults(payload: { [string]: any })
	for _, child in resultsList:GetChildren() do
		if child:IsA("TextLabel") then
			child:Destroy()
		end
	end
	local winner = tostring(payload.winner)
	resultsTitle.Text = if winner == "Ничья" then "Ничья" else `Победа: {winner}`
	resultsTitle.TextColor3 = TEAM_COLORS[winner] or Color3.new(1, 1, 1)
	local rows = payload.rows
	if type(rows) == "table" then
		for i, row in rows do
			if i > 10 then
				break
			end
			local line = label(resultsList, UDim2.new(1, 0, 0, 24), UDim2.new(), 18)
			line.LayoutOrder = i
			line.FontFace = UiStyle.from(Enum.Font.GothamBold)
			line.TextXAlignment = Enum.TextXAlignment.Left
			line.TextColor3 = if row.team then TEAM_COLORS[row.team] or Color3.new(1, 1, 1) else Color3.new(1, 1, 1)
			line.Text = string.format("%d. %s   убийств: %d   смертей: %d%s", i, tostring(row.name), row.kills or 0, row.deaths or 0, if row.won then "   ★" else "")
		end
	end
	local reward = payload.reward
	if type(reward) == "table" then
		rewardText.Text = `Награда: {reward.text} $`
		if reward.won then
			Sounds.play("Victory")
		end
	else
		rewardText.Text = ""
	end
end

local function formatTime(seconds: number): string
	local s = math.max(0, math.floor(seconds))
	return string.format("%d:%02d", s // 60, s % 60)
end

local function step()
	local state = ReplicatedStorage:FindFirstChild("RoundState")
	local mode = player:GetAttribute(Attr.Mode)
	local inMatch = mode == "Match"
	gui.Enabled = mode == "Match" or mode == "TestZone"
	if not state or not gui.Enabled then
		return
	end
	local t = workspace:GetServerTimeNow()
	local phase = state:GetAttribute("State")
	local roundMode = state:GetAttribute("Mode")
	local endsAt = (state:GetAttribute("EndsAt") :: number?) or 0

	panel.Visible = inMatch
	feed.Visible = inMatch
	if inMatch then
		if roundMode == "TDM" then
			local first, second = RoundsConfig.Teams[1], RoundsConfig.Teams[2]
			scoreLeft.Text = tostring(state:GetAttribute("Score_" .. first.id) or 0)
			scoreRight.Text = tostring(state:GetAttribute("Score_" .. second.id) or 0)
			subline.Text = `{RoundsConfig.ModeNames.TDM} · до {state:GetAttribute("KillLimit")} убийств`
		else
			scoreLeft.Text = ""
			scoreRight.Text = tostring(player:GetAttribute("RoundKills") or 0)
			scoreRight.TextColor3 = Color3.new(1, 1, 1)
			local leaderName = tostring(state:GetAttribute("LeaderName") or "")
			local leaderKills = state:GetAttribute("LeaderKills") or 0
			subline.Text = if leaderName ~= ""
				then `{RoundsConfig.ModeNames.FFA} · лидер {leaderName} ({leaderKills}) · до {state:GetAttribute("KillLimit")}`
				else `{RoundsConfig.ModeNames.FFA} · до {state:GetAttribute("KillLimit")} убийств`
		end
		if roundMode == "TDM" then
			scoreRight.TextColor3 = RoundsConfig.Teams[2].color.Color
		end
		timer.Text = formatTime(endsAt - t)
	end

	-- экран результатов и голосование (тест зону раунды не касаются)
	resultsPanel.Visible = inMatch and phase == "Results"
	votePanel.Visible = inMatch and phase == "Vote"
	if phase == "Results" then
		banner.Text = ""
	elseif phase == "Vote" and inMatch then
		banner.Text = `Новый раунд через {math.max(0, math.ceil(endsAt - t))}`
		for id, b in voteButtons do
			local votes = state:GetAttribute("Votes_" .. id) or 0
			b.Text = `{RoundsConfig.MapNames[id] or id}\n{votes} голосов`
			b.BackgroundColor3 = if myVote == id then Color3.fromRGB(128, 26, 26) else Color3.fromRGB(44, 34, 26)
		end
	else
		banner.Text = ""
		myVote = nil
	end

	-- смерть
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local dead = humanoid ~= nil and humanoid.Health <= 0
	deathPanel.Visible = dead and phase == "Playing" or (dead and mode == "TestZone")
	if dead then
		if diedAt == 0 then
			diedAt = os.clock()
			respawnRequested = false
		end
		local left = math.max(0, math.ceil(RoundsConfig.RespawnTime - (os.clock() - diedAt)))
		if respawnRequested then
			respawnButton.Text = if left > 0 then `Возрождение {left}...` else "Возрождение..."
		else
			respawnButton.Text = if left > 0 then `Возродиться ({left})` else "Возродиться"
		end
	else
		diedAt = 0
	end
	if resultsPanel.Visible or votePanel.Visible or deathPanel.Visible then
		UserInputService.MouseIconEnabled = true
	end
end

function RoundHud.start()
	build()
	Net.combatFx().OnClientEvent:Connect(function(payload)
		if type(payload) == "table" and payload.k == "Kill" then
			addFeed(payload)
		end
	end)
	Net.roundResults().OnClientEvent:Connect(function(payload)
		if type(payload) == "table" then
			showResults(payload)
		end
	end)
	RunService:BindToRenderStep("BC_RoundHud", Enum.RenderPriority.Last.Value, step)
end

return RoundHud
