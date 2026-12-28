# Блочный стиль, эффекты экрана, музыка  (О8, О9)
Проверено: 2026-11-25, дополнено 2026-11-26 скринами Ильи.

## Блочный стиль (Steal a Brainrot и похожие)
- Steal a Brainrot уходит от "типичного Roblox": смелые насыщенные цвета, быстрые анимации, утрированные эмоции. (constrofacilitator, nichegamer)
- У каждого объекта свой силуэт и своя четкая палитра, все читается с одного взгляда. (constrofacilitator)
- Roblox сам пишет, что блочный стиль с насыщенными цветами выбирают за простоту и доступность. (about.roblox.com)
- [мое] Стиль работает, потому что он дешевый для телефона, читается на маленьком экране и объекты выделяются на фоне.
  Это совпадает с 5.4 (платформы всегда читаются) и 6.1 (понятно без объяснений).

## Скрины Ильи 26.11: Steal An Egg и Throw Food For Animals
- Steal An Egg: https://www.roblox.com/games/107778070777162/Steal-An-Egg (поиск Roblox 26.11: 91% лайков, ~662 тыс. онлайн)
- Throw Food For Animals: https://www.roblox.com/games/120219252362013/Throw-Food-For-Animals (94% лайков, ~159 тыс. онлайн)
Обе игры сейчас в топе и в одном стиле, поэтому это хороший ориентир "как в моде на Roblox".
[лобби](style/animals-lobby.webp), [база](style/animals-base.webp), [существо с огнем](style/flame-creature.webp).
Что я вижу на них (разбор мой):
- **Чистые насыщенные цвета при дневном свете**: салатовый пол, ярко-голубое небо с пухлыми облаками, желтый, оранжевый. Тумана и темноты нет.
- **Фактура "студов" и шахматка** на полу и стенах (классические кубики Roblox), стены как блоки земли с травой. Пол никогда не гладкий: на скорости такая фактура как раз дает глазу "бегущий пол".
- **Существа собраны из кубиков**, плоские цвета без реалистичных материалов. Огонь мультяшный: плоские желто-оранжевые языки с обводкой-свечением, а не частицы дыма.
- **Важное выделено ярким**: желтые стрелки на полу ведут к цели, желтый светящийся круг зоны, зеленые "+$830" всплывают над объектами.
- **Интерфейс**: крупные квадратные кнопки со скругленными углами и темной рамкой, иконка + жирная подпись с черной обводкой; цифры денег яркие (зеленые, оранжевые) с толстой обводкой.
- Даже темная сцена (3-й скрин) читается: темный пол со студами, но светлый персонаж и яркий огонь на фоне.

**Сравнение с нашей игрой (запись 26.11):** шрифт HUD уже похож (жирный, белый с обводкой). Не хватает: дневного света и чистых цветов в аду и на парковке,
фактуры на верху плиток (студы или шахматка), ярких указателей пути. Мультяшный огонь подходит для лавы ада вместо светящихся осколков.

## Свет и эффекты экрана в Roblox
- Эффекты в Lighting действуют на всех, эффекты в Camera только на одного игрока (удобно для эффектов скорости). (create.roblox.com)
- Главный инструмент стилизации: ColorCorrection (например, теплее и солнечнее). Bloom держать умеренным, иначе пересвет или темнота. (devforum)
- Future-освещение красивее, но лагает при многих источниках света. (devforum)
- У нас сейчас (плейтест 25.11): Atmosphere, Bloom, SunRays, 2 ColorCorrection, Blur, DepthOfField (в concept.md писали, что DoF убрали против лагов: проверить).
- [мое] Наша проблема не в отсутствии эффектов, а в темных сценах и низком контрасте платформ (ад, ночная парковка).

## Музыка (5.6: "нагнетающая, но не громкая")
- Ровный пульс без пиков лучше держит долгий забег, чем драматичный трек. (gamedeveloper "urgency vs persistency")
- Темп или слои растут вместе со скоростью: так сделано в Oshka и Just Keep Running (3 состояния: спокойно, тревога, экшн).
- Исследование на раннере City Escape: темп музыки влияет на результат и на ощущение сложности. (DFKI)
- [мое] Предложение: один трек на локацию с 2-3 слоями, громкость слоев растет со скоростью. Музыку конкретных раннеров найти не удалось.

## Берем / не берем (мое предложение, решает Илья)
Берем: насыщенные цвета, четкие силуэты, светлые сцены, ColorCorrection по локации, адаптивная музыка по скорости,
фактура студов или шахматки на верху плиток, мультяшный огонь и лава, яркие указатели пути (по скринам 26.11).
Не берем: тяжелое Future-освещение с кучей ламп (телефон), драматичные треки с кульминациями.

## Что нужно от Ильи
1. Скрины и названия игр получены 26.11.
2. Название раннера в стиле Doors (О2): поиск нашел только чейзы в духе Doors (Seek chase и т.п.) и Pressure, точного совпадения нет.

## Источники
- https://constrofacilitator.com/how-steal-a-brainrot-builds-immersive-gameplay-lessons-for-designers/
- https://nichegamer.com/this-meme-game-looks-like-total-nonsense-then-it-steals-your-whole-afternoon/
- https://about.roblox.com/newsroom/2026/07/roblox-studio-fidelity-creator-interviews-twin-atlas-fluorlite-maximillian-ecos
- https://create.roblox.com/docs/environment/post-processing-effects
- https://devforum.roblox.com/t/tips-tricks-for-improving-your-game-using-lighting/1062421
- https://devforum.roblox.com/t/lighting-settings-for-cartoony-style/2167959
- https://gamedeveloper.com/audio/getting-making-game-music-that-fits---comparative-music-series---urgency-vs-persistency
- https://www.gamedeveloper.com/audio/dynamic-music-in-a-hurry-creating-an-adaptive-music-system-for-oshka
- https://imiself.itch.io/jkr/devlog/524048/adaptive-music-how-the-music-system-in-just-keep-running-works
- https://www-live.dfki.de/fileadmin/user_upload/import/13472_Faster__harder__Investigating_the_Impact_of_Background_Music_Speed_on_Gameplay_Performance_and_Experience.pdf
- https://www.dexerto.com/roblox/best-scary-roblox-games-horror-1494718/
