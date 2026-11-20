-- Полоска игроков справа сверху во время забега (как высотомер в Tower of Hell, только по метрам).
-- Вертикальная шкала: внизу старт, вверху лучший из бегущих (с запасом). На ней круглые
-- аватарки всех, кто сейчас бежит, на высоте их дистанции (атрибут TR_Dist от сервера).
-- Свой кружок крупнее и в золотой рамке. Снизу синим поднимается твоё цунами,
-- чёрточка BEST = твой рекорд дистанции.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local State = require(script.Parent.Parent.State)
local Ui = require(script.Parent.Parent.Ui)
local Rules = require(game:GetService("ReplicatedStorage").Shared.Rules)

local RaceBar = {}

local player = Players.LocalPlayer
local C = Ui.Colors

local TOP, HEIGHT = 112, 215 -- где начинается шкала и её высота (ниже стоит ранг стиля)
local WAVE = Color3.fromRGB(70, 170, 230)

local frame: Frame
local bar: Frame
local waveFill: Frame
local bestMark: Frame
local topLabel: TextLabel
local heads: { [Player]: { root: Frame, label: TextLabel, y: number } } = {}
local thumbs: { [number]: string } = {}
local scale = 100 -- сколько метров во всю высоту (плавно растёт)

-- круглая аватарка игрока (кэш, грузится один раз). "" = нет (тестовые игроки в Studio)
local function thumb(userId: number): string
	if thumbs[userId] == nil then
		local ok, img = pcall(function()
			return Players:GetUserThumbnailAsync(userId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size48x48)
		end)
		thumbs[userId] = if ok and img then img else ""
	end
	return thumbs[userId]
end

local function makeHead(p: Player)
	local me = p == player
	local size = if me then 40 else 32
	local root = Ui.new("Frame", {
		Name = p.Name,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = if me then C.Gold else Color3.fromRGB(235, 235, 240),
		ZIndex = if me then 5 else 3,
		Parent = bar,
	})
	Ui.corner(root, size)
	local img = Ui.new("ImageLabel", {
		Name = "Avatar",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -6, 1, -6),
		BackgroundColor3 = Color3.fromRGB(60, 64, 80),
		Image = "",
		ZIndex = root.ZIndex + 1,
		Parent = root,
	})
	Ui.corner(img, size)
	-- в Studio у тестовых игроков нет аватарки: тогда первая буква имени
	local letter = Ui.label({
		Size = UDim2.fromScale(1, 1),
		Text = string.upper(string.sub(p.DisplayName, 1, 1)),
		TextColor3 = Color3.new(1, 1, 1),
		ZIndex = img.ZIndex + 1,
		Parent = img,
	})
	local label = Ui.label({
		Name = "Meters",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(0, -6, 0.5, 0),
		Size = UDim2.fromOffset(110, 20),
		TextXAlignment = Enum.TextXAlignment.Right,
		Font = Enum.Font.GothamBold,
		Text = "",
		TextColor3 = if me then C.Gold else C.Text,
		ZIndex = root.ZIndex,
		Parent = root,
	})
	Ui.stroke(label, 2)
	heads[p] = { root = root, label = label, y = 0 }
	task.spawn(function()
		local t = thumb(p.UserId)
		if t ~= "" and img.Parent then
			img.Image = t
			letter.Visible = false
		end
	end)
end

local function running(p: Player): boolean
	local s = p:GetAttribute("TR_State")
	return s == "run" or s == "revive" or s == "countdown"
end

local function step(dt: number)
	local show = State.onTrack()
	frame.Visible = show
	if not show then
		return
	end
	-- кто бежит и сколько
	local list: { { p: Player, m: number } } = {}
	local top = 0
	for _, p in Players:GetPlayers() do
		if running(p) then
			local m = p:GetAttribute("TR_Dist") or 0
			if p == player then
				m = math.max(m, Rules.meters(math.max(0, State.progress())))
			end
			table.insert(list, { p = p, m = m })
			top = math.max(top, m)
		end
	end
	-- шкала растёт ступенями по 50 м, чтобы лидер был ниже верха
	local want = math.max(100, math.ceil(top * 1.2 / 50) * 50)
	scale += (want - scale) * math.min(1, dt * 3)
	topLabel.Text = string.format("%d m", math.floor(scale + 0.5))

	local seen = {}
	for _, e in list do
		seen[e.p] = true
		if not heads[e.p] then
			makeHead(e.p)
		end
		local h = heads[e.p]
		local k = math.clamp(e.m / scale, 0, 1)
		h.y += (k - h.y) * math.min(1, dt * 8)
		h.root.Position = UDim2.fromScale(0.5, 1 - h.y)
		h.label.Text = if e.p == player then string.format("YOU %d m", e.m) else string.format("%s %d m", e.p.DisplayName, e.m)
	end
	for p, h in heads do
		if not seen[p] or not p.Parent then
			h.root:Destroy()
			heads[p] = nil
		end
	end
	-- своё цунами снизу и рекорд
	local wave = Rules.meters(math.max(0, State.fogP()))
	waveFill.Size = UDim2.fromScale(1, math.clamp(wave / scale, 0, 1))
	local best = player:GetAttribute("TR_BestDist") or 0
	bestMark.Visible = best > 0 and best <= scale
	bestMark.Position = UDim2.fromScale(0.5, 1 - math.clamp(best / scale, 0, 1))
end

function RaceBar.start()
	local gui = Ui.screen({
		Name = "TR_RaceBar",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 2,
		Parent = player:WaitForChild("PlayerGui"),
	})
	frame = Ui.new("Frame", {
		Name = "Race",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -46, 0, TOP),
		Size = UDim2.fromOffset(12, HEIGHT),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = gui,
	})
	bar = Ui.new("Frame", {
		Name = "Bar",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.45,
		Parent = frame,
	})
	Ui.corner(bar, 6)
	Ui.stroke(bar, 2, Color3.fromRGB(240, 240, 245))
	waveFill = Ui.new("Frame", {
		Name = "Wave",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromScale(1, 0),
		BackgroundColor3 = WAVE,
		Parent = bar,
	})
	Ui.corner(waveFill, 6)
	bestMark = Ui.new("Frame", {
		Name = "Best",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(26, 3),
		BackgroundColor3 = C.Green,
		ZIndex = 2,
		Visible = false,
		Parent = bar,
	})
	local bestText = Ui.label({
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(1, 4, 0.5, 0),
		Size = UDim2.fromOffset(40, 16),
		TextXAlignment = Enum.TextXAlignment.Left,
		Font = Enum.Font.GothamBold,
		Text = "BEST",
		TextColor3 = C.Green,
		Parent = bestMark,
	})
	Ui.stroke(bestText, 1)
	topLabel = Ui.label({
		Name = "Top",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 0, -4),
		Size = UDim2.fromOffset(80, 18),
		Font = Enum.Font.GothamBold,
		Text = "100 m",
		TextColor3 = C.Dim,
		Parent = frame,
	})
	Ui.stroke(topLabel, 2)
	local zero = Ui.label({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 1, 4),
		Size = UDim2.fromOffset(60, 18),
		Font = Enum.Font.GothamBold,
		Text = "0 m",
		TextColor3 = C.Dim,
		Parent = frame,
	})
	Ui.stroke(zero, 2)
	RunService.RenderStepped:Connect(step)
end

return RaceBar
