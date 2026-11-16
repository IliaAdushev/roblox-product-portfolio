-- Звуки на клиенте: Sfx.play("Shatter") или Sfx.play("Metal", { at = позиция, pitch = 1.1 }).
-- Список звуков и громкость: Config.Sounds. Без at звук «в голове» (не зависит от расстояния).

local SoundService = game:GetService("SoundService")
local ContentProvider = game:GetService("ContentProvider")
local Debris = game:GetService("Debris")

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)

local Sfx = {}

local folder = Instance.new("Folder")
folder.Name = "TR_Sfx"
folder.Parent = SoundService

local templates: { [string]: Sound } = {}

for name, def in Config.Sounds do
	local s = Instance.new("Sound")
	s.Name = name
	s.SoundId = "rbxassetid://" .. def.id
	s.Volume = def.volume
	s.Parent = folder
	templates[name] = s
end

task.spawn(function()
	local list = {}
	for _, s in templates do
		table.insert(list, s)
	end
	pcall(function()
		ContentProvider:PreloadAsync(list)
	end)
end)

function Sfx.play(name: string, opts: { at: Vector3?, pitch: number?, volume: number? }?)
	local t = templates[name]
	if not t then
		return
	end
	local o = opts or {}
	local s = t:Clone()
	s.PlaybackSpeed = o.pitch or 1
	if o.volume then
		s.Volume = o.volume
	end
	if o.at then
		local a = Instance.new("Attachment")
		a.WorldPosition = o.at
		a.Parent = workspace.Terrain
		s.RollOffMinDistance = 20
		s.RollOffMaxDistance = 300
		s.Parent = a
		Debris:AddItem(a, 8)
	else
		s.Parent = folder
		Debris:AddItem(s, 8)
	end
	s:Play()
end

-- постоянный звук (ветер): один экземпляр, управляем громкостью сами
function Sfx.loop(name: string): Sound?
	local t = templates[name]
	if not t then
		return nil
	end
	local s = t:Clone()
	s.Looped = true
	s.Volume = 0
	s.Parent = folder
	return s
end

return Sfx
