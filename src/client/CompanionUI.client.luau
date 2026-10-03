-- Табличка спутника справа внизу: 3D-иконка мутанта, его способность и (у легендарных)
-- кнопка активной способности с перезарядкой. Клавиша Q или нажатие на кнопку.
-- Способность летит туда, куда смотрит курсор (на телефоне: в центр экрана).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local UiTheme = require(ReplicatedStorage:WaitForChild("UiTheme"))
local MutantTypes = require(ReplicatedStorage:WaitForChild("MutantTypes"))
local MutantModels = require(ReplicatedStorage:WaitForChild("MutantModels"))
local MutantAbilities = require(ReplicatedStorage:WaitForChild("MutantAbilities"))

local player = Players.LocalPlayer
local mouse = player:GetMouse()
local remote = ReplicatedStorage:WaitForChild("CompanionRemote")
local C = UiTheme.Colors

local ABILITY_KEY = Enum.KeyCode.Q
local onPhone = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

local gui = Instance.new("ScreenGui")
gui.Name = "CompanionGui"
gui.ResetOnSpawn = false
gui.DisplayOrder = 3
gui.Parent = player:WaitForChild("PlayerGui")

-- На телефоне справа внизу кнопка прыжка: поднимаем табличку выше.
local panel = Instance.new("Frame")
panel.AnchorPoint = Vector2.new(1, 1)
panel.Position = UDim2.new(1, -20, 1, onPhone and -190 or -20)
panel.Size = UDim2.fromOffset(250, 84)
panel.BackgroundColor3 = C.WoodDark
panel.Visible = false
panel:SetAttribute("NoTheme", true)
panel.Parent = gui
Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 12)
local stroke = Instance.new("UIStroke")
stroke.Color = C.Brass
stroke.Thickness = 3
stroke.Parent = panel

local icon = Instance.new("ViewportFrame")
icon.Position = UDim2.fromOffset(8, 8)
icon.Size = UDim2.fromOffset(68, 68)
icon.BackgroundColor3 = C.Wood
icon.Ambient = Color3.fromRGB(200, 200, 200)
icon.LightColor = Color3.fromRGB(255, 245, 225)
icon.Parent = panel
Instance.new("UICorner", icon).CornerRadius = UDim.new(0, 10)

local nameLabel = Instance.new("TextLabel")
nameLabel.Position = UDim2.fromOffset(84, 8)
nameLabel.Size = UDim2.new(1, -92, 0, 22)
nameLabel.BackgroundTransparency = 1
nameLabel.Font = UiTheme.TitleFont
nameLabel.TextSize = 17
nameLabel.TextXAlignment = Enum.TextXAlignment.Left
nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
nameLabel.Parent = panel

local abilityLabel = Instance.new("TextLabel")
abilityLabel.Position = UDim2.fromOffset(84, 30)
abilityLabel.Size = UDim2.new(1, -92, 0, 46)
abilityLabel.BackgroundTransparency = 1
abilityLabel.Font = UiTheme.BodyFont
abilityLabel.TextSize = 12
abilityLabel.TextWrapped = true
abilityLabel.TextXAlignment = Enum.TextXAlignment.Left
abilityLabel.TextYAlignment = Enum.TextYAlignment.Top
abilityLabel.TextColor3 = C.CreamDim
abilityLabel.Parent = panel

-- Кнопка активной способности (только у легендарных), над табличкой.
local abilityBtn = Instance.new("TextButton")
abilityBtn.AnchorPoint = Vector2.new(1, 1)
abilityBtn.Position = UDim2.new(1, 0, 0, -8)
abilityBtn.Size = UDim2.fromOffset(250, 46)
abilityBtn.BackgroundColor3 = C.Brass
abilityBtn.Font = UiTheme.TitleFont
abilityBtn.TextSize = 17
abilityBtn.TextColor3 = C.Ink
abilityBtn.AutoButtonColor = true
abilityBtn.Visible = false
abilityBtn:SetAttribute("NoTheme", true)
abilityBtn.Parent = panel
Instance.new("UICorner", abilityBtn).CornerRadius = UDim.new(0, 10)
local btnStroke = Instance.new("UIStroke")
btnStroke.Color = C.BrassDark
btnStroke.Thickness = 2
btnStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
btnStroke.Parent = abilityBtn

