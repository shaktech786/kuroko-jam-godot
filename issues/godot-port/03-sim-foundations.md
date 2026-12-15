# Story 3: Sim foundations in GDScript (RNG, data, state, physics)

## Goal
When done, the GDScript sim can create a match state identical to the JS one and move players and the ball exactly as the JS physics does.

## Out of scope
- Shooting, passing, stealing, specials, match phases (story 4).
- AI (story 5).
- Anything with a node or a scene.

## Context
Project: Jam Circuit, Godot build
Relevant files:
- `../kuroko-jam/src/sim/rng.js` — mulberry32 with `>>>` and `Math.imul`
- `../kuroko-jam/src/sim/constants.js`, `tuning.js`, `roster.js` — loaded here from `data/*.json`
- `../kuroko-jam/src/sim/state.js` — `createGameState`, `initMatch`, `resetPositions`
- `../kuroko-jam/src/sim/physics.js`, `helpers.js` — movement, collisions, ball flight
- `data/golden/rng.json`, `data/golden/steps/*.json` — fixtures from story 2
Stack: Godot 4.6, GDScript (static typing), GUT

## What to build
1. `sim/rng.gd`: mulberry32 on 64-bit ints masked to 32 bits after every operation. `imul(a, b)` is `(a * b) & 0xFFFFFFFF`. Expose `next`, `range`, `chance`, `get_state`, `set_state`.
2. `sim/data.gd`: loads `data/tuning.json`, `constants.json`, `roster.json` once. No number from those files is typed into a script.
3. `sim/state.gd`: `create_game_state(seed)`, `init_match(state, human)`, `reset_positions`, `snapshot`, `restore`. Field names match the JS state so fixtures load without a mapping table. Positions and velocities are scalar floats, never `Vector2`.
4. `sim/physics.gd`, `sim/helpers.gd`: line-for-line ports.
5. `tests/parity/parity.gd`: a helper that loads a fixture, restores `before`, calls a function, and diffs against `after` with 1e-9 tolerance on numbers and exact equality elsewhere, printing the path of every mismatch.
6. `tests/unit/test_sim_purity.gd`: fails if any file under `sim/` contains `Vector2`, `Node`, `Input.`, `Time.`, `Engine.`, `randf`, `randi` or `randomize`.

## Acceptance criteria
- [ ] The RNG matches all exported sequences exactly, including `range` and `chance` (verify: `tests/parity/test_rng.gd`; prove it fails by dropping one mask)
- [ ] `create_game_state` followed by `init_match` equals the JS state for 6 seeds and every team pairing in the fixtures (verify: `tests/parity/test_state.gd`)
- [ ] `snapshot` then `restore` round-trips every fixture `before` state with no differences (verify: `tests/parity/test_snapshot.gd`)
- [ ] Physics-only steps (fixtures tagged with no action events) match within 1e-9 (verify: `tests/parity/test_physics.gd`)
- [ ] No file under `sim/` uses a banned symbol (verify: `tests/unit/test_sim_purity.gd`; prove it fails by adding a `Vector2` to a scratch sim file)

## Definition of done
- [ ] No GDScript warnings in `sim/`
- [ ] Tests pass headless
- [ ] CI green on main
- [ ] Commit on main references the Tack story
