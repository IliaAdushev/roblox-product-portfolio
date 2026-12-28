--!strict
-- Одноразовые эффекты от сервера: цифры урона, искры, надписи "БЛОК", "ПАРИРОВАНИЕ", "ОТСКОК".
-- Звуки появятся в P5.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Net = require(ReplicatedStorage.Shared.Net)
local CombatConfig = require(ReplicatedStorage.Shared.Config.Combat)
local Hud = require(script.Parent.Hud)
local CombatInput = require(script.Parent.CombatInput)
local ViewModel = require(script.Parent.ViewModel)
local CharacterVisuals = require(script.Parent.CharacterVisuals)
local Settings = require(script.Parent.Settings)
local Sounds = require(script.Parent.Sounds)
local UiStyle = require(script.Parent.UiStyle)

local Fx = {}

local player = Players.LocalPlayer

local MATERIAL_SPARK: { [string]: Color3 } = {
	Wood = Color3.fromRGB(170, 120, 70),
	WoodPlanks = Color3.fromRGB(170, 120, 70),
	Sand = Color3.fromRGB(230, 210, 150),
	Grass = Color3.fromRGB(110, 170, 80),
	Metal = Color3.fromRGB(255, 220, 120),
	DiamondPlate = Color3.fromRGB(255, 220, 120),
}

local function anchor(position: Vector3): Attachment
	local a = Instance.new("Attachment")
	a.WorldPosition = position
	a.Parent = workspace.Terrain
	Debris:AddItem(a, 1.5)
	return a
end

local function sparks(position: Vector3, color: Color3, count: number, speed: number)
	local a = anchor(position)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(color)
	emitter.LightEmission = 1
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.18), NumberSequenceKeypoint.new(1, 0) })
	emitter.Lifetime = NumberRange.new(0.15, 0.35)
	emitter.Speed = NumberRange.new(speed * 0.5, speed)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Drag = 6
	emitter.Rate = 0
	emitter.Parent = a
	emitter:Emit(count)
end

