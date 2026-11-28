-- Прощение нажатий (как в Dying Light): на скорости игрок жмёт пробел чуть раньше или чуть позже,
-- чем ноги на краю, и это не должно стоить ему прыжка.
--   * чуть позже: ноги уже сошли с края плитки, но прошло не больше COYOTE секунд, а прыжка с земли
--     не было: это обычный прыжок (двойной прыжок не тратится)
--   * чуть раньше: до касания плитки осталось не больше BUFFER секунд: нажатие запоминается,
--     прыжок срабатывает сразу при касании (двойной прыжок тоже не тратится)
-- Пробел в воздухе сначала проверяет это (Abilities.doubleJump зовёт JumpAssist.tryAir), и только
-- если не подошло, это двойной прыжок. Для стены то же самое делает WallRun (jumpOff).

local Players = game:GetService("Players")

local State = require(script.Parent.Parent.State)
local WallRun = require(script.Parent.WallRun)

local JumpAssist = {}

local player = Players.LocalPlayer

JumpAssist.COYOTE = 0.1 -- сколько секунд после схода с края прыжок ещё считается прыжком с земли
JumpAssist.BUFFER = 0.12 -- за сколько секунд до касания нажатие запоминается

local groundAt = 0 -- когда последний раз стоял на земле
local jumpedAt = 0 -- когда последний раз прыгнул (Humanoid в состоянии Jumping)
local bufferedAt = -1e9 -- когда нажал пробел перед касанием

local function parts(): (Humanoid?, BasePart?)
	local c = player.Character
	if not c then
		return nil, nil
	end
	return c:FindFirstChildOfClass("Humanoid"), c:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- сколько секунд до касания земли (если падаем на что-то под собой), иначе nil
local function timeToGround(h: Humanoid, root: BasePart): number?
	local vy = root.AssemblyLinearVelocity.Y
	if vy > -1 then
		return nil
	end
	local feet = h.HipHeight + root.Size.Y / 2
	local dist = -vy * JumpAssist.BUFFER + 0.5
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character :: Instance }
	local hit = workspace:Raycast(root.Position, Vector3.new(0, -(feet + dist), 0), params)
	if not hit or not hit.Instance.CanCollide then
		return nil
	end
	return math.max(0, (root.Position.Y - hit.Position.Y - feet) / -vy)
end

-- пробел в воздухе: true = нажатие «прощено» (прыжок сделан или запомнен), двойной прыжок не нужен
function JumpAssist.tryAir(): boolean
	local h, root = parts()
	if not h or not root or not State.canMove() or State.stunned() then
		return false
	end
	local now = os.clock()
	if WallRun.coyote() then
		return true -- только что сошёл со стены: прыжок от стены
	end
	-- чуть позже края: падаем, а не летим после своего прыжка
	if
		now - groundAt <= JumpAssist.COYOTE
		and now - jumpedAt > 0.3
		and h:GetState() == Enum.HumanoidStateType.Freefall
	then
		h:ChangeState(Enum.HumanoidStateType.Jumping)
		return true
	end
	-- чуть раньше касания: запомнить
	local tg = timeToGround(h, root)
	if tg and tg <= JumpAssist.BUFFER then
		bufferedAt = now
		return true
	end
	return false
end

local function hook(c: Model)
	local h = c:WaitForChild("Humanoid", 10) :: Humanoid?
	if not h then
		return
	end
	h.StateChanged:Connect(function(_, new)
		local now = os.clock()
		if new == Enum.HumanoidStateType.Jumping then
			jumpedAt = now
		elseif new == Enum.HumanoidStateType.Landed or new == Enum.HumanoidStateType.Running then
			groundAt = now
			if now - bufferedAt <= JumpAssist.BUFFER + 0.05 then
				bufferedAt = -1e9
				h:ChangeState(Enum.HumanoidStateType.Jumping)
			end
		end
	end)
end

function JumpAssist.start()
	if player.Character then
		task.spawn(hook, player.Character)
	end
	player.CharacterAdded:Connect(hook)
	-- пока стоим, время «на земле» обновляется каждый кадр (StateChanged бывает не на каждом шаге)
	game:GetService("RunService").PreSimulation:Connect(function()
		local h = parts()
		if h and h.FloorMaterial ~= Enum.Material.Air then
			groundAt = os.clock()
		end
	end)
end

return JumpAssist
