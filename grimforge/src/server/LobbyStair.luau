--!strict
-- Бесконечная лестница по стене башни (задачи Л3, Л6, А40). Числа в Config.Test.LobbyTest.Stair.
--
-- Лестница начинается справа от ворот (если смотреть из зала) и поднимается ровной спиралью вдоль стены:
-- каждая ступень на TurnHeight / StepsPerTurn выше предыдущей, площадок нет. Оборот = один отрезок
-- (TurnHeight, ровно 28 плиток камня стены), ступени, стена и факелы через оборот одинаковые, поэтому
-- клиент (StairLoop) может незаметно опустить игрока ровно на один оборот.
--
-- Положение на лестнице задаётся пройденным углом s (градусы) от начала StartAngle.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local LobbyStair = {}

local function cfg()
	return Config.Test.LobbyTest.Stair
end

-- угол одной ступени (градусы)
local function stepDeg(): number
	return 360 / cfg().StepsPerTurn
end

function LobbyStair.ModuleHeight(): number
	return cfg().TurnHeight
end

-- высота верха ступени (над полом) в точке s: ровная спираль
function LobbyStair.HeightAt(s: number): number
	local st = cfg()
	return (math.floor(s / stepDeg()) + 1) * st.TurnHeight / st.StepsPerTurn
end

-- угол на полу (радианы, как dirAt в LobbyTestBuilder) для пройденного угла s
function LobbyStair.AngleAt(s: number): number
	local st = cfg()
	return math.rad(st.StartAngle + st.Direction * s)
end

-- все высоты ступеней над точкой стены с углом a (радианы): по одной на каждый оборот
function LobbyStair.TreadsAt(a: number): { number }
	local st = cfg()
	local s0 = ((math.deg(a) - st.StartAngle) * st.Direction) % 360
	local list = {}
	local s = s0
	while true do
		local h = LobbyStair.HeightAt(s)
		if h > st.TopHeight then
			break
		end
		table.insert(list, h)
		s += 360
	end
	return list
end

-- можно ли повесить настенный факел на высоте y над полом под углом a: не в пролёте и не над головой
function LobbyStair.TorchFree(a: number, y: number): boolean
	local st = cfg()
	for _, h in LobbyStair.TreadsAt(a) do
		if y > h - st.TorchClearBelow and y < h + st.TorchClearAbove then
			return false
		end
	end
	return true
end

type WallPoint = (a: number, y: number) -> (Vector3, Vector3)
type TorchFn = (
	parent: Instance,
	name: string,
	mount: Vector3,
	normal: Vector3,
	fire: number,
	shadows: boolean,
	range: number?,
	lit: boolean?,
	boost: boolean?
) -> ()

