-- Звуки игры, которые не привязаны к одному контроллеру:
--  * ветер: громче и выше на скорости (только в забеге)
--  * портал: звон стекла и свист; стан: удар; итоги забега: монеты
--  * клик у всех кнопок интерфейса
-- Звуки опасностей, рывка, стены и ранга играют их контроллеры (через Sfx).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local State = require(script.Parent.Parent.State)
local Sfx = require(script.Parent.Parent.Sfx)
local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Net = require(Shared.Net)

local Audio = {}

local player = Players.LocalPlayer

local function hookButton(d: Instance)
	if d:IsA("GuiButton") then
		d.Activated:Connect(function()
			Sfx.play("Click")
		end)
	end
end

function Audio.start()
	local wind = Sfx.loop("Wind")
	local maxVol = Config.Sounds.Wind.volume
	RunService.RenderStepped:Connect(function(dt)
		if not wind then
			return
		end
		local target = 0
		local speed = player:GetAttribute("TR_Speed") or Config.Move.BaseSpeed
		if State.running() then
			target = math.clamp((speed - 12) / 34, 0.08, 1) * maxVol
		end
		wind.Volume += (target - wind.Volume) * math.min(1, dt * 3)
		wind.PlaybackSpeed = 0.85 + math.clamp((speed - 16) / 40, 0, 0.5)
		if wind.Volume > 0.01 and not wind.IsPlaying then
			wind:Play()
		elseif wind.Volume <= 0.01 and wind.IsPlaying then
			wind:Stop()
		end
	end)

	-- звон стекла играет Scenery в момент, когда оно разбилось (от кулака или телом)
	Net.event("Portal").OnClientEvent:Connect(function()
		Sfx.play("Whoosh", { pitch = 0.7, volume = 0.15 })
	end)
	Net.event("Result").OnClientEvent:Connect(function(r)
		if r and (r.money or 0) > 0 then
			Sfx.play("Coin")
		end
	end)
	player:GetAttributeChangedSignal("TR_StunUntil"):Connect(function()
		if player:GetAttribute("TR_StunUntil") then
			Sfx.play("Hit")
		end
	end)

	local pg = player:WaitForChild("PlayerGui")
	for _, d in pg:GetDescendants() do
		hookButton(d)
	end
	pg.DescendantAdded:Connect(hookButton)
end

return Audio
