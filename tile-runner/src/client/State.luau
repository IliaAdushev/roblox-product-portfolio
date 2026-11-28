-- Что сейчас с игроком: в лобби, отсчёт или забег, где начало дорожки, где туман.
-- Всё читается из атрибутов, которые ставит сервер (Runs), поэтому числа совпадают с серверными.

local Players = game:GetService("Players")

local Rules = require(game:GetService("ReplicatedStorage").Shared.Rules)

local State = {}

local player = Players.LocalPlayer

-- до какого момента (os.clock) игрок оглушён опасностью: не бежит и не управляется
State.stunUntil = 0

-- телефон/планшет без клавиатуры: свои кнопки, автобег всегда (ставит TouchControls)
State.touchMode = false
-- сенсорные кнопки стрейфа: -1 влево, 1 вправо, 0 нет
State.touchStrafe = 0

-- скольжение (Moves): когда началось и до какого момента (os.clock)
State.slideStart = 0
State.slideUntil = 0
-- когда был удар (os.clock), по нему рисуется поза руки
State.punchAt = -1e9
-- до какого момента (os.clock) идёт рывок Dash (ставит Abilities)
State.dashUntil = 0
-- прибавка к углу обзора сверх скорости (скольжение, рывок), её ставит CameraFx
State.fovExtra = 0

function State.sliding(): boolean
	return os.clock() < State.slideUntil
end

function State.get(): string
	return player:GetAttribute("TR_State") or "lobby"
end

function State.stunned(): boolean
	return os.clock() < State.stunUntil
end

function State.running(): boolean
	return State.get() == "run"
end

-- можно двигаться по-паркурному: забег или лобби (там разгонная дорожка)
function State.canMove(): boolean
	local s = State.get()
	return s == "run" or s == "lobby"
end

-- разгонная дорожка лобби: начало её осей (как State.origin у дорожки забега) и папка
function State.practice(): (Vector3?, Instance?)
	local lobby = workspace:FindFirstChild("Lobby")
	local f = lobby and lobby:FindFirstChild("Practice")
	if not f then
		return nil, nil
	end
	return f:GetAttribute("Origin"), f
end

function State.onTrack(): boolean
	local s = State.get()
	return s == "run" or s == "countdown" or s == "revive"
end

function State.origin(): Vector3
	return Vector3.new(
		player:GetAttribute("TR_OriginX") or 0,
		player:GetAttribute("TR_OriginY") or 0,
		player:GetAttribute("TR_OriginZ") or 0
	)
end

-- секунды с начала забега
function State.elapsed(): number
	local t0 = player:GetAttribute("TR_T0")
	if not t0 then
		return 0
	end
	return math.max(0, workspace:GetServerTimeNow() - t0)
end

function State.fogP(): number
	return Rules.fogP(State.elapsed(), player:GetAttribute("TR_FogDelay") or 0)
end

-- сколько stud пробежал по дорожке
function State.progress(): number
	local c = player.Character
	local hrp = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hrp then
		return 0
	end
	return State.origin().Z - hrp.Position.Z
end

-- текстовые подсказки в забеге (WALL: PUNCH IT, PUNCH THE GLASS!, DASH NOW!, ready...) только
-- с настройкой «Text hints in runs». Без неё в забеге только метки в мире (жёлтый = действие)
-- и короткие подсказки обучения в первом забеге (Tutorial)
function State.hints(): boolean
	return player:GetAttribute("TR_Set_Hints") == true
end

function State.track(): Folder?
	local tracks = workspace:FindFirstChild("Tracks")
	return tracks and tracks:FindFirstChild("Track_" .. player.Name) :: Folder?
end

return State
