-- Генерация мира по id. Результат кэшируется: один раз на сервер / клиент.
-- hash нужен, чтобы клиент проверил, что у него тот же мир, что у сервера.

local WorldGen = {}

WorldGen.SEED = 20261029

local layouts = {
	City = require(script.City),
	Region = require(script.Region),
	Continent = require(script.Continent),
	Planet = require(script.Planet),
	SolarSystem = require(script.Space).SolarSystem,
	Galaxy = require(script.Space).Galaxy,
	Universe = require(script.Space).Universe,
}

local cache = {}

local function hash(items): number
	local h = 7
	for _, it in items do
		h = (h * 31 + it.k * 131 + math.floor(it.x * 16) * 7 + math.floor(it.z * 16) * 13) % 2147483647
	end
	return h
end

function WorldGen.get(worldId: string)
	local data = cache[worldId]
	if data then
		return data
	end
	local layout = layouts[worldId] or layouts.City
	data = layout.generate(WorldGen.SEED)
	data.spawn = layout.spawn
	data.hash = hash(data.items)
	cache[worldId] = data
	return data
end

return WorldGen