-- собрать лестницу. center: середина пола, floorTop: высота пола, wallPoint и newTorch из LobbyTestBuilder
function LobbyStair.Build(root: Instance, center: Vector3, floorTop: number, wallPoint: WallPoint, newTorch: TorchFn)
	local st = cfg()
	local model = Instance.new("Model")
	model.Name = "Stair"
	local mid = (st.InnerRadius + st.OuterRadius) / 2
	local depth = st.OuterRadius - st.InnerRadius

	-- кусок пролёта между s0 и s1 с верхом на высоте h: плоская плита по хорде, торец к центру
	local function slab(name: string, s0: number, s1: number, h: number)
		local a0, a1 = LobbyStair.AngleAt(s0), LobbyStair.AngleAt(s1)
		local am = (a0 + a1) / 2
		local half = math.abs(a1 - a0) / 2
		local chord = 2 * st.OuterRadius * math.sin(half) + st.Overlap
		local dir = Vector3.new(math.sin(am), 0, math.cos(am))
		local pos = Vector3.new(center.X, floorTop + h - st.Thickness / 2, center.Z) + dir * mid
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.Size = Vector3.new(chord, st.Thickness, depth)
		p.CFrame = CFrame.lookAt(pos, Vector3.new(center.X, pos.Y, center.Z))
		p.Material = Enum.Material.Slate
		p.MaterialVariant = st.Variant
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = model
	end

	-- ступени ровной спиралью, пока не дойдём до TopHeight
	local sd = stepDeg()
	local i = 0
	while true do
		local h = LobbyStair.HeightAt(i * sd)
		if h > st.TopHeight then
			break
		end
		slab(string.format("Step%03d", i + 1), i * sd, (i + 1) * sd, h)
		i += 1
	end
	-- Л9: лестница каменная и заделанная в стену. Под ступенями наклонный каменный свод от края до стены
	-- (ступени толще и уходят в него, снизу не пусто), по внутреннему краю бортик от низа свода до перил,
	-- под сводом консоли через равные промежутки. Камень как у стены. Всё по кускам Soffit.Every градусов,
	-- поэтому через четверть оборота повторяется так же, как ступени (петля незаметна)
	local rise = st.TurnHeight / st.StepsPerTurn
	local so, pa, co = st.Soffit, st.Parapet, st.Corbel
	local function lineY(s: number): number -- верх свода: чуть ниже ступеней по всей длине
		return floorTop + (s / sd) * rise - so.BelowTreads
	end
	local function onLine(s: number, r: number): Vector3
		local a = LobbyStair.AngleAt(s)
		return Vector3.new(center.X, lineY(s), center.Z) + Vector3.new(math.sin(a), 0, math.cos(a)) * r
	end
	local function stone(name: string, p: BasePart, parent: Instance)
		p.Name = name
		p.Anchored = true
		p.Material = Enum.Material.Slate
		p.MaterialVariant = st.WallVariant
		p.Color = Color3.fromRGB(st.WallColor[1], st.WallColor[2], st.WallColor[3])
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = parent
	end
	local under = Instance.new("Model")
	under.Name = "Support"
	under.Parent = model
	local k = 0
	while lineY(k * so.Every) - floorTop < st.TopHeight do
		local s0, s1 = k * so.Every, (k + 1) * so.Every
		local p0, p1 = onLine(s0, mid), onLine(s1, mid)
		local am = LobbyStair.AngleAt((s0 + s1) / 2)
		local z = (p1 - p0).Unit
		local x = Vector3.new(math.sin(am), 0, math.cos(am)) -- наружу, к стене
		local y = z:Cross(x)
		if y.Y < 0 then
			x = -x
			y = z:Cross(x)
		end
		local outward = if x:Dot(Vector3.new(math.sin(am), 0, math.cos(am))) > 0 then 1 else -1
		local cosT = Vector3.new(z.X, 0, z.Z).Magnitude
		local len = (p1 - p0).Magnitude + so.Overlap
		local m = (p0 + p1) / 2
		-- свод: плита под линией ступеней, заходит в стену на Embed
		local slabPart = Instance.new("Part")
		slabPart.Size = Vector3.new(depth + so.Embed, so.Thickness, len)
		slabPart.CFrame = CFrame.fromMatrix(m + x * outward * (so.Embed / 2) - y * (so.Thickness / 2), x, y, z)
		stone(string.format("Soffit%03d", k + 1), slabPart, under)
		-- бортик по внутреннему краю: от низа свода до Parapet.Height над ступенями
		local top = (rise + so.BelowTreads + pa.Height) * cosT
		local par = Instance.new("Part")
		par.Size = Vector3.new(pa.Width, top + so.Thickness, len)
		par.CFrame = CFrame.fromMatrix(m - x * outward * (depth / 2 - pa.Width / 2) + y * ((top - so.Thickness) / 2), x, y, z)
		stone(string.format("Parapet%03d", k + 1), par, under)
		k += 1
	end
	-- консоли под сводом: клин от стены, верх уходит в свод
	local n = 0
	while true do
		local s = co.Every / 2 + n * co.Every
		if (s / sd) * rise > st.TopHeight then
			break
		end
		local a = LobbyStair.AngleAt(s)
		local out = Vector3.new(math.sin(a), 0, math.cos(a))
		local slope = math.atan(rise / (math.rad(sd) * mid))
		local soffitBottom = lineY(s) - so.Thickness / math.cos(slope)
		local topEmbed = (co.Width / 2) * math.tan(slope) + co.TopEmbed
		local wallAt = Vector3.new(center.X, soffitBottom, center.Z) + out * st.OuterRadius
		local pos = wallAt - out * (co.Out / 2 - co.WallEmbed) + Vector3.new(0, topEmbed - co.Height / 2, 0)
		local w = Instance.new("WedgePart")
		w.Size = Vector3.new(co.Width, co.Height, co.Out)
		-- лицом к центру, вверх ногами: верх плоский, высокая сторона у стены, скос смотрит вниз в зал
		w.CFrame = CFrame.lookAt(pos, pos - out) * CFrame.Angles(0, 0, math.pi)
		if soffitBottom - co.Height > floorTop then -- у самого пола консоль не нужна
			stone(string.format("Corbel%03d", n + 1), w, under)
		else
			w:Destroy()
		end
		n += 1
	end

	-- Л5: факелы на стене над ступенями через равные промежутки по пути (TorchesPerTurn за оборот),
	-- огонь по очереди, свет только у каждого TorchLightEvery-го. Номер по обороту одинаковый, отрезки совпадают
	local per = 360 / st.TorchesPerTurn
	local s0 = per / 2
	local j = 0
	while true do
		local s = s0 + j * per
		local h = LobbyStair.HeightAt(s)
		if h > st.TopHeight then
			break
		end
		local mount, normal = wallPoint(LobbyStair.AngleAt(s), floorTop + h + st.TorchAbove)
		local idx = j % st.TorchesPerTurn
		newTorch(model, string.format("StairTorch%03d", j + 1), mount, normal, idx % 3 + 1, false, st.TorchRange, idx % st.TorchLightEvery == 0, true)
		j += 1
	end
	model.Parent = root
	return model
end

return LobbyStair
