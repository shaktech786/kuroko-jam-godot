# Story 11: Measure both games and write the comparison

## Goal
When done, one command measures the HTML game and the Godot game on the same machine and writes a report that says, with numbers and side-by-side screenshots, how they differ, and the owner has a scorecard for the parts only a person can judge.

## Out of scope
- Deciding which build to keep. The report informs that decision; the owner makes it.
- Changing either game to win a measurement.
- Measuring on other machines or browsers beyond Chromium and the Windows build.

## Context
Project: Jam Circuit, both repos
Relevant files:
- `../kuroko-jam/tools/screenshot-game.mjs` — walks every screen of the HTML game and saves a screenshot of each
- `../kuroko-jam/src/main.js` — `window.__jam.frameMs`, `speed`
- `../kuroko-jam/tests/e2e/helpers.mjs` — key-driven navigation helpers
- `tools/capture.gd`, `game/debug_hook.gd`, `tests/web/smoke.spec.mjs` — the Godot equivalents
- `build/drift.json`, `docs/BALANCE.md` — from story 5
- `data/SOURCE.json` — which web commit the Godot data came from
Stack: Node 20+, Playwright, Godot 4.6, sharp (already a web repo dependency)

## What to build
1. `compare/script.json`: one fixed input script (seed, teams, difficulty, timed key presses for a 60-second stretch with a dunk, a three, a steal, a block and a special). Both builds replay it.
2. `compare/measure-web.mjs` and `compare/measure-godot.mjs` (the latter drives the Web export in Chromium and the Windows build through `tools/capture.gd`). Each records, over the scripted stretch:
   - frame time median, 95th and 99th percentile, and count of frames over 16.7 ms
   - sim step cost in microseconds
   - time from navigation or launch to the title screen
   - download size (HTML game: `index.html` + `game.js` + sprites; Godot Web: wasm + pck; Windows: exe)
   - memory after 60 seconds
   - time from a key event to the first sim state change it causes
3. `compare/screens.mjs`: captures every screen from both builds and joins each pair into one side-by-side image under `docs/compare/`.
4. `compare/code.mjs`: lines of code by layer (sim, presentation, tooling, tests), test counts and test run time for each repo.
5. `compare/report.mjs`: writes `docs/COMPARISON.md` with one table per topic, the screenshot pairs, the drift result, the balance numbers side by side, the two commit SHAs, and a list of what each build has that the other lacks. Each measurement runs 5 times and the report gives the median and the spread.
6. `docs/SCORECARD.md`: ten questions for a 10-minute play-test of each build (control response, readability at a glance, animation, effects, sound, menus, any bug seen), each scored 1 to 5 for both builds, with space for one sentence.

## Acceptance criteria
- [ ] `npm run compare` in this repo runs every measurement for both builds and writes `docs/COMPARISON.md` with no empty cells (verify: `tests/web/report.spec.mjs` parses the tables and fails on a blank or `NaN`)
- [ ] Both builds replay `compare/script.json` and end the stretch with a score within 6 points of each other (verify: the measure scripts record the score; the report test asserts it; an exact match is not expected because of the last-bit math differences)
- [ ] The report states the web commit, the Godot commit and the web commit in `data/SOURCE.json`, and warns in its first line if the last two differ (verify: report test with a deliberately stale `SOURCE.json`)
- [ ] `docs/compare/` holds one side-by-side image for each of the ten screens (verify: report test counts files and checks each is twice the width of a single capture)
- [ ] Repeating `npm run compare` gives frame-time medians within 15% of the first run (verify: run twice and compare; the story records both)
- [ ] The owner has filled in `docs/SCORECARD.md` for both builds (verify: manual; this is the one step that needs a person)

## Definition of done
- [ ] Tests pass in both repos
- [ ] CI green on main
- [ ] `docs/COMPARISON.md` and `docs/compare/*.png` committed
- [ ] The report is attached to the Tack epic
- [ ] Commit on main references the Tack story
