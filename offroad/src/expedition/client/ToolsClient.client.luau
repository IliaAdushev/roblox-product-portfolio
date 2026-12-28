--!strict
-- Инструменты на клиенте: панель ячеек, выбор (1-4), полупрозрачный "призрак" под курсором
-- (зелёный = можно, красный = нельзя), установка (ЛКМ/R1/кнопка ОК). Ставит сервер (ToolService).
-- С выбранным инструментом камера планирования: выше, курсор свободен, крутить правой кнопкой.
-- Доска: клик = начало, второй клик = конец (длина и причина отказа подписаны у призрака),
-- Backspace = заново. Кладётся по одной: под каждую колею своя.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Units = require(Shared.Config.Units)
local Tools = require(Shared.Config.Tools)

local Controls = require(script.Parent:WaitForChild("Controls"))
local Hud = require(script.Parent:WaitForChild("Hud"))
local ChaseCamera = require(script.Parent:WaitForChild("ChaseCamera"))
local Planks = require(Shared.Vehicle.Planks)

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local M = Units.METER
local toolEvent = Net.event("ToolUse")

local OK_COLOR = Color3.fromRGB(120, 230, 140)
local BAD_COLOR = Color3.fromRGB(240, 90, 80)

local selected: number? = nil
local ghost: Model? = nil
local ghostValid = false
local ghostPayload: { [string]: any }? = nil
local plankStart: Vector3? = nil -- доски: начало уже выбрано

local function myCar(): Model?
	local name = player:GetAttribute("CarName")
	local vehicles = workspace:FindFirstChild("Vehicles")
	local car = vehicles and typeof(name) == "string" and vehicles:FindFirstChild(name)
	return if car and car:IsA("Model") then car else nil
end

local function slotTool(i: number): (string?, number)
	local tool = player:GetAttribute("Slot" .. i .. "Tool")
	local count = player:GetAttribute("Slot" .. i .. "Count")
	return if typeof(tool) == "string" then tool else nil, if typeof(count) == "number" then count else 0
end

local function refreshBar()
	local slots = player:GetAttribute("SlotCount")
	local list = {}
	if typeof(slots) == "number" then
		for i = 1, slots do
			local tool, count = slotTool(i)
			local def = tool and Tools.list[tool]
			table.insert(list, { name = if def then def.name else "-", count = count })
		end
	end
	Hud.setTools(list, selected)
end
player.AttributeChanged:Connect(function(name)
	if string.sub(name, 1, 4) == "Slot" then
		refreshBar()
	end
end)
refreshBar()

local function clearGhost()
	if ghost then
		ghost:Destroy()
	end
	ghost = nil
	ghostPayload = nil
	plankStart = nil
	ChaseCamera.setPlanning(false)
end

local function ghostPart(model: Model, size: Vector3, shape: Enum.PartType?): BasePart
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Transparency = 0.45
	if shape then
		p.Shape = shape
	end
	p.Size = size
	p.Parent = model
	return p
end

local function makeGhost(tool: string): Model
	local model = Instance.new("Model")
	model.Name = "ToolGhost"
	if tool == "planks" then
		local left = ghostPart(model, Vector3.new(Planks.WIDTH, Planks.THICK, 2))
		left.Name = "L"
		local tip = Instance.new("BillboardGui")
		tip.Adornee = left
		tip.Name = "Tip"
		tip.Size = UDim2.fromOffset(240, 46)
		tip.StudsOffset = Vector3.new(0, 4, 0)
		tip.AlwaysOnTop = true
		local text = Instance.new("TextLabel")
		text.Name = "Text"
		text.Size = UDim2.fromScale(1, 1)
		text.BackgroundTransparency = 1
		text.Font = Enum.Font.GothamBold
		text.TextSize = 17
		text.TextStrokeTransparency = 0.3
		text.TextColor3 = Color3.new(1, 1, 1)
		text.Parent = tip
		tip.Parent = model
	elseif tool == "anchor" then
		ghostPart(model, Vector3.new(0.9, 3.6, 0.9)).Name = "Post"
	end
	model.Parent = workspace.CurrentCamera
	return model
end

local function aimRay(): (Vector3, Vector3)
	if UserInputService.MouseEnabled and not Controls.isTouch then
		local mouse = UserInputService:GetMouseLocation()
		local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
		return ray.Origin, ray.Direction
	end
	local size = camera.ViewportSize
	local ray = camera:ViewportPointToRay(size.X / 2, size.Y * 0.55)
	return ray.Origin, ray.Direction
end

