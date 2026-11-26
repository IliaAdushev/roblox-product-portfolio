-- Музыка: свой трек на каждую локацию и спокойный в лобби (Config.Music).
--   * смена трека плавная (перекрёстное затухание): на портале, при старте и в лобби
--   * на скорости насыщеннее: чуть громче, чуть быстрее и «ярче» (эквалайзер открывает верха)
--   * негромко: тише шагов и предупреждений
--   * выключатель в Settings (TR_Set_Music)

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local State = require(script.Parent.Parent.State)
local Config = require(game:GetService("ReplicatedStorage").Shared.Config)

local Music = {}

local player = Players.LocalPlayer
local M = Config.Music

local group: SoundGroup
local eq: EqualizerSoundEffect
local current: Sound? = nil
local currentKey: string? = nil
local fading: { Sound } = {}
local level = 0 -- 0..1 громкость текущего трека (нарастает при старте)

local function wantKey(): string
	if State.onTrack() then
		return player:GetAttribute("TR_Loc") or "School"
	end
	return "Lobby"
end

local function switch(key: string)
	if current then
		table.insert(fading, current)
	end
	currentKey = key
	local id = M.Tracks[key] or M.Tracks.Lobby
	local s = Instance.new("Sound")
	s.Name = "Music_" .. key
	s.SoundId = "rbxassetid://" .. id
	s.Looped = true
	s.Volume = 0
	s.SoundGroup = group
	s.Parent = group
	s:Play()
	current = s
	level = 0
end

local function step(dt: number)
	local key = wantKey()
	if key ~= currentKey then
		switch(key)
	end
	local on = player:GetAttribute("TR_Set_Music") ~= false
	local speed = player:GetAttribute("TR_Speed") or Config.Move.BaseSpeed
	local k = if State.running() then math.clamp((speed - Config.Move.BaseSpeed) / 40, 0, 1) else 0
	level = math.min(1, level + dt / M.FadeSeconds)
	local base = if key == "Lobby" then M.LobbyVolume else M.Volume * (0.8 + 0.45 * k)
	if current then
		current.Volume = if on then base * level else 0
		current.PlaybackSpeed = 1 + M.TempoUp * k
	end
	-- верха открываются на скорости: на старте музыка глуше, на полной скорости яркая
	eq.HighGain = -12 + 12 * k
	eq.MidGain = -3 + 3 * k
	for i = #fading, 1, -1 do
		local s = fading[i]
		s.Volume -= dt * (M.Volume / M.FadeSeconds) * 1.5
		if s.Volume <= 0.002 then
			s:Destroy()
			table.remove(fading, i)
		end
	end
end

function Music.start()
	group = Instance.new("SoundGroup")
	group.Name = "TR_Music"
	group.Volume = 1
	group.Parent = SoundService
	eq = Instance.new("EqualizerSoundEffect")
	eq.LowGain = 0
	eq.Parent = group
	RunService.RenderStepped:Connect(step)
end

return Music
