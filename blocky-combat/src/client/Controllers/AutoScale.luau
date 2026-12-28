--!strict
-- Уменьшает интерфейс, если экран меньше расчётного (маленькое окно, ноутбук, телефон).
-- Интерфейс рисуется под refWidth x refHeight, на экране поменьше всё сжимается пропорционально.

local AutoScale = {}

function AutoScale.attach(gui: ScreenGui, refWidth: number, refHeight: number)
	local scale = Instance.new("UIScale")
	scale.Parent = gui
	local function update()
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local size = camera.ViewportSize
		scale.Scale = math.min(1, (size.X - 20) / refWidth, (size.Y - 20) / refHeight)
	end
	update()
	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		update()
		local camera = workspace.CurrentCamera
		if camera then
			camera:GetPropertyChangedSignal("ViewportSize"):Connect(update)
		end
	end)
	local camera = workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(update)
	end
end

return AutoScale
