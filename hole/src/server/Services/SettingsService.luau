-- Настройки игрока сохраняются в профиль (тени, производительность, скрыть других, звук, музыка).

local SettingsService = {}

local ALLOWED = { shadows = true, perf = true, hideOthers = true, sound = true, music = true }

function SettingsService.init(_, services)
	local PlayerData = services.PlayerData
	services.ActionService.on("setting", function(p: Player, key: any, value: any)
		local d = PlayerData.get(p)
		if not d or not ALLOWED[key] or typeof(value) ~= "boolean" then
			return
		end
		d.Settings[key] = value
		PlayerData.push(p, "Settings")
	end)
end

return SettingsService
