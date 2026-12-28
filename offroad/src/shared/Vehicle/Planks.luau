--!strict
-- Доска "начало-конец" (решение автора: кладёшь по одной, под каждую колею свою): одни и те же
-- правила для призрака на клиенте и для проверки на сервере (сервер клиенту не верит).
--   длина 2..12 м; под обоими концами опора не глубже 1.5 м; уклон не круче 35°.
-- Доска физическая: лежит на опорах сама, неаккуратно положенную можно уронить.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Units = require(Shared.Config.Units)
local Tools = require(Shared.Config.Tools)

local M = Units.METER
local DEF = Tools.list.planks
local SUPPORT_DEPTH = 1.5 * M
local THICK = 0.6

export type Layout = {
	ok: boolean,
	reason: string?, -- почему нельзя (для подписи)
	lengthM: number,
	p0: Vector3, -- концы по оси доски (верх опоры + полдоски)
	p1: Vector3,
}

local Planks = {}

Planks.THICK = THICK
Planks.WIDTH = 1.0 * M

function Planks.layout(a: Vector3, b: Vector3, params: RaycastParams): Layout
	local function support(p: Vector3): Vector3?
		local hit = workspace:Raycast(p + Vector3.new(0, 3, 0), Vector3.new(0, -(3 + SUPPORT_DEPTH), 0), params)
		return if hit then hit.Position else nil
	end
	local s0, s1 = support(a), support(b)
	local p0 = (s0 or a) + Vector3.new(0, THICK / 2, 0)
	local p1 = (s1 or b) + Vector3.new(0, THICK / 2, 0)
	local d = p1 - p0
	local out: Layout = { ok = false, reason = nil, lengthM = d.Magnitude / M, p0 = p0, p1 = p1 }
	local slope = math.deg(math.atan2(math.abs(d.Y), Vector2.new(d.X, d.Z).Magnitude))
	if out.lengthM < DEF.minLength then
		out.reason = "короче 2 м"
	elseif out.lengthM > DEF.maxLength then
		out.reason = "длиннее " .. DEF.maxLength .. " м"
	elseif not s0 or not s1 then
		out.reason = "конец висит в воздухе"
	elseif slope > DEF.maxSlope then
		out.reason = "слишком круто"
	else
		out.ok = true
	end
	return out
end

return Planks
