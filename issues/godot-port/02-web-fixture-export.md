# Story 2: Export data and parity fixtures from the web game

## Goal
When done, one command in the web repo writes everything the Godot build needs from it: tuning, roster, controls, sprites and step-by-step fixtures that fully describe the JS sim's behaviour.

## Out of scope
- Any GDScript.
- Any change to how the web game plays. Balance numbers must not move.
- Sounds (story 9).

## Context
Project: Jam Circuit, web build (`../kuroko-jam`), writing into this repo
Relevant files:
- `../kuroko-jam/src/sim/rng.js` — counter is hidden in a closure; needs `getState` and `setState`
- `../kuroko-jam/src/sim/state.js` — `createGameState`, `initMatch`; the snapshot must cover every field
- `../kuroko-jam/src/sim/ai/*.js` — check for module-level or closure memory that is not in `state`
- `../kuroko-jam/src/sim/tuning.js`, `constants.js`, `roster.js` — exported as JSON
- `../kuroko-jam/src/render/controlsData.js` — exported as JSON
- `../kuroko-jam/tools/sim-match.mjs`, `tools/bots.mjs` — source of AI-vs-AI and bot matches
- `../kuroko-jam/tests/flow.test.mjs` — has a `snapshot()` helper that skips the RNG; the model for the new one
Stack: Node 20+, node:test

## What to build
1. Make the sim fully snapshot-able. Add `getState()` and `setState(n)` to the RNG. Move any AI or module-level memory into `state`. Add `snapshot(state)` and `restore(json)` to `src/sim/` that round-trip every field, including the RNG counter.
2. Add `tests/snapshot.test.mjs`: for 10 seeds, run a match, snapshot at a random step, restore into a fresh state, and run both 600 more steps with the same inputs. The two must stay identical. This is the completeness proof.
3. Add `tools/export-godot.mjs <godotRepoPath>` that writes:
   - `data/tuning.json`, `data/constants.json`, `data/roster.json`, `data/controls.json`
   - `data/golden/rng.json`: first 1,000 values for seeds 1, 2, 3, 0xFFFFFFFF and 123456789, plus `range` and `chance` samples
   - `data/golden/steps/*.json`: `{before, input, after, events}` triples. Sample 40 steps from each of: 15 AI-vs-AI matches (every team pairing once), 4 bot matches (one per bot), and 6 scripted-input matches that exercise shoot, pass, steal, shove, switch, every special, pause, the pause controls view, halftime and game over. Sample so every sim event type and every match phase appears at least 5 times; the tool fails if one is missing.
   - `data/golden/match-traces/*.json`: for 3 seeds, score and clock every 60 steps (for the drift report)
   - `assets/sprites/*.png`: the 12 sheets, byte for byte
   - `data/SOURCE.json`: web commit SHA, export date, file hashes
4. Add `npm run export:godot`. Document it in the web README.

## Acceptance criteria
- [ ] Restoring a snapshot reproduces the original run exactly for 10 seeds over 600 steps (verify: `node --test tests/snapshot.test.mjs`; prove it fails by leaving the RNG counter out of the snapshot)
- [ ] `npm run balance` reports the same numbers before and after this change (verify: diff the two reports; they must be identical)
- [ ] The exporter writes every file listed and fails if any sim event type or match phase has fewer than 5 fixtures (verify: `tests/export.test.mjs` runs the exporter into a temp folder and counts)
- [ ] Every number in `tuning.js`, `constants.js` and `roster.js` is present in the JSON with the same value (verify: `tests/export.test.mjs` deep-compares)
- [ ] `npm run check` passes in the web repo (verify: run it)

## Definition of done
- [ ] Unit and browser tests pass in the web repo
- [ ] Exported files are committed in the Godot repo with `data/SOURCE.json`
- [ ] Commits on main in both repos reference the Tack story
