-- Обучение: подсказки на экране в первом забеге (бег, прыжок, бездна, скорость, туман, стиль)
-- и при первой встрече с остальным (стена у пропасти, каждая опасность, портал, магазин).
-- Каждая подсказка показывается один раз за всё время: сервер запоминает (Setting "Hint", id),
-- список показанных в атрибуте TR_Hints. В настройках «Replay tutorial» показывает всё заново.
-- В забеге подсказка сверху под таймером, полупрозрачная, не закрывает дорогу (26.11):
-- в первом забеге полный текст (text), дальше коротко (short, до ~6 слов), а про опасности
-- после первого забега не пишем вовсе: хватает знака «!» с подписью действия (Hazards).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local State = require(script.Parent.Parent.State)
local Ui = require(script.Parent.Parent.Ui)
local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Net = require(Shared.Net)

local Tutorial = {}

local player = Players.LocalPlayer
local C = Ui.Colors

-- тексты: key = крупная клавиша слева (или пусто), text = что делать
local HINTS = {
	Run = { key = "W", text = "Hold W to run. A / D to move left and right", short = "W run, A / D move" },
	AutoRun = { key = "A D", text = "Auto-run is on: you run by yourself. A / D to move sideways", short = "Auto-run on. A / D move" },
	Jump = { key = "SPACE", text = "Jump over the gaps. Falling into the abyss = game over!", short = "Jump over the gaps!" },
	Speed = { key = "", text = "Every landing makes you faster. There is no speed limit!", short = "Every landing = more speed" },
	Fog = { key = "", text = "A TSUNAMI is chasing you and it gets faster. Run, don't slow down!", short = "Tsunami behind you: keep running!" },
	Style = { key = "", text = "Every trick raises your style. Money = distance × style", short = "Tricks multiply your money" },
	Wall = { key = "", text = "Too far to jump! Jump next to the wall to run along it", short = "Jump at the wall: wall run" },
	Hazard_Locker = { key = "SPACE", text = "Lockers fell across the road! Jump over them, or you get stunned", short = "Jump over the lockers" },
	Hazard_Lamp = { key = "C", text = "Lamps are falling! Slide under them (C or Ctrl)", short = "Slide under the lamps" },
	Hazard_Fire = { key = "A D", text = "Fire from the gap! Go around it on the other side", short = "Fire! Go around it" },
	Hazard_Tree = { key = "SPACE", text = "A tree is falling across the road! Jump over it, or you get stunned", short = "Jump over the tree" },
	Hazard_Stalactite = { key = "A D", text = "A stalactite is about to fall! Run past on the other side", short = "Stalactite! Pass on the other side" },
	Hazard_Bats = { key = "C", text = "Bats at head height! Slide under them (C or Ctrl)", short = "Slide under the bats" },
	Hazard_Train = {
		key = "A D",
		text = "Train coming! Don't slow down: jump the gap before it gets there, on the far side", short = "Train! Jump before it",
	},
	Hazard_Smash = { key = "CLICK", text = "A wall blocks the road! Punch it (Click or E) to smash through", short = "Punch the wall!" },
	Hazard_Demon = {
		key = "CLICK",
		text = "A demon! It waits, then attacks. Punch it (Click or E) when it flies at you", short = "Punch the demon when it attacks",
	},
	DashGap = { key = "Q", text = "Too far to jump! Jump, then DASH (Q) in the air to fly over", short = "Jump, then dash across" },
	Portal = { key = "CLICK", text = "Glass portal ahead: punch it (Click or E) to smash through!", short = "Punch the glass portal!" },
	Surge = { key = "R", text = "Portal passed! Press R for a big SURGE of speed (they stack)", short = "Speed SURGE ready!" },
	Shop = { key = "", text = "Spend your money in the SHOP: double jump, dash, revive...", short = "Spend money in the SHOP" },
}

local gui: Frame
local box: Frame
local keyLabel: TextLabel
local textLabel: TextLabel

