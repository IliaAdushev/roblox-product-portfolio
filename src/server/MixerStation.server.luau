-- Логика смесителя ДНК в центре карты. Визуал строит MixerBuilder, здесь только работа машины.
-- Игрок подходит, открывает меню (ProximityPrompt), выбирает 1-3 мензурки и получает мутанта.
-- Мензурки при этом исчезают навсегда, мутант попадает в инвентарь игрока.

local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BeakerTypes = require(ReplicatedStorage:WaitForChild("BeakerTypes"))
local MutantTypes = require(ReplicatedStorage:WaitForChild("MutantTypes"))

local CONFIG = {
	PromptDistance = 18, -- машина большая, поэтому подходить можно издалека
	MixCooldown = 1.5, -- секунд между смешиваниями, защита от спама кнопкой
}

local mapFolder = Workspace:WaitForChild("Map")
local mixer = mapFolder:WaitForChild("DnaMixer")

local remote = ReplicatedStorage:FindFirstChild("MixerRemote")
if not remote then
	remote = Instance.new("RemoteEvent")
	remote.Name = "MixerRemote"
	remote.Parent = ReplicatedStorage
end

-- Невидимая точка, к которой крепится подсказка "Смешать ДНК".
local anchor = Instance.new("Part")
anchor.Name = "MixerPromptAnchor"
anchor.Anchored = true
anchor.CanCollide = false
anchor.CanQuery = false
anchor.CanTouch = false
anchor.Transparency = 1
anchor.Size = Vector3.new(1, 1, 1)
-- Точка подсказки внизу, на уровне игрока: раньше она висела в середине машины и к ней приходилось прыгать.
do
	local boxCf, boxSize = mixer:GetBoundingBox()
	anchor.Position = Vector3.new(boxCf.Position.X, boxCf.Position.Y - boxSize.Y / 2 + 3, boxCf.Position.Z)
end
anchor.Parent = mixer

local prompt = Instance.new("ProximityPrompt")
prompt.ActionText = "Смешать ДНК"
prompt.ObjectText = "ДНК-машина"
prompt.HoldDuration = 0.2
prompt.MaxActivationDistance = CONFIG.PromptDistance
prompt.RequiresLineOfSight = false
prompt.Parent = anchor

prompt.Triggered:Connect(function(player)
	remote:FireClient(player, "Open")
end)

local lastMix = {}

-- Игрок должен стоять у машины (читер может отправить запрос с другого конца карты).
local function isNearMixer(player)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root then return false end
	return (root.Position - anchor.Position).Magnitude <= CONFIG.PromptDistance + 10
end

-- Проверяет выбор игрока и возвращает {[вид] = количество} и общее число, либо nil и причину.
-- Клиенту не доверяем: всё пересчитываем по его настоящему инвентарю.
local function validateSelection(player, selection)
	if type(selection) ~= "table" then
		return nil, 0, "Неверный выбор"
	end
	local clean = {}
	local total = 0
	local keys = 0
	for typeId, count in pairs(selection) do
		keys += 1
		if keys > #BeakerTypes.Order then
			return nil, 0, "Неверный выбор"
		end
		if not BeakerTypes.IsValid(typeId) then
			return nil, 0, "Неизвестная мензурка"
		end
		if type(count) ~= "number" or count ~= math.floor(count) or count < 0 then
			return nil, 0, "Неверное количество"
		end
		if count > 0 then
			if _G.Money.GetBeakers(player, typeId) < count then
				return nil, 0, "Не хватает мензурок"
			end
			clean[typeId] = count
			total += count
		end
	end
	if total < MutantTypes.MinBeakers or total > MutantTypes.MaxBeakers then
		return nil, 0, "Положи от " .. MutantTypes.MinBeakers .. " до " .. MutantTypes.MaxBeakers .. " мензурок"
	end
	return clean, total, nil
end

remote.OnServerEvent:Connect(function(player, action, selection)
	if action ~= "Mix" then
		return
	end
	if not _G.Money then
		return
	end

	local now = os.clock()
	-- Всегда отвечаем игроку, иначе в окне навсегда зависнет "Машина гудит...".
	if lastMix[player] and now - lastMix[player] < CONFIG.MixCooldown then
		remote:FireClient(player, "MixResult", false, "Машина ещё работает, подожди секунду")
		return
	end
	lastMix[player] = now

	if not isNearMixer(player) then
		remote:FireClient(player, "MixResult", false, "Подойди к ДНК-машине в центре площади")
		return
	end

	local clean, _, err = validateSelection(player, selection)
	if not clean then
		remote:FireClient(player, "MixResult", false, err)
		return
	end

	-- Шансы те же, что окно показывает игроку: наборы всех мензурок складываются.
	local pool = MutantTypes.PoolFor(clean)
	local mutantType = MutantTypes.Roll(pool)
	if not mutantType then
		remote:FireClient(player, "MixResult", false, "Такой смеси пока нет")
		return
	end

	for typeId, count in pairs(clean) do
		_G.Money.AddBeakers(player, -count, typeId)
	end

	local mutant = _G.Money.AddMutant(player, mutantType)
	if not mutant then
		-- Не смогли записать мутанта: возвращаем мензурки, чтобы игрок ничего не потерял.
		for typeId, count in pairs(clean) do
			_G.Money.AddBeakers(player, count, typeId)
		end
		remote:FireClient(player, "MixResult", false, "Не получилось, попробуй ещё раз")
		return
	end

	remote:FireClient(player, "MixResult", true, MutantTypes.DisplayName(mutantType), mutantType)
end)

game:GetService("Players").PlayerRemoving:Connect(function(player)
	lastMix[player] = nil
end)
