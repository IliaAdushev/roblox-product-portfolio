# Case study: Grimforge

[Back to portfolio](../../README.md)

**Co-op 3D bullet heaven for Roblox, 1-4 players.** Dark fantasy, automatic weapons, 10-minute runs.
**Period:** December 2026, in development. **My role:** product owner.

![Forest map](img/LES2-play.jpg)

## Product idea

- **Audience:** Roblox players from about 10 years old, solo or with friends.
- **Hook:** two maxed-out weapons fuse into a new, stronger one.
- **Reason to return:** coins that persist, weapon unlocks, permanent upgrades, best-time leaderboard.
- **Deliberately out of scope:** PvP, pets, trading, achievements, character selection.

## Key decisions

| Problem | Evidence | Decision | Outcome |
| --- | --- | --- | --- |
| Boss fights dragged on | Bot test: one boss survived 417 seconds | Target of about 90 seconds | Boss health cut from 1200-2500 to 350-400 |
| Levels came at the wrong pace | Bot measurement of experience over time | Experience cost per level raised from 6 to 20 | Level 20 lands around minute 8 |
| The crypt played like a maze | Review of the first layout, genre research | Nine open halls with wide openings and 3-4 tunnels | Layout and final look approved |
| The crypt was too dark | Visual review, study of Diablo lighting | Readable floor, light around the player, warm torches | Look approved |
| Enemies popped into view | My own playtest | Spawn only outside every player's screen | Passed PM checks |

## Economy and monetization

- **Earned:** coins from enemies, bosses and playtime milestones.
- **Spent:** three locked weapons at 500 coins each, five permanent upgrades with five levels.
- **Robux:** revive (29), upgrades (15-179), weapons (39-59). Everything except the revive can also be earned with coins.

![Legendary weapons](img/LG2-icons.jpg)

## Delivered

- Lobby with matchmaking circles, shop and leaderboard
- Forest map with 6 enemy types, elite versions and 3 bosses
- 6 weapons with 10 levels and legendary forms, 3 fusions
- 11 items, co-op revive, results screen
- Crypt map with 6 enemy types

## Open

- Crypt bosses, map unlocking, then a third map
- Live co-op, real purchases and phone performance still need testing in the published build
- No player metrics yet

[Full game specification, in Russian](samples/grimforge-game-spec.ru.md)
