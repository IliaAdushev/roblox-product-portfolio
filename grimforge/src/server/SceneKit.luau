--!strict
-- Общие кирпичики для тестовых сцен (зал LobbyTest и площадка ArenaTest):
-- поиск моделей и эффектов в ReplicatedStorage.Models по имени, факел с огнём и мерцающим светом.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local SceneKit = {}

function SceneKit.findModel(name: string): Model
	local models = ReplicatedStorage:WaitForChild("Models")
	local m = models:FindFirstChild(name, true)
	assert(m and m:IsA("Model"), "нет модели " .. name .. " в ReplicatedStorage.Models")
	return m
end

-- готовый набор эффектов (папка с Attachment и эмиттерами) из Models/Effects
function SceneKit.findEffect(name: string): Instance
	local m = ReplicatedStorage:WaitForChild("Models"):FindFirstChild(name, true)
	assert(m, "нет эффекта " .. name .. " в ReplicatedStorage.Models")
	return m
end

function SceneKit.rgb(t: { number }): Color3
	return Color3.fromRGB(t[1], t[2], t[3])
end

function SceneKit.attachmentAt(part: BasePart, name: string, worldPos: Vector3): Attachment
	local a = Instance.new("Attachment")
	a.Name = name
	a.Parent = part
	a.WorldPosition = worldPos
	return a
end

function SceneKit.newTorch(
	parent: Instance,
	name: string,
	mount: Vector3,
	normal: Vector3,
	fireIndex: number,
	shadows: boolean,
	range: number?,
	lit: boolean?, -- false: только огонь, без PointLight (Л5, факелы лестницы)
	boost: boolean? -- Л7: факел стены или лестницы: ярче, дальше, огонь крупнее (Torch.Wall*)
): Model
	local torchCfg = Config.Lighting.Torch
	local torch = SceneKit.findModel("Torch"):Clone()
	torch.Name = name
	torch:PivotTo(CFrame.lookAt(mount, mount + normal))
	local anchor = torch:FindFirstChild("FlameAnchor") :: BasePart
	for _, att in SceneKit.findEffect("TorchFire" .. fireIndex):GetChildren() do
		att:Clone().Parent = anchor
	end
	if boost then -- огонь крупнее
		for _, e in anchor:GetDescendants() do
			if e:IsA("ParticleEmitter") then
				local keys = {}
				for _, k in e.Size.Keypoints do
					table.insert(keys, NumberSequenceKeypoint.new(k.Time, k.Value * torchCfg.WallFlameScale, k.Envelope * torchCfg.WallFlameScale))
				end
				e.Size = NumberSequence.new(keys)
			end
		end
	end
	local lightAtt = SceneKit.attachmentAt(
		anchor,
		"LightAttachment",
		anchor.Position + normal * torchCfg.LightForward + Vector3.new(0, torchCfg.LightUp, 0)
	)
	if lit == false then
		torch.Parent = parent
		return torch
	end
	local light = Instance.new("PointLight")
	light.Name = "TorchLight"
	light.Color = SceneKit.rgb(torchCfg.Color)
	local bright = if boost then torchCfg.WallBrightness else torchCfg.Brightness
	light.Brightness = bright
	light:SetAttribute("Base", bright) -- мерцание идёт вокруг этой яркости
	light.Range = range or (if boost then torchCfg.WallRange else torchCfg.Range)
	light.Shadows = shadows
	light.Parent = lightAtt
	CollectionService:AddTag(light, torchCfg.Tag)
	torch.Parent = parent
	return torch
end

return SceneKit
