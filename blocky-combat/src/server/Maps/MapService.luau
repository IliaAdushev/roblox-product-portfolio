--!strict
-- Загружает карту раунда. Одновременно в мире только одна карта (обе стоят в центре).

local Playground = require(script.Parent.Playground)
local Beach = require(script.Parent.Beach)

export type MapInfo = {
	model: Model,
	spawns: { [string]: { CFrame } },
	ffa: { CFrame },
}

local builders: { [string]: () -> MapInfo } = {
	Playground = Playground.build,
	Beach = Beach.build,
}

local MapService = {}

local current: MapInfo? = nil
local currentId: string? = nil

function MapService.exists(id: any): boolean
	return type(id) == "string" and builders[id] ~= nil
end

function MapService.load(id: string): MapInfo
	if current and currentId == id then
		return current
	end
	if current then
		current.model:Destroy()
	end
	local info = builders[id]()
	current = info
	currentId = id
	return info
end

function MapService.current(): MapInfo?
	return current
end

return MapService
