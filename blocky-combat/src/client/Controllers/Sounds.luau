--!strict
-- Проигрывание звуков из Config/Sounds. Звуки идут через группу Master (громкость из настроек).

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local SoundsConfig = require(ReplicatedStorage.Shared.Config.Sounds)
local WeaponStats = require(ReplicatedStorage.Shared.Combat.WeaponStats)

local Sounds = {}

local function group(): SoundGroup?
	local g = SoundService:FindFirstChild("Master")
	return if g and g:IsA("SoundGroup") then g else nil
end

local function make(name: string, parent: Instance, pitchJitter: number?, pitchScale: number?): Sound?
	local def = SoundsConfig[name]
	if not def then
		return nil
	end
	local s = Instance.new("Sound")
	s.SoundId = def.id
	s.Volume = def.volume
	s.PlaybackSpeed = def.pitch * (pitchScale or 1) * (1 + (math.random() - 0.5) * (pitchJitter or 0.1))
	s.SoundGroup = group()
	s.RollOffMaxDistance = 120
	s.Parent = parent
	return s
end

-- Звук в точке мира (слышно тише издалека). pitchScale: ниже 1 = ниже и глуше (тяжёлое оружие).
function Sounds.playAt(name: string, position: Vector3, pitchScale: number?)
	local a = Instance.new("Attachment")
	a.WorldPosition = position
	a.Parent = workspace.Terrain
	local s = make(name, a, nil, pitchScale)
	if s then
		s:Play()
	end
	Debris:AddItem(a, 4)
end

-- Звук "в голове" (интерфейс, свои действия).
function Sounds.play(name: string)
	local s = make(name, SoundService, 0.05)
	if s then
		s:Play()
		Debris:AddItem(s, 4)
	end
end

-- Звук взмаха: укол, тяжёлый взмах (топоры, дробящее) или обычный.
function Sounds.swingFor(weaponId: string, dir: string): string
	if dir == "Center" then
		return "Thrust"
	end
	local def = WeaponStats.get(weaponId)
	if def.category == "Axes" or def.category == "Blunt" then
		return "SlashHeavy"
	end
	return "Slash"
end

-- Отскок: звук по материалу, в который упёрся клинок.
function Sounds.bounceFor(material: string?): string
	if material == "Wood" or material == "WoodPlanks" then
		return "BounceWood"
	elseif material == "Metal" or material == "DiamondPlate" or material == "CorrodedMetal" then
		return "BounceMetal"
	elseif material == "Sand" or material == "Grass" or material == "Fabric" or material == "Ground" then
		return "BounceSoft"
	end
	return "BounceStone"
end

return Sounds
