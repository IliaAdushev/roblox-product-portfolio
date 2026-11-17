-- Туман позади игрока. Рисуется только у себя (у каждого свой туман на своей дорожке).
-- Где он, считается той же формулой, что на сервере (Rules.fogP), поэтому смерть «честная».

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local State = require(script.Parent.Parent.State)
local Config = require(game:GetService("ReplicatedStorage").Shared.Config)

local Fog = {}

local player = Players.LocalPlayer
local model: Model? = nil

local function build(): Model
	local m = Instance.new("Model")
	m.Name = "TR_Fog"
	-- несколько слоёв: плотная стена и полупрозрачные «языки» перед ней
	for i = 0, 3 do
		local p = Instance.new("Part")
		p.Name = "Layer" .. i
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CastShadow = false
		p.Size = Vector3.new(Config.Track.RoadHalfWidth * 2 + 120, 160, 6)
		p.Color = Color3.fromRGB(205 - i * 10, 205 - i * 10, 215 - i * 8)
		p.Material = Enum.Material.SmoothPlastic
		p.Transparency = 0.15 + i * 0.2
		p:SetAttribute("Off", i * 5)
		p.Parent = m
		if i == 0 then
			local e = Instance.new("ParticleEmitter")
			e.Texture = "rbxasset://textures/particles/smoke_main.dds"
			e.Rate = 60
			e.Lifetime = NumberRange.new(2, 3)
			e.Speed = NumberRange.new(6, 12)
			e.EmissionDirection = Enum.NormalId.Front
			e.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 12),
				NumberSequenceKeypoint.new(1, 30),
			})
			e.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.3),
				NumberSequenceKeypoint.new(1, 1),
			})
			e.Color = ColorSequence.new(Color3.fromRGB(220, 220, 230))
			e.LightEmission = 0.1
			e.Parent = p
		end
	end
	m.Parent = workspace
	return m
end

function Fog.start()
	RunService.RenderStepped:Connect(function()
		if not State.running() then
			if model then
				model:Destroy()
				model = nil
			end
			return
		end
		if not model then
			model = build()
		end
		local o = State.origin()
		local fogP = State.fogP()
		for _, p in (model :: Model):GetChildren() do
			if p:IsA("BasePart") then
				local off = p:GetAttribute("Off") or 0
				local wobble = math.sin(os.clock() * 1.7 + off) * 1.5
				p.CFrame = CFrame.new(o + Vector3.new(0, 20, -(fogP + off * 0.6 + wobble) + 3))
			end
		end
	end)
	player.CharacterRemoving:Connect(function()
		if model then
			model:Destroy()
			model = nil
		end
	end)
end

return Fog