-- Всплывающая надпись или цифра в мире.
local function popup(position: Vector3, text: string, color: Color3, size: number)
	local a = anchor(position)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(240, 50)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 80
	gui.Adornee = a
	gui.StudsOffsetWorldSpace = Vector3.new(0, 0.5, 0)
	gui.Parent = a
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.FontFace = UiStyle.from(Enum.Font.GothamBlack)
	label.TextSize = size
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.2
	label.Text = text
	label.Parent = gui
	local info = TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(gui, info, { StudsOffsetWorldSpace = Vector3.new(0, 2.5, 0) }):Play()
	TweenService:Create(label, info, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
end

------------------------------------------------------------------------
-- Снаряды: сервер присылает старт (точка, скорость, гравитация), полёт рисуем сами
------------------------------------------------------------------------

type Flying = { part: BasePart, origin: Vector3, velocity: Vector3, gravity: number, born: number }
local flying: { [number]: Flying } = {}
local projectileFolder: Folder

local function spawnProjectile(payload: { [string]: any })
	local origin: Vector3 = payload.p
	local velocity: Vector3 = payload.v
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	local color: Color3 = if typeof(payload.c) == "Color3" then payload.c else Color3.fromRGB(200, 200, 200)
	p.Color = color
	if payload.kind == "Spell" then
		local d = (payload.r or 0.5) * 2
		p.Shape = Enum.PartType.Ball
		p.Size = Vector3.new(d, d, d)
		p.Material = Enum.Material.Neon
		local light = Instance.new("PointLight")
		light.Color = color
		light.Range = 10
		light.Brightness = 2
		light.Parent = p
	elseif payload.kind == "Knife" then
		p.Size = Vector3.new(0.1, 0.1, 0.8)
		p.Material = Enum.Material.Metal
	else
		p.Size = Vector3.new(0.12, 0.12, if payload.kind == "Bolt" then 1.4 else 2)
		p.Material = Enum.Material.Wood
	end
	p.CFrame = CFrame.lookAt(origin, origin + velocity)
	p.Parent = projectileFolder
	local sound = if payload.kind == "Arrow"
		then "Bow"
		elseif payload.kind == "Bolt" then "Crossbow"
		elseif payload.kind == "Knife" then "Knife"
		elseif payload.spell == "Fireball" then "Fireball"
		else "Bolt"
	Sounds.playAt(sound, origin)
	flying[payload.id] = { part = p, origin = origin, velocity = velocity, gravity = payload.g or 0, born = os.clock() }
end

local function endProjectile(payload: { [string]: any })
	local f = flying[payload.id]
	flying[payload.id] = nil
	if f then
		f.part:Destroy()
	end
	local pos: Vector3? = payload.p
	if typeof(pos) == "Vector3" then
		if payload.kind == "Spell" then
			sparks(pos, Color3.fromRGB(150, 200, 255), 25, 14)
		else
			sparks(pos, Color3.fromRGB(220, 200, 160), 8, 8)
		end
	end
end

local function stepProjectiles()
	local now = os.clock()
	for _, f in flying do
		local t = now - f.born
		local position = f.origin + f.velocity * t + Vector3.new(0, -0.5 * f.gravity * t * t, 0)
		local velocity = f.velocity + Vector3.new(0, -f.gravity * t, 0)
		f.part.CFrame = CFrame.lookAt(position, position + velocity)
		if t > 6 then
			f.part:Destroy()
		end
	end
end

local function explosion(position: Vector3, radius: number)
	local ball = Instance.new("Part")
	ball.Shape = Enum.PartType.Ball
	ball.Anchored = true
	ball.CanCollide = false
	ball.CanQuery = false
	ball.CanTouch = false
	ball.Material = Enum.Material.Neon
	ball.Color = Color3.fromRGB(255, 140, 40)
	ball.Transparency = 0.3
	ball.Size = Vector3.new(1, 1, 1)
	ball.CFrame = CFrame.new(position)
	ball.Parent = projectileFolder
	local info = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(ball, info, { Size = Vector3.new(radius * 2, radius * 2, radius * 2), Transparency = 1 }):Play()
	Debris:AddItem(ball, 0.5)
	sparks(position, Color3.fromRGB(255, 160, 60), 40, 20)
end

-- Волна душ: светящаяся стена летит вперёд и тает.
local function soulWave(origin: Vector3, direction: any, range: number)
	if typeof(direction) ~= "Vector3" then
		return
	end
	local dir = direction :: Vector3
	local wave = Instance.new("Part")
	wave.Anchored = true
	wave.CanCollide = false
	wave.CanQuery = false
	wave.CanTouch = false
	wave.Material = Enum.Material.Neon
	wave.Color = Color3.fromRGB(120, 230, 255)
	wave.Transparency = 0.2
	wave.Size = Vector3.new(4, 5, 0.6)
	wave.CFrame = CFrame.lookAt(origin, origin + dir)
	wave.Parent = projectileFolder
	local info = TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(wave, info, {
		CFrame = CFrame.lookAt(origin + dir * range, origin + dir * (range + 1)),
		Size = Vector3.new(range * 0.6, 6, 0.6),
		Transparency = 1,
	}):Play()
	Debris:AddItem(wave, 0.6)
end

local function isMe(model: any): boolean
	return model ~= nil and model == player.Character
end

-- Удар в голову: картинка на миг расплывается, потом приходит в себя.
local function daze()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local cfg = CombatConfig.HeadHit
	local blur = Instance.new("BlurEffect")
	blur.Name = "BC_Daze"
	blur.Size = cfg.BlurSize
	blur.Parent = camera
	TweenService:Create(blur, TweenInfo.new(cfg.Time, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = 0 }):Play()
	Debris:AddItem(blur, cfg.Time + 0.1)
end

-- Короткая тряска камеры, когда бьют тебя.
local function shake(strength: number)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	task.spawn(function()
		local stop = os.clock() + 0.15
		while os.clock() < stop do
			humanoid.CameraOffset = Vector3.new((math.random() - 0.5) * strength, (math.random() - 0.5) * strength, 0)
			task.wait()
		end
		humanoid.CameraOffset = Vector3.zero
	end)
end

-- Hit-stop: оружие на миг замирает в момент удара (тяжёлое дольше), так удар ощущается весомым.
local function hitStop(model: any, duration: number)
	if typeof(model) ~= "Instance" or not model:IsA("Model") then
		return
	end
	if model == player.Character then
		ViewModel.hitStop(duration)
	else
		CharacterVisuals.hitStop(model, duration)
	end
end

local function weightOf(model: any): number
	if typeof(model) == "Instance" then
		local weapon = model:GetAttribute("BC_Weapon")
		if type(weapon) == "string" then
			return CombatInput.weight(weapon)
		end
	end
	return 0.5
end

local function onFx(payload: any)
	if type(payload) ~= "table" then
		return
	end
	local kind = payload.k
	local p: Vector3? = payload.p
	if kind == "Denied" then
		if payload.r == "Stamina" then
			Hud.message("Не хватает стамины")
		elseif payload.r == "Late" then
			Hud.message("Поздно: замах уже заперт")
		elseif payload.r == "Mana" then
			Hud.message("Не хватает маны")
		elseif payload.r == "Ammo" then
			Hud.message("Боеприпасы кончились")
		elseif payload.r == "Kills" then
			Hud.message(`Нужно {payload.a or 2} убийства за жизнь`)
		end
		return
	elseif kind == "Proj" then
		spawnProjectile(payload)
		return
	elseif kind == "ProjEnd" then
		endProjectile(payload)
		return
	end
	if typeof(p) ~= "Vector3" then
		return
	end
	local pos = p :: Vector3

	if kind == "Hit" then
		local amount = math.floor((payload.a or 0) + 0.5)
		local color = Color3.fromRGB(255, 255, 255)
		local text = tostring(amount)
		if payload.z == "Head" then
			color = Color3.fromRGB(255, 150, 40)
			text ..= " в голову"
		end
		if payload.s == "Slide" then
			text = "ПОДСЕЧКА " .. text
			color = Color3.fromRGB(255, 200, 120)
		end
		if payload.s == "Riposte" then
			text = "РИПОСТ " .. text
			color = Color3.fromRGB(255, 230, 60)
		end
		if isMe(payload.m) then
			color = Color3.fromRGB(255, 70, 70)
			shake(0.35)
			if payload.z == "Head" then
				daze()
			end
		end
		-- тяжёлое оружие бьёт глуше и ниже, лёгкое звонче
		Sounds.playAt("Hit", pos, 1.15 - 0.35 * weightOf(payload.by))
		local victim = payload.m
		if typeof(victim) == "Instance" and victim:IsA("Model") and not isMe(victim) then
			local by = payload.by
			local attackDir = if typeof(by) == "Instance" then by:GetAttribute("BC_Dir") else nil
			CharacterVisuals.hitReact(victim, if type(attackDir) == "string" then attackDir else nil, 0.6 + 0.6 * weightOf(by))
		end
		if payload.s == "Melee" or payload.s == "Riposte" then
			hitStop(payload.by, 0.04 + 0.05 * weightOf(payload.by))
		end
		if Settings.get().damageNumbers then
			popup(pos, text, color, if payload.z == "Head" then 30 else 26)
		end
		sparks(pos, Color3.fromRGB(200, 30, 30), 14, 10)
	elseif kind == "Block" then
		popup(pos, `БЛОК -{payload.a or 0}`, Color3.fromRGB(110, 210, 255), 22)
		Sounds.playAt("Block", pos, 1.15 - 0.3 * weightOf(payload.by))
		sparks(pos, Color3.fromRGB(255, 230, 150), 18, 16)
		hitStop(payload.by, 0.07)
		hitStop(payload.m, 0.07)
	elseif kind == "Parry" then
		popup(pos, "ПАРИРОВАНИЕ", Color3.fromRGB(255, 80, 90), 28)
		Sounds.playAt("Parry", pos)
		sparks(pos, Color3.fromRGB(255, 255, 255), 30, 22)
		hitStop(payload.by, 0.09)
		hitStop(payload.m, 0.09)
	elseif kind == "Chamber" then
		-- перехват: клинки встретились, удар врага отбит, твой идёт дальше
		popup(pos, "ПЕРЕХВАТ", Color3.fromRGB(255, 200, 80), 28)
		Sounds.playAt("Parry", pos)
		sparks(pos, Color3.fromRGB(255, 240, 200), 34, 24)
		hitStop(payload.by, 0.09)
		hitStop(payload.m, 0.05)
	elseif kind == "Kick" then
		-- пинок: глухой удар, тот, кого пнули, отлетает назад
		popup(pos + Vector3.new(0, 1.2, 0), if payload.b then "ПИНОК: БЛОК СЛОМАН" else "ПИНОК", Color3.fromRGB(235, 170, 90), 24)
		Sounds.playAt("Kick", pos)
		hitStop(payload.by, 0.06)
		local victim = payload.m
		local push = payload.d
		if victim == player.Character and typeof(push) == "Vector3" then
			local root = victim:FindFirstChild("HumanoidRootPart")
			local attachment = root and root:FindFirstChild("RootAttachment")
			if root and attachment and attachment:IsA("Attachment") then
				local v = Instance.new("LinearVelocity")
				v.Name = "BC_KickPush"
				v.Attachment0 = attachment
				v.RelativeTo = Enum.ActuatorRelativeTo.World
				v.ForceLimitMode = Enum.ForceLimitMode.PerAxis
				v.MaxAxesForce = Vector3.new(4e4, 0, 4e4)
				v.VectorVelocity = Vector3.new(push.X, 0, push.Z)
				v.Parent = root
				Debris:AddItem(v, 0.15)
			end
			ViewModel.hitStop(0.12)
		end
	elseif kind == "GuardBreak" then
		popup(pos, "ПРОБИТИЕ БЛОКА", Color3.fromRGB(255, 60, 40), 28)
		Sounds.playAt("GuardBreak", pos)
		sparks(pos, Color3.fromRGB(255, 120, 60), 30, 18)
	elseif kind == "Bounce" then
		popup(pos, "ОТСКОК", Color3.fromRGB(255, 200, 120), 22)
		Sounds.playAt(Sounds.bounceFor(payload.mat), pos)
		sparks(pos, MATERIAL_SPARK[payload.mat or ""] or Color3.fromRGB(220, 220, 220), 20, 14)
	elseif kind == "Flinch" then
		popup(pos + Vector3.new(0, 1, 0), "ПРЕРВАН", Color3.fromRGB(200, 200, 255), 20)
	elseif kind == "SlideSweep" then
		sparks(pos - Vector3.new(0, 2.5, 0), Color3.fromRGB(200, 190, 160), 30, 12)
	elseif kind == "Charged" then
		popup(pos + Vector3.new(0, 3, 0), "МЕЧ ЗАРЯЖЕН", Color3.fromRGB(120, 230, 255), 24)
		Sounds.playAt("Magic", pos)
		sparks(pos, Color3.fromRGB(120, 230, 255), 30, 10)
	elseif kind == "SoulWave" then
		soulWave(pos, payload.d, payload.r or 25)
		Sounds.playAt("SoulWave", pos)
	elseif kind == "Explosion" then
		explosion(pos, payload.r or 6)
		Sounds.playAt("Explosion", pos)
	elseif kind == "Absorb" then
		popup(pos + Vector3.new(0, 1, 0), `ОБЕРЕГ ({payload.a or 0})`, Color3.fromRGB(120, 230, 200), 22)
		Sounds.playAt("Magic", pos)
		sparks(pos, Color3.fromRGB(120, 230, 200), 20, 12)
	elseif kind == "Reflect" then
		popup(pos + Vector3.new(0, 1, 0), "ОТРАЖЕНИЕ", Color3.fromRGB(170, 140, 255), 26)
		Sounds.playAt("Magic", pos)
		sparks(pos, Color3.fromRGB(170, 140, 255), 30, 18)
	elseif kind == "HyperArmor" then
		popup(pos + Vector3.new(0, 1, 0), "ГИПЕРБРОНЯ", Color3.fromRGB(255, 170, 60), 20)
	end
end

function Fx.start()
	projectileFolder = Instance.new("Folder")
	projectileFolder.Name = "BC_Projectiles"
	projectileFolder.Parent = workspace
	RunService.RenderStepped:Connect(stepProjectiles)
	Net.combatFx().OnClientEvent:Connect(onFx)
end

return Fx
