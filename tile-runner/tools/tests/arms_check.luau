-- Проверка правила рук (docs/arms-rule.md). Запуск: Studio Play, забег с автопилотом
-- (ServerStorage.TR_Dev: "auto", true и "begin", "Forest"), потом весь этот файл через
-- MCP execute_luau в Client. Держит позу бега (TR_DevArmPose = "run": стена и удар выключены),
-- проходит N фаз шага и в каждой честно меряет, что закрывают руки: сетка лучей из камеры
-- через экран (как пиксели), луч попал в кисть или предплечье = эта клетка экрана закрыта.
-- Печатает PASS/FAIL по каждому пункту правила.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local p = Players.LocalPlayer
local c = p.Character
local cam = workspace.CurrentCamera
local hud = p.PlayerGui:FindFirstChild("TR_Hud", true)
-- TR_Hud рисуется во весь экран (IgnoreGuiInset), тогда его координаты = координаты экрана
local inset = if hud and hud:IsA("ScreenGui") and not hud.IgnoreGuiInset
	then game:GetService("GuiService"):GetGuiInset()
	else Vector2.zero
local GX, GY = 96, 48 -- сетка лучей
local N = 24 -- фаз шага за цикл

-- где на экране цифры: спидометр целиком, у надписей только сам текст
local function hudRects(): { { number } }
	local out = {}
	for _, name in { "Speedo", "Combo", "Chain" } do
		local g = hud and hud:FindFirstChild(name, true)
		if g and g.Visible then
			local a, s = g.AbsolutePosition, g.AbsoluteSize
			local cx, cy = a.X + s.X / 2, a.Y + s.Y / 2 + inset.Y
			local w, h = s.X, s.Y
			if g:IsA("TextLabel") then
				w, h = g.TextBounds.X, g.TextBounds.Y
			end
			if w > 0 then
				table.insert(out, { cx - w / 2, cy - h / 2, cx + w / 2, cy + h / 2 })
			end
		end
	end
	return out
end

local function inRect(x: number, y: number, r: { number }): boolean
	return x >= r[1] and x <= r[3] and y >= r[2] and y <= r[4]
end

local res = { both = 0, none = 0, maxFist = 0, maxArm = 0, maxCenter = 0, hudHit = 0, peakY = 1, seen = 0, bad = 0 }
local per = {}
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Include

