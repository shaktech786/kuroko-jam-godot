# Story 5: AI, headless matches and the balance targets

## Goal
When done, Godot can play whole AI-vs-AI matches headless, the AI makes the same decision as the JS AI in every fixture, and a balance run meets the web game's targets.

## Out of scope
- Tuning the AI or the balance numbers. If a target misses, the port is wrong; fix the port.
- Any visual or audio work.

## Context
Project: Jam Circuit, Godot build
Relevant files:
- `../kuroko-jam/src/sim/ai/defense.js`, `evaluate.js`, `offense.js`, `perception.js`, `steer.js`, `index.js` — 457 lines
- `../kuroko-jam/tools/sim-match.mjs` — `simulateMatch` and the stats tally
- `../kuroko-jam/tools/balance.mjs` — `targetRows`, the 38 targets and their bands
- `../kuroko-jam/tools/bots.mjs` — rimRunner, chucker, ballHog, parker
- `../kuroko-jam/tests/balance.test.mjs` — the reduced-sample rule (bands widened by 2.5 standard errors)
- `data/golden/match-traces/*.json` — for the drift report
Stack: Godot 4.6, GDScript, GUT

## What to build
1. Port the five AI files to `sim/ai/`.
2. `tools/sim_match.gd`: `simulate_match(home, away, seed, difficulty, policies)` returning the same stats shape as the JS tool. Runnable as `godot --headless -s tools/sim_match.gd -- granite tidewall 7`.
3. `tools/bots.gd` and `tools/balance.gd`: the four bots and the target table. Read the bands from `data/balance-targets.json`; extend story 2's exporter to write that file from `targetRows` so the two repos cannot disagree.
4. `tools/drift.gd`: plays the 3 traced seeds and prints, per seed, the first sampled step where score or clock differs from the JS trace, and the final scores of both. Writes `build/drift.json` for the comparison report.
5. Measure one headless match. Record the time in the README. If it is over 5 seconds, profile and fix the hot spots before sizing the balance sample.

## Acceptance criteria
- [ ] Every AI-vs-AI and bot step fixture matches within 1e-9 with identical events (verify: `tests/parity/test_step_ai.gd`; prove it fails by swapping two branches in `ai/offense.gd`)
- [ ] 15 seeded matches finish with `phase == GAME_OVER`, zero shot-clock stalls and a box score that sums to the final score (verify: `tests/unit/test_match_runs.gd`)
- [ ] A reduced-sample balance run meets every target with bands widened by 2.5 standard errors (verify: `tests/unit/test_balance.gd`, same rule as `tests/balance.test.mjs`)
- [ ] A full-sample balance run is recorded once in `docs/BALANCE.md` next to the web numbers, with every miss listed (verify: file exists and the command that produced it is in the README)
- [ ] One headless match takes under 5 seconds on this machine, or the README states the measured time and why (verify: `tools/sim_match.gd` prints elapsed milliseconds)

## Definition of done
- [ ] No GDScript warnings in `sim/` or `tools/`
- [ ] Tests pass headless; the CI job finishes in under 10 minutes
- [ ] CI green on main
- [ ] Commit on main references the Tack story
