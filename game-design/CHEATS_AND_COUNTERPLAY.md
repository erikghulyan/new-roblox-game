# Cheat design and counterplay

Status: design recommendations for review after Milestone 11. Existing five scripts remain the playable baseline.

## Inspiration

[EVERYONE CHEATS on Steam](https://store.steampowered.com/app/5696060/EVERYONE_CHEATS/) is an upcoming fictional FPS. Its public listing (mirrored by [SteamDB](https://steamdb.info/app/5696060/)) advertises 38 abilities and nine modes, with readable weaknesses, counters and adaptable loadouts across solo, free-for-all and faction play. The Steam page was unavailable during review, so these are the publicly indexed claims, rather than a gameplay assessment.

Use the underlying idea of readable ability interactions and loadout adaptation to strengthen Hackusation's own social-deduction loop. Create original mechanics, maps, visual identity, names and presentation. Hackusation's distinguishing feature is its Tribunal and the risk of forfeiting a round's unbanked kill earnings. Players must be able to succeed with normal aim, positioning and movement.

## Ability design rules

- Every script should have a clear benefit, a limitation, an observable clue and a counter available through ordinary play or a low-cost utility.
- A stronger Blatant setting should be more detectable through its actual behavior. Closet settings should require skill and provide a smaller advantage.
- Keep evidence consistent between live combat and server-recorded replay. A viewer should be able to distinguish information, aim assistance and movement anomalies, while uncertainty remains possible.
- All mechanical effects stay bounded by configurable server rules. Own purchases are private and server validated; other players can infer effects by observing them.
- Avoid ability combinations that deny every reasonable response. Trial a maximum of two equipped scripts per round and a shared budget before opening additional slots. This is a proposed balancing change.

## Existing catalog and counterplay proposals

These clues and counters are future design work unless already implemented in the code.

| Existing script | Current cost | Advantage | Observable clue | Proposed counter or limitation |
| --- | ---: | --- | --- | --- |
| ESP | 75 | Track targets behind cover | Pre-aim and wall tracking on replay | Decoy targets, route changes, short tracking range or periodic reveal rather than continuous omniscience |
| WalkSpeed / Bhop | 100 | Faster traversal and high jumps | Unusually fast routes, repeated high jumps | Movement inaccuracy, tight turns, anti-rush utility and a short boost cooldown |
| Silent Aim | 150 | Redirect a near-miss toward a visible target; existing 8°/22° settings | Tracer deviates from crosshair | Hard line-of-sight and range cap, break sightlines, make high intensity costly or more visible |
| Hitbox Expander | 600 | More forgiving hits around enemy heads and bodies | Consistent hits near silhouettes | Narrow expansion, correct obstruction checks, preserve normal weapon spread |
| Rage Spinbot / Fly | 2,500 | Highly visible spinning and mobility | Abnormal rotations and airtime | Short activation window, reduced precision while active, roofed routes and strong visual tells |

The current expensive scripts are likely unreachable or dominant at certain earnings levels. Measure purchase rates and win rates before setting prices. Keep the three MVP scripts affordable and preserve the existing two-intensity interface.

## Original expansion candidates

Introduce a small set only after the current five feel balanced. Suggested designs:

| Candidate | Benefit | Tell | Counter / constraint |
| --- | --- | --- | --- |
| Ghost Ping | Brief last-known enemy position pulse | Audible scan and a flicker on the buyer | Move after scan, cooldown, stale positions |
| False Signal | Place a temporary false silhouette/footstep signal | Repeating animation and subtle flicker | Check movement patterns and real line of sight; short duration |
| Burst Dash | One short movement burst | Distinct sound and motion trail | Miss the burst timing, maintain cover; limited charges |
| Stabilizer | Reduce recoil for a few shots | Unusually tight repeated shot pattern | Cooldown and finite charges; normal damage rules remain |
| Trace Jam | Short-lived counter-utility that conceals one reveal | Local distortion effect | Charge limit; does not hide a player's health or make them invulnerable |

Design new abilities around distinct decisions, sound and readable effects. Never make a scripted advantage equivalent to unrestricted aim, unlimited speed, or invulnerability. Avoid selling superior permanent combat power.

## Modes to evaluate after the core loop

- **Core FFA:** 6–10 players, fast respawns and post-round Tribunal. One queue at launch.
- **Duel / training:** Solo practice and small-group calibration of legit shooting, counters and replay clues.
- **5v5 team mode:** Later experiment with team objectives, team-aware targeting, flag eligibility and team-based scoring. Keep the current FFA code and map as the initial test baseline.
- **High-risk rotating event:** More script slots or larger temporary budgets in a separate limited-time ruleset. Maintain the same evidence/settlement principles.

Each mode requires a distinct player decision and enough population to fill lobbies. Avoid building nine queues before the core game retains players.
