--!strict
-- Смерть и возрождение на экране (задача К1, Б41, Б42). Всё считает сервер (PlayerHealth), клиент только рисует:
-- 1) круг на земле вокруг тела: граница это полоска прогресса, идёт по часовой стрелке от верхней точки;
-- 2) значок с аватаркой у края экрана, когда тело союзника за краем экрана (показывает направление);
-- 3) мигание после возрождения (LocalTransparencyModifier: настоящая прозрачность частей не меняется);
-- 4) тестовые клавиши KillKey и AllyKillKey (только Studio).
-- Числа: Config.Death.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local ServerMode = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ServerMode"))
if ServerMode.Get() ~= "Run" or ServerMode.IsSafe() then
	return
end

local D = Config.Death
local R = D.Ring
local I = D.Icon
local me = Players.LocalPlayer
local camera = workspace.CurrentCamera

local function rgb(t: { number }): Color3
	return Color3.fromRGB(t[1], t[2], t[3])
end

-- все модели участников: персонажи игроков и манекен-союзник
local function models(): { { model: Model, userId: number } }
	local list = {}
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(list, { model = p.Character, userId = p.UserId })
		end
	end
	for _, m in CollectionService:GetTagged("GrimforgeDummy") do
		table.insert(list, { model = m :: Model, userId = me.UserId })
	end
	return list
end

-- ---------- круг на земле ----------
type Ring = { folder: Folder, parts: { Part }, lit: number }
local rings: { [Model]: Ring } = {}

local function buildRing(model: Model, root: BasePart): Ring
	local folder = Instance.new("Folder")
	folder.Name = "ReviveRing"
	local n = R.Segments
	local radius = D.Radius
	local arc = 2 * math.pi * radius / n * 1.06
	local floorY = (model:GetAttribute("FloorY") :: number?) or (root.Position.Y - 3)
	local c = Vector3.new(root.Position.X, floorY + R.Lift, root.Position.Z)
	local parts = {}
	for i = 0, n - 1 do
		-- от верхней точки экрана (камера смотрит на +Z, вправо на экране это -X) по часовой стрелке
		local a = 2 * math.pi * (i + 0.5) / n
		local dir = Vector3.new(-math.sin(a), 0, math.cos(a))
		local tangent = Vector3.new(-math.cos(a), 0, -math.sin(a))
		local part = Instance.new("Part")
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Material = Enum.Material.Neon
		part.Size = Vector3.new(R.Width, R.Thickness, arc)
		part.CFrame = CFrame.lookAt(c + dir * radius, c + dir * radius + tangent)
		part.Color = rgb(R.Track)
		part.Transparency = R.TrackTransparency
		part.Parent = folder
		parts[i + 1] = part
	end
	folder.Parent = workspace
	return { folder = folder, parts = parts, lit = 0 }
end

local function updateRing(model: Model, progress: number)
	local root = model:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return
	end
	local ring = rings[model]
	if not ring then
		ring = buildRing(model, root)
		rings[model] = ring
	end
	local lit = math.floor(progress * R.Segments + 0.5)
	if lit ~= ring.lit then
		for i, part in ring.parts do
			local on = i <= lit
			part.Color = if on then rgb(R.Fill) else rgb(R.Track)
			part.Transparency = if on then R.FillTransparency else R.TrackTransparency
		end
		ring.lit = lit
	end
end

local function dropRing(model: Model)
	local ring = rings[model]
	if ring then
		ring.folder:Destroy()
		rings[model] = nil
	end
end

-- ---------- значок у края экрана ----------
local gui = Instance.new("ScreenGui")
gui.Name = "GrimforgeBodyIcons"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Parent = me:WaitForChild("PlayerGui")

local icons: { [Model]: Frame } = {}
local thumbs: { [number]: string } = {}

