# Hackusation (Roblox) — Game Design Document

## Core premise

A fast-paced first-person free-for-all (FFA) Roblox shooter with a social-deduction twist. Players can earn Coins through eliminations and choose between conventional weapons and fictional in-game cheat scripts from a Fake Executor. Every kill creates Pending Coins. The lobby's Tribunal decides whether an accused player cheated, and the verdict determines whether their round earnings are secured, forfeited or multiplied.

The experience rewards skilled gunplay, risky loadouts, reading opponent behavior and making convincing accusations. Players continue playing after any verdict.

## Audience and tone

- Roblox FPS players who enjoy responsive combat, short matches and social deduction.
- Fast respawns, crisp aiming, individual decisions and minimal downtime.
- Chaotic, tongue-in-cheek paranoia, courtroom drama, memeable verdict labels and the intentionally sketchy terminal-style executor.
- A fictional, self-contained advantage system. Legitimate aim and movement remain viable, and each proposed new script has a weakness, a tell and a way to respond.

## Core loop

Five-round matches with the current phase timings:

1. **Intermission (10s).** Lobby, cosmetic shop, scoreboard, review the round settlement.
2. **Prep (10s).** Spend confirmed Match Coins on a conventional weapon (`B`) or a round-scoped script (`RightShift`). Purchases persist through respawns for that round. Pending earnings cannot be spent.
3. **Firefight (60s).** Locked first-person raycast gunplay, predictable recoil and movement spread. Each confirmed player kill adds 25 Pending Coins. The 3-second killcam and flag prompt help players identify suspicious opponents; rapid respawns keep them in combat.
4. **Admin Courtroom Tribunal (up to 28s when required).** Review the most-flagged suspect's replay, then vote on BAN or LEGIT pads. Existing phase split is 9s replay, 15s voting and 4s verdict. Skip if no eligible suspects; still resolve everyone's pending earnings at round end.
5. **Match Summary (15s after round five).** Present standings and honors such as Top Fragger, Top Detective and Master Gaslighter. Bank unspent confirmed earned Match Coins as persistent Lobby Coins for cosmetics. Milestone 12 distinguishes match-only starter credit from earned coins.

## Locked economy and consequences

- The server alone awards 25 Pending Coins per verified player kill. Resolve each round's ledger exactly once.
- Confirmed Match Coins and Lobby Coins remain protected. Only the current round's pending earnings can be forfeited.
- Cheated + voted BAN (EXPOSED): forfeit this round's entire pending balance.
- Cheated + unconvicted (UNDETECTED): keep pending earnings, with the existing private streak multiplier applied at settlement.
- Legit + flagged/acquitted: keep 100% of pending earnings.
- Legit + voted BAN (SKILL ISSUE): keep earnings and receive a false-conviction multiplier (initial tuning 2x).
- The penalty is financial only. Retire the Ban Cage, tomato launcher and EXPOSED foam-pistol nerf. Verdict effects may remain cosmetic. Players return to normal play in the next round.

See the detailed [Coins and Tribunal specification](game-design/ECONOMY_AND_TRIBUNAL.md) for settlement, edge cases, migration and implementation acceptance criteria.

## Combat and executor

The current conventional weapons are Pistol, SMG, Rifle and Sniper. The current scripted advantages are ESP (75 Coins), WalkSpeed/Bhop (100), Silent Aim (150), Hitbox Expander (600 before the Milestone 12 balance pass) and Rage Spinbot/Fly (2,500 before that pass). Existing Closet/Blatant intensity settings trade subtlety for stronger effects.

The publicly listed premise of [EVERYONE CHEATS](https://steamdb.info/app/5696060/) inspires future ability counterplay and adaptable loadouts. Hackusation retains its original Tribunal, evidence and economic-risk gameplay. See [Cheat design and counterplay](game-design/CHEATS_AND_COUNTERPLAY.md) for the design direction, and [Milestones 18–20](MILESTONES.md#milestone-18-existing-script-counterplay-and-meaningful-loadout-limits) for approved implementation scope.

## UI and audio

- Tactical, modern, high-contrast interface through `shared/UITheme.luau`; the executor remains a distinct dark slate and neon-green terminal.
- Show confirmed and pending coin balances with distinct labels, and clearly show payout, forfeiture and multipliers at round end.
- Retain readable kill feed, damage feedback, aim/tracer evidence and brief hit/fire feedback. Provide visual and audio information, including on mobile.
- Cosmetic-only hammer, verdict-effect, weapon appearance and executor theme unlocks provide progression without permanent combat advantages.

## Design documents and implementation

- [Coins, round settlement and Tribunal](game-design/ECONOMY_AND_TRIBUNAL.md) — approved Milestone 11 direction and technical handoff.
- [Cheat design and counterplay](game-design/CHEATS_AND_COUNTERPLAY.md) — ability and mode design reference.
- [Product direction and priorities](game-design/PRODUCT_ROADMAP.md) — repository baseline, balance suggestions and queued priorities.
- [Milestone roadmap](MILESTONES.md) — implementation status and acceptance criteria.

Milestone 11 is awaiting implementation, followed by queued Milestones 12–25. The explicit scope in `MILESTONES.md` is approved for the orchestrator; numerical tuning remains configurable. Additional design-folder candidates outside the queue require owner approval before implementation.
