# Roblox development rules

## Strict Execution Rule (No Computer Use)
- Never use Computer Use, GUI clicking, screen capture, or mouse/keyboard control in this project for the context of development.
- Edit ALL scripts strictly as local `.luau` files in `src/` (synced by Rojo).
- Use ONLY the `Roblox_Studio` MCP tools (`execute_luau`, `start_stop_play`, Explorer/Output inspection) for Studio interactions.
- If a task seems to require clicking in the UI for playtesting, ask me to confirm before using Computer Use.

## Source of truth

- Edit all game code exclusively in local `src/` `.luau` files, synced into Roblox Studio through Rojo.
- Never create or edit synced scripts directly inside Roblox Studio via MCP.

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
