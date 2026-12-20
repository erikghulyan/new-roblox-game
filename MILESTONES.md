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

**Status:** Implemented and verified (solo Studio playtest, static checks, and settlement matrix; live multi-client voting/privacy/disconnect scenarios require a multi-client test server).

Full specification: [Coins, round settlement and Tribunal](game-design/ECONOMY_AND_TRIBUNAL.md).

- [x] Rename the currency to Coins throughout authoritative balance APIs, leaderstats, configs, remotes/payloads, UI, scoreboard and saved profile; migrate legacy lobbyPoints without loss or duplication.
- [x] Award 25 Pending Coins for each server-confirmed player kill. Pending balance must remain separate, visibly locked and unavailable for shopping. Do not award competitive coins for training dummies.
- [x] Settle every player's pending ledger once per round, even when Tribunal is skipped. Preserve previously confirmed balances and bank only settled, unspent match coins after round five.
- [x] Cheater convicted: lose 100% of current pending kill coins. Innocent acquitted/flagged: preserve earnings. Innocent convicted: preserve earnings with initial 2x false-conviction multiplier. Apply any undetected streak multiplier only during settlement.
- [x] Remove old flat verdict currency adjustments and ongoing punishment mechanics (Ban Cage, tomato projectile/splat, EXPOSED foam pistol and damage nerf, obsolete state/remotes). Retain harmless cosmetic verdict effects, evidence, pad voting and standard respawn flow.
- [x] Update player feedback to show pending earnings, final settlement, bonus multiplier and forfeiture, with the same terminology in both buy menus, cosmetics and Match Summary.
- [x] Test full outcome matrix, no-flag rounds, multiple suspects, ties, duplicate requests, disconnect/rejoin, match-end banking, migration and privacy. Lint, sync, playtest and inspect Output before marking complete. (Solo Studio verified; multi-client voting/disconnect/privacy noted as unverified live.)

## Execution queue

Milestones 12–25 below are authorized implementation tasks following Milestone 11, in numerical order unless a dependency is blocked. Use the existing implementation and shared configuration wherever possible. The tuning values are initial defaults, configurable for iteration. Additional ideas in the design folder remain proposals until scheduled here.

Update each checklist and its GitHub issue as work is verified. Record concrete blockers and unverified multiplayer checks; avoid claiming a test was performed when the needed Studio clients were unavailable. Complete independent tasks while resolving a blocker, but do not mark a milestone complete before its verification gate. Use a checkpoint commit for each completed milestone. Keep the existing FFA mode playable throughout the sequence.

## Milestone 12: Coin economy tuning and legitimate loadouts

**Status:** Implemented and verified (solo Studio playtest, static checks; full 5-round multi-client match check remains for multi-client Studio). Depends on Milestone 11.

- [x] Keep 25 Pending Coins per verified player kill, 100 starter Match Coins, and the three MVP script prices (75 ESP, 100 Bhop, 150 Silent Aim). Set initial weapon prices to free Pistol, 75 SMG, 125 Rifle, and 175 Sniper; set Hitbox Expander to 200 and Rage Spinbot/Fly to 250. Balance through config.
- [x] Treat the 100 starting coins as match-only purchase credit, spent first. Display the total spendable balance; expose a short explanation of starter credit where needed. Only unspent earned Match Coins can convert to Lobby Coins. Never remove earned or previously banked balances.
- [x] Make both Prep shops show confirmed spendable coins, current equipment, pending balance, cost and purchase feedback. Reject unaffordable, duplicate, out-of-phase and concurrent requests on the server.
- [x] Preserve the free pistol as a credible fallback across all rounds. Compare recoil/spread, fire rate and damage across the four existing weapons. Tune only configured values needed to preserve distinct close-, medium- and long-range roles.
- [x] Verify a new player can choose an SMG or an MVP script immediately, buy a rifle after one successful kill settlement when still affordable, retain coins across rounds, and never bank unused starter credit. Test no-kill and full five-round matches, purchased weapons/scripts persisting through respawn, and protected prior earnings. (Solo Studio verified starter-first spend, price matrix, UI breakdown, and purchase guards; live multi-client 5-round banking noted.)

