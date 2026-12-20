--!strict
-- Общие куски интерфейса забега (задача 2.3, У1, У4): шрифт, разбор оружия, иконки.
-- У4: иконка оружия = его 3D модель (Config.LevelUi.Icons.Models) в ViewportFrame на тёмном круглом медальоне с золотой
-- каймой. «Лечение» и «Монеты»: простые значки из рамок, нет модели: «?». Используют RunHud и LevelUpView.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local IC = Config.LevelUi.Icons

local UiKit = {}

-- шрифт интерфейса забега (Config.RunFont): один на всё, title = более жирное начертание для заголовков
local RF = Config.RunFont
local function fontOption(): { [string]: any }
	return RF.Options[RF.Use] or RF.Options.A
end

function UiKit.RunFont(title: boolean?): Font
	local o = fontOption()
	return Font.fromName(o.Family, (Enum.FontWeight :: any)[if title then o.TitleWeight else o.Weight])
end

-- стрелка «было → станет» с пробелами (для RichText): шрифтом забега, если он её умеет, иначе запасным
function UiKit.Arrow(): string
	if fontOption().Arrow then
		return " → "
	end
	return ' <font family="rbxasset://fonts/families/' .. RF.ArrowFallback .. '.json">→</font> '
end

function UiKit.Rgb(t: { number }): Color3
	return Color3.fromRGB(t[1], t[2], t[3])
end

local function plain(name: string, parent: Instance?): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.BorderSizePixel = 0
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromScale(0.5, 0.5)
	f.BackgroundTransparency = 1
	f.Parent = parent
	return f
end

local function circle(name: string, d: number, color: Color3, parent: Instance): Frame
	local f = plain(name, parent)
	f.Size = UDim2.fromOffset(d, d)
	f.BackgroundColor3 = color
	f.BackgroundTransparency = 0
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0.5, 0)
	c.Parent = f
	return f
end

local function bar(name: string, w: number, h: number, color: Color3, parent: Instance, y: number?): Frame
	local f = plain(name, parent)
	f.Size = UDim2.fromOffset(w, h)
	f.Position = UDim2.new(0.5, 0, 0.5, y or 0)
	f.BackgroundColor3 = color
	f.BackgroundTransparency = 0
	return f
end

-- простые значки без моделей: «Лечение» (крест), «Монеты» (монета), всё неизвестное «?»
local function flatIcon(kind: string, h: number, parent: Instance)
	if kind == "heal" then
		bar("V", h * 0.16, h * 0.5, UiKit.Rgb(IC.Heal), parent)
		bar("H", h * 0.5, h * 0.16, UiKit.Rgb(IC.Heal), parent)
	elseif kind == "coins" then
		local coin = circle("Coin", h * 0.46, UiKit.Rgb(IC.Coin), parent)
		local st = Instance.new("UIStroke")
		st.Color = UiKit.Rgb(IC.CoinRim)
		st.Thickness = math.max(2, h * 0.05)
		st.Parent = coin
		circle("Shine", h * 0.12, UiKit.Rgb(IC.CoinRim), coin).BackgroundTransparency = 0.4
	elseif kind == "xp" then
		-- Мт1: кристалл опыта (улучшение «Опыт»): повёрнутый квадрат цвета полосы опыта
		local gem = bar("Gem", h * 0.34, h * 0.34, UiKit.Rgb(Config.RunHud.Xp.Fill), parent)
		gem.Rotation = 45
		gem.AnchorPoint = Vector2.new(0.5, 0.5)
		local gc = Instance.new("UIStroke")
		gc.Color = UiKit.Rgb(IC.CoinRim)
		gc.Thickness = math.max(2, h * 0.04)
		gc.Parent = gem
	elseif string.sub(kind, 1, 5) == "item:" and (Config.Items.Kinds :: any)[string.sub(kind, 6)] then
		-- Пр1: предмет сундука без модели-иконки (Пр2): символ цвета редкости на тёмном медальоне
		local k = (Config.Items.Kinds :: any)[string.sub(kind, 6)]
		local t = Instance.new("TextLabel")
		t.Name = "ItemSymbol"
		t.BackgroundTransparency = 1
		t.AnchorPoint = Vector2.new(0.5, 0.5)
		t.Position = UDim2.fromScale(0.5, 0.5)
		t.Size = UDim2.fromScale(0.8, 0.8)
		t.Text = k.Symbol
		t.TextScaled = true
		t.FontFace = UiKit.RunFont(true)
		t.TextColor3 = UiKit.Rgb(if k.Rare then Config.Items.Colors.Rare else Config.LevelUi.Text)
		t.Parent = parent
	else
		local q = Instance.new("TextLabel")
		q.Name = "Unknown"
		q.BackgroundTransparency = 1
		q.AnchorPoint = Vector2.new(0.5, 0.5)
		q.Position = UDim2.fromScale(0.5, 0.5)
		q.Size = UDim2.fromScale(0.6, 0.6)
		q.Text = "?"
		q.TextScaled = true
		q.FontFace = UiKit.RunFont(true)
		q.TextColor3 = UiKit.Rgb(IC.Unknown)
		q.Parent = parent
	end
