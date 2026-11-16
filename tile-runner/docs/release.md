# Tile Runner: выпуск игры

Что сделать, чтобы игра заработала у всех. Шаги для автора, по порядку.

## 1. Сохранить и опубликовать
1. В Studio: File › Save to File As › `~/Desktop/Roblox/TileRunner.rbxl`.
2. Подключить Rojo: вкладка Rojo, порт **34881**, Connect (не 34872: там Hungry Hole).
3. File › Publish to Roblox › создать новую игру «Tile Runner».
4. Game Settings › Security › включить **Enable Studio Access to API Services**
   (без этого в Studio не работают сохранения и таблица лидеров).
5. Game Settings › Places › Max Players: **12** (у каждого игрока своя дорожка).

## 2. Возрождение за Robux
1. Creator Hub › игра › Monetization › Developer Products › Create.
2. Название `Revive`, цена **15 Robux**, картинка любая.
3. Прислать Claude ID товара: он впишет его в `Config.Shop.ReviveProductId`.
   До этого кнопки «REVIVE 15 R$» в игре нет, остальное работает.

## 3. Проверить после публикации
- Сыграть забег, выйти, зайти снова: деньги, рекорд, покупки и настройки сохранились.
- Табло LEADERBOARD показывает тебя (в Studio без публикации видно только игроков на сервере).
- Studio › Test › Device: выбрать телефон и проверить кнопки ◀ ▶ JUMP, что всё влезает на экран.
- Поиграть руками 10–15 минут: как ощущаются прыжки, скорость, туман, опасности, цены.

## 4. Страница игры
- Иконка 512×512 и 2–3 скриншота (можно снять в Studio).
- Описание: «Endless first-person runner. Jump the tiles, run along walls, outrun the fog!».
- Жанр: Obby / Parkour. Возраст: проходит опросник Roblox.

## 5. Что ещё можно сделать позже
- Модели из Blender вместо блоков (шкафчики, машины, столбы, поезд).
- Музыка на фоне для каждой локации.
- Свои анимации бега и прыжка (сейчас стандартные Roblox).
- Аналитика: Creator Hub › Analytics › Funnels (воронка новичка), Economy (деньги), Custom Events.