local shownNow: { [string]: boolean } = {} -- показали в этой игре (пока сервер не ответил)
local queue: { string } = {}
local busyUntil = 0
local shownAt = 0

local function done(id: string): boolean
	if shownNow[id] then
		return true
	end
	local s = player:GetAttribute("TR_Hints") or ""
	return string.find(s, "," .. id .. ",", 1, true) ~= nil
end

-- urgent: то, что вот-вот случится (прыжок, стена, опасность, портал): показываем сразу, перебивая
local function want(id: string, urgent: boolean?)
	if done(id) or table.find(queue, id) then
		return
	end
	shownNow[id] = true
	if urgent then
		table.insert(queue, 1, id)
		busyUntil = math.min(busyUntil, shownAt + 1.5) -- текущую даём прочитать хотя бы 1,5 с
	else
		table.insert(queue, id)
	end
end

local function firstRun(): boolean
	return (player:GetAttribute("TR_Runs") or 0) < 1
end

local function display(id: string)
	local h = HINTS[id]
	if not h then
		return
	end
	if State.onTrack() and not firstRun() and string.sub(id, 1, 7) == "Hazard_" then
		return -- не первый забег: про опасность говорит только её знак
	end
	Net.event("Setting"):FireServer("Hint", id)
	local inRun = State.onTrack()
	local long = not inRun or firstRun()
	-- в забеге сверху под таймером и прозрачнее, в лобби по центру
	box.AnchorPoint = if inRun then Vector2.new(0.5, 0) else Vector2.new(0.5, 0.5)
	box.Position = if inRun then UDim2.new(0.5, 0, 0, 142) else UDim2.fromScale(0.5, 0.66)
	box.Size = if long then UDim2.fromOffset(600, 70) else UDim2.fromOffset(440, 50)
	box.BackgroundTransparency = if inRun then 0.5 else 0.15
	-- на телефоне вместо клавиш названия своих кнопок
	local key = h.key
	if State.touchMode then
		key = ({ SPACE = "JUMP", ["A D"] = "◀ ▶", W = "AUTO", C = "SLIDE", CLICK = "PUNCH", R = "SURGE", Q = "DASH" })[key]
			or key
	end
	keyLabel.Text = key
	keyLabel.Visible = h.key ~= ""
	local kw = if long then 110 else 80
	keyLabel.Position = UDim2.fromOffset(10, 8)
	keyLabel.Size = UDim2.new(0, kw, 1, -16)
	textLabel.Position = if h.key ~= "" then UDim2.fromOffset(kw + 22, 0) else UDim2.fromOffset(18, 0)
	textLabel.Size = if h.key ~= "" then UDim2.new(1, -kw - 36, 1, 0) else UDim2.new(1, -36, 1, 0)
	textLabel.Text = if long then h.text else (h.short or h.text)
	box.Visible = true
	box.GroupTransparency = 1
	TweenService:Create(box, TweenInfo.new(0.2), { GroupTransparency = 0 }):Play()
	local s = box:FindFirstChildOfClass("UIScale") or Ui.new("UIScale", { Parent = box })
	s.Scale = 0.8
	TweenService:Create(s, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	shownAt = os.clock()
	busyUntil = os.clock() + 3.6
	task.delay(3.3, function()
		if os.clock() >= busyUntil - 0.31 then
			TweenService:Create(box, TweenInfo.new(0.3), { GroupTransparency = 1 }):Play()
		end
	end)
end

local function pump()
	if os.clock() < busyUntil or #queue == 0 then
		if os.clock() >= busyUntil + 0.3 then
			box.Visible = false
		end
		return
	end
	display(table.remove(queue, 1) :: string)
end

-- что сейчас рядом с игроком на дорожке
local function scanTrack(pp: number)
	local track = State.track()
	if not track then
		return
	end
	local now = workspace:GetServerTimeNow()
	for _, t in track:GetChildren() do
		local wp0 = t:GetAttribute("WallP0")
		if wp0 and wp0 - pp < 45 and wp0 - pp > 0 then
			want("Wall", true)
		end
		local kind = t:GetAttribute("HazKind")
		local t0 = t:GetAttribute("HazT0")
		if kind and t0 and now - t0 < Config.Hazards.Warn then
			want("Hazard_" .. kind, true)
		end
		local dp = t:GetAttribute("DashP")
		if dp and dp - pp < 60 and dp - pp > 0 then
			want("DashGap", true)
		end
		if t:FindFirstChild("PortalGlass") then
			local gp = (t :: any).PortalGlass:GetAttribute("P")
			if gp and gp - pp < 70 and gp - pp > 0 then
				want("Portal", true)
			end
		end
	end
end

local function step()
	local s = State.get()
	if State.running() then
		local pp = State.progress()
		local jumps = player:GetAttribute("TR_Jumps") or 0
		if pp > Config.Track.StartTileLen - 22 then
			want("Jump", true)
		end
		if jumps >= 2 then
			want("Speed")
		end
		local gap = pp - State.fogP()
		if (gap < Config.Fog.WarnDistance and State.elapsed() > 4) or State.elapsed() > 15 then
			want("Fog")
		end
		if jumps >= 6 then
			want("Style")
		end
		if (player:GetAttribute("TR_Surge") or 0) > 0 then
			want("Surge", true)
		end
		scanTrack(pp)
	elseif s == "lobby" then
		if
			(player:GetAttribute("TR_Runs") or 0) >= 1
			and (player:GetAttribute("TR_Money") or 0) >= 1200 -- хватает на самое дешёвое (Speed Boost)
		then
			want("Shop")
		end
	end
	pump()
end

function Tutorial.start()
	gui = Ui.screen({
		Name = "TR_Tutorial",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 6,
		Parent = player:WaitForChild("PlayerGui"),
	})
	box = Ui.new("CanvasGroup", {
		Name = "Hint",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.66),
		Size = UDim2.fromOffset(640, 84),
		BackgroundColor3 = C.Panel,
		BackgroundTransparency = 0.15,
		Visible = false,
		Parent = gui,
	})
	Ui.corner(box, 14)
	Ui.stroke(box, 2, C.Gold)
	keyLabel = Ui.label({
		Position = UDim2.fromOffset(10, 8),
		Size = UDim2.fromOffset(110, 54),
		BackgroundTransparency = 0,
		BackgroundColor3 = C.Gold,
		TextColor3 = Color3.fromRGB(25, 25, 30),
		Text = "",
		Parent = box,
	})
	Ui.corner(keyLabel, 10)
	Ui.new(
		"UIPadding",
		{ PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8), Parent = keyLabel }
	)
	textLabel = Ui.label({
		Font = Enum.Font.GothamBold,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
		Parent = box,
	})
	Ui.new(
		"UIPadding",
		{ PaddingTop = UDim.new(0, 12), PaddingBottom = UDim.new(0, 12), Parent = textLabel }
	)

	-- в начале забега: как бежать
	player:GetAttributeChangedSignal("TR_State"):Connect(function()
		if State.get() == "run" then
			if player:GetAttribute("TR_AutoRun") == true or State.touchMode then
				want("AutoRun")
			else
				want("Run")
			end
		elseif State.get() == "lobby" then
			-- подсказки забега, не успевшие показаться, переносим на следующий забег
			for i = #queue, 1, -1 do
				if queue[i] ~= "Shop" then
					shownNow[queue[i]] = nil
					table.remove(queue, i)
				end
			end
		end
	end)
	-- «показать обучение заново» из настроек: сервер очистил TR_Hints
	player:GetAttributeChangedSignal("TR_Hints"):Connect(function()
		if player:GetAttribute("TR_Hints") == ",," then
			table.clear(shownNow)
		end
	end)
	RunService.RenderStepped:Connect(step)
end

return Tutorial
