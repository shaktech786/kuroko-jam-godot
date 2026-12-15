# Research: build Jam Circuit in Godot to compare against the HTML game

Date: 2026-12-14. Web game at `shaktech786/kuroko-jam` commit `c6b49f8`. This repo at `ef96873`.

## The two repos today

| | Web game (`../kuroko-jam`) | This repo (the June prototype) |
|---|---|---|
| Size | 4,567 lines of JS in `src/` | 2,604 lines of GDScript, 7 scripts, 3 scenes |
| History | 30+ commits, last on 2026-12-14 | 7 commits, last on 2026-06-18 |
| Tests | 145 unit, 31 browser | none |
| CI | none | none |
| Cast | 12 original players, 6 teams | old roster taken from a published series |
| Rules | contestable shots, turbo, shove, specials, EV-based AI, 3 difficulties | its own design: alley-oops, overtime (up to 5), 4 CPU difficulties, comeback rubber-banding, pass interception, heat streaks |
| Art | 12 sprite sheets, 720x720, 3x3 cells | 2 generated placeholder sheets (8 frames of 48x64), one per team |
| Court | flat, 880x440 | perspective (2.5D) |
| Engine | none; Canvas 2D, esbuild bundle | Godot 4.6 project file, GL Compatibility |

The June prototype is a different game from the web game: different rules, different AI, different court projection, different cast. Its logic lives inside nodes (`Game.gd` is 1,295 lines; `Player.gd` reads `Input` and uses `randf`), so it cannot be stepped headless or compared with the JS sim. Its `Characters.gd`, project name and description name a published series and an existing game, which the web game no longer does.

A comparison only answers the engine question if both builds play by the same rules, so this plan rebuilds the game here from the web game's sim. The prototype is not thrown away: story 1 tags it as `prototype-2026-06` before replacing it, and the comparison report lists its ideas the web game lacks (alley-oops, overtime, control switching to the pass catcher) as candidates for later.

The Input Map in `project.godot` is reusable but lacks gamepad bindings, shove, pause, mute, volume and fullscreen.

## Relevant files in the web game

- `src/sim/**` (2,300 lines): the whole game as a pure, deterministic step function. `step(state, input, dt)` mutates `state` and fills `state.events`. No DOM, no audio, no `Math.random`.
- `src/sim/rng.js`: mulberry32. Uses `>>>` and `Math.imul`, so the port needs explicit 32-bit masking.
- `src/sim/tuning.js` (229 lines): every tunable number, including the three difficulty profiles.
- `src/sim/roster.js`: `TEAMS`, `CHARS`, `SPECIAL_LABELS`. Each player has 33 stat points.
- `src/sim/ai/` (5 files, 457 lines): defense, evaluate, offense, perception, steer.
- `src/sim/constants.js`: court 880x440 inside a 960x540 screen, hoops at x=70 and x=890, `STEP = 1/60`.
- `src/main.js`: fixed 60 Hz loop with an accumulator, hit-stop, blur pause, and the test hook `window.__jam = { state, renderStats, speed, frameMs }`.
- `src/render/**` (1,800 lines): Canvas 2D drawing. `sprites.js` holds the frame-selection rules; `fx.js` turns sim events into effects; `style.js` holds colours and type sizes; `controlsData.js` holds the controls table.
- `src/input.js`: keyboard plus Gamepad API, with three button maps (play, menu, paused).
- `src/audio.js`: every sound is synthesised with WebAudio. There are no audio files.
- `sprites/<id>.png`: 12 sheets. Format constants in `tools/sheet-format.mjs`: 720x720 RGBA, 3x3 cells of 240x240, frames in order idle, run1, run2, run3, run4, jump, shoot, dunk, stunned; anchor x=120; baseline 4 px above the cell bottom.
- `tools/sim-match.mjs`, `tools/balance.mjs`, `tools/bots.mjs`: headless match runner, the 38 balance targets and the four exploit bots.
- `docs/DESIGN.md`: rules, shot model, specials, controls table, AI, difficulty, balance report.
- `tests/*.test.mjs`, `tests/e2e/*.spec.mjs`: the behaviours the Godot build has to reproduce.

## Sim events the presentation layer consumes

`assist, backboard, block, bounce, fire, horn, music, particle, pass, possession, rebound, rimHit, score, shot, shotClockTick, shotClockViolation, shove, special, steal, stealMiss, turnover`

## Key constraints

1. **Numbers.** GDScript `float` is 64-bit, the same as a JS number. `Vector2` is 32-bit in standard Godot builds. The sim must use scalar floats for positions and velocities or it will drift from the JS sim on step one.
2. **Transcendental functions.** The sim calls `sin`, `cos`, `atan2`, `hypot` and `sqrt`. `sqrt` is exact everywhere; the others can differ in the last bit between V8 and the C library Godot links. A whole-match trace compared bit for bit will therefore diverge. Parity has to be checked one step at a time with a tolerance, and over many matches with statistics.
3. **Hidden state.** `createRng` keeps its counter in a closure. To snapshot and restore a match the counter has to be readable and settable. Any per-player AI memory has to be inside `state` for the same reason.
4. **Speed.** GDScript is much slower than V8. The web balance report runs 3,000 matches; the Godot run will need a smaller sample and wider bands, as `tests/balance.test.mjs` already does.
5. **Headless Godot has no renderer.** `--headless` uses a dummy display driver, so logic tests run there but screenshots and frame timings need a real window (or xvfb on Linux CI).
6. **Godot is not installed on this machine.** No `godot` on PATH, nothing in `Program Files`, winget or scoop.
7. **Versions.** Latest stable found is Godot 4.6.2; 4.7 is in development. The prototype's project file already targets 4.6, so it was built on another machine. GUT 9.x targets 4.6. GdUnit4 refuses headless runs unless `--ignoreHeadlessMode` is passed. C# web export support in 4.6 was not verified, and GDScript avoids the question.
8. **Original content only.** The standing rule from the web game applies: no file names an existing character, series, studio, team, game or brand.

## What carries over unchanged

- The 12 sprite sheets, the art bible, `docs/DESIGN.md`.
- Every number in `tuning.js`, `constants.js` and `roster.js`, exported as JSON.
- The balance targets and the bots' logic.
- The synthesised sounds, if rendered to WAV once.

## Suggested approach

Port the sim line for line into node-free GDScript classes and prove it matches the JS sim with fixtures exported from the web repo: RNG sequences, then single-step state snapshots, then balance statistics. Build the presentation with Godot's own tools (AnimatedSprite2D, Control and Theme, particles, shaders, audio buses, Input Map) so the comparison measures what the engine adds. Finish with a harness that runs the same scripted match in both builds and writes one comparison report.

## Sources

- https://godotengine.org/article/maintenance-release-godot-4-6-2/
- https://github.com/bitwes/Gut
- https://github.com/MikeSchulze/gdUnit4
