-- Модели из Blender (шкафчики, дверь, вулкан, камни, машина, фонарь, светофор, переезд, поезд).
-- Сами модели лежат в ReplicatedStorage.TR_Models (их туда ставит tools/models/install.luau
-- после Import 3D). Rojo их не трогает: это не файлы, а меши, загруженные в Roblox.
--
-- Правила шаблона: Model, точка опоры (pivot) = низ по центру, перед смотрит в -Z,
-- атрибут Size = размер модели. Детали с именем "Body_..." перекрашиваются (цвет машины и т.п.).
--
-- Если моделей нет (не импортированы или место открыто без них), place вернёт nil,
-- и вызывающий код строит старые блоки. Игра работает в обоих случаях.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Models = {}

type Opts = {
	size: Vector3?, -- желаемый размер в осях модели (растягивает по осям)
	scale: number?, -- или просто во сколько раз увеличить
	color: Color3?, -- цвет деталей Body_
}

local cache: { [string]: Model | false } = {}

local function valid(m: Instance): boolean
	-- меш без MeshId (например, после перезапуска остался пустой) не годится
	for _, d in m:GetDescendants() do
		if d:IsA("MeshPart") and d.MeshId == "" then
			return false
		end
	end
	return true
end

function Models.get(name: string): Model?
	local c = cache[name]
	if c ~= nil then
		return c or nil
	end
	local folder = ReplicatedStorage:FindFirstChild("TR_Models")
	local m = folder and folder:FindFirstChild(name)
	local ok = m ~= nil and m:IsA("Model") and valid(m)
	cache[name] = if ok then m :: Model else false
	return if ok then m :: Model else nil
end

function Models.has(name: string): boolean
	return Models.get(name) ~= nil
end

-- поставить копию модели: низ по центру в cf, растянуть до opts.size. Вернёт nil, если модели нет.
function Models.place(name: string, cf: CFrame, parent: Instance, opts: Opts?): Model?
	local tpl = Models.get(name)
	if not tpl then
		return nil
	end
	local o: Opts = opts or {}
	local native = tpl:GetAttribute("Size") :: Vector3
	local s = Vector3.one
	if o.size and native then
		s = o.size / native
	elseif o.scale then
		s = Vector3.one * o.scale
	end
	local m = tpl:Clone()
	local pivot = tpl:GetPivot()
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") then
			local off = pivot:ToObjectSpace(p.CFrame)
			p.Size *= s -- детали стоят ровно по осям модели, так что растяжение честное
			p.CFrame = cf * CFrame.new(off.Position * s) * off.Rotation
			p.CastShadow = false -- тени от декора дорогие, а в беге их не видно
			if o.color and string.sub(p.Name, 1, 5) == "Body_" then
				p.Color = o.color
			end
		end
	end
	m.WorldPivot = cf
	m.Parent = parent
	return m
end

-- повернуть так, чтобы перед модели смотрел вдоль dir (в плоскости XZ)
function Models.facing(pos: Vector3, dir: Vector3): CFrame
	return CFrame.lookAt(pos, pos + Vector3.new(dir.X, 0, dir.Z))
end

return Models
