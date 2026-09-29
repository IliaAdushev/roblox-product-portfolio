# Roblox: репозитории для разработки и маркетинга

Подборка ресурсов для разработки игры (ДНК колбы, мутанты, PvP кража) и её продвижения.

Пометки:
- ⭐ приоритет, стоит поставить в первую очередь
- 🧬 особенно полезно для механики кражи колб
- ⚠️ устарело или требует осторожности

---

## 1. Курированные списки (с чего начать)

| Ресурс | Ссылка | Пометка |
| --- | --- | --- |
| ⭐ awesome-roblox (актуальный) | https://github.com/awesome-roblox/awesome-roblox | Самый свежий список: DataStore, ECS, сеть, UI, утилиты |
| ⭐ OpenRoblox | https://github.com/officialmmt/OpenRoblox | Готовые "стеки" библиотек для продакшна, помечает устаревшие проекты |
| useful-roblox-resources | https://github.com/loominatrx/useful-roblox-resources | Плагины и инструменты с ценами, есть OpenCloudTools для редактирования DataStore вне Roblox |
| awesome-roblox (elevenpassin) | https://github.com/elevenpassin/awesome-roblox | Старый, но большой список плагинов для билдинга |
| awesome-roblox (JodeRBX) | https://github.com/JodeRBX/awesome-roblox | Старый список, в основном для истории |
| awesome-roblox-ts | https://github.com/Coyenn/awesome-roblox-ts | Только если решишь писать на TypeScript |

---

## 2. Шаблоны и примеры игр

| Ресурс | Ссылка | Пометка |
| --- | --- | --- |
| ⭐ GameTemplate | https://github.com/AridAjd/GameTemplate | Rojo/Argon + Rokit + Wally + Selene + StyLua + rbxcloud. Для работы в VS Code |
| template-game | https://github.com/OrchidBlox/template-game | Минимальный стартер, чистая структура Rojo |
| 🧬 Dragon-RNG-Genetic-Supremacy | https://github.com/ClementeAbarzua/Dragon-RNG-Genetic-Supremacy | Целая игра: генетика, RNG, DataStore, реклама и аналитика. Близко к теме ДНК, смотреть структуру |
| rojo-template (Bura-Games) | https://github.com/Bura-Games/rojo-template | Ещё один базовый шаблон на Rojo |
| RPG-Template | https://github.com/A-Ricemusic/RPG-Template | Квесты, инвентарь, спавн, оружие. ⚠️ На старом Aero Framework |

---

## 3. Сохранение данных

| Ресурс | Ссылка | Пометка |
| --- | --- | --- |
| ⭐🧬 ProfileStore | https://github.com/MadStudioRoblox/ProfileStore | Автосейв + сессионная блокировка. Защищает от дюпа колб при краже |
| 🧬 Replica | https://github.com/MadStudioRoblox/Replica | Репликация состояния сервер → клиент, в паре с ProfileStore |
| ⚠️ ProfileService | https://github.com/MadStudioRoblox/ProfileService | Не поддерживается, для новых проектов брать ProfileStore |

---

## 4. Геймплей и утилиты

| Ресурс | Ссылка | Пометка |
| --- | --- | --- |
| ⭐🧬 ZonePlus | https://github.com/1ForeverHD/ZonePlus | Зоны: кто зашёл на чью базу |
| RbxUtil | https://github.com/Sleitnick/RbxUtil | Trove, Signal, Promise, Component |
| RbxCameraShaker | https://github.com/Sleitnick/RbxCameraShaker | Тряска камеры для сочности при краже или атаке |

Также упоминаются в списках (искать там же): Cmdr (админ-консоль), TopbarPlus (иконки в топбаре), Fusion / Vide (UI), ByteNet / Blink / Zap (быстрая сеть).

---

## 5. Инструменты разработки

| Ресурс | Ссылка | Пометка |
| --- | --- | --- |
| ⭐ Rojo | https://github.com/rojo-rbx/rojo | Синхронизация кода из VS Code в Studio. Удобно для скриптов от Claude |
| Wally | https://github.com/UpliftGames/wally | Пакетный менеджер |
| Selene | https://github.com/Kampfkarren/selene | Линтер Luau |
| StyLua | https://github.com/JohnnyMorganz/StyLua | Форматтер Luau |
| rbxcloud | https://github.com/Sleitnick/rbxcloud | CLI для Roblox Open Cloud API |

---

## 6. Аналитика

| Ресурс | Ссылка | Пометка |
| --- | --- | --- |
| ⭐ Gamebeast SDK | https://github.com/GamebeastGG/RobloxSDK | Удалённые конфиги, A/B тесты, воронки, тепловые карты. Лучший вариант для роста |
| GameAnalytics SDK | https://github.com/GameAnalytics/GA-SDK-ROBLOX | Официальный SDK, MIT. Нужно включить HTTP requests в Studio |
| GameAnalytics docs | https://docs.gameanalytics.com/integrations/sdk/roblox/ | Документация по установке |

---

## 7. Маркетинг и рост

| Ресурс | Ссылка | Пометка |
| --- | --- | --- |
| ⭐ Roblox Analytics (обзор) | https://github.com/Roblox/creator-docs/blob/main/content/en-us/production/analytics/index.md | Порядок: сначала D1 retention и время сессии, потом D7/D30, потом монетизация, потом трафик |
| Retention | https://github.com/Roblox/creator-docs/blob/main/content/en-us/production/analytics/retention.md | Как отслеживать шаги core loop и чинить отвалы в онбординге |
| Monetization | https://github.com/Roblox/creator-docs/blob/main/content/en-us/production/analytics/monetization.md | Метрики монетизации: конверсия, ARPPU |
| ⭐ Roblox Trend Radar | https://github.com/MoulinLouis/roblox-trends | Анализ трендов: какие механики в хайпе, насыщен ли жанр кражи |
| Гайд для новичков (BLOXG) | https://bloxg.com/roblox-marketing-for-beginners | Каналы: TikTok, YouTube, Discord, реклама Roblox. ⚠️ Цифры одного сайта, как ориентир |

---

## 8. AI + Studio

| Ресурс | Где искать | Пометка |
| --- | --- | --- |
| roblox-mcp-pro | GitHub, автор PeerapolSelanon | MCP сервер: AI управляет Studio (Luau, инстансы, UI, террейн). ⚠️ Сторонний проект, проверить код перед установкой |

---

## Рекомендуемый порядок

1. Поставить Rojo + шаблон (GameTemplate или template-game)
2. Подключить ProfileStore + ZonePlus под механику баз и кражи
3. Встроить аналитику (Gamebeast или GameAnalytics) до запуска
4. Проверить жанр через Roblox Trend Radar
5. Довести D1 retention до нормы, только потом тратить на рекламу
