-- Цунами позади игрока (в коде по-старому «туман»: Config.Fog, Rules.fogP). Рисуется только у себя
-- (у каждого своя волна на своей дорожке). Где она, считается той же формулой, что на сервере
-- (Rules.fogP), поэтому смерть «честная»: подножие волны = точка смерти.
--
-- Волна собрана из деталей (без мешей): тёмная толща воды, склон из слоёв, светлеющих к гребню
-- и нависающих вперёд, загнутый белый гребень, пена у подножия, брызги и пар, полосы воды
-- бегут вверх по склону. Гул волны (3D-звук) слышно издалека.
--
-- Отсчёт перед стартом (Intro): камера стоит впереди игрока и смотрит назад, на волну за его
-- спиной, потом плавно разворачивается вперёд. Сразу понятно, от чего и куда бежать.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local State = require(script.Parent.Parent.State)
local Config = require(game:GetService("ReplicatedStorage").Shared.Config)

local Fog = {}

local player = Players.LocalPlayer
local model: Model? = nil

local W = Config.Track.RoadHalfWidth * 2 + 140 -- ширина волны (шире дороги)
local CREST_Y = 46 -- верх гребня над плитками
local DEEP = Color3.fromRGB(14, 70, 112)
local LIGHT = Color3.fromRGB(110, 200, 230)
local FOAM = Color3.fromRGB(236, 248, 252)

-- детали волны: где стоят относительно её подножия (z > 0 = назад, к самой волне)
type Piece = { part: BasePart, off: CFrame, kind: string?, phase: number }
local pieces: { Piece } = {}
local cfs: { CFrame } = {}
local parts: { BasePart } = {}

local function newPart(m: Model, props: { [string]: any }): BasePart
	local p = Instance.new(props.Class or "Part") :: BasePart
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for k, v in props do
		if k ~= "Class" and k ~= "Off" and k ~= "Kind" then
			(p :: any)[k] = v
		end
	end
	p.Parent = m
	table.insert(pieces, { part = p, off = props.Off, kind = props.Kind, phase = math.random() * 6 })
	return p
end

