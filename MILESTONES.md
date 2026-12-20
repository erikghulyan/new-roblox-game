# Hackusation Roblox — Autonomous Milestone Roadmap

## Global Rules (Apply to Every Milestone)
- Strictly typed Luau (`--!strict`) inside `src/` (`server`, `client`, `shared`).
- Never replicate who is cheating to other clients.
- Weapons and cheats persist through respawns for the full 60s FFA round.
- **Verification Gate:** Before marking any milestone complete, run syntax/lint checks AND verify via Roblox Studio MCP playtest with zero Output errors.
- **Git Checkpoint:** After passing the verification gate, commit all changes with message `Milestone X: <summary>` before starting the next milestone.

---

## Milestone 4: 3-Second Killcam, Flagging & Admin Courtroom Tribunal
- **FFA Respawn & Flagging (`TribunalManager`):** 60s FFA rounds with 3s respawns. Expose `FlagSuspect(targetUserId)` (max 1 flag per suspect per round).
- **Killcam Buffer (`ReplayRecorder` + `KillcamClient`):** Sample alive players' `HumanoidRootPart.CFrame` and head `LookVector` at ~20 Hz into a rolling 3s ring buffer (60 frames). On death, replay the killer's last 3s in first-person on the victim's camera with an overlay: `"KILLCAM: [KillerName] — Press [F] to FLAG SUSPECT"`. Store the most-flagged player's latest clip for the Tribunal.
- **Admin Courtroom (`Tribunal` phase):** Build a courtroom area away from the arena with a defendant podium, green **LEGIT** pad, and red **BAN** pad. If at least 1 player was flagged, teleport everyone there, replay the accused's clip, and run a 15s pad vote. Resolve all 4 outcomes (EXPOSED, SKILL ISSUE, UNDETECTED, Legit) via `PointsManager` + `CheatManager`, then reset to `Intermission`.

## Milestone 5: CS:GO Buy Menu (`B`), Weapons, Recoil & Movement Inaccuracy
- **Weapon Shop (`B` during Prep):** Shared Cash (`$`) pool with the Fake Executor. Add Pistol (Free), SMG ($1,200), Rifle ($2,700), and Sniper ($4,500) in `WeaponConfig.luau`.
- **Gunplay Feel:** Add predictable vertical recoil and movement inaccuracy (spread increases while running/jumping) so legit gunplay is crisp and cheats (Silent Aim / Bhop) look subtly readable on killcams.
- **Kill Feed & Feedback:** Add headshot ding audio, damage numbers, and a clean top-right kill feed.

## Milestone 6: Arena Polish & Lobby Point Sinks
- **Simple FFA Arena:** Ensure clean cover, sightlines, and spawn points that avoid spawn-trapping.
- **Cosmetic Shop (Lobby/Intermission):** Let players spend banked points on cosmetic-only unlocks (custom Ban Hammer models/colors, custom "BANNED" elimination effects, and Executor UI themes).

## Milestone 7: Expanded Scripts, Cheat Sliders & Undetected Streaks
- **New Fake Executor Scripts (`CheatsConfig.luau` + `CheatManager.luau` + `WeaponServer.luau`):**
  - **Hitbox Expander ($600):** Server-side enlarged hit-check radius around enemy heads/torsos (low risk, subtle on killcam).
  - **Rage Spinbot / Low-Gravity Fly ($2,500):** High-chaos hail-mary script (fast character spin + boosted air control/hover, impossible to hide).
- **Closet vs. Blatant Toggle:** Let buyers toggle a script's intensity in the Executor UI (e.g., Silent Aim FOV `8°` Closet vs. `22°` Blatant) for risk/reward tuning.
- **Undetected Streak System:** Track consecutive rounds a player cheats without getting banned. Surviving increases their round-end cash multiplier (`1.5x` -> `2.0x` -> `2.5x`) and displays a private streak indicator in their Executor UI.

## Milestone 8: Playable "Banned" Punishments & Tribunal Replay Tools
- **Zero-Downtime Ban Punishments (`TribunalManager.luau`):** When a player is voted **BAN** and was cheating, apply a 1-round playable punishment instead of just a fling:
  - **Ban Cage:** Spawn them in a floating transparent glass cage above the arena for the next Firefight with a harmless **Tomato Launcher** (throws splat projectiles at players below that briefly blur vision for 0.5s).
  - **EXPOSED Nerf (alternate/random):** Bright neon `"EXPOSED"` vest + low-damage foam pistol for 1 round.
- **Falsely Accused ("Built Different") Perks:** If a legit player is falsely banned, grant them a glowing `"BUILT DIFFERENT"` overhead tag for the next round and deduct a small "Cried Wolf" penalty (`-$150`) from players who voted BAN.
- **Courtroom Replay Controls (`KillcamClient.client.luau`):** During the Tribunal clip playback, loop the accused's 3-second killcam with a client-side **0.5x Slow-Mo** pass and an **X-Ray Highlight** pass so the lobby can check for wall-tracking before voting.

## Milestone 9: Match Structure, End-of-Match Podium & DataStore Persistence
- **5-Round Match Loop (`RoundManager.luau`):** Group rounds into structured 5-round matches. At the end of Round 5, run a 15-second **Match Summary / MVP Podium** awarding titles (`Top Fragger`, `Master Gaslighter` for most undetected cheat rounds, `Top Detective` for most accurate BAN votes), bank match earnings into permanent Lobby Points, and reset match cash for a fresh Match 1.
- **DataStore Persistence (`DataManager.luau`):** Save permanent Lobby Points, unlocked cosmetics, and lifetime stats (Kills, Correct Bans, Undetected Streaks, False Bans Survived).
  - **Important Studio Gate Rule:** Wrap all `DataStoreService` calls in `pcall` with an automatic in-memory mock fallback when running in Roblox Studio without API Services enabled, so MCP playtests produce zero errors or warnings.

## Milestone 10: UI Polish, Viewmodels, Scoreboard & Settings
- **Unified UI Theme (`shared/UITheme.luau`):** Centralize colors, typography, and corner styling across the Phase HUD, Buy Menu, Kill Feed, Tribunal UI, and Cosmetic Shop (keeping the Fake Executor intentionally dark-terminal/neon-green).
- **First-Person Weapon Viewmodels & Game Feel (`Combat.client.luau`):** Add lightweight procedural first-person weapon models (distinct silhouettes for Pistol, SMG, Rifle, Sniper) with recoil kickback, reload dip animation, and subtle hit/fire camera punch.
- **Tab Scoreboard & Settings Menu:**
  - Hold `Tab` to view live FFA Kills, Deaths, Match Cash, and Times Banned.
  - Add a Settings menu (accessible in Intermission/Prep) for Mouse Sensitivity, Camera FOV (`70–100`), and SFX Volume.
- **Audio Polish:** Add clean sound feedback for shots, headshot dings, Buy Menu purchases, Executor "INJECT" clicks, and Ban Hammer slams (guard sound playback so missing/unloaded assets never throw Output warnings).
