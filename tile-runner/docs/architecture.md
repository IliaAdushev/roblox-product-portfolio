# Tile Runner: как устроен код

| Папка | Куда в Studio | Что |
|---|---|---|
| `src/shared` | ReplicatedStorage.Shared | Config (все числа), Rules (туман, множитель, ранг, деньги), TrackGen (генератор плиток), Net (ремоуты) |
| `src/server` | ServerScriptService | `Main.server` грузит все `Services/*`; `Lib/Analytics` общий модуль аналитики |
| `src/client` | StarterPlayerScripts | `Main.client` грузит все `Controllers/*`; State и Ui это помощники |

## Сервер (`Services`)
- **Runs**: забег целиком. Строит плитки впереди, удаляет за туманом, проверяет смерть (бездна, туман),
  засчитывает прыжки (ремоут `Landed`), считает итог и шлёт `Result`.
  Комбо: `Runs.addAction(player, "Wall Run")`, сброс при стане: `Runs.resetCombo(player)`.
- **PlayerData**: DataStore (деньги, рекорды, настройки), атрибуты `TR_Money`, `TR_BestTime`, `TR_BestDist`, `TR_AutoRun`, leaderstats.
- **Lobby**: строит лобби, `Lobby.teleport(player)`.
- **Metrics**: аналитика (воронка новичка, экономика Money).
- **DevHook**: только Studio, `ServerStorage.TR_Dev:Invoke(cmd, arg)` для тестов через MCP.

## Клиент (`Controllers`)
- **Camera**: первое лицо в забеге, показывает кисти и ноги, угол обзора растёт со скоростью.
- **Movement**: автобег, определение приземления на плитку, автопилот для тестов.
- **Fog**: стена тумана (позиция по той же формуле, что на сервере).
- **Hud**: время, метры, скорость, комбо, ранг, отсчёт, красные края при близком тумане.
- **LobbyUi**: кнопка BEGIN, деньги и рекорды, автобег, экран итогов.

## Координаты дорожки
Бежим в сторону -Z. `p` = сколько stud от начала дорожки (`TR_OriginZ - Z`), `x` = сдвиг вбок.
Верх плиток на `Config.Track.Y` (200). Туман: `Rules.fogP(t, delay)`; `TR_FogDelay` нужен для
возрождения (туман встаёт на время).

## Атрибуты игрока (сервер → клиент)
`TR_State` (lobby / countdown / run), `TR_OriginX/Y/Z`, `TR_T0`, `TR_FogDelay`, `TR_Speed`, `TR_Jumps`,
`TR_Actions`, `TR_Mult`, `TR_Chain`.
