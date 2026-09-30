-- Дом игрока по стадиям. Общий справочник для сервера и клиента.
--
-- База растёт стадиями: Разваленный сарай → Сарай → Домик → Ферма → Ранчо.
-- На каждой стадии 5 улучшений в её стиле. Каждое немного помогает (Bonus) и меняет вид базы.
-- Перейти на следующую стадию можно только купив все 5 улучшений текущей.
-- Переход даёт больше мест для мутантов (Slots) и новое главное здание.
-- Всё строится открытым (навесы, стена сзади, низкие заборы), чтобы по базе было удобно ходить.
--
-- Bonus:
--   Income        +доля к доходу мутантов (0.02 = +2%)
--   Slots         +места для мутантов
--   OfflineHours  +часы к доходу вне игры
--
-- В сохранении: BaseLevel (номер стадии) и BaseUpgrades (купленные улучшения текущей стадии).
-- Улучшения прошлых стадий считаются купленными: без них на стадию не перейти.

local BaseLevels = {}

BaseLevels.Levels = {
	{
		Name = "Разваленный сарай", Slots = 3, Price = 0,
		Upgrades = {
			{ Id = "Clean", Name = "Прибраться", Desc = "Убрать с пола старые доски, гвозди и грязь", Price = 3000, Bonus = { Income = 0.02 } },
			{ Id = "Fence", Name = "Починить забор", Desc = "Новые столбы и жерди вместо сломанных", Price = 5000, Bonus = { Income = 0.02 } },
			{ Id = "Hay", Name = "Постелить сено", Desc = "Тюки сена в углу, мутантам мягче спать", Price = 7000, Bonus = { OfflineHours = 1 } },
			{ Id = "Trough", Name = "Поставить корыто", Desc = "Корыто с чистой водой", Price = 9000, Bonus = { Income = 0.03 } },
			{ Id = "Lamps", Name = "Повесить фонари", Desc = "Фонари по углам загона", Price = 12000, Bonus = { Slots = 1 } },
		},
	},
	{
		Name = "Сарай", Slots = 4, Price = 40000,
		Upgrades = {
			{ Id = "Paint", Name = "Покрасить сарай", Desc = "Красная крыша и светлые стены", Price = 15000, Bonus = { Income = 0.03 } },
			{ Id = "Bed", Name = "Грядка у забора", Desc = "Ровная грядка с ростками", Price = 20000, Bonus = { Income = 0.03 } },
			{ Id = "Barrow", Name = "Тачка с сеном", Desc = "Садовая тачка у входа", Price = 25000, Bonus = { OfflineHours = 1 } },
			{ Id = "Bell", Name = "Колокол у входа", Desc = "Медный колокол на столбе", Price = 30000, Bonus = { Income = 0.04 } },
			{ Id = "Bench", Name = "Скамейка", Desc = "Скамейка, чтобы отдохнуть после погони", Price = 35000, Bonus = { Income = 0.04 } },
		},
	},
	{
		Name = "Домик", Slots = 5, Price = 150000,
		Upgrades = {
			{ Id = "Porch", Name = "Крыльцо", Desc = "Ступеньки и перила у домика", Price = 45000, Bonus = { Income = 0.04 } },
			{ Id = "Flowers", Name = "Клумбы", Desc = "Две клумбы с цветами", Price = 55000, Bonus = { Income = 0.04 } },
			{ Id = "Mailbox", Name = "Почтовый ящик", Desc = "Синий ящик у входа", Price = 65000, Bonus = { OfflineHours = 1 } },
			{ Id = "GardenLights", Name = "Садовые фонарики", Desc = "Огоньки вдоль дорожки", Price = 80000, Bonus = { Income = 0.05 } },
			{ Id = "DnaTank", Name = "Колба с ДНК", Desc = "Большая колба с бурлящей ДНК", Price = 100000, Bonus = { Slots = 1 } },
		},
	},
	{
		Name = "Ферма", Slots = 6, Price = 400000,
		Upgrades = {
			{ Id = "Paths", Name = "Каменные дорожки", Desc = "Дорожка от входа к амбару", Price = 120000, Bonus = { Income = 0.05 } },
			{ Id = "Windmill", Name = "Мельница", Desc = "Мельница с крутящимися крыльями", Price = 150000, Bonus = { Income = 0.05 } },
			{ Id = "WhiteFence", Name = "Белый забор", Desc = "Покрасить забор в белый", Price = 180000, Bonus = { Income = 0.05 } },
			{ Id = "Pond", Name = "Пруд", Desc = "Маленький пруд с кувшинками", Price = 210000, Bonus = { OfflineHours = 2 } },
			{ Id = "Silo", Name = "Силосная башня", Desc = "Высокая башня для зерна", Price = 250000, Bonus = { Income = 0.06 } },
		},
	},
	{
		Name = "Ранчо", Slots = 7, Price = 1000000,
		Upgrades = {
			{ Id = "Arch", Name = "Золотая арка", Desc = "Арка над входом с камнем ДНК", Price = 300000, Bonus = { Income = 0.06 } },
			{ Id = "Fountain", Name = "Фонтан", Desc = "Каменный фонтан", Price = 360000, Bonus = { Income = 0.06 } },
			{ Id = "Flags", Name = "Флаги", Desc = "Флаги ранчо вдоль забора", Price = 420000, Bonus = { OfflineHours = 2 } },
			{ Id = "Garland", Name = "Гирлянда", Desc = "Светящаяся гирлянда над входом", Price = 500000, Bonus = { Income = 0.07 } },
			{ Id = "Helix", Name = "Спираль ДНК", Desc = "Светящаяся золотая спираль ДНК", Price = 600000, Bonus = { Slots = 1 } },
		},
	},
}

