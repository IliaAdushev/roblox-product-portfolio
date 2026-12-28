--!strict
-- Позы снаряжения (лук, арбалет, нож, аптечка, щит) в пространстве замаха и куда тянутся руки.
-- Используется видом от первого лица и видом со стороны.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GearConfig = require(ReplicatedStorage.Shared.Config.Gear)
local SwingPath = require(ReplicatedStorage.Shared.Combat.SwingPath)

type GearDef = GearConfig.GearDef

export type Pose = {
	item: CFrame, -- где предмет (его хват) в пространстве замаха
	right: Vector3, -- куда тянется правая кисть (в пространстве замаха)
	left: Vector3?, -- куда тянется левая кисть (nil = опущена)
}

local GearPose = {}

local pose = SwingPath.pose

-- state, t0 и dur из состояния бойца; now: серверное время.
function GearPose.get(def: GearDef, state: string, t0: number, now: number, blocking: boolean): Pose
	local kind = def.kind
	if kind == "Bow" then
		-- лук в левой руке вертикально, правая тянет тетиву
		local item = pose(Vector3.new(-0.2, -0.3, -1.6), Vector3.new(0, 1, 0), Vector3.new(0, 0, -1))
		local draw = if state == "Draw" then math.clamp((now - t0) / (def.drawTime or 1), 0, 1) else 0
		local stringPoint = item:PointToWorldSpace(Vector3.new(0, 0, 0.2 + draw * 0.9))
		return { item = item, right = stringPoint, left = item.Position }
	elseif kind == "Crossbow" then
		local lowered = state == "Reload"
		local item = if lowered
			then pose(Vector3.new(0.3, -0.9, -1.0), Vector3.new(0, -0.6, -1), Vector3.new(0, 1, 0))
			else pose(Vector3.new(0.3, -0.55, -0.7), Vector3.new(0, 0, -1), Vector3.new(0, 1, 0))
		return { item = item, right = item.Position, left = item:PointToWorldSpace(Vector3.new(0, 1.4, 0)) }
	elseif kind == "Knives" then
		local item = pose(Vector3.new(0.55, -0.5, -1.0), Vector3.new(-0.1, 0.3, -1), Vector3.new(0, 1, 0))
		return { item = item, right = item.Position, left = nil }
	elseif kind == "Medkit" then
		local raised = state == "Cast"
		local item = CFrame.new(if raised then Vector3.new(0, -0.25, -0.8) else Vector3.new(0.2, -0.6, -1.0))
		return {
			item = item,
			right = item:PointToWorldSpace(Vector3.new(0.4, 0, 0)),
			left = item:PointToWorldSpace(Vector3.new(-0.4, 0, 0)),
		}
	elseif kind == "Shield" then
		-- щит в левой руке, лицом вперёд; в блоке поднят и закрывает центр
		local item = if blocking
			then pose(Vector3.new(-0.3, -0.3, -1.2), Vector3.new(0, 1, 0), Vector3.new(0, 0, -1))
			else pose(Vector3.new(-0.8, -0.75, -0.9), Vector3.new(0.1, 1, 0.2), Vector3.new(-0.3, 0, -1))
		return { item = item, right = Vector3.zero, left = item.Position }
	end
	return { item = CFrame.new(0, -0.6, -1), right = Vector3.new(0.4, -0.6, -1), left = nil }
end

return GearPose