local function emitter(parent: BasePart, props: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.LightEmission = 0.15
	for k, v in props do
		(e :: any)[k] = v
	end
	e.Parent = parent
	return e
end

-- где передний край склона на высоте f (0 = подножие, 1 = гребень): склон вогнутый,
-- подножие у точки смерти, верх нависает вперёд
local OVERHANG = 12
local function faceFront(f: number): number
	return 2 - OVERHANG * f * f
end

local function build(): Model
	table.clear(pieces)
	local m = Instance.new("Model")
	m.Name = "TR_Tsunami"
	-- толща воды за склоном (до самой бездны)
	newPart(m, {
		Name = "Body",
		Size = Vector3.new(W, 120, 70),
		Off = CFrame.new(0, -30, 52),
		Color = DEEP,
		Reflectance = 0.1,
	})
	-- склон: слои снизу вверх, каждый выше нависает вперёд сильнее и светлее. Цвет плавный:
	-- на каждом слое градиент от его низа к верху
	local n = 10
	for k = 0, n - 1 do
		local f0, f1 = k / n, (k + 1) / n
		local f = (f0 + f1) / 2
		local h = (CREST_Y + 8) / n + 2.5
		local y = -8 + (k + 0.5) * (CREST_Y + 8) / n
		local face = newPart(m, {
			Name = "Face" .. k,
			Size = Vector3.new(W, h, 18),
			Off = CFrame.new(0, y, faceFront(f) + 9) * CFrame.Angles(math.rad(-6 - 34 * f), 0, 0),
			Color = DEEP:Lerp(LIGHT, f),
			Kind = "Face",
		})
		local gui = Instance.new("SurfaceGui")
		gui.Face = Enum.NormalId.Front
		gui.PixelsPerStud = 2
		gui.LightInfluence = 0.35 -- вода чуть светится сама: в тёмных зонах не чернеет
		gui.Parent = face
		local fr = Instance.new("Frame")
		fr.Size = UDim2.fromScale(1, 1)
		fr.BorderSizePixel = 0
		fr.BackgroundColor3 = Color3.new(1, 1, 1)
		fr.Parent = gui
		local g = Instance.new("UIGradient")
		g.Rotation = 90 -- сверху вниз
		g.Color = ColorSequence.new(DEEP:Lerp(LIGHT, f1 ^ 0.8), DEEP:Lerp(LIGHT, f0 ^ 0.8))
		g.Parent = fr
		-- верх и низ слоя того же цвета, иначе между слоями видны тёмные швы
		for _, side in { Enum.NormalId.Top, Enum.NormalId.Bottom } do
			local sg = Instance.new("SurfaceGui")
			sg.Face = side
			sg.PixelsPerStud = 1
			sg.LightInfluence = 0.35
			sg.Parent = face
			local sf = Instance.new("Frame")
			sf.Size = UDim2.fromScale(1, 1)
			sf.BorderSizePixel = 0
			sf.BackgroundColor3 = DEEP:Lerp(LIGHT, (if side == Enum.NormalId.Top then f1 else f0) ^ 0.8)
			sf.Parent = sg
		end
	end
	-- гребень: неровный пенистый вал из шаров (нависает вперёд), сверху шапка пены
	local rng = Random.new(7)
	local x = -W / 2
	while x < W / 2 do
		local r = rng:NextNumber(13, 18)
		local dy = rng:NextNumber(-2.5, 3)
		newPart(m, {
			Name = "Lip",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(r, r, r),
			-- светится сама, чтобы в аду и на ночной парковке не темнела и не краснела
			Material = Enum.Material.Neon,
			Off = CFrame.new(x, CREST_Y + dy, faceFront(1) + 3 + rng:NextNumber(-2, 2)),
			Color = Color3.fromRGB(105, 172, 198),
			Kind = "Crest",
		})
		local b = rng:NextNumber(7, 11)
		newPart(m, {
			Name = "Froth",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(b, b, b),
			Material = Enum.Material.Neon,
			Off = CFrame.new(x + rng:NextNumber(-4, 4), CREST_Y + dy + r * 0.32, faceFront(1) + rng:NextNumber(0, 6)),
			Color = Color3.fromRGB(200, 228, 236),
			Kind = "Crest",
		})
		x += r * 0.62
	end
	local cap = newPart(m, {
		Name = "Cap",
		Size = Vector3.new(W, 6, 30),
		Off = CFrame.new(0, CREST_Y - 1, faceFront(1) + 18),
		Color = LIGHT,
		Kind = "Crest",
	})
	-- брызги с гребня вперёд и вверх
	emitter(cap, {
		Rate = 80,
		Lifetime = NumberRange.new(1.2, 2),
		Speed = NumberRange.new(16, 28),
		SpreadAngle = Vector2.new(40, 20),
		EmissionDirection = Enum.NormalId.Front,
		Acceleration = Vector3.new(0, -14, 0),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 6), NumberSequenceKeypoint.new(1, 16) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) }),
		Color = ColorSequence.new(FOAM),
	})
	-- пена у подножия: белая полоса и пар, который катится перед волной
	local foot = newPart(m, {
		Name = "Foam",
		Size = Vector3.new(W, 2, 10),
		Off = CFrame.new(0, -5, 6),
		Color = FOAM,
		Transparency = 1,
		Kind = "Foot",
	})
	-- пена у подножия: полупрозрачные клубы на уровне плиток
	local fx = -W / 2
	while fx < W / 2 do
		local b = rng:NextNumber(7, 11)
		newPart(m, {
			Name = "FootFroth",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(b * 2.2, b * 0.7, b),
			Material = Enum.Material.Neon,
			Off = CFrame.new(fx, rng:NextNumber(-4.5, -2.5), faceFront(0) + rng:NextNumber(1, 4)),
			Color = Color3.fromRGB(150, 200, 218),
			Transparency = 0.45,
			Kind = "Foot",
		})
		fx += b * 1.4
	end
	emitter(foot, {
		Rate = 55,
		Lifetime = NumberRange.new(1.4, 2.2),
		Speed = NumberRange.new(8, 16),
		SpreadAngle = Vector2.new(30, 30),
		EmissionDirection = Enum.NormalId.Front,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 8), NumberSequenceKeypoint.new(1, 22) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) }),
		Color = ColorSequence.new(Color3.fromRGB(220, 238, 245)),
	})
	-- пятна пены, которые ползут вверх по склону (двигает place)
	for k = 1, 8 do
		newPart(m, {
			Name = "Lace" .. k,
			Size = Vector3.new(rng:NextNumber(18, 40), 1.2, 0.4),
			Off = CFrame.new(rng:NextNumber(-W / 2 + 20, W / 2 - 20), 0, 0),
			Color = FOAM,
			Transparency = 0.4,
			Kind = "Streak",
		})
	end
	-- гул волны
	local roar = Instance.new("Sound")
	roar.SoundId = "rbxassetid://" .. Config.Sounds.Wind.id
	roar.Looped = true
	roar.PlaybackSpeed = 0.45
	roar.Volume = 0.9
	roar.RollOffMinDistance = 25
	roar.RollOffMaxDistance = 220
	roar.Parent = foot
	roar:Play()

	table.clear(parts)
	table.clear(cfs)
	for _, pc in pieces do
		table.insert(parts, pc.part)
		table.insert(cfs, CFrame.identity)
	end
	m.Parent = workspace
	return m
