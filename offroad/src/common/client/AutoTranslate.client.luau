--!strict
-- Перевод для игроков не с русским языком (решение автора: источник английский, русский наш).
-- Следит за всеми надписями: интерфейс (PlayerGui), таблички в мире (BillboardGui, SurfaceGui),
-- подсказки ProximityPrompt. Русский текст заменяется английским по словарю shared/Lang.
-- Дальше Roblox сам переводит английский на остальные языки (автоперевод в настройках игры).
-- Тест в Studio: атрибут игрока OR_ForceEnglish = true.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Lang = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Lang"))

local player = Players.LocalPlayer

local function wantsEnglish(): boolean
	if RunService:IsStudio() and player:GetAttribute("OR_ForceEnglish") == true then
		return true
	end
	local locale = string.lower(player.LocaleId)
	return string.sub(locale, 1, 2) ~= "ru"
end

local hooked: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any

local function hookText(obj: Instance)
	if hooked[obj] then
		return
	end
	if obj:IsA("TextLabel") or obj:IsA("TextButton") then
		hooked[obj] = true
		local label = obj :: TextLabel
		local function apply()
			local en = Lang.toEnglish(label.Text)
			if en ~= label.Text then
				label.Text = en -- повторный вызов увидит английский и ничего не сделает
			end
		end
		label:GetPropertyChangedSignal("Text"):Connect(apply)
		apply()
	elseif obj:IsA("ProximityPrompt") then
		hooked[obj] = true
		local prompt = obj :: ProximityPrompt
		local function apply()
			local a = Lang.toEnglish(prompt.ActionText)
			if a ~= prompt.ActionText then
				prompt.ActionText = a
			end
			local o = Lang.toEnglish(prompt.ObjectText)
			if o ~= prompt.ObjectText then
				prompt.ObjectText = o
			end
		end
		prompt:GetPropertyChangedSignal("ActionText"):Connect(apply)
		prompt:GetPropertyChangedSignal("ObjectText"):Connect(apply)
		apply()
	end
end

local function watch(root: Instance)
	for _, d in root:GetDescendants() do
		hookText(d)
	end
	root.DescendantAdded:Connect(hookText)
end

local started = false
local function start()
	if started or not wantsEnglish() then
		return
	end
	started = true
	watch(player:WaitForChild("PlayerGui"))
	watch(workspace)
end

player:GetAttributeChangedSignal("OR_ForceEnglish"):Connect(start)
start()