end

local function vec(t: { number }): Vector3
	return Vector3.new(t[1], t[2], t[3])
end

-- модель оружия в окне: остриё по диагонали снизу слева вверх направо, лицевой стороной к зрителю, чуть повёрнута
local function modelView(spec: { [string]: any }, d: number, parent: Instance): ViewportFrame?
	local models = ReplicatedStorage:FindFirstChild("Models")
	local template = models and models:FindFirstChild(spec.Model, true)
	if not (template and template:IsA("Model")) then
		return nil
	end
	local m = template:Clone()
	for _, x in m:GetDescendants() do
		if x:IsA("ParticleEmitter") or x:IsA("Light") or x:IsA("Trail") or x:IsA("Beam") then
			x:Destroy() -- в иконке только сама модель
		end
	end
	-- поворот: оси модели (tip, face) -> оси экрана (диагональ, к зрителю). Камера смотрит вдоль -Z мира
	local a = vec(spec.Tip).Unit
	local b = vec(spec.Face).Unit
	local ang = math.rad(spec.Angle or IC.Angle)
	local A = Vector3.new(math.cos(ang), math.sin(ang), 0)
	local B = Vector3.new(0, 0, 1)
	local from = CFrame.fromMatrix(Vector3.zero, a, b, a:Cross(b))
	local to = CFrame.fromMatrix(Vector3.zero, A, B, A:Cross(B))
	local rot = CFrame.fromAxisAngle(A, math.rad(spec.Tilt or IC.Tilt)) * to * from:Inverse()
	m:PivotTo(rot) -- оси модели (её Pivot) повёрнуты на экранные
	-- границы модели в мире (по углам всех деталей), чтобы поставить середину в центр окна
	local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") and p.Transparency < 1 then
			local h = p.Size / 2
			for _, sx in { -1, 1 } do
				for _, sy in { -1, 1 } do
					for _, sz in { -1, 1 } do
						local w = p.CFrame:PointToWorldSpace(Vector3.new(h.X * sx, h.Y * sy, h.Z * sz))
						lo = lo:Min(w)
						hi = hi:Max(w)
					end
				end
			end
		end
	end
	local center = (lo + hi) / 2
	m:PivotTo(CFrame.new(-center) * m:GetPivot())
	local size = hi - lo
	local extent = math.max(size.X, size.Y) / (spec.Fill or IC.Fill)
	local fov = IC.Fov
	local dist = (extent / 2) / math.tan(math.rad(fov / 2)) + size.Z

	local vf = Instance.new("ViewportFrame")
	vf.Name = "View"
	vf.BackgroundTransparency = 1
	vf.AnchorPoint = Vector2.new(0.5, 0.5)
	vf.Position = UDim2.fromScale(0.5, 0.5)
	vf.Size = UDim2.fromOffset(d * IC.Medallion.Inner, d * IC.Medallion.Inner)
	vf.Ambient = UiKit.Rgb(IC.Light.Ambient)
	vf.LightColor = UiKit.Rgb(IC.Light.Color)
	vf.LightDirection = vec(IC.Light.Direction).Unit
	local cam = Instance.new("Camera")
	cam.FieldOfView = fov
	cam.CFrame = CFrame.new(Vector3.new(0, 0, dist), Vector3.zero)
	cam.Parent = vf
	vf.CurrentCamera = cam
	m.Parent = vf
	vf.Parent = parent
	return vf
end

-- запас готовых медальонов: иконка создаётся один раз на вид и размер, потом только переносится (UiKit.Release)
local pool: { [string]: { Frame } } = {}