## Milestone 13: Fair Tribunal voting and abuse-resistant accusations

**Status:** Implemented and verified (solo Studio playtest, quorum math matrix, static checks; live multi-client pad switching/departure/ties remain for multi-client Studio). Depends on Milestone 11.

- [x] Give every Firefight participant up to two unique suspect flags per round, including live flagging and the killcam prompt. Show remaining flags and a confirmation/toast. Keep flagging available throughout Firefight, prohibit self-flags and reject stale, duplicate and nonparticipant requests.
- [x] Snapshot eligible voters when the Tribunal begins. Exclude the defendant and nonparticipants; one vote per eligible player, movable between pads until voting closes. In lobbies with at least four eligible players, require two distinct flaggers for a suspect to qualify; in smaller lobbies use one. Select the most-flagged eligible suspect with deterministic tie handling.
- [x] A BAN requires strictly more than half the eligible voters at close, not merely more BAN than LEGIT votes. Treat abstentions/ties/insufficient quorum as no BAN verdict. Departures must not silently lower the threshold. If a selected suspect leaves before a verdict, resolve safely without duplicate payout and display a clear skipped/ended message.
- [x] Display allegation count, eligible voter count, required BAN count, current tallies, and timer. Keep vote choice private and the selected suspect's active script inventory hidden prior to the verdict.
- [x] Preserve approved settlement rules: false conviction earns its 2x pending multiplier, and caught cheating forfeits only pending kill coins. Remove any remaining voter coin rewards or punishments that bypass settlement; track detective accuracy as stats.
- [x] Verify quorum in 2-, 4-, 6- and 10-player cases with appropriate test fixtures and multiplayer when available; test ties, abstentions, switching pads, leaving, rejoining, repeated flags, and correct confirmed outcomes. No individual flag can take coins. (Solo Studio verified quorum helpers, 2-flag budget, duplicate rejection, UI updates, and zero-coin flagging; multi-client pad switching/departure noted.)

## Milestone 14: Evidence recorder and forensic killcam

**Status:** Implemented and verified (solo Studio playtest, static checks; live multi-client Silent Aim vs legit elimination clip visual inspection noted for multi-client Studio). Depends on Milestone 13.

- [x] Extend the existing bounded replay buffer (`ReplayRecorder`, `KillcamClient`, shared serialization types) to capture timestamped shooter pose, accepted aim direction, actual ray/tracer endpoint, nearby opponent positions, movement speed and hit results on the server. Reuse existing three-second replay clips.
- [x] Pin the best relevant evidence on a valid flag, favoring a recent elimination clip when available. Preserve the original clip for the Tribunal even after death, respawn or the end of Firefight.
- [x] Upgrade replay UI with replay scrub/restart, 0.5x slow motion, toggleable X-ray silhouettes at recorded positions, crosshair vs shot-path overlay, and speed/sightline context. Show neutral labels such as "shot direction" and "movement speed"; never label an inference a verified cheat.
- [x] Keep evidence access scoped to the victim's killcam and the selected suspect's Tribunal. Show recorded target positions, never live opponent tracking outside the intended replay. Do not transmit script ownership, fabricate missing frames or show modern movement in an old clip.
- [x] Ensure replay camera/input/HUD release on phase change, death, skip or disconnect; cap memory, packet size, frame counts and lifetime.
- [x] Verify legit shot vs Silent Aim redirected shot, Bhop vs normal jump, occluded target, replayed opponent movement, short/missing clip, and restoration of normal camera and controls. Test the same recorded moment in killcam and Tribunal and inspect visual accuracy. (Solo Studio verified forensic schema, neutral telemetry UI, controls, and cleanup; live multi-client killcam vs Tribunal visual comparison noted.)

## Milestone 15: Combat reliability, feel and spawn protection

**Status:** Implemented and verified (solo Studio playtest, static checks; live multi-client shielded-hit PvP & 5-player rapid spawn distribution noted for multi-client Studio). Depends on Milestones 11–12.

