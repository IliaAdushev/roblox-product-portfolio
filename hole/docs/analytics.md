# Аналитика (Roblox AnalyticsService)

Смотреть: Creator Hub > игра > Analytics > **Funnels** (воронки), **Economy** (валюта), **Progression** (миры).
Данные приходят примерно через день и только из настоящей игры (не из Studio).

## Что считает Hungry Hole

| Отчёт | Что | Где в коде |
|---|---|---|
| Воронка новичка (Onboarding) | Loaded > Moved > FirstEat > Eat25 > LevelUp > Upgrade > Gift > WorldDone > World2. Только новые игроки, каждый шаг 1 раз за жизнь | `Services/Metrics.luau` |
| Воронка Shop | Open > RobuxTab > Prompt > Bought | клиент `ShopPanel`, сервер `ShopService` |
| Экономика Matter, Singularity | доходы (Food, Album, Rare, TrophySell, Code, PlayGift, Daily, IAP-пачки, Starter, Collapse) и траты (Upgrade_*, Skin_*, Trail_*) | все `An.add(...)` |
| Progression "Worlds" | Start при входе в мир, Complete когда мир доеден | `Services/Metrics.luau` |

## Как читать
- **Onboarding**: ищи самый большой обрыв между соседними шагами. Например, Loaded 100% > Moved 70% значит треть не поняла управление.
- **Shop**: Open > RobuxTab мало значит никто не смотрит донат; Prompt > Bought мало значит дорого или непонятно.
- **Economy**: сравни доходы и траты. Если Материю копят и не тратят, улучшения дешёвые или скучные.

## Как подключить в новом режиме (10-15 минут)
1. Скопировать `src/server/Lib/Analytics.luau` в `src/server/Lib/` нового режима (модуль общий, ничего не знает об игре).
2. Сделать сервис (как `Metrics.luau`): в `init` вызвать `An.setup({...})` со списком шагов новичка, воронок,
   валют, разрешённых клиентских шагов и `store` (где в сохранении игрока помнить пройденные шаги).
   В `start` вызвать `An.start()` и пометить новичков (`d.Onboard = {}` только если игрок новый).
3. Везде, где меняется валюта, писать `An.add(player, "Coins", +-amount, "Shop"/"Gameplay"/"IAP"/"TimedReward", "что")`
   вместо `SetAttribute`. Забытые места модуль поймает сам (причина "Other").
4. Расставить `An.step(player, "ИмяШага")` в ключевых местах первой игры и `An.funnel(player, "Shop", "...")` в магазине.
5. С клиента шаги (загрузился, поехал, открыл окно) слать через RemoteEvent, сервер пропускает только
   имена из `clientSteps`.
6. Проверить в Studio: в Output видны строки `[An] ...` и `AnalyticsService: ... event fired`.

Подводные камни (уже учтены в модуле):
- `PlayerData.loaded` (BindableEvent) передаёт КОПИЮ таблицы: писать в сохранение только через `PlayerData.get(p)`.
- Атрибуты игрока меняются с отложенными сигналами: причину траты нельзя "запомнить заранее", поэтому `An.add`.
- Доход от каждой мелочи шлётся пачкой раз в минуту, иначе тысячи событий.
- Лимиты Roblox: 10 воронок, 5 валют, 20 типов транзакций, 100 sku, шаги 1..100.