-- иконка kind (id оружия, "heal", "coins") размером d на тёмном круглом медальоне с золотой каймой.
-- rim: цвет каймы (по умолчанию Config.LevelUi.Icons.Medallion.Rim), z: ZIndex всех частей
-- Лг1: legend = true (оружие 10-го уровня): кайма ярче и толще плюс золотое кольцо-свечение вокруг
function UiKit.Medallion(kind: string, d: number, parent: Instance, z: number, rim: Color3?, legend: boolean?): Frame
	local shown = kind -- Сн2: у оружия 10-го уровня может быть своя модель (ключ Models: id + "L")
	if legend and (IC.Models :: any)[kind .. "L"] then
		shown = kind .. "L"
	end
	local key = shown .. ":" .. d
	local free = pool[key]
	local root = free and table.remove(free)
	if not root then
		local MD = IC.Medallion
		root = circle("Medallion", d, UiKit.Rgb(MD.Fill), parent)
		root:SetAttribute("UiKitIcon", key)
		local st = Instance.new("UIStroke")
		st.Name = "Rim"
		st.Thickness = math.max(MD.RimMin, d * MD.RimShare)
		st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		st.Parent = root
		-- Лг1: свечение легендарки: прозрачный круг с золотым ободком чуть шире медальона (включается только при legend)
		local halo = circle("LegendGlow", d * MD.LegendGlow, UiKit.Rgb(MD.LegendRim), root)
		halo.BackgroundTransparency = 1
		local hs = Instance.new("UIStroke")
		local syn = (Config.Synergies :: any)[kind]
		if syn then
			hs.Color = UiKit.Rgb(Config.Synergies.Rim) -- Сн1: у синергии свечение фиолетовое
			halo.BackgroundColor3 = hs.Color
		else
			hs.Color = UiKit.Rgb(MD.LegendRim)
		end
		hs.Transparency = MD.LegendGlowTransparency
		hs.Thickness = math.max(2, d * 0.06)
		hs.Parent = halo
		halo.Visible = false
		local spec = (IC.Models :: any)[shown]
		local view: Instance? = spec and modelView(spec, d, root)
		if not view and kind ~= "" then -- "" = пустой медальон (пустой слот HUD)
			flatIcon(if spec and string.sub(kind, 1, 5) ~= "item:" then "?" else kind, d * 0.8, root) -- у предмета без модели запасной символ
		end
	end
	local f = root :: Frame
	f.Parent = parent
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromScale(0.5, 0.5)
	local st = f:FindFirstChild("Rim") :: UIStroke
	local MDc = IC.Medallion
	local base = math.max(MDc.RimMin, d * MDc.RimShare)
	local isSyn = (Config.Synergies :: any)[kind] ~= nil
	local itemKind = string.sub(kind, 1, 5) == "item:" and (Config.Items.Kinds :: any)[string.sub(kind, 6)] -- Пр1: кайма предмета по редкости
	st.Color = if legend
		then UiKit.Rgb(if isSyn then Config.Synergies.Rim else MDc.LegendRim) -- Сн1: рамка синергии фиолетовая
		elseif rim then rim
		elseif itemKind then UiKit.Rgb(if itemKind.Rare then Config.Items.Colors.Rare else Config.Items.Colors.Common)
		else UiKit.Rgb(MDc.Rim)
	st.Thickness = if legend then base * MDc.LegendRimMul else base
	st.Transparency = 0
	local halo = f:FindFirstChild("LegendGlow") :: Frame?
	if halo then
		halo.Visible = legend == true
	end
	f.ZIndex = z
	for _, x in f:GetDescendants() do
		if x:IsA("GuiObject") then
			x.ZIndex = z
		end
	end
	return f
end

-- вернуть все медальоны из container в запас (вызывать перед Destroy или ClearAllChildren)
function UiKit.Release(container: Instance)
	for _, x in container:GetDescendants() do
		local key = x:GetAttribute("UiKitIcon")
		if typeof(key) == "string" and x:IsA("Frame") then
			x.Parent = nil
			pool[key] = pool[key] or {}
			table.insert(pool[key], x)
		end
	end
end

-- «Sword=3;FireWand=1» -> { { id, level } } по порядку слотов
function UiKit.ParseWeapons(s: any): { { id: string, level: number } }
	local out = {}
	if typeof(s) ~= "string" then
		return out
	end
	for id, level in string.gmatch(s, "(%w+)=(%d+)") do
		table.insert(out, { id = id, level = tonumber(level) or 0 })
	end
	return out
end

-- число для экрана: d знаков после запятой, без лишних нулей
function UiKit.Num(v: number, d: number): string
	local s = string.format("%." .. d .. "f", v)
	if d > 0 then
		s = string.gsub(string.gsub(s, "0+$", ""), "%.$", "")
	end
	return s
end

return UiKit