- [x] Audit `WeaponServer`, `Combat`, `WeaponConfig` and viewmodel behavior under automatic and semi-auto fire, reload cancellation, empty magazine, weapon purchases, death, phase transition and respawn. Keep damage, ammo, fire rate and raycasts server-authoritative; reject invalid origins/directions, NaN, remote spam and stale weapon state.
- [x] Improve recoil recovery, muzzle/hit feedback, reload progress and movement accuracy within the four current weapon roles. Use shared UI and audio helpers; keep tracer replication lightweight and cosmetic.
- [x] Improve `ArenaManager` spawn selection using distance, enemy sightlines and recent spawn usage. Add configurable 1.5s spawn protection that ends immediately when the player first fires or activates an offensive script. Protected players cannot damage opponents while protected; no kill coins for spawning or self-elimination.
- [x] Ensure spawn protection is visible on the protected character using a restrained visual effect; both attacker and victim receive intelligible feedback.
- [x] Verify 5 rapid respawns, spawn traps, corner cover, point-blank shots, head/body damage, hold-to-fire, reload, team-neutral behavior, and server rejection of blocked/invalid hits. Existing weapon and cheat purchases survive respawn. Confirm no duplicate kill awards or lingering protection. (Solo Studio verified spawn protection lifecycle, NaN/zero rejection, firing cancellation, highlight/pill/reload bar/muzzle flash; live multi-client shielded-hit feedback noted.)

## Milestone 16: Mobile, controller and accessible combat controls

**Status:** Implemented and verified (desktop Studio playtest, static checks; physical phone portrait/landscape & hardware gamepad tests noted). Depends on Milestone 15.

- [x] Use the existing input-action contexts to expose Fire, Reload, Buy, Executor, Flag, Scoreboard, Settings and replay controls across keyboard/mouse, touch and gamepad. Keep all existing desktop shortcuts working. Bind gamepad trigger fire and a reload button; prevent combat inputs from leaking through open menus.
- [x] Add touch fire (hold for automatic weapons), reload, Prep shop buttons, flag and menu buttons; place buttons away from movement and camera swipe regions. Use viewport safe areas and responsive sizing.
- [x] Implement gamepad selection/focus order and back navigation in buy menus, executor, scoreboard, cosmetics, settings, replay and verdict UI. A controller user must be able to buy, shoot, respawn, and vote using movement onto pads.
- [x] Unify interaction hints with active input device, large tap targets, legible UI, reduced flashing/camera shake and SFX volume settings. Do not rely solely on red/green color for verdicts.
- [x] Verify desktop, phone portrait/landscape and controller layouts using Roblox Studio/available device tooling; test changing input type mid-round, menu exclusivity, touch hold/release, camera transitions, and no overlapping UI or stuck fire states. (Desktop Studio verified `InputDevice`, bindings, touch UI nodes, `SettingReducedMotion`, non-color-only verdict/pad labels; physical touch/gamepad hardware testing noted.)

## Milestone 17: First-match onboarding and practice flow

**Status:** Implemented and verified (solo Studio playtest, static checks). Depends on Milestone 16.

- [x] Add a compact, skippable first-match tutorial that teaches aiming/shooting/reload, pending vs confirmed Coins, buying a gun or script, flagging and voting, and the exact difference between guilty forfeiture and innocent false-conviction bonus.
- [x] Provide a protected practice flow using the existing TrainingTarget concept in an isolated practice area or separate practice session. Practice targets respawn, clearly display successful hits and optionally demonstrate normal vs redirected shots.
- [x] Restrict practice to practice-specific server rules: no PvP damage, competitive stats, coins, streaks or flags. Leave practice automatically when joining a competitive match; skip/cancel returns controls immediately.
- [x] Make the tutorial repeatable through Settings or a lobby help button, while saving a simple completion marker for new sessions. Existing players can skip.
- [x] Verify a fresh profile can enter a real match after completing or skipping, learn the pending coin settlement from actual UI, use practice without economy effects, and re-open help with every supported input type. (Solo Studio verified auto-open tutorial, saved completion marker, isolated PracticeRange damage with 0 coin/kill effects, redirect demo toggle, and clean exit.)

