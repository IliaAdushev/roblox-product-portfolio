--!strict
-- Бегущая вода водопада: двигаем текстуры пены на деталях с тегом FlowingWater вдоль детали
-- (деталь смотрит по течению, текстура на верхней грани).

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local SPEED = 18 -- стад/с, если у детали нет атрибута FlowSpeed

local t = 0
RunService.RenderStepped:Connect(function(dt)
	t += dt
	for _, part in CollectionService:GetTagged("FlowingWater") do
		local tex = part:FindFirstChildOfClass("Texture")
		if tex then
			local speed = part:GetAttribute("FlowSpeed")
			tex.OffsetStudsV = -(t * (if typeof(speed) == "number" then speed else SPEED)) % tex.StudsPerTileV
		end
	end
end)
