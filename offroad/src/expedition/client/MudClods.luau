--!strict
-- Куски грязи из-под колёс: маленькие кубики (под блочный стиль мира) летят по дуге,
-- падают на землю и остаются шлепками, потом тают. Только на этом клиенте, по сети не ходят.
-- Физику считаем сами (баллистика + луч до земли): дёшево и ни во что не врезается.

local RunService = game:GetService("RunService")

local MudClods = {}

local MAX_CLODS = 260 -- одновременно в полёте и на земле
local LIE_SECONDS = 3.5 -- сколько шлепок лежит на земле
local FADE_SECONDS = 1

type Clod = {
	part: BasePart,
	vel: Vector3,
	spin: Vector3,
	landedAt: number?,
	age: number,
}

local folder = Instance.new("Folder")
folder.Name = "MudClods"
folder.Parent = workspace

local free: { BasePart } = {}
local live: { Clod } = {}

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.FilterDescendantsInstances = { workspace.Terrain }
rayParams.IgnoreWater = false

local function take(): BasePart
	local p = table.remove(free)
	if p then
		return p
	end
	local part = Instance.new("Part")
	part.Name = "Clod"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	return part
end

local function release(c: Clod)
	c.part.Parent = nil
	table.insert(free, c.part)
end

-- Выбросить кусок: откуда, начальная скорость (стад/с), цвет, размер (стад), материал
function MudClods.emit(pos: Vector3, vel: Vector3, color: Color3, size: number, material: Enum.Material?)
	if #live >= MAX_CLODS then
		-- самый старый уходит, новый важнее
		release(table.remove(live, 1) :: Clod)
	end
	local part = take()
	part.Size = Vector3.new(size, size * 0.8, size)
	part.Color = color
	part.Material = material or Enum.Material.Mud
	part.Transparency = 0
	part.CFrame = CFrame.new(pos) * CFrame.Angles(math.random() * 6, math.random() * 6, 0)
	part.Parent = folder
	table.insert(live, {
		part = part,
		vel = vel,
		spin = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 14,
		landedAt = nil,
		age = 0,
	})
end

RunService.Heartbeat:Connect(function(dt)
	local gravity = Vector3.new(0, -workspace.Gravity, 0)
	local now = os.clock()
	local i = 1
	while i <= #live do
		local c = live[i]
		c.age += dt
		local remove = false
		if c.landedAt then
			local lying = now - c.landedAt
			if lying > LIE_SECONDS then
				c.part.Transparency = math.clamp((lying - LIE_SECONDS) / FADE_SECONDS, 0, 1)
				remove = lying > LIE_SECONDS + FADE_SECONDS
			end
		else
			local from = c.part.Position
			c.vel += gravity * dt
			c.vel *= (1 - 0.4 * dt) -- воздух чуть тормозит
			local step = c.vel * dt
			local hit = workspace:Raycast(from, step, rayParams)
			if hit then
				-- шлёп: расплющивается по земле
				local s = c.part.Size.X
				c.part.Size = Vector3.new(s * 1.7, 0.12, s * 1.5)
				local up = hit.Normal
				local tangent = up:Cross(Vector3.xAxis)
				if tangent.Magnitude < 0.1 then
					tangent = up:Cross(Vector3.zAxis)
				end
				local at = hit.Position + up * 0.04
				c.part.CFrame = CFrame.lookAt(at, at + tangent.Unit, up) * CFrame.Angles(0, math.random() * 6, 0)
				c.landedAt = now
				if hit.Material == Enum.Material.Water then
					remove = true
				end
			else
				c.part.CFrame = (c.part.CFrame + step) * CFrame.Angles(c.spin.X * dt, c.spin.Y * dt, c.spin.Z * dt)
			end
			if c.age > 4 then
				remove = true -- улетел в пропасть
			end
		end
		if remove then
			release(c)
			live[i] = live[#live]
			live[#live] = nil
		else
			i += 1
		end
	end
end)

return MudClods