-- Кадры приземления и тряски не считаем: в эти моменты камера резко дёргается (CameraFx:
-- просадка, тряска от удара и стана), руки догоняют её на кадр позже, и на долю секунды кулак
-- сдвигается. На 15 кадрах/с (Studio в фоне) это сильнее, чем в игре. Такие кадры переснимаем,
-- их число печатаем (landings)
local h = c:FindFirstChildOfClass("Humanoid")
local root = c:FindFirstChild("HumanoidRootPart") :: BasePart
local lastLand, wasAir = -1e9, false
local lastRel: CFrame? = nil
local hb = RunService.Heartbeat:Connect(function()
	local air = h.FloorMaterial == Enum.Material.Air
	if wasAir and not air then
		lastLand = os.clock()
	end
	wasAir = air
end)
local rs = RunService.RenderStepped:Connect(function()
	local rel = root.CFrame:ToObjectSpace(cam.CFrame)
	if lastRel then
		local d = (lastRel.LookVector - rel.LookVector).Magnitude + (lastRel.Position - rel.Position).Magnitude * 0.1
		if d > 0.03 then
			lastLand = os.clock() -- камера дёрнулась относительно тела
		end
	end
	lastRel = rel
end)
res.landings = 0
p:SetAttribute("TR_DevArmPose", "run")
for i = 0, N - 1 do
	p:SetAttribute("TR_DevArmPhase", i * 2 * math.pi / N)
	task.wait(0.15)
	for _ = 1, 10 do
		if os.clock() - lastLand > 0.3 and h.FloorMaterial ~= Enum.Material.Air then
			break
		end
		res.landings += 1
		task.wait(0.05)
	end
	local done = false
	RunService:BindToRenderStep("TR_ArmsCheck", Enum.RenderPriority.Last.Value + 5, function()
		if done then
			return
		end
		done = true
		if p:GetAttribute("TR_State") ~= "run" then
			res.bad += 1 -- забег кончился: кадр не считается
			return
		end
		local vp = cam.ViewportSize
		local list = {}
		for _, n in { "RightHand", "LeftHand", "RightLowerArm", "LeftLowerArm" } do
			local part = c:FindFirstChild(n) :: BasePart?
			if part and part.LocalTransparencyModifier < 0.5 then
				table.insert(list, part)
			end
		end
		params.FilterDescendantsInstances = list
		local rects = hudRects()
		local fist = { Right = 0, Left = 0 }
		local arm, center, top = 0, 0, 1
		for gx = 0, GX - 1 do
			for gy = 0, GY - 1 do
				local x, y = (gx + 0.5) / GX * vp.X, (gy + 0.5) / GY * vp.Y
				local ray = cam:ViewportPointToRay(x, y)
				local hit = workspace:Raycast(ray.Origin, ray.Direction * 12, params)
				if hit then
					arm += 1
					local name = hit.Instance.Name
					if string.find(name, "Hand") then
						local side = if string.find(name, "Right") then "Right" else "Left"
						fist[side] += 1
						top = math.min(top, y / vp.Y)
					end
					local fx, fy = x / vp.X, y / vp.Y
					if fx > 0.35 and fx < 0.65 and fy > 0.3 and fy < 0.62 then
						center += 1
					end
					for _, r in rects do
						if inRect(x, y, r) then
							res.hudHit += 1
						end
					end
				end
			end
		end
		local cells = GX * GY
		local seen = (if fist.Right > 0 then 1 else 0) + (if fist.Left > 0 then 1 else 0)
		res.seen += seen
		res.maxFist = math.max(res.maxFist, math.max(fist.Right, fist.Left) / cells)
		res.maxArm = math.max(res.maxArm, arm / cells)
		res.maxCenter = math.max(res.maxCenter, center / cells)
		res.peakY = math.min(res.peakY, top)
		if seen == 2 then
			res.both += 1
		elseif seen == 0 then
			res.none += 1
		end
		table.insert(per, string.format("%d:%.1f", i, arm / cells * 100))
	end)
	repeat
		task.wait()
	until done
	RunService:UnbindFromRenderStep("TR_ArmsCheck")
end
hb:Disconnect()
rs:Disconnect()
p:SetAttribute("TR_DevArmPose", nil)
p:SetAttribute("TR_DevArmPhase", nil)
local function line(ok: boolean, text: string): string
	return (if ok then "PASS " else "FAIL ") .. text
end
return table.concat({
	(if res.bad > 0 then "НЕДЕЙСТВИТЕЛЬНО: " .. res.bad .. " кадров не в забеге, перезапустить" else "кадры в забеге")
		.. ", FOV "
		.. math.floor(cam.FieldOfView)
		.. ", ждали конца приземления: "
		.. res.landings,
	line(res.maxFist <= 0.01, string.format("1. кулак закрывает <= 1%% экрана: %.2f%%", res.maxFist * 100)),
	line(res.maxArm <= 0.03, string.format("2. рука целиком (кулак + предплечье) <= 3%%: %.2f%%", res.maxArm * 100)),
	line(res.peakY >= 0.62, string.format("3. кулак не выше 62%% высоты (нижняя часть экрана): %.0f%%", res.peakY * 100)),
	line(res.both <= N * 0.25, string.format("4. обе руки сразу <= 25%% кадров: %d/%d", res.both, N)),
	line(res.none >= N * 0.2, string.format("5. без рук >= 20%% кадров: %d/%d", res.none, N)),
	line(res.seen >= N * 0.5, string.format("6. кулак виден (сумма по рукам) >= %d: %d", N // 2, res.seen)),
	line(res.maxCenter <= 0.002, string.format("7. середина экрана свободна: %.2f%%", res.maxCenter * 100)),
	line(res.hudHit == 0, string.format("8. спидометр, комбо, цепочка не закрыты: %d клеток", res.hudHit)),
	"рука по фазам (% экрана): " .. table.concat(per, " "),
}, "\n")
