# Story 4: Sim rules (actions, shots, specials, match flow)

## Goal
When done, the GDScript `step(state, input, dt)` reproduces the JS sim for every fixture that does not depend on AI decisions, including menus, pause, halftime and game over.

## Out of scope
- AI decision-making (story 5). AI-controlled players receive the recorded commands from the fixture.
- Rendering, input devices and sound.
- Tuning changes of any kind.

## Context
Project: Jam Circuit, Godot build
Relevant files:
- `../kuroko-jam/src/sim/match.js` — `step`, phases, pause menu (four items since `c6b49f8`: resume, controls, restart, quit), menus, mute
- `../kuroko-jam/src/sim/actions.js`, `control.js` — pass, steal, shove, switch, human control
- `../kuroko-jam/src/sim/shooting.js`, `shotModel.js` — jump shots, rim attempts, blocks, rebounds
- `../kuroko-jam/src/sim/specials.js` — one special per character
- `../kuroko-jam/src/sim/stats.js`, `phases.js` — box score tallies, phase sets
- `../kuroko-jam/docs/DESIGN.md` — the rules in prose, for when the code is unclear
- `../kuroko-jam/tests/rules.test.mjs`, `tests/flow.test.mjs`, `tests/sim.test.mjs` — behaviours to re-express as GUT tests
Stack: Godot 4.6, GDScript, GUT

## What to build
1. Port `actions`, `control`, `shooting`, `shot_model`, `specials`, `stats`, `phases` and `match` to `sim/`, keeping function boundaries so a diff against the JS reads side by side.
2. `sim/sim.gd`: the public surface (`create_game_state`, `init_match`, `step`, `pause_game`, `is_menu_context`). `step` clears and refills `state.events` with dictionaries whose keys match the JS events.
3. Input is a plain dictionary `{held, pressed, commands}` with the same key names the JS uses, so fixture inputs load directly.
4. Parity tests over every fixture whose match was recorded with scripted commands for all four players.
5. Port the rule tests from `rules.test.mjs` and `flow.test.mjs` as GUT tests. Fixtures prove sameness; these prove intent and will still mean something after the two games diverge.

## Acceptance criteria
- [ ] Every scripted-input step fixture matches within 1e-9, and its event list matches exactly in order, type and fields (verify: `tests/parity/test_step_scripted.gd`; prove it fails by changing one tuning value in memory)
- [ ] Every sim event type and every match phase is covered by at least 5 passing fixtures (verify: the test prints and asserts a coverage table)
- [ ] The pause menu resumes, shows controls, restarts and quits, and a paused step changes nothing (verify: `tests/unit/test_flow.gd`, ported from `flow.test.mjs`)
- [ ] Shot clock, possession, on-fire, special meter and box-score rules behave as `docs/DESIGN.md` states (verify: `tests/unit/test_rules.gd`, one test per rule heading)
- [ ] `sim/` still passes the purity test (verify: `tests/unit/test_sim_purity.gd`)

## Definition of done
- [ ] No GDScript warnings in `sim/`
- [ ] Tests pass headless
- [ ] CI green on main
- [ ] Commit on main references the Tack story
