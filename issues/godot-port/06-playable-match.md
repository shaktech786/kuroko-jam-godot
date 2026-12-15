# Story 6: A playable match with sprites, keyboard and gamepad

## Goal
When done, pressing Play in Godot starts a match on a drawn court with the 12 real sprite sheets, controllable by keyboard or gamepad, running the ported sim at a fixed 60 Hz.

## Out of scope
- Menus and end screens (story 7). This story boots straight into a match between two fixed teams, with a debug key to cycle teams.
- HUD beyond a plain score and clock label, effects, sound (stories 8 and 9).
- Matching the web game pixel for pixel. Layout and proportions match; the drawing uses Godot's tools.

## Context
Project: Jam Circuit, Godot build
Relevant files:
- `../kuroko-jam/src/main.js` — accumulator loop, `MAX_FRAME_SECONDS`, `MAX_STEPS_PER_FRAME`, hit-stop, blur pause, the `__jam` test hook
- `../kuroko-jam/src/input.js` — play, menu and paused button maps; Shift+J shove chord
- `../kuroko-jam/src/render/sprites.js` — `frameFor`: which of the 9 frames to show, run cycle at 11 fps, facing, scale
- `../kuroko-jam/tools/sheet-format.mjs` — cell size 240, anchor x=120, baseline 4 px, idle height 180
- `../kuroko-jam/src/render/court.js`, `hoops.js`, `ball.js`, `camera.js`, `crowd.js` — what is drawn and where
- `../kuroko-jam/src/render/style.js` — colours
- `assets/sprites/*.png` — the 12 sheets from story 2
Stack: Godot 4.6, GDScript, GUT

## What to build
1. `game/loop.gd`: steps the sim at exactly 1/60 from `_process` with an accumulator, the same frame clamp and step cap as `main.js`, and render interpolation between the last two sim states so motion is smooth on 120 and 144 Hz displays. Pauses on window focus loss.
2. `game/input/input_reader.gd`: turns Input Map actions into the sim's `{held, pressed}` dictionary for the play, menu and paused contexts. Handles the Shift+J chord and gamepad B for shove.
3. `tools/build_sprite_frames.gd`: an editor script that turns each sheet into a `SpriteFrames` resource with animations `idle`, `run` (4 frames, 11 fps), `jump`, `shoot`, `dunk`, `stunned`. Nearest-neighbour filtering off; mipmaps on for clean downscaling.
4. `game/players/player_view.tscn`: `AnimatedSprite2D` with offset set from the anchor and baseline, a shadow, a team-colour ring for the controlled player, and y-sorting. Frame choice ports `frameFor`.
5. `game/court/court.tscn`: floor, lines, three-point arcs, hoops with backboards and nets, crowd. Use `Polygon2D`, `Line2D` and a `TileMapLayer` or textures as fits; no per-frame `_draw` of static geometry.
6. `game/ball/ball_view.tscn`, `Camera2D` framing that never clips a tall jumper.
7. `game/debug_hook.gd` autoload exposing `state`, `speed` and `render_stats` (count of placeholder figures drawn), the equivalent of `window.__jam`.

## Acceptance criteria
- [ ] The sim advances exactly 60 steps per second of wall time at 60, 120 and 144 Hz display rates and at 30 fps (verify: `tests/scene/test_loop.gd` drives `_process` with fixed deltas and counts steps)
- [ ] Every one of the 12 players draws from its `SpriteFrames` in a match with zero placeholders (verify: `tests/scene/test_sprites.gd` plays each team 5 sim-seconds and asserts `render_stats.placeholders == 0`; prove it fails by removing one resource)
- [ ] Frame choice matches `frameFor` for a table of player states covering all 9 frames and both facings (verify: `tests/unit/test_frame_for.gd`, cases exported from the JS function)
- [ ] Keyboard and a simulated gamepad each produce every sim command, including the shove chord and pause (verify: `tests/scene/test_input.gd` using `Input.parse_input_event`)
- [ ] A scripted human scores a basket in a running scene with no errors logged (verify: `tests/scene/test_playable.gd`)
- [ ] Losing window focus pauses the match (verify: `tests/scene/test_focus.gd` sends `NOTIFICATION_APPLICATION_FOCUS_OUT`)

## Definition of done
- [ ] No GDScript warnings
- [ ] Tests pass headless
- [ ] CI green on main
- [ ] A screenshot of a live match is attached to the Tack story
- [ ] Commit on main references the Tack story
