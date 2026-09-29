local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

Players.CharacterAutoLoads = false

local BASE_COUNT = 6
local SIGN_HEIGHT = 80
local AVATAR_SIZE = 180

local mapFolder = Workspace:WaitForChild("Map")

local bases = {}
for i = 1, BASE_COUNT do
	local basePart = mapFolder:WaitForChild("Base" .. i)

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "BaseSpawn" .. i
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Size = Vector3.new(10, 1, 10)
	spawn.CFrame = basePart.CFrame * CFrame.new(0, 1, -(basePart.Size.X / 2 - 10))
	spawn.Color = Color3.fromRGB(240, 240, 255)
	spawn.Material = Enum.Material.SmoothPlastic
	spawn.Parent = basePart

	local signPart = Instance.new("Part")
	signPart.Name = "SignAnchor"
	signPart.Anchored = true
	signPart.CanCollide = false
	signPart.Transparency = 1
	signPart.Size = Vector3.new(1, 1, 1)
	signPart.Position = basePart.Position + Vector3.new(0, SIGN_HEIGHT, 0)
	signPart.Parent = basePart

	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.new(0, 280, 0, AVATAR_SIZE + 80)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 600
	gui.Parent = signPart

	local avatar = Instance.new("ImageLabel")
	avatar.Name = "Avatar"
	avatar.Size = UDim2.new(0, AVATAR_SIZE, 0, AVATAR_SIZE)
	avatar.Position = UDim2.new(0.5, -AVATAR_SIZE / 2, 0, 0)
	avatar.BackgroundColor3 = Color3.fromRGB(30, 30, 40)
	avatar.BackgroundTransparency = 0.2
	avatar.Image = ""
	avatar.Visible = false
	avatar.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = avatar

	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 4
	stroke.Color = Color3.new(1, 1, 1)
	stroke.Parent = avatar

	local label = Instance.new("TextLabel")
	label.Name = "NameLabel"
	label.Size = UDim2.new(1, 0, 0, 60)
	label.Position = UDim2.new(0, 0, 0, AVATAR_SIZE + 15)
	label.BackgroundTransparency = 1
	label.Text = "Свободная база"
	label.TextScaled = true
	label.Font = Enum.Font.SourceSansBold
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0
	label.Parent = gui

	bases[i] = {Part = basePart, Spawn = spawn, Label = label, Avatar = avatar, Owner = nil}
end

local function loadAvatar(base, player)
	task.spawn(function()
		local ok, result = pcall(function()
			return Players:GetUserThumbnailAsync(
				player.UserId,
				Enum.ThumbnailType.AvatarBust,
				Enum.ThumbnailSize.Size150x150
			)
		end)

		if ok and base.Owner == player then
			base.Avatar.Image = result
			base.Avatar.Visible = true
		elseif not ok then
			warn("Не удалось загрузить аватар: " .. tostring(result))
		end
	end)
end

local function assignBase(player)
	for _, base in ipairs(bases) do
		if base.Owner == nil then
			base.Owner = player
			base.Label.Text = player.DisplayName
			base.Part:SetAttribute("OwnerUserId", player.UserId)
			player:SetAttribute("BaseName", base.Part.Name)
			loadAvatar(base, player)
			return base
		end
	end
	return nil
end

local function releaseBase(player)
	for _, base in ipairs(bases) do
		if base.Owner == player then
			base.Owner = nil
			base.Label.Text = "Свободная база"
			base.Avatar.Visible = false
			base.Avatar.Image = ""
			base.Part:SetAttribute("OwnerUserId", nil)
		end
	end
end

local function onPlayerAdded(player)
	local base = assignBase(player)
	if not base then
		player:Kick("Сервер полон: все базы заняты. Зайди на другой сервер.")
		return
	end

	player.RespawnLocation = base.Spawn

	player.CharacterAdded:Connect(function(character)
		local humanoid = character:WaitForChild("Humanoid")
		humanoid.Died:Connect(function()
			task.wait(Players.RespawnTime)
			if player.Parent then
				player:LoadCharacter()
			end
		end)
	end)

	player:LoadCharacter()
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(releaseBase)

for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, player)
end
