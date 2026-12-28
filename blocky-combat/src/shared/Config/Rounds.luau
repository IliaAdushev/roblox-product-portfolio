--!strict
-- Раунды и режимы.

return {
	RoundTime = 300, -- 5 минут
	TDMKillLimit = 30, -- убийств команды
	FFAKillLimit = 15, -- убийств одного игрока
	RespawnTime = 5,
	ResultsTime = 15, -- экран счёта и награды
	VoteTime = 15, -- голосование за карту
	KillCreditWindow = 10, -- убийство засчитывается тому, кто последним бил не раньше чем N секунд назад
	FriendlyFire = false,
	-- режимы идут по очереди
	Modes = { "TDM", "FFA" },
	ModeNames = { TDM = "Стенка на стенку", FFA = "Король горы" } :: { [string]: string },
	-- карты для голосования
	Maps = { "Playground", "Beach" },
	MapNames = { Playground = "Детская площадка", Beach = "Пляж" } :: { [string]: string },
	-- id латиницей: он идёт в имена атрибутов (Score_Red), а они не могут быть по-русски
	Teams = {
		{ id = "Red", name = "Красные", color = BrickColor.new("Bright red") },
		{ id = "Blue", name = "Синие", color = BrickColor.new("Bright blue") },
	},
}