-- Короткие сообщения над табличкой (например, "Пугало-страж отпугнул моба").
local toast = Instance.new("TextLabel")
toast.AnchorPoint = Vector2.new(1, 1)
toast.Position = UDim2.new(1, 0, 0, -62)
toast.Size = UDim2.fromOffset(320, 30)
toast.BackgroundTransparency = 1
toast.Font = UiTheme.TitleFont
toast.TextSize = 16
toast.TextColor3 = Color3.fromRGB(150, 240, 150)
toast.TextStrokeTransparency = 0.3
toast.TextXAlignment = Enum.TextXAlignment.Right
toast.TextTransparency = 1
toast.TextStrokeTransparency = 1
toast.Parent = panel

local function showToast(text, ok)
	toast.Text = text
	toast.TextColor3 = ok and Color3.fromRGB(150, 240, 150) or Color3.fromRGB(255, 130, 110)
	toast.TextTransparency = 0
	toast.TextStrokeTransparency = 0.3
	task.delay(3, function()
		if toast.Text == text then
			TweenService:Create(toast, TweenInfo.new(0.5), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end
	end)
end

local function setIcon(typeId)
	for _, c in ipairs(icon:GetChildren()) do
		c:Destroy()
	end
	local model = MutantModels.Build(typeId)
	model.Parent = icon
	local cam = Instance.new("Camera")
	local cf, size = model:GetBoundingBox()
	local dist = math.max(size.X, size.Y, size.Z) * 1.5
	cam.CFrame = CFrame.lookAt(cf.Position + Vector3.new(dist * 0.35, dist * 0.2, -dist), cf.Position)
	cam.FieldOfView = 40
	cam.Parent = icon
	icon.CurrentCamera = cam
end

local function refresh()
	local typeId = player:GetAttribute("CompanionType")
	local ability = typeId and MutantAbilities.Get(typeId)
	panel.Visible = typeId ~= nil
	if not typeId then return end
	setIcon(typeId)
	nameLabel.Text = MutantTypes.DisplayName(typeId)
	nameLabel.TextColor3 = MutantTypes.RarityColor(typeId)
	abilityLabel.Text = ability and ability.Text or ""
	abilityBtn.Visible = ability ~= nil and ability.Active ~= nil
end
player:GetAttributeChangedSignal("CompanionType"):Connect(refresh)
refresh()

-- Куда бросать: курсор на компьютере, центр экрана на телефоне.
local function aimPoint()
	if onPhone then
		local cam = Workspace.CurrentCamera
		local vp = cam.ViewportSize
		local ray = cam:ViewportPointToRay(vp.X / 2, vp.Y / 2)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { player.Character }
		local hit = Workspace:Raycast(ray.Origin, ray.Direction * 300, params)
		return hit and hit.Position or (ray.Origin + ray.Direction * 60)
	end
	return mouse.Hit.Position
end

local function useAbility()
	local ability = MutantAbilities.Active(player)
	if not ability then return end
	if (player:GetAttribute("AbilityReadyAt") or 0) > Workspace:GetServerTimeNow() then return end
	remote:FireServer("Ability", aimPoint())
end

abilityBtn.MouseButton1Click:Connect(useAbility)
UserInputService.InputBegan:Connect(function(input, processed)
	if processed then return end
	if input.KeyCode == ABILITY_KEY then
		useAbility()
	end
end)

remote.OnClientEvent:Connect(function(action, ok, message)
	if action == "Result" and type(message) == "string" then
		showToast(message, ok)
	end
end)

-- Перезарядка на кнопке.
local elapsed = 0
RunService.Heartbeat:Connect(function(dt)
	elapsed += dt
	if elapsed < 0.1 or not abilityBtn.Visible then return end
	elapsed = 0
	local ability = MutantAbilities.Active(player)
	if not ability then return end
	local left = (player:GetAttribute("AbilityReadyAt") or 0) - Workspace:GetServerTimeNow()
	local key = onPhone and "" or " [Q]"
	if left > 0 then
		abilityBtn.Text = ability.Name .. "  " .. math.ceil(left) .. " с"
		abilityBtn.BackgroundColor3 = C.Off
		abilityBtn.TextColor3 = C.CreamDim
	else
		abilityBtn.Text = ability.Name .. key
		abilityBtn.BackgroundColor3 = C.Brass
		abilityBtn.TextColor3 = C.Ink
	end
end)
