# Course guide

`LevelData` returns an ordered array. Use the stable `id` to save progress and the array index to pick the next course.

| Course | ID | Difficulty | Length (studs) | Platforms | Spinners | Movers | Checkpoints |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: |
| Gumdrop Gallop | `gumdrop-gallop` | Easy | 135 | 10 | 1 | 2 | 1 |
| Jelly Jamboree | `jelly-jamboree` | Medium | 194 | 12 | 2 | 5 | 2 |
| Whirligig Summit | `whirligig-summit` | Hard | 236 | 15 | 4 | 5 | 3 |

Gumdrop Gallop has short gaps, one slow spinner, and two slow sliding blocks. Jelly Jamboree adds a three-arm spinner and vertical stompers. Whirligig Summit narrows the platforms, stacks two counter-rotating spinners, and shortens every timing window.

## Coordinates

Distances are studs, angles are radians, and times are seconds. Y is up and courses run toward -Z, so forward input is `moveZ = -1`. Every position is an object center. Colors are RGB bytes for `Color3.fromRGB`.

## Level fields

| Field | Meaning |
| --- | --- |
| `id`, `name`, `difficulty`, `description`, `background` | Menu text and sky color |
| `spawn` | `{ x, y, z }` character center at the start |
| `length` | Distance from spawn to finish. Progress is `(spawn.z - character.z) / length`, clamped to 0–1 |
| `killY` | A character below this height has fallen |
| `platforms` | Solid boxes in route order, which rivals can follow |
| `spinners`, `movers`, `checkpoints` | Grouped objects |
| `finish` | The finish trigger |
| `objects` | Every object above in one list. The groups share these tables |

Every object has `kind`, a unique `id`, `x`, `y`, `z`, and `color`. All kinds except spinners have `size = { x, y, z }`.

| Kind | Extra fields |
| --- | --- |
| `platform` | None |
| `spinner` | `radius` (arm length from the hub), `arms`, `thickness`, `height`, `speed` (radians per second), `phase`, `knockback` |
| `mover` | `axis`, `amplitude`, `period`, `phase`, `knockback`. Its position swings by `amplitude` on each side of the center |
| `checkpoint` | `index`, `respawn` |
| `finish` | None |

Level tables are shared and read-only. Keep per-run state, such as the current checkpoint, in Simulation.

## Drawing moving obstacles

Pose obstacles from the same clock that physics uses, `character.time`:

- `Physics.getMoverPosition(mover, time)` returns `x, y, z`.
- `Physics.getSpinnerAngle(spinner, time, index)` returns the angle of arm `index`, counting from 0. The arm points along `(cos(angle), sin(angle))` in the XZ plane. Roblox yaw turns the other way, so rotate a part whose length runs along X with `CFrame.Angles(0, -angle, 0)`.

## Character state

Create a character with `Physics.createCharacter(level, config)` and return it to a checkpoint with `Physics.respawn(character, checkpoint.respawn)`. Respawning keeps `character.time`, so obstacles do not jump.

| Field | Meaning |
| --- | --- |
| `x`, `y`, `z`, `vx`, `vy`, `vz`, `radius` | Center, velocity, and collision radius. The body is an upright cylinder two radii tall |
| `facingX`, `facingZ` | Unit direction of the last controlled movement |
| `grounded`, `ground` | Whether the character is supported, and by which platform |
| `diving`, `recoveryTime`, `stunTime` | Dive in progress, time until control returns after a dive, and time until control returns after a knock |
| `hit` | The spinner or mover that knocked the character during this step, otherwise nil |
| `fallen` | True below `killY` |
| `time` | Obstacle clock |

`moveCharacter` advances `time` itself and clamps `dt` to `MaxDelta`, so split longer frames into steps. Check `hit`, `fallen`, and `checkCollisions` after each step. Jump and dive fire once per press, whether the caller sends a held button or a single pressed step.

`checkCollisions` returns `{ kind, object }` for each touched object. Contact events repeat while the overlap lasts, so use `character.hit` for one-shot sounds. `moveCharacter` already applies knockback. Hazards never kill directly; they push characters off the course.

## Feel

At the current tuning, a jump rises 3.06 studs and lasts 0.875 seconds, which covers 8.75 studs at full speed. Jumps are accepted 0.1 seconds before landing and 0.1 seconds after leaving an edge. A dive commits to one direction at dive speed and ends in a 0.8 second recovery. It extends a single jump, but chained dives are slower than running. A knock removes control for 0.45 seconds and blocks further knocks for 0.7.

## Editing a course

Each course is a list of builder calls in `src/shared/LevelData.luau`:

- `add.platform(length, width, { gap, rise, x })` appends the next platform. `gap` is measured edge to edge along Z and `rise` is relative to the previous surface.
- `add.spinner(...)` and `add.mover(...)` place an obstacle on the latest platform. `along` moves it toward the finish.
- `add.checkpoint()` and `add.finish()` place triggers across the center of the latest platform.

Checkpoint triggers extend 3 studs past each side of the platform so that a drifting jump still counts.

Give each checkpoint a platform without obstacles. Keep spinner arms and sideways movers reaching past both platform edges, or players can walk around them. Run `lune run tests/physics.luau` after an edit. It checks that spawns are safe, that hazards cover the full platform width, that each gap leaves 15% of the running jump in reserve, and that no obstacle can pass through a character in one step. A planning bot then has to finish every course at 60 and 30 updates per second, and its 60 Hz run must replay exactly.
