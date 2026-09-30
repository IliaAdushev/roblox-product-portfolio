local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local KFSProvider = game:GetService("KeyframeSequenceProvider")

local NetModel = require(ReplicatedStorage:WaitForChild("NetModel"))
local localPlayer = Players.LocalPlayer

local CFG = {
	Recoil = 10,
	ReloadTime = 0.85,
	FlightScaleEnd = 1.5,
	CoverDropTime = 0.22,
	CoverFadeTime = 0.35,
}

local folder = Instance.new("Folder")
folder.Name = "NetFXLocal"
folder.Parent = Workspace

local KEYS = {
	{t = 0.00, sx = 82,  sp = 12, el = 28, ln = 0,   ny = 1.1, nz = -2.0, tl = 18},
	{t = 0.14, sx = 45,  sp = 8,  el = 90, ln = -8,  ny = 0.7, nz = -1.0, tl = 35},
	{t = 0.26, sx = 104, sp = 10, el = 0,  ln = 24,  ny = 1.4, nz = -2.7, tl = -5},
	{t = 0.42, sx = 96,  sp = 12, el = 8,  ln = 12,  ny = 1.4, nz = -2.7, tl = -5},
	{t = 0.70, sx = 82,  sp = 12, el = 28, ln = 0,   ny = 1.1, nz = -2.0, tl = 18},
}
local HOLD = KEYS[1]
local DURATION = KEYS[#KEYS].t

local function smooth(a)
	a = math.clamp(a, 0, 1)
	return a * a * (3 - 2 * a)
end

local function sample(tt)
	local prev, nxt = KEYS[1], KEYS[#KEYS]
	for i = 1, #KEYS - 1 do
		if tt >= KEYS[i].t and tt <= KEYS[i + 1].t then
			prev, nxt = KEYS[i], KEYS[i + 1]
			break
		end
	end
	local a = (nxt.t == prev.t) and 1 or smooth((tt - prev.t) / (nxt.t - prev.t))
	local function L(k)
		return prev[k] + (nxt[k] - prev[k]) * a
	end
	return {sx = L("sx"), sp = L("sp"), el = L("el"), ln = L("ln"), ny = L("ny"), nz = L("nz"), tl = L("tl")}
end

local function fadeModel(model, t)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			TweenService:Create(d, TweenInfo.new(t), {Transparency = 1}):Play()
		end
	end
	Debris:AddItem(model, t + 0.1)
end

local function addPose(parent, name, cf, weight)
	local p = Instance.new("Pose")
	p.Name = name
	p.CFrame = cf
	p.Weight = weight
	p.EasingStyle = Enum.PoseEasingStyle.Cubic
	p.EasingDirection = Enum.PoseEasingDirection.InOut
	p.Parent = parent
	return p
end

local function addKeyframe(seq, time, k, withTorso)
	local kf = Instance.new("Keyframe")
	kf.Time = time
	local sh, el, sp = math.rad(k.sx), math.rad(k.el), math.rad(k.sp)

	local root = addPose(kf, "HumanoidRootPart", CFrame.new(), 0)
	local lower = addPose(root, "LowerTorso", CFrame.new(), 0)
	local upper = addPose(lower, "UpperTorso",
		withTorso and CFrame.Angles(-math.rad(k.ln), 0, 0) or CFrame.new(), withTorso and 1 or 0)

	local rUp = addPose(upper, "RightUpperArm", CFrame.Angles(0, -sp, 0) * CFrame.Angles(sh, 0, 0), 1)
	addPose(rUp, "RightLowerArm", CFrame.Angles(el, 0, 0), 1)
	local lUp = addPose(upper, "LeftUpperArm", CFrame.Angles(0, sp, 0) * CFrame.Angles(sh, 0, 0), 1)
	addPose(lUp, "LeftLowerArm", CFrame.Angles(el, 0, 0), 1)

	kf.Parent = seq
end

local function registerSequence(seq)
	local ok, id = pcall(function()
		return KFSProvider:RegisterKeyframeSequence(seq)
	end)
	if not ok then
		warn("[NetAnimation] Не удалось зарегистрировать анимацию: " .. tostring(id))
		return nil
	end
	local anim = Instance.new("Animation")
	anim.AnimationId = id
	return anim
end

local holdAnim, throwAnim

do
	local hold = Instance.new("KeyframeSequence")
	hold.Name = "NetHold"
	hold.Loop = true
	hold.Priority = Enum.AnimationPriority.Action4
	addKeyframe(hold, 0, HOLD, false)
	addKeyframe(hold, 1, HOLD, false)
	holdAnim = registerSequence(hold)

	local throw = Instance.new("KeyframeSequence")
	throw.Name = "NetThrow"
	throw.Loop = false
	throw.Priority = Enum.AnimationPriority.Action4
	for _, k in ipairs(KEYS) do
		addKeyframe(throw, k.t, k, true)
	end
	throwAnim = registerSequence(throw)
end

local states = {}
local flights = {}
local warnedRig = false

local function newState(char)
	local hum = char:FindFirstChildOfClass("Humanoid")
	local torso = char:FindFirstChild("UpperTorso")
	local animator = hum and hum:FindFirstChildOfClass("Animator")
	if not (hum and torso and animator) then
		if hum and not torso and not warnedRig then
			warnedRig = true
			warn("[NetAnimation] Нужен R15-аватар (нет UpperTorso). Поставь Avatar Type = R15 в Game Settings.")
		end
		return nil
	end

	local holdTrack, throwTrack
	if holdAnim then
		holdTrack = animator:LoadAnimation(holdAnim)
		holdTrack.Priority = Enum.AnimationPriority.Action4
		holdTrack.Looped = true
	end
	if throwAnim then
		throwTrack = animator:LoadAnimation(throwAnim)
		throwTrack.Priority = Enum.AnimationPriority.Action4
		throwTrack.Looped = false
	end
	if holdTrack then
		holdTrack:Play(0.15, 1, 1)
	end

	local net = NetModel.build()
	net.Parent = folder
	return {
		char = char, torso = torso, net = net, netShown = true,
		holdTrack = holdTrack, throwTrack = throwTrack,
		leaving = false, throwAt = nil, released = false,
		release = 0.22, reloadAt = 0, pending = nil,
	}
end

local function destroyState(st)
	if st.holdTrack then st.holdTrack:Stop(0.2) end
	if st.throwTrack then st.throwTrack:Stop(0.1) end
	st.net:Destroy()
end

local function netCF(st, p)
	return st.torso.CFrame * CFrame.new(0, p.ny, p.nz) * CFrame.Angles(-math.rad(p.tl), 0, 0)
		* CFrame.new(0, -NetModel.Height / 2, 0)
end

local function launch(st, p)
	local pend = st.pending
	if not pend then return end
	st.pending = nil
	st.reloadAt = os.clock() + CFG.ReloadTime

	local cf0 = netCF(st, p)

	if st.char == localPlayer.Character and CFG.Recoil > 0 then
		local hrp = st.char:FindFirstChild("HumanoidRootPart")
		if hrp then
			local look = hrp.CFrame.LookVector * Vector3.new(1, 0, 1)
			if look.Magnitude > 0.01 then
				hrp.AssemblyLinearVelocity += -look.Unit * CFG.Recoil
			end
		end
	end

	local target = pend.endPos
	local hit = false
	if pend.hitModel and pend.hitModel.Parent then
		local bcf, bsize = pend.hitModel:GetBoundingBox()
		target = bcf.Position + Vector3.new(0, bsize.Y * 0.25, 0)
		hit = true
	end

	local from = cf0.Position
	local flat = Vector3.new(target.X - from.X, 0, target.Z - from.Z)
	if flat.Magnitude < 0.01 then flat = Vector3.new(0, 0, -1) end
	local flatRot = CFrame.lookAt(Vector3.zero, Vector3.new(0, -1, 0), flat.Unit)

	local model = NetModel.build()
	model.Parent = folder

	table.insert(flights, {
		model = model, phase = "fly", t0 = os.clock(), dur = pend.flightTime,
		from = from, to = target, rot0 = cf0 - cf0.Position, flatRot = flatRot,
		arc = math.clamp((target - from).Magnitude * 0.12, 1, 6), hit = hit,
	})
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function updateFlights(now)
	for i = #flights, 1, -1 do
		local f = flights[i]
		if f.phase == "fly" then
			local a = math.clamp((now - f.t0) / f.dur, 0, 1)
			local pos = f.from:Lerp(f.to, a) + Vector3.new(0, math.sin(a * math.pi) * f.arc, 0)
			local rot = f.rot0:Lerp(f.flatRot, smooth(a))
			f.model:ScaleTo(1 + (CFG.FlightScaleEnd - 1) * smooth(a * 1.6))
			f.model:PivotTo(CFrame.new(pos) * rot * CFrame.Angles(0, 0, a * 2.2))
			if a >= 1 then
				f.phase = "land"
				f.t1 = now
				f.landPos = pos
				f.landCF = CFrame.new(pos) * rot * CFrame.Angles(0, 0, 2.2)
				if not f.hit then
					rayParams.FilterDescendantsInstances = {folder, localPlayer.Character}
					local res = Workspace:Raycast(pos + Vector3.new(0, 6, 0), Vector3.new(0, -80, 0), rayParams)
					f.ground = res and (res.Position + Vector3.new(0, 0.25, 0)) or pos
				end
			end
		else
			local e2 = now - f.t1
			if f.hit then
				if e2 > 0.25 then
					f.model:Destroy()
					table.remove(flights, i)
				end
			else
				local a = smooth(e2 / 0.25)
				local pos = f.landPos:Lerp(f.ground, a)
				f.model:PivotTo((f.landCF - f.landCF.Position) + pos)
				if e2 > 1.4 then
					fadeModel(f.model, 0.5)
					table.remove(flights, i)
				end
			end
		end
	end
end

local covers = {}

local function buildCover(mob)
	local bcf, size = mob:GetBoundingBox()
	local A = size.X * 0.55 + 0.4
	local H = size.Y * 0.55 + 0.3
	local B = size.Z * 0.55 + 0.4
	local phiMax = math.rad(125)

	local model = Instance.new("Model")
	model.Name = "NetCover"
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Anchored = true
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	root.Transparency = 1
	root.Size = Vector3.new(0.2, 0.2, 0.2)
	root.CFrame = CFrame.new()
	root.Parent = model
	model.PrimaryPart = root

	local function P(theta, phi)
		return Vector3.new(A * math.sin(phi) * math.cos(theta), H * math.cos(phi), B * math.sin(phi) * math.sin(theta))
	end

	local function rope(a, b)
		local len = (b - a).Magnitude
		if len < 0.05 then return end
		local p = Instance.new("Part")
		p.Name = "Rope"
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		p.Size = Vector3.new(0.16, 0.16, len + 0.06)
		p.CFrame = CFrame.lookAt((a + b) / 2, b)
		p.Color = Color3.fromRGB(226, 210, 168)
		p.Material = Enum.Material.Fabric
		p.Parent = model
	end

	local M, S = 10, 6
	for m = 0, M - 1 do
		local theta = m / M * math.pi * 2
		local prev = P(theta, 0.001)
		for s = 1, S do
			local cur = P(theta, s / S * phiMax)
			rope(prev, cur)
			prev = cur
		end
		local w = Instance.new("Part")
		w.Name = "Weight"
		w.Shape = Enum.PartType.Ball
		w.Anchored = true
		w.CanCollide = false
		w.CanQuery = false
		w.CanTouch = false
		w.Size = Vector3.new(0.5, 0.5, 0.5)
		w.CFrame = CFrame.new(prev)
		w.Color = Color3.fromRGB(70, 72, 78)
		w.Material = Enum.Material.Metal
		w.Parent = model
	end

	for _, f in ipairs({0.3, 0.5, 0.7, 0.85, 1.0}) do
		local N = 16
		local prev = P(0, phiMax * f)
		for n = 1, N do
			local cur = P(n / N * math.pi * 2, phiMax * f)
			rope(prev, cur)
			prev = cur
		end
	end

	model.Parent = folder
	return model, bcf
end

local function addCover(mob)
	if covers[mob] then return end
	local ok, model, bcf = pcall(buildCover, mob)
	if not ok then
		warn("[NetAnimation] Не удалось построить сеть на мобе: " .. tostring(model))
		return
	end
	covers[mob] = {
		model = model, mob = mob, t0 = os.clock(),
		rel = mob:GetPivot():ToObjectSpace(bcf),
	}
end

local function removeCover(mob, instant)
	local c = covers[mob]
	if not c then return end
	covers[mob] = nil
	if instant then
		c.model:Destroy()
	else
		fadeModel(c.model, CFG.CoverFadeTime)
	end
end

local function updateCovers(now)
	for mob, c in pairs(covers) do
		if not mob.Parent then
			c.model:Destroy()
			covers[mob] = nil
		else
			local a = math.clamp((now - c.t0) / CFG.CoverDropTime, 0, 1)
			local ease = 1 - (1 - a) ^ 3
			if a < 1 then
				c.model:ScaleTo(1.4 - 0.4 * ease)
			end
			c.model:PivotTo((mob:GetPivot() * c.rel) + Vector3.new(0, 6 * (1 - ease), 0))
		end
	end
end

local function watchMob(mob)
	if not mob:IsA("Model") then return end
	if not (mob:GetAttribute("MobType") or mob:GetAttribute("BossType")) then return end
	local function refresh()
		-- От транквилизатора моб засыпает (это рисует сервер), сетку не накрываем.
		if mob:GetAttribute("Stunned") and mob:GetAttribute("StunKind") ~= "Tranq" then
			addCover(mob)
		else
			removeCover(mob, false)
		end
	end
	mob:GetAttributeChangedSignal("Stunned"):Connect(refresh)
	mob.Destroying:Connect(function()
		removeCover(mob, true)
	end)
	refresh()
end

local function watchFolder(name)
	task.spawn(function()
		local f = Workspace:WaitForChild("Map"):WaitForChild(name)
		for _, m in ipairs(f:GetChildren()) do
			watchMob(m)
		end
		f.ChildAdded:Connect(watchMob)
	end)
end
watchFolder("Mobs")
watchFolder("Bosses")

local function trackCharacter(char)
	local function refresh()
		local held = char:GetAttribute("NetHeld")
		local st = states[char]
		if held then
			if st then
				st.leaving = false
				if st.holdTrack and not st.holdTrack.IsPlaying then
					st.holdTrack:Play(0.15, 1, 1)
				end
			else
				local ns = newState(char)
				if ns then
					states[char] = ns
				else
					task.delay(1, refresh)
				end
			end
		elseif st then
			st.leaving = true
			if st.holdTrack then st.holdTrack:Stop(0.2) end
		end
	end
	char:GetAttributeChangedSignal("NetHeld"):Connect(refresh)
	refresh()
end

local function trackPlayer(p)
	p.CharacterAdded:Connect(trackCharacter)
	if p.Character then trackCharacter(p.Character) end
end
Players.PlayerAdded:Connect(trackPlayer)
for _, p in ipairs(Players:GetPlayers()) do
	trackPlayer(p)
end

task.spawn(function()
	local fxEvt = ReplicatedStorage:WaitForChild("NetFX", 15)
	if not fxEvt then
		warn("[NetAnimation] Нет события NetFX в ReplicatedStorage. Замени CombatManager на новую версию.")
		return
	end
	fxEvt.OnClientEvent:Connect(function(userId, endPos, releaseDelay, flightTime, hitModel)
		local plr = Players:GetPlayerByUserId(userId)
		local char = plr and plr.Character
		local st = char and states[char]
		if not st or st.leaving then return end
		st.throwAt = os.clock()
		st.released = false
		st.release = releaseDelay
		st.pending = {endPos = endPos, flightTime = flightTime, hitModel = hitModel}
		if st.throwTrack then
			st.throwTrack:Play(0.05, 10, 1)
		end
	end)
end)

local warnedFrame = false

RunService.RenderStepped:Connect(function()
	local now = os.clock()

	for char, st in pairs(states) do
		if not char.Parent or not st.torso.Parent then
			destroyState(st)
			states[char] = nil
		else
			local ok, err = pcall(function()
				local p = HOLD
				if st.throwAt then
					local tt = now - st.throwAt
					if tt >= DURATION then
						st.throwAt = nil
					else
						p = sample(tt)
						if not st.released and tt >= st.release then
							st.released = true
							launch(st, p)
						end
					end
				end

				local show = (not st.leaving) and now >= st.reloadAt
				if show ~= st.netShown then
					st.net.Parent = show and folder or nil
					st.netShown = show
				end
				if show then
					st.net:PivotTo(netCF(st, p))
				end

				if st.leaving then
					destroyState(st)
					states[char] = nil
				end
			end)
			if not ok and not warnedFrame then
				warnedFrame = true
				warn("[NetAnimation] Ошибка в кадре: " .. tostring(err))
			end
		end
	end

	updateFlights(now)
	updateCovers(now)
end)
