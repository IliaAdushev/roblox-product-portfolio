-- Частицы из-под ног (разбор статей про ощущение скорости: следы и частицы у земли делают скорость
-- заметной). На каждом шаге из-под ноги вылетает горсть частиц по теме локации:
--   ад искры, лес листья и земля, пещера кристальная крошка, школа пыль, парковка пыль и мусор.
-- Частицы остаются в мире, а игрок бежит дальше: они уносятся назад по низу экрана. Чем выше
-- скорость, тем быстрее и дальше летят. Их немного (несколько штук на шаг), путь не закрывают;
-- на телефоне вдвое меньше. Видны только у себя. Шаги считает Footsteps и зовёт FootDust.puff.

local Players = game:GetService("Players")

local State = require(script.Parent.Parent.State)
local Config = require(game:GetService("ReplicatedStorage").Shared.Config)

local FootDust = {}

local player = Players.LocalPlayer

local DUST = "rbxasset://textures/particles/smoke_main.dds"
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"

type Style = {
	texture: string,
	color: ColorSequence,
	glow: number,
	size: number,
	life: number,
	fall: number, -- ускорение вниз (крошка падает, пыль висит)
	alpha: number, -- прозрачность в начале
}

local STYLE: { [string]: Style } = {
	Hell = {
		texture = SPARK,
		color = ColorSequence.new(Color3.fromRGB(255, 210, 120), Color3.fromRGB(255, 90, 40)),
		glow = 1,
		size = 0.35,
		life = 0.45,
		fall = 30,
		alpha = 0,
	},
	Forest = {
		texture = DUST,
		color = ColorSequence.new(Color3.fromRGB(120, 175, 70), Color3.fromRGB(125, 92, 58)),
		glow = 0,
		size = 0.7,
		life = 0.55,
		fall = 18,
		alpha = 0.25,
	},
	Cave = {
		texture = SPARK,
		color = ColorSequence.new(Color3.fromRGB(220, 190, 255), Color3.fromRGB(120, 230, 255)),
		glow = 0.7,
		size = 0.3,
		life = 0.5,
		fall = 26,
		alpha = 0,
	},
	School = {
		texture = DUST,
		color = ColorSequence.new(Color3.fromRGB(235, 232, 222)),
		glow = 0,
		size = 1,
		life = 0.6,
		fall = -2,
		alpha = 0.45,
	},
	Parking = {
		texture = DUST,
		color = ColorSequence.new(Color3.fromRGB(205, 190, 170), Color3.fromRGB(120, 112, 104)),
		glow = 0,
		size = 0.85,
		life = 0.55,
		fall = 8,
		alpha = 0.35,
	},
}

local holder: Part? = nil
local emitter: ParticleEmitter? = nil
local styled = ""

local function make(): (Part, ParticleEmitter)
	if holder and emitter and holder.Parent then
		return holder, emitter
	end
	local p = Instance.new("Part")
	p.Name = "TR_FootDust"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.new(0.8, 0.1, 0.8)
	local pe = Instance.new("ParticleEmitter")
	pe.Enabled = false
	pe.EmissionDirection = Enum.NormalId.Top
	pe.SpreadAngle = Vector2.new(55, 55)
	pe.Rotation = NumberRange.new(0, 360)
	pe.RotSpeed = NumberRange.new(-200, 200)
	pe.Drag = 3
	pe.LockedToPart = false
	pe.Parent = p
	p.Parent = workspace
	holder, emitter = p, pe
	styled = ""
	return p, pe
end

local function style(pe: ParticleEmitter, loc: string)
	if styled == loc then
		return
	end
	styled = loc
	local s = STYLE[loc] or STYLE.School
	pe.Texture = s.texture
	pe.Color = s.color
	pe.LightEmission = s.glow
	pe.Lifetime = NumberRange.new(s.life * 0.6, s.life)
	pe.Acceleration = Vector3.new(0, -s.fall, 0)
	pe.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, s.size),
		NumberSequenceKeypoint.new(1, s.size * 0.3),
	})
	pe.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, s.alpha),
		NumberSequenceKeypoint.new(0.6, math.min(1, s.alpha + 0.3)),
		NumberSequenceKeypoint.new(1, 1),
	})
end

-- горсть частиц из-под ноги. side = какая нога (1 правая, -1 левая, 0 обе: приземление),
-- power = сила (1 шаг, больше = приземление)
function FootDust.puff(side: number, power: number)
	local c = player.Character
	local h = c and c:FindFirstChildOfClass("Humanoid")
	local root = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not h or not root or not State.running() then
		return
	end
	local p, pe = make()
	style(pe, player:GetAttribute("TR_Loc") or "School")
	local speed = player:GetAttribute("TR_Speed") or Config.Move.BaseSpeed
	local k = math.clamp((speed - Config.Move.BaseSpeed) / 40, 0, 1)
	-- нога ставится чуть впереди тела: там частицы видно по низу экрана, дальше они уносятся назад
	local feet = h.HipHeight + root.Size.Y / 2 - 0.1
	local fwd = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	local right = root.CFrame.RightVector
	p.CFrame = CFrame.new(root.Position - Vector3.new(0, feet, 0) + fwd * (2.2 + 2 * k) + right * (0.7 * side))
	pe.Speed = NumberRange.new(3 + 5 * k, 6 + 12 * k)
	local n = math.floor((2 + 3 * k) * power + 0.5)
	if State.touchMode then
		n = math.max(1, math.floor(n / 2))
	end
	pe:Emit(n)
end

return FootDust