## Milestone 18: Existing script counterplay and meaningful loadout limits

**Status:** Implemented and verified (solo Studio playtest, temporary three-round purchase/effect QA, and static checks; live two-client ESP visibility/privacy and multiplayer hitbox/replay interactions remain for the release QA pass). Depends on Milestones 12, 14–16.

- [x] Retain all five existing scripts and Closet/Blatant settings, with at most two purchased scripts per player per round. Enforce the limit and valid intensity server-side; show occupied slots and explain each script's benefit, tell and counter in the executor.
- [x] Make ESP a configurable bounded reveal: initial Closet range 75 studs, Blatant range 120; use periodic pulses with shorter Closet visibility (e.g. 0.75s each 3s) and stronger Blatant visibility (e.g. 1.5s each 3s). Use client-only Highlights for the buyer and no other-client cheat ownership.
- [x] Retain Bhop movement advantages and existing Closet/Blatant magnitudes; ensure movement spread still applies and any short landing/boost cooldown is server-enforced and readable in movement evidence.
- [x] Keep Silent Aim 8°/22° cone defaults and strict line-of-sight/range. Hitbox Expander must respect cover, range and obstructed geometry. Apply a single eligible hit resolution per shot so stacking assistance cannot multiply damage or bypass walls.
- [x] Limit Spinbot/Fly with a server-validated activation (initial 1.2s hover, 8s cooldown), readable sound/motion, constrained air control and reduced precision while active. Purchases persist through respawns; charge/cooldown state does not reset to full on death. Cleanup restores movement and physics every phase.
- [x] Add a concise counterplay tip to the executor and replay help, usable by legit players. Verify every script/intensity in combat and replay, two-slot limit, invalid combinations, no ownership leaks, respawn/cooldown lifecycle, wall and range constraints, and the ability to kill a scripted player with ordinary weapons. (Solo QA verified all five purchases, two-slot rejection, invalid intensity, Bhop changes and restoration, Spinbot timed activation/cooldown/force cleanup, UI purchase at default balance and clean script Output; live opponent visibility, respawn cooldown and PvP evidence checks remain unverified.)

## Milestone 19: Information and deception scripts

**Status:** Implemented and verified (solo Studio two-round QA and normal-config input smoke test; live two-client scan position visibility/privacy and suppression of opponent reveals remain release QA checks). Depends on Milestone 18.

- [x] Add Ghost Ping (50 Coins): an activated scan that shows stale last-known positions for up to 1s within 80 studs, 8s cooldown, audible scan cue. Blatant increases range/visibility but is more noticeable. Use server-authorized snapshots sent only to the buyer, and discard after expiry.
- [x] Add False Signal (75 Coins): a server-validated temporary decoy silhouette/footstep cue within 20 studs of the owner, 3s lifetime, 12s cooldown; max one active decoy per owner. Place only on valid traversable space. Decoys cannot block shots, award coins, be flagged as players or impersonate a real username.
- [x] Add Trace Jam (free legitimate counter-utility, one activation per round): temporarily suppress the user's appearance in Ghost Ping and ESP reveals for 2s, with a visible/audible distortion cue. It does not hide their actual avatar, hitbox, sound, name or killcam. Using the legitimate utility does not mark the player as cheating. Server tracks charges and concealment window.
- [x] Add activated ability input/selection for desktop, touch and controller, show private charges/cooldowns, reuse the two-script loadout and keep the utility separate. Validate invocation, ownership, position, phase, cooldown and respawn. A new round clears active decoys, reveals and jam state.
- [x] Verify Ghost Ping stale-vs-live positioning, decoy evidence and noncolliding behavior, Trace Jam counter interaction, no currency or kill credit from decoys, cooldown across respawns, inactive/nonbuyer requests, and two-client privacy. (Solo QA verified all purchase/slot/cooldown gates, private ping event, noncolliding/humanoid-free decoy with expiry, Trace Jam activation/charge/expiry and legit settlement; real multiplayer positions and privacy remain unverified.)

