# Документация DNA Beakers

С чего начать, в зависимости от того, что нужно:

| Хочу понять... | Читать |
|---|---|
| Что это за игра, в чём цикл, какие решения приняты | [concept.md](concept.md) |
| Что уже сделано и что делать дальше | [roadmap.md](roadmap.md) |
| Где какой скрипт, как они связаны, как устроены сохранения | [architecture.md](architecture.md) |
| Как запустить проект у себя | [../README.md](../README.md) |
| Сколько стоит всё в игре и за сколько минут игрок до этого доходит | [balance.md](balance.md) |
| Полезные библиотеки, аналитика, маркетинг | [resources.md](resources.md) |
| Самый первый документ (с копиями старого кода) | [archive/game-context-original.md](archive/game-context-original.md), только для истории, код в нём устарел |

## Как работаем

1. Открыть Studio с place "Test 2", в терминале `rojo serve`, в Studio Plugins › Rojo › Connect.
2. Claude правит файлы в `src/`, Rojo сразу заливает их в Studio.
3. Проверка: Play в Studio, смотреть Output.
4. Перед коммитом `selene src` без ошибок, потом `git push`.
5. После задачи обновить статус в [roadmap.md](roadmap.md), а новые решения записать в [concept.md](concept.md).