local function selectSlot(i: number)
	local car = myCar()
	local tool, count = slotTool(i)
	if not car or not tool then
		return
	end
	if selected == i then
		selected = nil
		clearGhost()
		refreshBar()
		return
	end
	clearGhost()
	if count <= 0 then
		selected = nil
		refreshBar()
		return
	end
	if tool == "repair" or tool == "jack" then
		-- Ремкомплект и домкрат сразу: своя машина
		toolEvent:FireServer({ tool = tool })
		selected = nil
		refreshBar()
		return
	end
	selected = i
	ghost = makeGhost(tool)
	ChaseCamera.setPlanning(true)
	refreshBar()
end

for i = 1, 4 do
	local a = Controls.actions["Tool" .. i]
	if a then
		a.Pressed:Connect(function()
			selectSlot(i)
		end)
	end
end
Controls.actions.ToolNext.Pressed:Connect(function()
	local slots = player:GetAttribute("SlotCount")
	if typeof(slots) == "number" and slots > 0 then
		selectSlot(((selected or 0) % slots) + 1)
	end
end)
Controls.actions.ToolCancel.Pressed:Connect(function()
	if plankStart then
		plankStart = nil -- доски: выбрать начало заново
		return
	end
	selected = nil
	clearGhost()
	refreshBar()
end)
Controls.actions.ToolPlace.Pressed:Connect(function()
	if ghost and selected and slotTool(selected) == "planks" and not plankStart then
		-- первый клик: начало досок
		if ghostPayload and ghostPayload.start then
			plankStart = ghostPayload.start
		end
		return
	end
	if ghost and ghostValid and ghostPayload then
		toolEvent:FireServer(ghostPayload)
		selected = nil
		clearGhost()
		refreshBar()
	end
end)

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = true

RunService.RenderStepped:Connect(function()
	local car = myCar()
	local g = ghost
	if not g or not selected or not car or not car.PrimaryPart then
		return
	end
	local tool = slotTool(selected)
	local root = car.PrimaryPart :: BasePart
	local ignore: { Instance } = { g, car }
	if player.Character then
		table.insert(ignore, player.Character)
	end
	local vehicles = workspace:FindFirstChild("Vehicles")
	if vehicles then
		table.insert(ignore, vehicles)
	end
	rayParams.FilterDescendantsInstances = ignore
	local origin, dir = aimRay()
	local hit = workspace:Raycast(origin, dir * 400, rayParams)
	if not hit then
		g.Parent = nil
		ghostValid = false
		return
	end
	g.Parent = workspace.CurrentCamera
	local point = hit.Position
	local flatLook = Vector3.new(camera.CFrame.LookVector.X, 0, camera.CFrame.LookVector.Z)
	if flatLook.Magnitude < 0.01 then
		flatLook = Vector3.new(0, 0, -1)
	end
	flatLook = flatLook.Unit
	local dist = (point - root.Position).Magnitude
	local valid = false

	if tool == "planks" then
		local reach = Tools.list.planks.range * M + 6
		local tip = (g:FindFirstChild("Tip") :: BillboardGui):FindFirstChild("Text") :: TextLabel
		local plank = g:FindFirstChild("L") :: BasePart
		local start = plankStart
		if not start then
			-- выбираем начало: короткий призрак по направлению взгляда
			plank.Size = Vector3.new(Planks.WIDTH, Planks.THICK, 2)
			local c = point + Vector3.new(0, 0.3, 0)
			plank.CFrame = CFrame.lookAt(c, c + flatLook)
			valid = dist <= reach
			tip.Text = if valid then "Клик: начало доски" else "Далеко от машины"
			ghostPayload = { start = point }
		else
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			params.FilterDescendantsInstances = ignore
			params.IgnoreWater = true
			local layout = Planks.layout(start, point, params)
			plank.Size = Vector3.new(Planks.WIDTH, Planks.THICK, math.max(0.5, (layout.p1 - layout.p0).Magnitude))
			plank.CFrame = CFrame.lookAt((layout.p0 + layout.p1) / 2, layout.p1)
			valid = layout.ok
			tip.Text = string.format("%.1f м", layout.lengthM) .. (if layout.ok then " · клик: положить" else " · " .. tostring(layout.reason))
			ghostPayload = { tool = "planks", a = start, b = point }
		end
	elseif tool == "anchor" then
		local post = g:FindFirstChild("Post") :: BasePart
		post.CFrame = CFrame.new(point + Vector3.new(0, 1.8, 0))
		local range = car:GetAttribute("WinchRangeM")
		valid = dist <= (if typeof(range) == "number" then range else Tools.winch.baseRange) * M + 6
		ghostPayload = { tool = "anchor", position = point }
	end
	ghostValid = valid
	for _, part in g:GetChildren() do
		if part:IsA("BasePart") then
			part.Color = if valid then OK_COLOR else BAD_COLOR
		end
	end
end)
