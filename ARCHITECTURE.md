# Fall Guys Roblox architecture

The game is a single-player physics platformer with AI rivals. Pure shared modules own deterministic movement and course rules; client modules own presentation and input.

## Module contracts

### `src/shared/Config.luau`

Shared tuning constants. Other agents must not edit this file.

### `src/shared/LevelData.luau`

Returns colorful obstacle-course definitions with platforms, spinners, moving obstacles, checkpoints, and finish lines.

### `src/shared/Physics.luau`

Pure platformer math with no Roblox service requires.

- `moveCharacter(character, input, dt, level, config)` mutates and returns character state.
- `checkCollisions(character, objects)` returns collision events.
- `normalize(x, z)` and `clamp(value, minimum, maximum)` helpers.

### `src/shared/Simulation.luau`

Pure deterministic game-state machine.

- `createState(levelData, config)` returns initial state.
- `update(state, dt, input, levelData, config)` mutates and returns state.
- Status values: `playing`, `paused`, `dead`, `won`.

Input is `{ moveX = number, moveZ = number, jump = boolean, dive = boolean, restart = boolean }`.

### Client modules

- `src/client/Game.client.luau`: composition root.
- `src/client/WorldView.luau`: course geometry, lighting, camera, and effects.
- `src/client/EntityView.luau`: player, rivals, obstacles, and effects.
- `src/client/HudView.luau`: progress, pause, death, and win UI.
- `src/client/Input.luau`: keyboard, mouse, touch, and gamepad input.
- `src/client/Audio.luau`: music and sound cues.

Agents must only edit assigned files, must not commit unless working in an isolated worktree, and must run targeted checks where possible.
