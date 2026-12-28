# How I run product work

[Back to portfolio](../../README.md)

## Roles

| Role | Who | Responsible for |
| --- | --- | --- |
| Product owner | Ilia | Vision, priorities, product decisions, visual approval, publishing |
| PM assistant | Claude (separate chat) | Options, task briefs, checking reports against the spec |
| Developer | Claude Code (one session per task) | Code, models, tests, report |

The PM assistant does not write game code, and the developer does not make product decisions. That separation keeps scope under control.

## 1. Decisions are numbered

Open questions are never settled silently inside a task. Each gets an ID, a proposal and a recorded answer with a date. Example from Grimforge:

> **Question 37:** how long should a boss fight last? A bot test showed one boss surviving 417 seconds.
> **Decision, 12 December:** about 90 seconds.
> **Result:** a new task retuned boss health against that target.

## 2. Tasks say how to prove they are done

Every brief contains the goal, what not to touch, steps, and a table of checks. Example, "enemies must appear off-screen":

| Check | Required |
| --- | --- |
| Spawns outside the view, 16:9 | 100% over 3 minutes |
| 4:3 and phone screens | 100% |
| Two-player co-op | No enemy appears on either player's screen |
| Wave size and timing | Unchanged |

[Full brief, in Russian](samples/grimforge-task-P3.ru.md)

## 3. Look and feel is approved in stages

Three sample models are approved before a full set is made, and a grey layout is approved before a map is decorated. Mistakes stay cheap.

## 4. Priorities follow the vision

Tile Runner has one rule for conflicts: **the feeling of speed beats everything else**, including the number of locations. If two tasks compete, the one that serves speed wins.

## 5. Status is honest

Each project separates "built", "verified" and "not verified". Live co-op and phone performance, for example, stay listed as unverified until tested on real devices.
