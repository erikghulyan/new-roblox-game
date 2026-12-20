# Coins, round settlement and Tribunal

Status: approved gameplay direction for Milestone 11. The gameplay implementation is outstanding. Numerical reward multipliers are initial tuning values.

## Currency and spend rules

Use "Coins" throughout the experience. Replace player-facing "Points", "PTS", "Cash", and dollar signs with the appropriate balance name.

| Balance | Source | Spending and lifetime |
| --- | --- | --- |
| Pending Coins | Each server-confirmed player elimination earns 25 during Firefight | Locked until that round resolves. Reset to zero after settlement. |
| Match Coins | 100 starting coins at match entry, plus successfully settled pending earnings | Spend on weapons or executor scripts during Prep. Unspent balance carries between rounds in the same match. |
| Lobby Coins | Unspent Match Coins banked at Match Summary | Persist across sessions and buy cosmetics. |

The current 25-per-kill value, 100 starting balance and existing purchase prices are the Milestone 11 baseline. Milestone 12 updates the weapon and advanced-script prices, and treats starting coins as non-bankable match-only purchase credit spent first. Preserve all confirmed earned and saved balances. A training dummy is for practice and should never generate persistent or competitive coins or kill statistics.

Pending Coins cannot be spent, transferred, saved, or included in the public spendable balance. The eliminated player retains their own Pending Coins. The killer receives exactly one award per confirmed elimination. The coin HUD should make the distinction immediately legible, for example "150 Coins | +75 Pending".

## Tribunal and payout

At the end of Firefight, close earning and flagging, freeze the round ledger, and review the most-flagged eligible suspect using the existing replay and BAN / LEGIT pads. Only the selected suspect can receive a Tribunal verdict. A flag records suspicion; it never takes coins on its own. No-flag rounds skip the courtroom and still settle.

The server determines whether the accused purchased or activated a script that round, using CheatManager's existing round history. Vote results determine whether the lobby caught the cheater. The protected base amount is the current round's pending kill earnings.

| Round outcome | Current pending payout | Other effects |
| --- | ---: | --- |
| No conviction, played legit (including flagged but acquitted) | 100% | Normal settlement |
| Cheated and not convicted (including voted LEGIT) | 100% base, with the existing undetected streak multiplier if earned | Private streak continues |
| Cheated and voted BAN (EXPOSED) | 0% | Forfeit all current-round Pending Coins and reset undetected streak |
| Legit and voted BAN (SKILL ISSUE / false conviction) | 200% initially | False-ban bonus multiplier; clean player keeps all earnings |
| Unselected suspect | Resolve using their own cheat history as unconvicted | No forfeiture |

Suggested initial tuning: false conviction multiplier 2.0x, configurable in shared config. Preserve existing streak progression (1.5x, 2.0x, 2.5x) for undetected cheat rounds but apply it to eligible pending kill earnings exactly once instead of separate flat payouts. A zero-kill round settles zero at every multiplier. Round results and bonus amounts are integer coins, rounded consistently once.

Examples using three kills (75 Pending Coins):

- Legit and unflagged or acquitted: +75 Match Coins.
- Legit and falsely convicted: +150 Match Coins.
- Cheated and caught: +0 Match Coins.
- Cheated, acquitted, and at first undetected streak: +113 Match Coins (75 x 1.5, rounded).

Previously secured Match Coins, Lobby Coins, unlocked cosmetics, and existing purchases are safe from verdict forfeiture. Remove the old EXPOSED flat fine, false-ban flat cash award, and Cried Wolf cash deduction. Any detector rewards should be tracked as statistics or non-currency recognition in this milestone, avoiding a second path for immediate rewards. The player continues normal play next round. Keep the courtroom verdict effects as cosmetic feedback, including existing purchased hammer/effect styles. Retire the floating Ban Cage, tomato launcher and splat effects, EXPOSED foam pistol and damage nerf. No verdict kicks, suspends, or removes a Roblox account.

## Settlement contract

