-- Свои звуки движения вместо стандартных звуков Roblox (их у персонажа глушим):
--   шаги     на каждую поверхность свой звук (по локации), два шага за цикл бега (Pose.phase),
--            поэтому темп растёт со скоростью; высота звука не растёт, только чуть гуляет
--   прыжок   короткий толчок; приземление: глухой удар, громче после высокого прыжка
--   скольжение  шорох, пока скользишь; стена: шаги по стене; дыхание: тихо, чаще на скорости
-- Ветер на скорости в Audio.luau, рывок и Surge свистят в своих контроллерах.
-- Громкости в Config.Sounds (Step*, Land, Slide, Breath): тише звуков опасностей.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local State = require(script.Parent.Parent.State)
local Sfx = require(script.Parent.Parent.Sfx)
local Pose = require(script.Parent.Pose)
local FootDust = require(script.Parent.FootDust)
local WallRun = require(script.Parent.WallRun)
local Config = require(game:GetService("ReplicatedStorage").Shared.Config)

local Footsteps = {}

local player = Players.LocalPlayer
local rng = Random.new()

-- шаг по локации (поверхность плиток)
local STEP = {
	School = "StepTile",
	Parking = "StepMetal",
	Hell = "StepRock",
	Forest = "StepWood",
	Cave = "StepStone",
}

-- стандартные звуки персонажа Roblox (RbxCharacterSounds): глушим
local DEFAULT = {
	Running = true,
	Jumping = true,
	Landing = true,
	FreeFalling = true,
	GettingUp = true,
	Climbing = true,
	Splash = true,
	Swimming = true,
}

local function mute(s: Instance)
	if s:IsA("Sound") and DEFAULT[s.Name] then
		s.Volume = 0
		s:GetPropertyChangedSignal("Volume"):Connect(function()
			if s.Volume ~= 0 then
				s.Volume = 0
			end
		end)
	end
end

local function hookCharacter(c: Model)
	for _, d in c:GetDescendants() do
		mute(d)
	end
	c.DescendantAdded:Connect(mute)
end

local lastHalf = -1
local wallHalf = -1
local wasAir = false
local lastVy = 0
local slideSound: Sound? = nil
local wasSliding = false

local function step(volume: number?)
	local name = STEP[player:GetAttribute("TR_Loc") or ""] or "StepTile"
	local base = Config.Sounds[name].volume
	Sfx.play(name, { pitch = rng:NextNumber(0.92, 1.08), volume = base * (volume or 1) })
end

local function tick(dt: number)
	local c = player.Character
	local h = c and c:FindFirstChildOfClass("Humanoid")
	local root = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not h or not root or not State.onTrack() then
		wasAir = false
		lastHalf = -1
		return
	end
	local running = State.running() and not State.stunned()
	local air = h.FloorMaterial == Enum.Material.Air
	local vy = root.AssemblyLinearVelocity.Y
	local speed = player:GetAttribute("TR_Speed") or Config.Move.BaseSpeed
	local k = math.clamp((speed - Config.Move.BaseSpeed) / 40, 0, 1)
	local sliding = State.sliding()

	-- шаги: два за цикл бега (фаза ноги переходит через 0 и π)
	local half = math.floor(Pose.phase / math.pi)
	if running and not air and not sliding and not WallRun.isActive() then
		if lastHalf >= 0 and half ~= lastHalf then
			step(0.85 + 0.3 * k)
			FootDust.puff(if half == 0 then 1 else -1, 1)
		end
	end
	lastHalf = half

	-- бег по стене: шаги по стене чаще, чуть выше
	if WallRun.isActive() then
		local wh = math.floor(os.clock() * 11 / math.pi)
		if wallHalf >= 0 and wh ~= wallHalf then
			Sfx.play("StepTile", { pitch = rng:NextNumber(1.05, 1.15), volume = Config.Sounds.StepTile.volume * 0.9 })
		end
		wallHalf = wh
	else
		wallHalf = -1
	end

	-- прыжок: толчок ногой и короткий выдох воздуха; приземление: удар по скорости падения
	if running then
		if not wasAir and air and vy > 10 then
			step(1.1)
			Sfx.play("Whoosh", { pitch = 1.7, volume = 0.05 })
		elseif wasAir and not air and lastVy < -8 then
			local hard = math.clamp((-lastVy - 8) / 60, 0, 1)
			Sfx.play("Land", { pitch = rng:NextNumber(0.95, 1.05) - 0.12 * hard, volume = Config.Sounds.Land.volume * (0.55 + 0.9 * hard) })
			step(0.8)
			FootDust.puff(0, 1.6 + 1.4 * hard)
		end
	end
	wasAir = air
	lastVy = vy

	-- скольжение: шорох, пока скользишь, потом быстро затихает
	if sliding and not wasSliding and running then
		local s = Sfx.loop("Slide")
		if s then
			s.Looped = false
			s.Volume = Config.Sounds.Slide.volume
			s.PlaybackSpeed = rng:NextNumber(0.95, 1.1)
			s:Play()
			if slideSound then
				slideSound:Destroy()
			end
			slideSound = s
		end
	end
	if slideSound and not sliding then
		slideSound.Volume -= dt * 1.2
		if slideSound.Volume <= 0 then
			slideSound:Destroy()
			slideSound = nil
		end
	end
	wasSliding = sliding
end

function Footsteps.start()
	if player.Character then
		hookCharacter(player.Character)
	end
	player.CharacterAdded:Connect(hookCharacter)
	RunService.RenderStepped:Connect(tick)

	-- дыхание: тихая петля, на скорости громче и чаще (только в забеге)
	local breath = Sfx.loop("Breath")
	local maxVol = Config.Sounds.Breath.volume
	RunService.RenderStepped:Connect(function(dt)
		if not breath then
			return
		end
		local speed = player:GetAttribute("TR_Speed") or Config.Move.BaseSpeed
		local k = math.clamp((speed - Config.Move.BaseSpeed) / 40, 0, 1)
		local target = if State.running() then maxVol * (0.45 + 0.55 * k) else 0
		breath.Volume += (target - breath.Volume) * math.min(1, dt * 2)
		breath.PlaybackSpeed = 0.95 + 0.3 * k
		if breath.Volume > 0.005 and not breath.IsPlaying then
			breath:Play()
		elseif breath.Volume <= 0.005 and breath.IsPlaying then
			breath:Stop()
		end
	end)
end

return Footsteps