BaseLevels.Max = #BaseLevels.Levels

function BaseLevels.Get(level)
	return BaseLevels.Levels[math.clamp(level or 1, 1, BaseLevels.Max)]
end

-- Места на стадии без бонусов улучшений.
function BaseLevels.Slots(level)
	return BaseLevels.Get(level).Slots
end

-- Где лежит улучшение: номер стадии и само описание.
function BaseLevels.FindUpgrade(id)
	for stage, info in ipairs(BaseLevels.Levels) do
		for _, up in ipairs(info.Upgrades) do
			if up.Id == id then
				return stage, up
			end
		end
	end
	return nil
end

-- Куплено ли улучшение: всё с прошлых стадий куплено, с текущей по списку owned ({[id] = true}).
function BaseLevels.Has(level, owned, id)
	local stage = BaseLevels.FindUpgrade(id)
	if not stage then
		return false
	end
	return stage < level or (stage == level and owned[id] == true)
end

-- Сколько улучшений текущей стадии куплено.
function BaseLevels.OwnedCount(level, owned)
	local n = 0
	for _, up in ipairs(BaseLevels.Get(level).Upgrades) do
		if owned[up.Id] then
			n += 1
		end
	end
	return n
end

-- Сумма бонусов: { Income = доля, Slots = всего мест, OfflineHours = доп. часы }.
function BaseLevels.Bonuses(level, owned)
	local out = { Income = 0, Slots = BaseLevels.Slots(level), OfflineHours = 0 }
	for stage = 1, math.clamp(level or 1, 1, BaseLevels.Max) do
		for _, up in ipairs(BaseLevels.Levels[stage].Upgrades) do
			if stage < level or owned[up.Id] then
				out.Income += up.Bonus.Income or 0
				out.Slots += up.Bonus.Slots or 0
				out.OfflineHours += up.Bonus.OfflineHours or 0
			end
		end
	end
	return out
end

-- Текст бонуса для окна: "+2% к доходу", "+1 место", "+1 ч дохода вне игры".
function BaseLevels.BonusText(bonus)
	if bonus.Income then
		return "+" .. math.floor(bonus.Income * 100 + 0.5) .. "% к доходу"
	elseif bonus.Slots then
		return "+" .. bonus.Slots .. " место для мутанта"
	elseif bonus.OfflineHours then
		return "+" .. bonus.OfflineHours .. " ч дохода вне игры"
	end
	return ""
end

return BaseLevels