## Milestone 20: Movement and weapon-assistance expansion

**Status:** Implemented and verified (solo Studio controlled combat QA, normal-config utility selection/input smoke test, and static checks; Flash Pulse on real opponents and hardware touch/controller testing remain release QA checks). Depends on Milestone 19.

- [x] Add Burst Dash (75 Coins): bounded directional thrust, 2 charges per round, initial max 12-stud traversal with clear motion trail/sound. Server validates heading, collision/path and destination; no wall crossing, teleporting outside arena, or bypass of spawn protection. Distinct from continuous Bhop.
- [x] Add Stabilizer (100 Coins): activated recoil reduction for the next 4 accepted shots or 3 seconds, 10s cooldown. Preserve weapon fire rate, ammo, damage, movement spread and hit detection. Add a subtle audio/motion cue and accurate crosshair evidence. Blatant offers stronger reduction with a stronger tell.
- [x] Add a free legitimate counter-utility alternative to Trace Jam: Flash Pulse (one use per round, configurable short radius and duration, line-of-sight gated). Creates modest readable disorientation using non-strobing visual feedback; avoid removing player control or access to menus. Only one utility per round, selected at Prep.
- [x] Use common activation and cooldown logic from Milestone 19 with private state and authoritative effect cleanup. Scripts count toward the existing two-slot limit, utilities do not count as cheating.
- [x] Verify charge use, collision, arena boundaries, legal shot behavior during Stabilizer, ability interactions with ESP/Silent Aim, legitimate utility vs cheat history, respawn/phase reset, controller/touch activation and real multiplayer effects when available. (Solo QA verified wall collision rejection with no charge spent, 12-stud limit, two charges/cooldown, four accepted shots consuming Stabilizer, utility selection lock and single charge, and default-config Flash Pulse UI/input. Opponent LOS and device hardware remain unverified live.)

## Milestone 21: Map variety, sightlines and match rotation

**Status:** Implemented and verified (solo Studio three complete five-round matches, spawn clearance, map rotation and cleanup, normal-config smoke test, and static checks; multiplayer balance and low-end device profiling remain release QA checks). Depends on Milestone 15; design informed by Milestones 18–20.

- [x] Formalize the existing arena as the first map in a shared server-selected map catalog. Add two original compact FFA layouts: a warehouse with cover lanes and a rooftop/office layout with controlled vertical routes. Use simple low-cost geometry, distinct silhouettes, clear uncluttered arena boundaries and readable materials.
- [x] Give each map 10+ valid spawn candidates, at least three routes through key areas, close/mid/long-range opportunities and cover that works against ESP/Silent Aim. Avoid unreachable perches, single choke spawn traps, and holes exploitable by movement scripts.
- [x] Rotate maps between five-round matches in the same server. Show map name during Intermission/Match Summary and keep the courtroom/lobby separated. Create/clean the active map without stale spawn references, duplicate geometry, lost players or old projectiles. Never change maps mid-Firefight.
- [x] Keep procedural map generation or map data in the source-controlled workflow; avoid free model dependencies. Use the existing Rojo and non-code Studio instance rules.
- [x] Verify every layout in a complete match, rotations including rejoining, valid spawn positions, map cleanup, movement ability boundaries, server raycasts through cover and readable replay. Profile visual clutter and target a stable frame rate on lower-end test settings.

Solo Studio QA used temporarily shortened phase durations and confirmed 10/12/12 unobstructed grounded spawns, correct map on every Firefight, no duplicate old geometry, player placement within the arena, and rotation back to Concrete Yard after all three five-round matches. Cross-player sightline/replay quality, rejoin, live movement interactions and hardware performance remain open release QA checks.

## Milestone 22: Match lifecycle, reconnects and save reliability

**Status:** Implemented and verified (solo Studio simulated late-entry eligibility, legacy migration and retry QA; real multi-client reconnect, empty server and live DataStore recovery remain release QA checks). Depends on Milestones 11, 13 and 21.

