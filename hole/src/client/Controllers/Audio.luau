-- Звуки. Главное: поедание как ASMR.
--   * мягкие полые попы, у каждого размера свой набор (мелочь / средние / крупные), варианты чередуются;
--   * серия поеданий звучит мелодией: высота идёт по пентатонике вверх и обратно (Config.EatMelody);
--   * всё через группу с тёплым эквалайзером (срезаны резкие верха), лёгким эхом и компрессором;
--   * не больше нескольких звуков разом и небольшой разброс громкости, чтобы не было "трещотки".
-- Плюс уровень, баннеры, награды и фоновая музыка. Выключаются в Настройках.

local Players = game:GetService("Players")
local SoundService = game:GetService("SoundService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Growth = require(Shared.Growth)
local Net = require(Shared.Net)

local Audio = {}

local Hole, EatController, Settings, CameraController
local player = Players.LocalPlayer
local templates: { [string]: Sound } = {}
local eatSounds: { [string]: { Sound } } = {}
local eatGroup: SoundGroup
local uiGroup: SoundGroup

local MAX_VOICES = 6
local voices = 0
local combo = 0
local lastEatT = 0
local lastSmallT = 0
local variant = 0

local function group(name: string, warm: boolean): SoundGroup
	local g = Instance.new("SoundGroup")
	g.Name = name
	g.Volume = 1
	if warm then
		local eq = Instance.new("EqualizerSoundEffect")
		eq.HighGain = -9 -- мягче, без щелчков
		eq.MidGain = -1
		eq.LowGain = 2 -- чуть "теплее"
		eq.Priority = 1
		eq.Parent = g
		local rv = Instance.new("ReverbSoundEffect")
		rv.DecayTime = 0.7
		rv.Density = 0.6
		rv.Diffusion = 0.8
		rv.DryLevel = 0
		rv.WetLevel = -16
		rv.Priority = 2
		rv.Parent = g
		local comp = Instance.new("CompressorSoundEffect")
		comp.Threshold = -18
		comp.Ratio = 3
		comp.Attack = 0.005
		comp.Release = 0.15
		comp.Priority = 3
		comp.Parent = g
	end
	g.Parent = SoundService
	return g
end

local function make(id: string, vol: number, g: SoundGroup): Sound
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = vol
	s.SoundGroup = g
	s.Parent = SoundService
	return s
end

local function fire(t: Sound, pitch: number, vol: number)
	local s = t:Clone()
	s.PlaybackSpeed = pitch
	s.Volume = vol
	s.Parent = SoundService
	voices += 1
	s:Play()
	s.Ended:Once(function()
		voices -= 1
		s:Destroy()
	end)
end

function Audio.play(name: string, pitch: number?, vol: number?)
	if not Settings.get("sound") then
		return
	end
	local t = templates[name]
	if t then
		fire(t, pitch or 1, vol or t.Volume)
	end
end

-- один "поп" поедания
local function eatPop(rel: number)
	if not Settings.get("sound") then
		return
	end
	local now = os.clock()
	if now - lastEatT > Config.EatComboGap then
		combo = 0
	end
	lastEatT = now

	local kind, base
	if rel > 0.45 then
		kind, base = "big", 1.05 - rel * 0.35 -- крупное: глубокий мягкий "бум"
	elseif rel > 0.15 then
		kind, base = "mid", 0.95
	else
		kind, base = "small", 1.15
		-- мелочь сыплется десятками: не чаще ~14 раз в секунду
		if now - lastSmallT < 0.07 then
			return
		end
		lastSmallT = now
	end
	if voices >= MAX_VOICES and kind ~= "big" then
		return
	end

	combo += 1
	local semi = Config.EatMelody[((combo - 1) % #Config.EatMelody) + 1]
	-- у крупного своя высота, мелодия только слегка его окрашивает
	local pitch = if kind == "big" then base * 2 ^ (semi / 48) else base * 2 ^ (semi / 12)
	pitch *= 1 + (math.random() - 0.5) * 0.03 -- живой разброс

	local list = eatSounds[kind]
	variant = variant % #list + 1
	local vol = Config.EatVolume * (0.85 + math.random() * 0.15) * (if kind == "big" then 1.3 else 1)
	fire(list[variant], pitch, vol)
end

function Audio.init(_, controllers)
	Hole = controllers.HoleController
	EatController = controllers.EatController
	Settings = controllers.SettingsPanel
	CameraController = controllers.CameraController
end

function Audio.start()
	eatGroup = group("EatSfx", true)
	uiGroup = group("UiSfx", false)
	for name, id in Config.Sounds do
		templates[name] = make(id, 0.45, uiGroup)
	end
	for kind, ids in Config.EatSounds do
		eatSounds[kind] = {}
		for _, id in ids do
			table.insert(eatSounds[kind], make(id, Config.EatVolume, eatGroup))
		end
	end

	EatController.ate.Event:Connect(function(_, itemSize)
		local rel = itemSize / Hole.size()
		eatPop(rel)
		if rel > 0.45 then
			CameraController.shake(rel * 0.06)
		end
	end)

	local lastLevel = Growth.level(Hole.size())
	player:GetAttributeChangedSignal("HoleSize"):Connect(function()
		local lv = Growth.level(Hole.size())
		if lv > lastLevel then
			Audio.play("level", 1, 0.4)
		end
		lastLevel = lv
	end)

	Net.event("Notify").OnClientEvent:Connect(function()
		Audio.play("notify", 1, 0.35)
	end)
	Net.event("Fx").OnClientEvent:Connect(function(kind)
		if kind == "trophy" or kind == "reward" or kind == "newKind" then
			Audio.play("reward", 1, 0.35)
		elseif kind == "worldLoaded" or kind == "collapsed" then
			Audio.play("level", 0.8, 0.45)
		end
	end)

	-- музыка по кругу, тихо, чтобы не перебивать "попы"
	local music = make(Config.Music[1], Config.MusicVolume, uiGroup)
	-- на входе начинаем с тишины и плавно прибавляем
	music.Volume = 0
	game:GetService("TweenService")
		:Create(music, TweenInfo.new(Config.MusicFadeIn, Enum.EasingStyle.Sine), { Volume = Config.MusicVolume })
		:Play()
	local i = 1
	music.Ended:Connect(function()
		i = i % #Config.Music + 1
		music.SoundId = Config.Music[i]
		music:Play()
	end)
	local function upd()
		if Settings.get("music") then
			if not music.IsPlaying then
				music:Play()
			end
		else
			music:Pause()
		end
	end
	Settings.changed:Connect(upd)
	upd()

	-- быстрая кнопка музыки внизу рядом с PvP
	local UiKit = require(script.Parent.Parent.Ui.UiKit)
	local btn = UiKit.button(UiKit.screen(), "", UiKit.colors.purple, function()
		Settings.toggle("music")
	end)
	btn.AnchorPoint = Vector2.new(0.5, 1)
	btn.Position = UDim2.new(0.5, 130, 1, -16)
	btn.Size = UDim2.fromOffset(56, 52)
	btn.TextSize = 26
	local function icon()
		btn.Text = if Settings.get("music") then "🎵" else "🔇"
		btn.BackgroundColor3 = if Settings.get("music") then UiKit.colors.purple else UiKit.colors.gray
	end
	Settings.changed:Connect(icon)
	icon()
end

return Audio
