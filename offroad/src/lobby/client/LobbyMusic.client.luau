--!strict
-- Музыка в лобби-кемпе (решение автора: из бесплатной лицензированной библиотеки Roblox).
-- Тихо, по кругу: акустика у костра.

local SoundService = game:GetService("SoundService")

local TRACKS = {
	"rbxassetid://9038622919", -- Home Camp (Acoustic Guitar Version), APM
	"rbxassetid://76861986298261", -- Outdoor Peace
}

local sound = Instance.new("Sound")
sound.Name = "LobbyMusic"
sound.Volume = 0.25
sound.Parent = SoundService

local index = 0
local function nextTrack()
	index = index % #TRACKS + 1
	sound.SoundId = TRACKS[index]
	sound:Play()
end
sound.Ended:Connect(nextTrack)
task.delay(1.5, nextTrack)
