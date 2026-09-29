-- Общий порядок для окон интерфейса (только на клиенте).
-- 1. Одновременно открыто одно окно: открываем новое, старое закрывается.
-- 2. Пока открыто окно, прячем панель инструментов Roblox внизу экрана:
--    на маленьких экранах она закрывала кнопки окон ("Смешать" и т.п.).
--
-- Как пользоваться в окне:
--   WindowManager.Opened("Mixer", function() gui.Enabled = false end)  -- при открытии
--   WindowManager.Closed("Mixer")                                        -- при закрытии

local StarterGui = game:GetService("StarterGui")

local WindowManager = {}

local openName = nil
local closeCurrent = nil

local function setBackpack(visible)
	-- SetCoreGuiEnabled иногда не готов в первые секунды, поэтому через pcall.
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, visible)
	end)
end

function WindowManager.Opened(name, closeFn)
	if openName and openName ~= name and closeCurrent then
		local fn = closeCurrent
		openName, closeCurrent = nil, nil
		fn()
	end
	openName = name
	closeCurrent = closeFn
	setBackpack(false)
end

function WindowManager.Closed(name)
	if openName == name then
		openName, closeCurrent = nil, nil
		setBackpack(true)
	end
end

return WindowManager
