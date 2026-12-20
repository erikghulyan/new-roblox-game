# Hackusation (Roblox) — Game Design Document

## Core Premise
A fast-paced, first-person Free-For-All (FFA) Roblox shooter with a social-deduction twist: **cheating is a built-in mechanic.** Players earn Match Cash ($) from kills and round outcomes, and must decide every round whether to spend it on legitimate CS:GO-style weapons or sketchy "hack scripts" from a Fake Executor—trying to dominate without getting caught and voted out in the Admin Courtroom.

## Target Audience & Vibe
- **Audience:** Roblox FPS players (fans of RIVALS, Arsenal, Counter Blox).
- **Pacing:** Fast, individualistic, zero boring downtime. No sitting dead for 45 seconds.
- **Tone:** Chaotic, memeable, tongue-in-cheek "pre-anti-cheat" paranoia. Think loud Ban Hammer slams, "SKILL ISSUE" banners, "BUILT DIFFERENT" tags, and sketchy dark-mode script executor UI.

## Core Loop (5-Round Matches)
1. **Intermission (10s):** Lobby downtime, cosmetic shop access, leaderboard check.
2. **Prep / Buy Phase (10s):** Shared Cash ($) pool. Players press `B` for the **Weapon Buy Menu** (Pistol, SMG, Rifle, Sniper) and `RightShift` for the **Fake Executor** (ESP, WalkSpeed/Bhop, Silent Aim, Hitbox Expander, Rage Spinbot). Purchases last the entire round through respawns.
3. **Firefight (60s FFA):** Locked first-person combat with predictable recoil and movement inaccuracy (so legit play feels crisp and cheats look subtly suspicious).
   - **On Death:** 3-second first-person **Killcam** of the killer's POV with a `[F] FLAG SUSPECT` prompt, then instant respawn.
4. **Admin Courtroom Tribunal (20s):** If anyone was flagged, the lobby teleports to the Courtroom. The most-flagged player stands on the defendant podium while their 3-second killcam replays (with slow-mo / X-Ray passes). Players vote by standing on the **BAN** or **LEGIT** pads.

## Risk / Reward Economy (The "Gaslight" Meta)
- **Undetected (Cheated + Voted Legit):** Keep round earnings + streak multiplier (`1.5x` -> `2.5x`).
- **EXPOSED (Cheated + Banned):** Lose round earnings, cash penalty, Ban Hammer fling, and a 1-round playable punishment next round (Ban Cage with Tomato Launcher or neon EXPOSED vest + foam pistol).
- **SKILL ISSUE (Legit + Falsely Banned):** Massive clout cash bonus (`+$200`) + glowing `BUILT DIFFERENT` tag next round; players who voted BAN take a small "Cried Wolf" penalty.

## UI & Visual Direction
- **General UI (HUD, Buy Menu, Scoreboard, Shop):** Clean, modern, high-contrast tactical style (RIVALS-inspired), centralized in `shared/UITheme.luau`.
- **Fake Executor UI:** Intentionally distinct—sketchy dark-slate terminal aesthetic, neon green monospace text, "INJECT" buttons, and closet/blatant toggles.
