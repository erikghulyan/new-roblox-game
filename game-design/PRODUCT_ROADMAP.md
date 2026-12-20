# Product direction and priorities

Status: product direction and tuning reference. [Milestones 12–25](../MILESTONES.md#execution-queue) are approved for implementation; recommendations beyond their scope require owner review. Milestone 11 requirements are in [Coins and Tribunal](ECONOMY_AND_TRIBUNAL.md).

## Current repository baseline

The GitHub main branch at review (4516c18, Milestone 10) contains an FFA arena, five-round matches, 3s respawns, 4 guns and server raycasts, five round-scoped scripts and intensity settings, replay and flagging, pad votes, cosmetics and persistence, viewmodels, HUD, scoreboard, settings, and audio. The following is a source review, not a fresh runtime certification.

- RoundManager and main.server orchestrate the match; ArenaManager creates the cover/spawn layout; TrainingTarget provides solo testing.
- WeaponServer, WeaponConfig, Combat and ViewmodelController implement shooting, buying, reload, recoil, hit feedback and first-person presentation.
- CheatManager, CheatsConfig and Executor implement private cheat ownership, intensities, effects and streaks.
- ReplayRecorder, TribunalManager and KillcamClient implement recorded aim/shots, accusation, replay, vote and verdict.
- PointsManager, MatchStats, DataManager, CosmeticManager and CosmeticsConfig handle balances, stats, profile saves, and purchased cosmetics.
- BuyMenu, CosmeticShop, Scoreboard, MatchSummary, main.client, SettingsMenu, UITheme and AudioHelper handle game-state display, settings, menus and feedback.
- Rojo mappings in default.project.json, tool pins in rokit.toml and Selene config govern the existing local Luau workflow.

Highest-priority technical dependency: the current kill award is immediate in WeaponServer, and several Tribunal/streak branches also add spendable points. Settlement must be unified before more reward sources or abilities are introduced.

## Recommended order

| Priority | Work | Why it matters | What to measure |
| --- | --- | --- | --- |
| P0 | Milestone 11 pending Coins and cage removal | Makes the risk/reward loop understandable and keeps every player participating | Coins earned, forfeited, and settled by outcome; no duplicate payouts |
| P1 | Economy tuning + legal gun viability | Current SMG 1,200, rifle 2,700, sniper 4,500 vs 25 coins/kill makes upgrades implausible in typical matches. | Purchase rate, first-upgrade timing, kills/round, spend and balance distribution |
| P1 | Fair accusation and evidence improvements | A false-conviction multiplier can invite friends to collude; flags need meaningful evidence and voting must be understandable | Flags per round, false convictions, correct verdicts, abstentions |
| P1 | Responsive phone/controller support, onboarding and HUD | Keyboard hotkeys and vote pads must work for Roblox input devices; newcomers need to understand Pending Coins | Tutorial completion, first purchase, first flag, first match completion |
| P2 | Counterplay pass on the existing five scripts | Makes cheats strategic and creates skill-based responses | Choice distribution, win rate by script/intensity, counter use |
| P2 | Arena and combat iteration | A readable map and accurate replays give legitimate players a reason to stay | Spawn kills, engagement distance, time to next fight, average round activity |
| P3 | Cosmetics, events and an optional team mode | Expand after the core queue proves retention | Repeat matches, cosmetic engagement, queue time, session length |

## Proposed balancing starting point

- Keep 25 coins per verified kill and 100 starting Match Coins initially. Illustrative weapon costs to test: free pistol, 75 SMG, 125 rifle, 175 sniper. Evaluate prices alongside the current 75/100/150 MVP script costs so the Prep choice is meaningful. Milestone 12 adopts these values as initial configurable tuning.
- Start the false-conviction bonus at 2x and limit it to that player's pending kill earnings. No kill earnings means no free bonus.
- Consider replacing the undetected streak escalation with a smaller capped multiplier if it causes runaway advantages. No bonus should apply before settlement.
- Milestone 12 makes starting purchase credit non-bankable so repeated empty matches cannot generate permanent coins.
- Milestone 13 introduces two independent flaggers in sufficiently populated games, strict majority of eligible voters for BAN, abstention handling and a limited accusation budget. Further anti-collusion tuning (such as repeat-pair restrictions) remains a candidate and must preserve the approved false-conviction bonus.
- Add brief server-verified markers to evidence, such as tracer vs crosshair, speed relative to normal movement and sightline context. Replay clues should support a verdict without displaying a hidden cheat inventory.

## Player experience

Teach the three steps in the first match: earn pending coins, choose legitimate equipment or a limited script, then secure or lose the pending reward during Tribunal. A compact HUD should show the pending number increment with a distinct sound, and settlement should show the exact outcome and multiplier. Keep the clean tactical HUD and deliberately terminal-like executor, consistent with the original Roblox concept.

Keep a single accessible FFA queue, a short warm-up/training option, and a basic onboarding prompt for mobile/controller actions. Add cosmetics that change appearances and effects, rather than combat outcomes. Track match completion, leave-during-Tribunal rate, retention, and whether legit players can earn comparable rewards before expanding the scope.

## Definition of release readiness

Before a broader launch, complete Milestone 11 and verify the economy and all four verdict outcomes with real players. Test varied screen sizes, input types, multiplayer cheat-state privacy, reconnect/leave cases, saved profile migration, and stable performance. Collect multiple sessions of feedback on whether flags are fair, evidence is readable and the risk is worth taking.
