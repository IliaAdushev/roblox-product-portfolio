local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")

local mapFolder = Workspace:WaitForChild("Map")
local mixer = mapFolder:WaitForChild("DnaMixer")

local movers = {}
local blinkers = {}

local function register(inst)
	if inst:IsA("Model") then
		local spin = inst:GetAttribute("SpinSpeed")
		local bob = inst:GetAttribute("BobAmp")
		if spin or bob then
			local axis = inst:GetAttribute("SpinAxis") or Vector3.new(0, 1, 0)
			table.insert(movers, {
				model = inst,
				spin = spin,
				axis = axis.Unit,
				bob = bob,
				bobSpeed = inst:GetAttribute("BobSpeed") or 2,
				phase = inst:GetAttribute("BobPhase") or 0,
			})
		end
	elseif inst:IsA("BasePart") then
		local period = inst:GetAttribute("BlinkPeriod")
		if period then
			table.insert(blinkers, {
				part = inst,
				period = period,
				phase = inst:GetAttribute("BlinkPhase") or 0,
			})
		end
	end
end

for _, d in ipairs(mixer:GetDescendants()) do
	register(d)
end
mixer.DescendantAdded:Connect(register)

RunService.RenderStepped:Connect(function()
	local t = os.clock()

	for _, m in ipairs(movers) do
		local model = m.model
		if model.Parent and model.PrimaryPart then
			if not m.orig then
				m.orig = model:GetPivot()
			end
			local cf = m.orig
			if m.spin then
				cf = cf * CFrame.fromAxisAngle(m.axis, m.spin * t)
			end
			if m.bob then
				cf = cf * CFrame.new(0, math.sin(t * m.bobSpeed + m.phase) * m.bob, 0)
			end
			model:PivotTo(cf)
		end
	end

	for _, b in ipairs(blinkers) do
		if b.part.Parent then
			local on = math.sin(t * math.pi * 2 / b.period + b.phase) > 0
			b.part.Transparency = on and 0 or 0.7
		end
	end
end)
