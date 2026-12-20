# Roblox development rules

## Source of truth

- Edit all game code exclusively in local `src/` `.luau` files, synced into Roblox Studio through Rojo.
- Never create or edit synced scripts directly inside Roblox Studio via MCP.

## Game design reference

- Always read `GAME_DESIGN.md` in the repository root and the relevant documents linked from `game-design/` before designing or modifying UI, audio, or gameplay features. The approved specification takes precedence over historical milestones. Milestones explicitly queued in `MILESTONES.md` are approved work; implement them in order, mark completion after verification, and continue to the next eligible milestone without routine approval. Ideas outside the queue require owner approval.

## Roblox Studio MCP

Use Roblox Studio MCP only for these operations:

- Inspect the Explorer hierarchy.
- Create or modify non-code instances, including Parts, UI, and Attributes.
- Run playtests.
- Take screenshots.
- Read Output logs.

## Luau standards

- Begin every Luau file with `--!strict`.
- Access services through `game:GetService()`.
- Use `task.wait()` and `task.spawn()` for waits and spawned tasks.
- Enforce zero-client-trust server validation for client requests. Validate types, values, permissions, and relevant game state on the authoritative server before acting.

## Feature verification

After implementing any feature:

1. Sync the local changes through Rojo.
2. Run a playtest via Roblox Studio MCP.
3. Inspect the Output console for errors.
4. Fix any issues in the local `src/` files.
5. Sync and repeat the playtest until Output is clean.

## Locked game specifications

- First-person shooter with locked first-person camera and raycast weapons.
- Tribunal triggers at the end of Firefight. Players can flag suspects anytime during the round.
- Verdict is decided by lobby majority vote using BAN vs. LEGIT pads.
- Current baseline is free-for-all (FFA), with five rounds per match and rapid respawns. 5v5 is queued as a private prototype in Milestone 24; FFA remains the public default.
- MVP Cheats: ESP (75 Coins), WalkSpeed/Bhop (100 Coins), Silent Aim (150 Coins).
- Currency terminology is Coins. Kills add 25 Pending Coins; pending earnings cannot be spent and settle once at the end of the round, including skipped Tribunals.
- Only current-round pending kill coins are at risk. A cheating player voted BAN loses all of that round's pending coins. A legit player who is flagged keeps their earnings; a legit player voted BAN receives a false-conviction multiplier (initial 2x tuning).
- Remove the Ban Cage, tomato launcher and EXPOSED foam-pistol nerf. Players continue playing normally after a verdict. Keep cosmetic verdict effects and the existing Tribunal/replay.
- Read [Coins, round settlement and Tribunal](game-design/ECONOMY_AND_TRIBUNAL.md) for the authoritative Milestone 11 settlement and saved-data migration rules.