- One authoritative ledger per player/user ID and match-round identity. Create it before Firefight and freeze it when Firefight ends.
- The same server settlement path runs after Tribunal, when Tribunal is skipped, or when the selected suspect becomes unavailable. Every eligible participant's ledger is resolved exactly once; only a confirmed BAN verdict on a cheating suspect forfeits earnings.
- Preserve the frozen cheat history through settlement; do not clear it during the transition to Intermission before payout. Pending Coins never carry to a new round or Match Summary.
- Never trust client-provided damage, kill attribution, currency amount, cheat history or verdict. Validate phase, connected players, vote eligibility, distinct flaggers, and round identity on the server.
- Keep the existing 1 flag per flagger/suspect/round and self-flag prohibition in live games. Prevent duplicate flags, stale round requests, double payout, and client-side wallet tampering. A tie or absent vote cannot convict. Milestone 11 preserves the existing vote rule. Milestone 13 supersedes it with a strict majority of eligible voters, minimum flag threshold in populated lobbies and a per-round flag budget. The approved payout matrix remains the same.
- Handle departure/rejoin safely. Retain the server round record until resolution, so a disconnect cannot evade forfeiture or create a duplicate payout. If a disconnected participant cannot receive a confirmed reward, resolve according to a documented policy and never bank unresolved pending earnings.
- Match Summary banks only the confirmed unspent Match Coins once. When Milestone 12 is implemented, exclude unused match-only starter credit from permanent banking. Preserve lifetime cosmetics and existing saved balances. Read the existing `lobbyPoints` data field as a legacy alias when the new field is absent; migrate to `lobbyCoins` idempotently without adding both values. Keep the current DataStore key and Studio fallback.

## Implementation map

| Area | Existing repository files | Work for the implementation orchestrator |
| --- | --- | --- |
| Authoritative currency | `src/server/PointsManager.luau`, `src/shared/Config.luau`, `src/server/main.server.luau` | Rename to CoinsManager/Coins naming, introduce pending per-round ledger and spendable balance; update boot order and migrate call sites together. |
| Combat and loadouts | `src/server/WeaponServer.luau`, `src/shared/WeaponConfig.luau` | Replace immediate AddPoints on elimination with pending coin recording; deduct confirmed coins for purchases; remove cage/foam special cases. Keep normal hit detection, recoil and kill feed. |
| Cheat state | `src/server/CheatManager.luau`, `src/shared/CheatsConfig.luau` | Keep active ownership private and round-scoped; move streak rewards into settlement and prevent flat/duplicate payouts. |
| Round and Tribunal | `src/server/RoundManager.luau`, `src/server/TribunalManager.luau`, `src/server/ReplayRecorder.luau` | Resolve every ledger including skipped trials; replace old money and punishment branches; remove cage, tomato, foam and ongoing punishment state; preserve flag/vote/replay and cosmetic verdict effects. |
| Persistence and stats | `src/server/DataManager.luau`, `src/server/MatchStats.luau`, `src/server/CosmeticManager.luau`, `src/shared/CosmeticsConfig.luau` | Rename saved/public currency terminology; compatibility migration; confirmed-only banking; update summary fields and stats; preserve existing cosmetic ownership and IDs. |
| Menus and wallet HUD | `src/client/BuyMenu.client.luau`, `Executor.client.luau`, `CosmeticShop.client.luau`, `Scoreboard.client.luau`, `MatchSummary.client.luau`, `main.client.luau` | Display Coins, Pending Coins, Lobby Coins, actual forfeited/settled amount and multiplier. Remove $/PTS labels and obsolete waits on renamed leaderstats or attributes. |
| Client punishment cleanup | `src/client/Combat.client.luau`, `KillcamClient.client.luau`, `ViewmodelController.luau`, `src/shared/AudioHelper.luau` | Remove tomato remotes, visual effects, viewmodels and sounds; remove foam weapon overrides and punishment dependencies. Keep replay controls and harmless verdict effects. |

## Acceptance scenarios

- Three legit kills create 75 pending and do not raise spendable coins before round end. Attempted purchase with only pending coins fails.
- No flags: all players' pending balance settles once, then resets. Five-round match banks confirmed coins only.
- Cheater convicted: 75 pending becomes zero, no loss to prior confirmed balance, no next-round cage or equipment nerf.
- Innocent flagged then acquitted: 75 pending settles to 75. Innocent convicted: 75 settles to 150 at 2x.
- Cheater acquitted and unflagged cheater: eligible streak multiplier applies once; no extra flat rewards; caught-cheater streak resets.
- Multiple suspects, tie, zero votes, zero-kill round, duplicate flag/settlement request, round transition, disconnect/rejoin, and fifth-round settlement behave consistently.
- Legacy profile loads the same prior lobby balance and cosmetics; repeated saves/migrations do not duplicate coins.
- All menus, scoreboard, kill feed and Match Summary use the new terminology. A player can play normally after any verdict, with no obsolete remote waits or cage in the world.
- Run StyLua and Selene, sync through Rojo, and verify both solo and multiplayer scenarios with Roblox Studio MCP and clean Output. Solo tests cannot prove real voting or other-client privacy.
