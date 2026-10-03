-- Камера для витрины моделей (только Studio): смотрит прямо на ряд моделей,
-- пока на сервере работает ModelShowroom.
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

if not RunService:IsStudio() then
	return
end

local CENTER = Vector3.new(0, 600, 0) -- как Center в ModelShowroom
local DISTANCE = 20

local showroom = Workspace:WaitForChild("ModelShowroom", 120)
if not showroom then
	return
end
showroom:WaitForChild("Shown", 120)

local cam = Workspace.CurrentCamera
RunService.RenderStepped:Connect(function()
	if not showroom.Parent then return end
	cam.CameraType = Enum.CameraType.Scriptable
	cam.FieldOfView = 60
	cam.CFrame = CFrame.lookAt(CENTER + Vector3.new(0, 8, 22), CENTER + Vector3.new(0, 3.5, -DISTANCE))
end)