local function thumbOf(userId: number, image: ImageLabel)
	if thumbs[userId] then
		image.Image = thumbs[userId]
		return
	end
	task.spawn(function()
		local ok, content = pcall(function()
			return Players:GetUserThumbnailAsync(userId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
		end)
		if ok then
			thumbs[userId] = content
			image.Image = content
		end
	end)
end

local function makeIcon(userId: number): Frame
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Size = UDim2.fromOffset(I.Size, I.Size)
	f.BackgroundColor3 = Color3.fromRGB(20, 18, 18)
	f.BackgroundTransparency = 0.2
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = f
	local stroke = Instance.new("UIStroke")
	stroke.Color = rgb(I.Border)
	stroke.Thickness = 3
	stroke.Parent = f
	local img = Instance.new("ImageLabel")
	img.Name = "Face"
	img.BackgroundTransparency = 1
	img.Size = UDim2.fromScale(1, 1)
	local c2 = Instance.new("UICorner")
	c2.CornerRadius = UDim.new(1, 0)
	c2.Parent = img
	img.Parent = f
	thumbOf(userId, img)
	local arrow = Instance.new("TextLabel")
	arrow.Name = "Arrow"
	arrow.BackgroundTransparency = 1
	arrow.AnchorPoint = Vector2.new(0.5, 0.5)
	arrow.Size = UDim2.fromOffset(I.Arrow, I.Arrow)
	arrow.Text = "▲"
	arrow.TextSize = I.Arrow
	arrow.TextColor3 = rgb(I.Border)
	arrow.Font = Enum.Font.GothamBold
	arrow.Parent = f
	f.Visible = false
	f.Parent = gui
	return f
end

local function updateIcon(model: Model, userId: number, show: boolean)
	local icon = icons[model]
	if not show then
		if icon then
			icon.Visible = false
		end
		return
	end
	local root = model:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return
	end
	if not icon then
		icon = makeIcon(userId)
		icons[model] = icon
	end
	local view = camera.ViewportSize
	local pos, onScreen = camera:WorldToViewportPoint(root.Position)
	local sx, sy = pos.X, pos.Y
	if pos.Z < 0 then
		sx, sy = view.X - sx, view.Y - sy -- за камерой: зеркалим
	end
	local m = I.Margin
	if onScreen and sx > m and sx < view.X - m and sy > m and sy < view.Y - m then
		icon.Visible = false
		return
	end
	local centre = view / 2
	local v = Vector2.new(sx, sy) - centre
	if v.Magnitude < 1 then
		v = Vector2.new(0, -1)
	end
	-- луч от центра экрана до рамки: сверху, слева и справа I.Edge, снизу I.EdgeBottom
	local e = I.Edge
	local tx = if v.X > 0 then (view.X - e - centre.X) / v.X elseif v.X < 0 then (e - centre.X) / v.X else math.huge
	local ty = if v.Y > 0 then (view.Y - I.EdgeBottom - centre.Y) / v.Y elseif v.Y < 0 then (e - centre.Y) / v.Y else math.huge
	local p = centre + v * math.min(tx, ty)
	icon.Position = UDim2.fromOffset(p.X, p.Y)
	-- стрелка снаружи значка в сторону тела
	local dir = v.Unit
	local arrow = icon:FindFirstChild("Arrow") :: TextLabel
	arrow.Position = UDim2.fromOffset(I.Size / 2 + dir.X * (I.Size / 2 + 6), I.Size / 2 + dir.Y * (I.Size / 2 + 6))
	arrow.Rotation = math.deg(math.atan2(dir.X, -dir.Y))
	icon.Visible = true
end

-- ---------- мигание после возрождения ----------
local blinking: { [Model]: boolean } = {}

local function setModifier(model: Model, value: number)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" then
			d.LocalTransparencyModifier = value
		end
	end
end

RunService.RenderStepped:Connect(function()
	local now = workspace:GetServerTimeNow()
	local meDead = me:GetAttribute("Fallen") == true
	local seen: { [Model]: boolean } = {}
	for _, m in models() do
		local model = m.model
		seen[model] = true
		local dead = model:GetAttribute("Dead") == true
		local progress = model:GetAttribute("Revive")
		if dead and typeof(progress) == "number" and progress > 0 then
			updateRing(model, progress)
		else
			dropRing(model)
		end
		updateIcon(model, m.userId, dead and not meDead and model ~= me.Character)
		local until_ = model:GetAttribute("InvulnUntil")
		if typeof(until_) == "number" and until_ > now then
			blinking[model] = true
			local on = math.floor((until_ - now) * D.BlinkRate * 2) % 2 == 0
			setModifier(model, if on then D.BlinkTransparency else 0)
		elseif blinking[model] then
			blinking[model] = nil
			setModifier(model, 0)
		end
	end
	for model in rings do
		if not seen[model] then
			dropRing(model)
		end
	end
	for model, icon in icons do
		if not seen[model] then
			icon:Destroy()
			icons[model] = nil
		end
	end
end)

-- ---------- тестовые клавиши (только Studio) ----------
if RunService:IsStudio() then
	local remote = ReplicatedStorage:WaitForChild("DeathTest", 10)
	local keys = {
		[(Enum.KeyCode :: any)[Config.Test.KillKey or "K"]] = "Kill",
		[(Enum.KeyCode :: any)[Config.Test.AllyKillKey or "J"]] = "KillAlly",
	}
	UserInputService.InputBegan:Connect(function(input, processed)
		local action = keys[input.KeyCode]
		if not processed and action and remote and remote:IsA("RemoteEvent") then
			remote:FireServer(action)
		end
	end)
end