end

-- поставить волну: подножие на fogP
local function place(fogP: number)
	local o = State.origin()
	local base = CFrame.new(o + Vector3.new(0, 0, -fogP))
	local t = os.clock()
	local streakN = 0
	for i, pc in pieces do
		local cf = pc.off
		if pc.kind == "Crest" then
			-- гребень дышит: чуть вверх-вниз и вперёд-назад
			cf = CFrame.new(0, 1.6 * math.sin(t * 1.3 + pc.phase * 0.1), -1.2 * math.sin(t * 0.9)) * cf
		elseif pc.kind == "Face" then
			cf = CFrame.new(0, 0.6 * math.sin(t * 2 + pc.phase), 0) * cf
		elseif pc.kind == "Foot" then
			cf = CFrame.new(0, 0.5 * math.sin(t * 3), -1.5 * math.abs(math.sin(t * 1.7))) * cf
		elseif pc.kind == "Streak" then
			-- полоса ползёт снизу к гребню по вогнутому склону и пропадает
			streakN += 1
			local k = (t * 0.35 + streakN / 8) % 1
			local y = -6 + k * (CREST_Y - 2)
			local z = faceFront(k) - 0.6
			cf = CFrame.new(pc.off.X, y, z) * CFrame.Angles(math.rad(-6 - 34 * k), 0, 0)
			pc.part.Transparency = 0.3 + 0.7 * math.abs(k - 0.5) * 2
		end
		cfs[i] = base * cf
	end
	workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
end

---------------------------------------------------------------- вступление на отсчёте

local INTRO_LOOK = 1.7 -- сколько секунд смотрим на волну
local INTRO_TURN = 0.9 -- за сколько разворачиваемся вперёд
local introStart: number? = nil
local saved: CFrame? = nil -- камера до нашей подмены (её видит модуль камеры Roblox)

local function showWholeBody(on: boolean)
	local c = player.Character
	if not c then
		return
	end
	for _, d in c:GetDescendants() do
		if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" then
			if on then
				d.LocalTransparencyModifier = 0
			end
		end
	end
end

local function introStep()
	local cam = workspace.CurrentCamera
	if State.get() ~= "countdown" or not introStart then
		return
	end
	local c = player.Character
	local head = c and c:FindFirstChild("Head") :: BasePart?
	if not head then
		return
	end
	local t = os.clock() - (introStart :: number)
	local total = INTRO_LOOK + INTRO_TURN
	if t >= total then
		return
	end
	saved = cam.CFrame
	local o = State.origin()
	-- кадр: впереди игрока, сбоку и выше, смотрим назад через игрока на волну
	local wave = o + Vector3.new(0, CREST_Y * 0.42, Config.Fog.StartGap)
	local drift = math.min(t, INTRO_LOOK) * 0.8
	local eye = head.Position + Vector3.new(6, 7 + drift * 0.5, -24 - drift)
	local shot = CFrame.lookAt(eye, wave)
	if t <= INTRO_LOOK then
		cam.CFrame = shot
		showWholeBody(true)
	else
		local k = (t - INTRO_LOOK) / INTRO_TURN
		k = k * k * (3 - 2 * k)
		cam.CFrame = shot:Lerp(saved :: CFrame, k)
		if k < 0.7 then
			showWholeBody(true)
		end
	end
end

function Fog.start()
	RunService.RenderStepped:Connect(function()
		if not State.onTrack() then
			if model then
				model:Destroy()
				model = nil
			end
			return
		end
		if not model then
			model = build()
		end
		-- на отсчёте волна стоит на старте (fogP при t = 0), потом катится
		place(State.fogP())
	end)
	player:GetAttributeChangedSignal("TR_State"):Connect(function()
		introStart = if State.get() == "countdown" then os.clock() else nil
	end)
	-- подмена камеры: снимаем до модуля камеры (он берёт поворот из прошлого кадра),
	-- ставим после всех эффектов камеры
	RunService:BindToRenderStep("TR_IntroRestore", Enum.RenderPriority.Camera.Value - 2, function()
		if saved then
			workspace.CurrentCamera.CFrame = saved :: CFrame
			saved = nil
		end
	end)
	RunService:BindToRenderStep("TR_Intro", Enum.RenderPriority.Camera.Value + 3, introStep)
	player.CharacterRemoving:Connect(function()
		if model then
			model:Destroy()
			model = nil
		end
	end)
end

return Fog
