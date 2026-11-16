-- Лобби: площадка, куда игрок попадает при входе и после смерти.
-- Пока серые блоки: пол, точка появления, вывеска. Магазин и таблицы лидеров появятся на своих этапах.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)

local Lobby = {}

local function part(props: { [string]: any }, parent: Instance): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = parent
	return p
end

function Lobby.spawnCFrame(): CFrame
	-- смотрим в сторону -Z (туда же, куда бежим на дорожке)
	return CFrame.new(Config.LobbySpawn)
end

-- вернуть персонажа в лобби (после смерти или выхода из забега)
function Lobby.teleport(p: Player)
	local char = p.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hrp then
		return
	end
	local h = Lobby.spawnCFrame() + Vector3.new(math.random(-6, 6), 0, math.random(-4, 4))
	hrp.AssemblyLinearVelocity = Vector3.zero
	hrp.AssemblyAngularVelocity = Vector3.zero
	char:PivotTo(h)
end

local function build()
	local old = workspace:FindFirstChild("Lobby")
	if old then
		old:Destroy()
	end
	local base = workspace:FindFirstChild("Baseplate")
	if base then
		base:Destroy() -- под дорожкой должна быть бездна
	end
	-- точки появления из шаблона Studio: у нас своя в лобби
	for _, d in workspace:GetChildren() do
		if d:IsA("SpawnLocation") then
			d:Destroy()
		end
	end

	local m = Instance.new("Model")
	m.Name = "Lobby"

	part({
		Name = "Floor",
		Size = Vector3.new(120, 2, 120),
		CFrame = CFrame.new(0, -1, 0),
		Color = Color3.fromRGB(70, 74, 86),
	}, m)
	-- бортики, чтобы не упасть с края лобби
	for _, d in { { 0, 60, 120, 2 }, { 0, -60, 120, 2 }, { 60, 0, 2, 120 }, { -60, 0, 2, 120 } } do
		part({
			Name = "Rail",
			Size = Vector3.new(d[3], 4, d[4]),
			CFrame = CFrame.new(d[1], 2, d[2]),
			Color = Color3.fromRGB(50, 52, 60),
		}, m)
	end

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "Spawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(14, 1, 14)
	spawn.CFrame = CFrame.new(Config.LobbySpawn.X, 0.5, Config.LobbySpawn.Z)
	spawn.Color = Color3.fromRGB(255, 200, 60)
	spawn.Material = Enum.Material.SmoothPlastic
	spawn.Duration = 0
	spawn.Neutral = true
	spawn.Parent = m

	-- вывеска с названием
	local sign = part({
		Name = "Sign",
		Size = Vector3.new(40, 12, 1),
		CFrame = CFrame.new(0, 10, -40),
		Color = Color3.fromRGB(30, 32, 40),
	}, m)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 25
	gui.Parent = sign
	local title = Instance.new("TextLabel")
	title.Size = UDim2.fromScale(1, 0.7)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBlack
	title.Text = "TILE RUNNER"
	title.TextScaled = true
	title.TextColor3 = Color3.fromRGB(255, 210, 70)
	title.Parent = gui
	local sub = title:Clone()
	sub.Position = UDim2.fromScale(0, 0.68)
	sub.Size = UDim2.fromScale(1, 0.25)
	sub.Font = Enum.Font.GothamBold
	sub.Text = "jump the tiles, outrun the fog"
	sub.TextColor3 = Color3.fromRGB(220, 220, 230)
	sub.Parent = gui

	-- магазин и табло лидеров
	for i, name in { "SHOP", "LEADERBOARD" } do
		local x = if i == 1 then -35 else 35
		local stand = part({
			Name = name,
			Size = Vector3.new(16, 10, 1),
			CFrame = CFrame.new(x, 5, -20)
				* CFrame.Angles(0, if i == 1 then math.rad(30) else math.rad(-30), 0),
			Color = Color3.fromRGB(45, 48, 58),
		}, m)
		if name == "LEADERBOARD" then
			-- большое табло: таблицы рисует клиент (LeaderboardUi), у каждого свои друзья
			stand.Size = Vector3.new(26, 22, 1)
			stand.CFrame = CFrame.new(38, 11.5, -22) * CFrame.Angles(0, math.rad(-28), 0)
			continue
		end
		local g = gui:Clone()
		g:ClearAllChildren()
		g.Parent = stand
		local l = title:Clone()
		l.Size = UDim2.fromScale(1, 1)
		l.Text = name
		l.TextColor3 = Color3.fromRGB(255, 210, 70)
		l.Parent = g
		if name == "SHOP" then
			-- подойти и нажать E: откроется магазин (окно рисует клиент, ShopUi)
			local prompt = Instance.new("ProximityPrompt")
			prompt.Name = "ShopPrompt"
			prompt.ActionText = "Open shop"
			prompt.ObjectText = "Shop"
			prompt.MaxActivationDistance = 14
			prompt.RequiresLineOfSight = false
			prompt.Parent = stand
		end
	end

	m.Parent = workspace
end

function Lobby.init()
	build()
	Lighting.ClockTime = 15
	Players.RespawnTime = 1
end

return Lobby
