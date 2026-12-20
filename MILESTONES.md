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
