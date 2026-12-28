--!strict
-- Звуки тела всех бойцов рядом: шаги по материалу под ногами и тяжёлое дыхание, когда выдохся.
-- Стандартный звук бега Roblox глушим: вместо него свои шаги в такт пройденному пути.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local Attr = require(ReplicatedStorage.Shared.Combat.Attr)
local Config = require(ReplicatedStorage.Shared.Config.BodySounds)
local CombatInput = require(script.Parent.CombatInput)

local BodySounds = {}

local MUTED = { Running = true, Landing = true }

type Track = {
	travelled: number,
	lastPos: Vector3?,
	wasAir: boolean,
	lastIndex: number,
	breath: Sound?,
	breathLevel: number,
}

local tracks: { [Model]: Track } = setmetatable({}, { __mode = "k" }) :: any

local function group(): SoundGroup?
	local g = SoundService:FindFirstChild("Master")
	return if g and g:IsA("SoundGroup") then g else nil
end

-- глушим стандартные шаги и приземление Roblox (они одинаковые на любом полу)
local function muteDefault(root: BasePart)
	for _, child in root:GetChildren() do
		if child:IsA("Sound") and MUTED[child.Name] and child.Volume > 0 then
			child.Volume = 0
		end
	end
end

local function setFor(material: Enum.Material): Config.StepSet
	return Config.Sets[Config.Materials[material.Name] or "Hard"]
end

local function playStep(track: Track, root: BasePart, material: Enum.Material, loudness: number, weight: number)
	local set = setFor(material)
	-- не повторяем одну и ту же запись два шага подряд
	local index = math.random(1, #set.ids)
	if index == track.lastIndex and #set.ids > 1 then
		index = index % #set.ids + 1
	end
	track.lastIndex = index
	local s = Instance.new("Sound")
	s.SoundId = set.ids[index]
	s.Volume = set.volume * loudness
	s.PlaybackSpeed = set.pitch * (1 - Config.HeavyPitch * weight) * (1 + (math.random() - 0.5) * 0.12)
	s.RollOffMaxDistance = Config.HearDistance
	s.RollOffMinDistance = 6
	s.SoundGroup = group()
	s.Parent = root
	s:Play()
	s.Ended:Once(function()
		s:Destroy()
	end)
end

local function updateBreath(track: Track, model: Model, root: BasePart, dt: number)
	local stamina = model:GetAttribute(Attr.Stamina)
	local maxStamina = model:GetAttribute(Attr.MaxStamina)
	local fraction = if type(stamina) == "number" and type(maxStamina) == "number" and maxStamina > 0
		then stamina / maxStamina
		else 1
	local cfg = Config.Breath
	local want = math.clamp((cfg.Below - fraction) / cfg.Below * 2, 0, 1)
	track.breathLevel += (want - track.breathLevel) * math.clamp(dt * cfg.FadeSpeed, 0, 1)

	local breath = track.breath
	if track.breathLevel < 0.02 then
		if breath and breath.IsPlaying then
			breath:Stop()
		end
		return
	end
	if not breath or breath.Parent ~= root then
		local s = Instance.new("Sound")
		s.Name = "BC_Breath"
		s.SoundId = cfg.id
		s.Looped = true
		s.RollOffMaxDistance = cfg.HearDistance
		s.RollOffMinDistance = 4
		s.SoundGroup = group()
		s.Parent = root
		track.breath = s
		breath = s
	end
	assert(breath, "breath sound")
	breath.Volume = cfg.Volume * track.breathLevel
	if not breath.IsPlaying then
		breath:Play()
	end
end

local function update(model: Model, isMe: boolean, dt: number)
	local root = model:FindFirstChild("HumanoidRootPart")
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not (root and root:IsA("BasePart") and humanoid) then
		return
	end
	local track = tracks[model]
	if not track then
		track = { travelled = 0, lastPos = nil, wasAir = false, lastIndex = 0, breath = nil, breathLevel = 0 }
		tracks[model] = track
	end
	muteDefault(root)
	if humanoid.Health <= 0 then
		local breath = track.breath
		if breath then
			breath:Stop()
		end
		return
	end
	updateBreath(track, model, root, dt)

	local pos = root.Position
	local last = track.lastPos or pos
	track.lastPos = pos
	local material = humanoid.FloorMaterial
	local inAir = material == Enum.Material.Air
	local weapon = model:GetAttribute(Attr.Weapon)
	local weight = if type(weapon) == "string" then CombatInput.weight(weapon) else 0.5
	local own = if isMe then Config.OwnVolume else 1

	if inAir then
		track.wasAir = true
		return
	end
	if track.wasAir then
		-- приземление: громкий шаг и отсчёт заново
		track.wasAir = false
		track.travelled = 0
		playStep(track, root, material, Config.LandVolume * own, weight)
		return
	end

	local step = Vector3.new(pos.X - last.X, 0, pos.Z - last.Z).Magnitude
	if dt <= 0 or step / dt < Config.MinSpeed or step > 10 then
		-- стоит на месте или телепортировался
		track.travelled = math.min(track.travelled, Config.Stride * 0.5)
		return
	end
	local sprinting = model:GetAttribute(Attr.Sprinting) == true
	local stride = if sprinting then Config.SprintStride else Config.Stride
	track.travelled += step
	if track.travelled >= stride then
		track.travelled -= stride
		playStep(track, root, material, (if sprinting then Config.SprintVolume else 1) * own, weight)
	end
end

function BodySounds.start()
	RunService.Heartbeat:Connect(function(dt)
		local me = Players.LocalPlayer.Character
		local camera = workspace.CurrentCamera
		local listener = if camera then camera.CFrame.Position else Vector3.zero
		for _, model in CollectionService:GetTagged(Attr.Combatant) do
			if model:IsA("Model") then
				local root = model:FindFirstChild("HumanoidRootPart")
				-- далеко: не считаем (всё равно не слышно)
				if root and root:IsA("BasePart") and (root.Position - listener).Magnitude <= Config.HearDistance then
					update(model, model == me, dt)
				end
			end
		end
	end)
end

return BodySounds