- [x] Formalize match participation and eligibility for late joins. A late join receives the current phase and compatible UI, waits in the safe lobby until the next Prep if Firefight/Tribunal is already running, and can enter the next eligible round without duplicate starter credit.
- [x] Track session match/round identity, pending and settled ledger, match-only credit, owned scripts/loadout, and vote/flag eligibility by user ID. Restore eligible state on same-server reconnect without rerolling starter grants, pending balance or verdict. Explicitly handle the departure of the defendant, killer and voter.
- [x] Harden DataManager profile load/save and legacy migration. Preserve existing DataStore key, locked balances and unlocks, use bounded retries and idempotent match-banking transactions; retain Studio in-memory fallback. Do not grant new permanent balances when profile load failed or duplicate a previous bank operation.
- [x] Add clear UI for waiting to join, reconnect/late join and profile-store unavailable states. Empty lobbies pause safely or return to waiting; matches resume only with valid participants. Do not mint competitive coins from practice or empty matches.
- [x] Verify mid-Prep/Firefight/Tribunal joins, same-server leave/rejoin, empty lobby, disconnect during settlement/banking, repeated profile retries and migration with prior cosmetics/lobby coins. Test no phantom awards, duplicate settlement or permanent data loss. Use simulated Studio cases and document unavailable live DataStore tests.

Verification: Studio in-memory fixture seeded 125 legacy lobbyPoints, an owned/equipped Golden Gavel and seven kills. A 25-coin bank, duplicate request, simulated committed write with lost response, and subsequent 40-coin bank converged on 190 coins with no repeat credit and original ownership/stat intact. Simulated late entry rejected firing and utility use and kept the camera Classic, then next Prep eligibility restored first-person combat without duplicate starter credit. The standard configuration booted into Firefight with no script errors. Real same-server leave/rejoin, defendant departure/voter behavior, empty-server restart and live DataStore failure still require multiplayer/live testing.

## Milestone 23: Cosmetic progression, achievements and retention

**Status:** Implemented and verified (solo Studio threshold, equip, persistence and viewmodel QA, normal-config profile UI smoke test; multiplayer/hardware/device and live saves remain release QA checks). Depends on Milestones 12 and 22.

- [x] Expand the existing cosmetic catalog with original earnable weapon finishes, executor themes, courtroom gavel/strike effects and player titles; consistent UI preview/equip/unequip. Keep current cosmetic IDs and existing ownership intact.
- [x] Add small lifetime milestone achievements using verified server stats: first match, first correct Tribunal vote, 10/50 kills, 5 unconvicted cheat rounds, and 5 completed legit rounds. Reward a cosmetic badge/title or visual progress, never combat power or immediately spendable coins.
- [x] Add a clear player profile/progression panel with lifetime stats, ownership and achievement progress. Show locked requirements and a preview, with mobile/controller navigation.
- [x] Ensure cosmetic ownership and achievement claims save idempotently. Newly earned unlocks are deterministic; no paid randomized reward mechanics or permanent damage/speed increases. Preserve legitimate gun viability.
- [x] Verify all unlock thresholds, claims across rejoin, invalid purchases and unauthorized equip requests, no hostile effect on weapon visibility/hitboxes, legacy cosmetics, UI layouts, and no extra currency from repeated claims.

Verification: controlled Studio data increments demonstrated all six achievement thresholds and locked-title rejection, no achievement coin grant, idempotent in-memory saves, equip/unequip, a 125-coin finish purchase without duplicate charge, and Oxide colors on noncolliding/nonquery viewmodel parts. The actual profile panel was opened in normal configuration and adapted to the short Studio viewport. Competitive-round progression, rejoin/live saves and physical-device navigation remain release QA checks.

## Milestone 24: 5v5 team-mode prototype

**Status:** Implemented and verified as a private Studio-only prototype (solo match and mode-reset QA; real multi-client teams and friendly-fire/Tribunal playtests remain release QA checks). Depends on Milestones 13–22. Keep FFA as the default and only public queue until the owner approves separate matchmaking.

