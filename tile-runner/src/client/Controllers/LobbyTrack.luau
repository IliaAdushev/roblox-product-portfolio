-- Разгонная дорожка в лобби (строит сервер, Lobby.luau → Lobby.Practice):
--   * трамплин (JumpPad): наступил = подбрасывает вверх и вперёд
--   * низкая балка (SlideBar): пробежал под ней без скольжения = «бум» (звук и тряска), не больно
--   * финиш (LoopPad): снова на старт дорожки, скорость сохраняется (петля)
--   * упал с дорожки = снова на старте (без смерти)
-- Бег по стене работает сам (WallRun.luau знает стену дорожки), скольжение и рывок тоже.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local State = require(script.Parent.Parent.State)
local Sfx = require(script.Parent.Parent.Sfx)
local Fx = require(script.Parent.Parent.Fx)

local LobbyTrack = {}

local player = Players.LocalPlayer

local padAt = 0
local lastPP: number? = nil

local function root(): BasePart?
	local c = player.Character
	return c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function toStart(keepSpeed: boolean)
	local o = State.practice()
	local r = root()
	if not o or not r then
		return
	end
	local v = r.AssemblyLinearVelocity
	local c = player.Character :: Model
	c:PivotTo(CFrame.new(o + Vector3.new(0, 3.2, -6)))
	r.AssemblyLinearVelocity = if keepSpeed then Vector3.new(0, 0, math.min(v.Z, 0)) else Vector3.zero
	lastPP = nil
end

-- стоит ли игрок на детали (по положению: касания на тонких деталях ненадёжны)
local function over(part: BasePart?, pos: Vector3, up: number): boolean
	if not part then
		return false
	end
	local v = part.CFrame:PointToObjectSpace(pos)
	local hs = part.Size / 2
	return math.abs(v.X) <= hs.X + 0.5 and math.abs(v.Z) <= hs.Z + 0.5 and v.Y > -1 and v.Y < up
end

local function boost(pad: BasePart)
	padAt = os.clock()
	local r = root()
	if r then
		local v = r.AssemblyLinearVelocity
		r.AssemblyLinearVelocity = Vector3.new(v.X, pad:GetAttribute("Boost") or 70, math.min(v.Z, -20))
		Sfx.play("Whoosh", { pitch = 1.2, volume = 0.22 })
	end
end

local function step()
	local o, f = State.practice()
	if not o or not f then
		return
	end
	local r = root()
	if not r or State.get() ~= "lobby" then
		lastPP = nil
		return
	end
	local pos = r.Position
	local pp = o.Z - pos.Z
	local lx = pos.X - o.X
	local onTrack = lx > -20 and lx < 20 and pp > -6 and pp < 150
	-- упал с дорожки: обратно на старт
	if onTrack and pos.Y < o.Y - 12 then
		toStart(false)
		return
	end
	-- трамплин и финиш
	local pad = f:FindFirstChild("JumpPad") :: BasePart?
	if pad and over(pad, pos, 4) and os.clock() - padAt > 0.6 then
		boost(pad)
	end
	if over(f:FindFirstChild("LoopPad") :: BasePart?, pos, 5) then
		Sfx.play("Whoosh", { pitch = 0.8, volume = 0.2 })
		toStart(true)
		return
	end
	-- балка: пересёк её без скольжения
	local bar = f:FindFirstChild("SlideBar") :: BasePart?
	if bar and onTrack and lastPP then
		local bp = bar:GetAttribute("P") or 0
		if lastPP < bp and pp >= bp and pos.Y < o.Y + 5 and math.abs(lx) < 7.5 and not State.sliding() then
			Sfx.play("Hit", { volume = 0.25 })
			Fx.addTrauma(0.35)
			Fx.dip(4)
		end
	end
	lastPP = if onTrack then pp else nil
end

function LobbyTrack.start()
	RunService.Heartbeat:Connect(step)
end

return LobbyTrack
