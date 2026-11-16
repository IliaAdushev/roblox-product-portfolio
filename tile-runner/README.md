# Tile Runner

Бесконечный раннер от первого лица: прыгаешь по плиткам над бездной и убегаешь от тумана.
Каждый успешный прыжок ускоряет и поднимает множитель стиля. Цель: побить свой рекорд.

Исходный дизайн-документ автора: [docs/ref/design-doc.pdf](docs/ref/design-doc.pdf).

| Документ | Что там |
|---|---|
| [docs/concept.md](docs/concept.md) | коротко об игре и принятые решения |
| [docs/roadmap.md](docs/roadmap.md) | этапы и статусы (делать сверху вниз) |
| [docs/architecture.md](docs/architecture.md) | как устроен код, где что крутить |
| [docs/release.md](docs/release.md) | как выпустить игру (шаги для автора) |

## Запуск

1. Открыть Roblox Studio с местом Tile Runner.
2. В терминале в папке `tile-runner/`: `~/.rokit/bin/rojo serve` (порт **34881**).
3. В Studio: вкладка Rojo, в поле порта `34881`, **Connect**.
4. Play. В лобби кнопка **BEGIN** (или Enter).

Запасной способ без плагина Rojo (так тестировал Claude): `python3 tools/push.py > tools/_out/push.lua`,
раздать папку `tools/_out` по http на 34882 и в Studio (Edit) выполнить
`loadstring(game.HttpService:GetAsync("http://localhost:34882/push.lua"))()`.

## Проверки

- `selene src` без ошибок, `stylua src` для форматирования.
- Тесты в Studio через MCP: `game.ServerStorage.TR_Dev:Invoke("auto", true)` + `Invoke("begin")`
  (автопилот сам бежит и прыгает), `Invoke("state")` показывает прыжки, скорость, множитель.
  `Invoke("begin", "Hell")` старт в нужной локации, `Invoke("portal", 12)` портал через 12 с, `Invoke("walls", 1)` стены у пропастей часто, `Invoke("hazards", 1)` опасности часто, `Invoke("money", 5000)` денег для магазина, `Invoke("touch", true)` кнопки телефона на ПК.
