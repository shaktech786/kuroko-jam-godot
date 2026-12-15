# Story 1: Toolchain, tests, CI and a clean slate

## Goal
When done, this repo opens in Godot 4.6, has no trace of the old roster, and runs a GUT test suite headless both locally and in GitHub Actions.

## Out of scope
- Any game logic or art.
- Export presets (story 10).
- Reusing the June prototype's scripts. They are tagged, then removed, and the game is rebuilt by later stories from the web game's sim.

## Context
Project: Jam Circuit, Godot build (this repo; the web game is checked out beside it as `../kuroko-jam`)
Relevant files:
- `project.godot` — names the old series in `config/name` and `config/description`; Input Map lacks gamepad, shove, pause, mute, volume, fullscreen
- `scripts/Characters.gd` — the old roster; remove
- `scripts/Game.gd` (1,295 lines), `Player.gd` (650), `Ball.gd` (388), `GameManager.gd`, `Shots.gd`, `SFX.gd`, `scenes/*.tscn` — the June prototype: its own rules and AI inside nodes; remove after tagging
- `assets/sprites/gen_sprites.py`, `player_team0.png`, `player_team1.png` — generated placeholder sprites; remove
- `../kuroko-jam/tests/roster.test.mjs` — the deny list to copy
- `../kuroko-jam/src/render/controlsData.js` — the controls the Input Map must cover
Stack: Godot 4.6.x, GDScript, GUT 9.x, GitHub Actions

## What to build
1. Ask the owner before installing Godot (it is a download; this machine has none, the prototype was built elsewhere). Install the latest 4.6.x stable and record the exact version in `README.md` and in the CI workflow.
2. Tag the current commit `prototype-2026-06` and push the tag, so the June game stays one checkout away. Write `docs/PROTOTYPE.md` listing what it had that the web game lacks (alley-oops, overtime, four difficulties, comeback rubber-banding, control switching to the pass catcher), read from its commit messages and code. Then remove its seven scripts, three scenes and placeholder sprites. Create the folder layout from `prd.md` (`sim/`, `data/`, `game/`, `assets/`, `tools/`, `tests/`) with one placeholder main scene that shows the title text "JAM CIRCUIT".
3. Set `config/name="Jam Circuit"` and a description with no third-party names. Keep 960x540, `canvas_items` stretch, GL Compatibility. Set physics ticks to 60.
4. Rebuild the Input Map with keyboard and gamepad events for: move (4), turbo, shoot, pass, special, switch, shove (gamepad B), pause, confirm, back, mute, volume up, volume down, fullscreen. Bindings come from `controlsData.js`.
5. Vendor GUT 9.x under `addons/gut`. Add `tools/test.sh` that runs the suite headless and exits non-zero on failure.
6. Add `tests/unit/test_repo_rules.gd`: scans every text file in the repo (excluding `addons/`, `.godot/`, `.git/`) for the deny-list terms and fails on a hit.
7. Add `.github/workflows/test.yml`: download the pinned Godot build, import the project, run `tools/test.sh`.
8. Add `README.md` (what this is, how to run, how to test), `CLAUDE.md` (the layer rules from `prd.md`, the original-content rule, the test command) and `.tack-project` pointing at KUR.

## Acceptance criteria
- [ ] The tag `prototype-2026-06` exists on the remote and points at `ef96873`, and `docs/PROTOTYPE.md` lists the prototype's extra features (verify: `git ls-remote --tags origin prototype-2026-06`)
- [ ] The project opens in the pinned Godot version with no errors or warnings in the output panel (verify: `godot --headless --import` exits 0 with no `ERROR` lines)
- [ ] `tools/test.sh` runs GUT headless and exits 0; adding a deliberately failing test makes it exit non-zero (verify: run both ways, then remove the failing test)
- [ ] No file outside `addons/` contains a deny-list term (verify: `tests/unit/test_repo_rules.gd`, and prove it fails by adding one term to a scratch file)
- [ ] The Input Map has every action listed above with one keyboard and one gamepad event each, except shove which is gamepad B plus the Shift+J chord handled in code (verify: `tests/unit/test_input_map.gd` reads `InputMap`)
- [ ] The GitHub Actions run on `main` is green (verify: `gh run list --repo shaktech786/kuroko-jam-godot --branch main --limit 1`)

## Definition of done
- [ ] GDScript has no parse errors or warnings treated as errors
- [ ] Tests pass headless
- [ ] CI green on main
- [ ] Commit on main references the Tack story
