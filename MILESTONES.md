# Hackusation Roblox — Autonomous Milestone Roadmap

## Global rules

- Follow `AGENTS.md`, `GAME_DESIGN.md`, and the relevant approved specification in `game-design/`.
- Strictly typed Luau (`--!strict`) inside `src/` (`server`, `client`, `shared`).
- Private, server-authoritative cheat ownership. Weapons and scripts persist through respawns for the current Firefight.
- Before marking an implementation milestone complete, run syntax/lint checks, sync via Rojo and verify via Roblox Studio MCP playtest with zero Output errors. Verify multiplayer-dependent behavior with multiplayer clients where available and report any unverified scenarios.
- Commit verified changes with message `Milestone X: <summary>` before starting the next milestone.

## Current baseline (Milestones 1–10)

The current main branch contains the following milestones. These entries summarize historical implementation. Milestone 11 supersedes the prior economics and ongoing BAN punishments.

| Milestone | Existing feature |
| --- | --- |
| 1 | Round state machine, spendable points and phase HUD |
| 2 | Fake Executor, private script ownership, ESP and movement effects |
| 3 | Firefight first-person camera, raycast attacks, ammo/reload, tracer and Silent Aim |
| 4 | FFA respawn, flagging, 3-second killcam, replay and Tribunal pad votes |
| 5 | Pistol/SMG/Rifle/Sniper buy menu, recoil and movement spread, damage feedback |
| 6 | Arena, spawn protection through placement, cosmetic shop |
| 7 | Hitbox Expander and Spinbot/Fly, intensity settings, undetected streaks |
| 8 | Tribunal replay tools and earlier punishment mechanics (superseded below) |
| 9 | Five-round match structure, podium, lifetime stats and persistent cosmetics |
| 10 | Unified UI theme, viewmodels, scoreboard, settings and audio polish |

## Milestone 11: Pending Coins and Tribunal settlement

**Status:** Approved design; implementation pending.

Full specification: [Coins, round settlement and Tribunal](game-design/ECONOMY_AND_TRIBUNAL.md).

- [ ] Rename the currency to Coins throughout authoritative balance APIs, leaderstats, configs, remotes/payloads, UI, scoreboard and saved profile; migrate legacy lobbyPoints without loss or duplication.
- [ ] Award 25 Pending Coins for each server-confirmed player kill. Pending balance must remain separate, visibly locked and unavailable for shopping. Do not award competitive coins for training dummies.
- [ ] Settle every player's pending ledger once per round, even when Tribunal is skipped. Preserve previously confirmed balances and bank only settled, unspent match coins after round five.
- [ ] Cheater convicted: lose 100% of current pending kill coins. Innocent acquitted/flagged: preserve earnings. Innocent convicted: preserve earnings with initial 2x false-conviction multiplier. Apply any undetected streak multiplier only during settlement.
- [ ] Remove old flat verdict currency adjustments and ongoing punishment mechanics (Ban Cage, tomato projectile/splat, EXPOSED foam pistol and damage nerf, obsolete state/remotes). Retain harmless cosmetic verdict effects, evidence, pad voting and standard respawn flow.
- [ ] Update player feedback to show pending earnings, final settlement, bonus multiplier and forfeiture, with the same terminology in both buy menus, cosmetics and Match Summary.
- [ ] Test full outcome matrix, no-flag rounds, multiple suspects, ties, duplicate requests, disconnect/rejoin, match-end banking, migration and privacy. Lint, sync, playtest and inspect Output before marking complete.

## Proposed subsequent work (owner review required)

See [Product direction and priorities](game-design/PRODUCT_ROADMAP.md) and [Cheat design and counterplay](game-design/CHEATS_AND_COUNTERPLAY.md) for a sequenced balance pass, flag/evidence improvements, mobile and controller onboarding, existing-script counterplay, arena iteration, and potential team modes. Approve individual tasks before implementing them.