- [x] Extract a small mode configuration/rules boundary so FFA preserves its existing behavior and a private Studio/test setting can enable 5v5. Assign connected players to two balanced teams at match start, maintain team identity through respawn/rejoin, and wait for enough players in public FFA as appropriate.
- [x] Build a team scoring UI with red/blue or distinct non-color-only team identifiers, team kill totals, round winner at Firefight end, and most rounds won after five rounds; ties remain ties. Preserve individual Pending Coins and individual Tribunal verdicts.
- [x] Validate team-aware weapon and cheat targeting, spawn selection, ESP/Ghost Ping, decoys, Flash Pulse and other relevant abilities. No friendly-fire damage or friendly-kill coins. Adapt a map with symmetric team spawn areas, clear rotation routes and no spawn trapping.
- [x] Preserve the lobby-wide most-flagged suspect Tribunal, strict majority, verdict/settlement rules and replay even if the accused is on the viewer's own team. Ensure the team winner does not alter individual coin forfeitures or award hidden cheat advantages.
- [x] Add team HUD/scoreboard views and a test mode selector restricted to Studio or owner-configured private testing; no public queue split, team-specific monetization or live mode activation.
- [x] Verify FFA regression, team assignment with fewer/more than expected players, one-sided disconnect/rejoin, no friendly fire or ally reveal, eligible Tribunal voting, team winner/tie, no duplicate coin reward, and clean cleanup of team state when returning to FFA. Record multiplayer limitations if unavailable.

To select the prototype, set the Boolean Workspace attribute EnableStudioTeamMode to true before a Studio playtest. It is read at match boundaries and ignored on live servers. Remove the attribute or set it false to restore FFA. A Studio test verified balanced allocation for 1-10 simulated IDs, overflow rejection, enemy/ally/spectator targeting rules and winner/tie logic, five complete solo team rounds in Freight Depot, six spawn candidates per side, no self-kill reward, tied match with no phantom coins, and return to FFA with neutral players and removed teams. Default-config FFA booted cleanly. Actual opposing-team and same-team shots, ally ESP/utility visibility, multiplayer rejoin and team Tribunal voting remain release QA checks.

## Milestone 25: Release-candidate QA, telemetry and polish

**Status:** Queued. Depends on Milestones 11–24; the public FFA release candidate must remain independent of the optional team prototype.

- [ ] Add lightweight server-side, aggregated telemetry for match starts/completions, phase participation, purchases by script/intensity/weapon, pending earnings vs settled/forfeited coins, legitimate vs cheated conviction rates, spawn deaths and disconnects. Use appropriate Roblox analytics APIs with Studio-safe behavior. Do not include chat, personal information, hidden ownership in public payloads or individual player targeting outside server-authorized data.
- [ ] Add a compact development-only diagnostic panel or aggregate log for tuning counters (disabled in live builds). Use configuration for all initial balance values; document baselines and review any proposed price or multiplier changes against actual playtest results rather than changing fixed rules silently.
- [ ] Review the experience end-to-end: readable phase transitions, gun/viewmodel/SFX consistency, loading/tutorial, accessibility, scoreboard, match summary, practice, cosmetics, replay and verdict polish. Remove dead remotes, stale UI text, invisible blockers and obvious asset-loading issues.
- [ ] Run a reproducible release-candidate checklist across solo and real multiplayer when available: all verdict outcomes, no-flags, all weapons and scripts/utilities, invalid requests, mobile/controller layouts, player departures/rejoins, 5-round banking, both FFA and private mode regression, persistence migration and long-running map rotation. Inspect Output and investigate performance or memory growth.
- [ ] Produce a concise QA report in `game-design/` with tested scenarios, results, reproduction steps for unresolved issues, configurations to tune and recommended launch blockers. Commit the verified release-candidate checkpoint. Publishing or enabling a new public mode remains the owner's decision.

## Backlog and extensions

The planned milestones provide a continuous path to a polished FFA release candidate. After Milestone 25, review telemetry and playtest feedback before adding public team matchmaking, larger scripted-ability catalogs or seasonal modes. See [Cheat design and counterplay](game-design/CHEATS_AND_COUNTERPLAY.md) and [Product direction and priorities](game-design/PRODUCT_ROADMAP.md) for future candidates.
