-- Друзья по пати в забеге. У каждого своя копия дорожки на своей полосе мира (плитки одинаковые),
-- поэтому настоящий персонаж друга далеко сбоку. Мы рисуем у себя его полупрозрачную копию
-- ровно там, где он был бы на твоей дорожке: позиция друга - начало его дорожки + начало твоей.
-- Копия без столкновений и без лучей: мешать друг другу нельзя, только видеть.
-- Поза копии берётся с настоящего персонажа каждый кадр (анимации Roblox приходят по сети).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local State = require(script.Parent.Parent.State)
local Config = require(game:GetService("ReplicatedStorage").Shared.Config)

local Ghosts = {}

local player = Players.LocalPlayer

type Ghost = { model: Model, pairs: { { src: BasePart, dst: BasePart } }, char: Model }
local ghosts: { [Player]: Ghost } = {}

local STRIP = {
	"JointInstance",
	"Constraint",
	"AnimationConstraint",
	"Script",
	"LocalScript",
	"Sound",
	"ParticleEmitter",
	"WrapLayer",
	"WrapTarget",
}

local function originOf(p: Player): Vector3?
	local x = p:GetAttribute("TR_OriginX")
	if not x then
		return nil
	end
	return Vector3.new(x, p:GetAttribute("TR_OriginY") or 0, p:GetAttribute("TR_OriginZ") or 0)
end

local function onTrackP(p: Player): boolean
	local s = p:GetAttribute("TR_State")
	return s == "run" or s == "countdown" or s == "revive"
end

local function strip(inst: Instance)
	for _, d in inst:GetDescendants() do
		for _, cls in STRIP do
			if d:IsA(cls) then
				d:Destroy()
				break
			end
		end
	end
end

local function build(p: Player, char: Model): Ghost
	local model = Instance.new("Model")
	model.Name = "TR_Ghost_" .. p.Name
	local list = {}
	local t = Config.Party.GhostTransparency
	for _, d in char:GetDescendants() do
		if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" then
			local ok, copy = pcall(function()
				local a = d.Archivable
				d.Archivable = true
				local c = d:Clone()
				d.Archivable = a
				return c
			end)
			if ok and copy then
				for _, ch in copy:GetChildren() do
					-- у детали оставляем только внешний вид (меш, лицо, текстуры)
					if not (ch:IsA("DataModelMesh") or ch:IsA("Decal") or ch:IsA("SurfaceAppearance")) then
						ch:Destroy()
					end
				end
				strip(copy)
				copy.Anchored = true
				copy.CanCollide = false
				copy.CanQuery = false
				copy.CanTouch = false
				copy.CastShadow = false
				copy.Massless = true
				copy.Transparency = math.max(d.Transparency, t)
				for _, dec in copy:GetChildren() do
					if dec:IsA("Decal") then
						dec.Transparency = math.max(dec.Transparency, t)
					end
				end
				copy.Parent = model
				table.insert(list, { src = d, dst = copy })
			end
		end
	end
	-- имя над головой
	local head = model:FindFirstChild("Head") :: BasePart?
	if head then
		local bb = Instance.new("BillboardGui")
		bb.Size = UDim2.fromOffset(200, 34)
		bb.StudsOffset = Vector3.new(0, 2.6, 0)
		bb.AlwaysOnTop = true
		bb.MaxDistance = 300
		bb.LightInfluence = 0
		bb.Parent = head
		local l = Instance.new("TextLabel")
		l.Size = UDim2.fromScale(1, 1)
		l.BackgroundTransparency = 1
		l.Font = Enum.Font.GothamBlack
		l.TextScaled = true
		l.TextColor3 = Color3.fromRGB(120, 230, 255)
		l.TextStrokeTransparency = 0.3
		l.Text = p.DisplayName
		l.Parent = bb
	end
	model.Parent = workspace.CurrentCamera -- только у себя
	return { model = model, pairs = list, char = char }
end

local function drop(p: Player)
	local g = ghosts[p]
	if g then
		g.model:Destroy()
		ghosts[p] = nil
	end
end

local function step()
	local myParty = player:GetAttribute("TR_Party")
	local mine = originOf(player)
	local active = myParty ~= nil and mine ~= nil and State.onTrack()
	local devSelf = player:GetAttribute("TR_DevGhost") == true -- тест: призрак самого себя
	for _, p in Players:GetPlayers() do
		if p == player and not devSelf then
			drop(p)
			continue
		end
		local theirs = originOf(p)
		local char = p.Character
		if p == player then
			active = mine ~= nil and State.onTrack()
		end
		local show = active
			and (p == player or p:GetAttribute("TR_Party") == myParty)
			and onTrackP(p)
			and theirs ~= nil
			and char ~= nil
			and char:FindFirstChild("HumanoidRootPart") ~= nil
		if not show then
			drop(p)
			continue
		end
		local g = ghosts[p]
		if g and g.char ~= char then
			drop(p)
			g = nil
		end
		if not g then
			g = build(p, char :: Model)
			ghosts[p] = g
		end
		local offset = (mine :: Vector3) - (theirs :: Vector3)
		if p == player then
			offset = Vector3.new(6, 0, 0)
		end
		for _, pr in g.pairs do
			if pr.src.Parent then
				pr.dst.CFrame = pr.src.CFrame + offset
			end
		end
	end
	for p in ghosts do
		if not p.Parent then
			drop(p)
		end
	end
end

function Ghosts.start()
	RunService.RenderStepped:Connect(step)
	Players.PlayerRemoving:Connect(drop)
end

return Ghosts
