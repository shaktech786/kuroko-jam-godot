# Story 7: Every screen, from title to game over

## Goal
When done, a player can go from the title screen through difficulty and team select, play a match, pause, read the controls, reach halftime and the game-over box score, and return to the menu, all with keyboard or gamepad.

## Out of scope
- In-match HUD and effects (story 8).
- Sound (story 9).
- Mouse or touch navigation.
- A settings screen. The web game has none.

## Context
Project: Jam Circuit, Godot build
Relevant files:
- `../kuroko-jam/src/render/screens.js` — boot, menu, difficulty, team select with stat bars and special text, controls table
- `../kuroko-jam/src/render/endScreens.js` — halftime, game over with box score and player of the game, pause menu
- `../kuroko-jam/src/render/controlsData.js` — exported as `data/controls.json`
- `../kuroko-jam/src/render/style.js`, `ui.js`, `contrast.js` — colours, type scale, panel shapes, contrast rule
- `../kuroko-jam/src/render/index.js` — which screen draws for which phase, including pause over any match phase
- `../kuroko-jam/tests/flow.test.mjs`, `tests/contrast.test.mjs`, `tests/layout.test.mjs`, `tests/e2e/polish.spec.mjs` — behaviours to carry over
Stack: Godot 4.6, GDScript, Control nodes, Theme, GUT

## What to build
1. `assets/theme.tres`: one Theme with the colours and type sizes from `style.js`. No colour or font size is set on an individual node.
2. One scene per screen under `game/screens/`: `title`, `menu`, `controls`, `difficulty`, `team_select`, `controls_countdown`, `halftime`, `game_over`, `pause`. Built from containers so they survive a resize.
3. `game/screens/screen_router.gd`: shows the scene for `state.phase`, with `pause` and its controls view layered over any match phase. The sim stays the source of truth for cursors and selection; screens only read state.
4. Team select shows both players per team from their sprites, a bar per stat and the special's name and one-line description.
5. Game over shows the box score, player of the game and three choices. The controls screen switches its first column between keyboard and gamepad labels when a pad is connected.
6. Window behaviour: resizable, keeps 16:9 with letterboxing, fullscreen toggle on F.

## Acceptance criteria
- [ ] An automated run goes title, menu, difficulty, team select, match, pause, pause controls, back, resume, halftime, game over, menu with no errors, using only key events (verify: `tests/scene/test_full_flow.gd` with the debug speed hook)
- [ ] The same run passes using only simulated gamepad events (verify: second case in the same test)
- [ ] Every phase in the sim maps to exactly one visible screen, and pause overlays every match phase (verify: `tests/scene/test_router.gd` iterates the phase list)
- [ ] The controls screen rows equal `data/controls.json`, and equal the pause controls view (verify: `tests/scene/test_controls_screen.gd`)
- [ ] Every text node meets a 4.5:1 contrast ratio against its panel on every screen (verify: `tests/scene/test_contrast.gd`, same rule as `contrast.test.mjs`)
- [ ] At 1280x720, 1920x1080 and 800x600 no control overflows the viewport or overlaps a sibling (verify: `tests/scene/test_layout.gd`)

## Definition of done
- [ ] No GDScript warnings
- [ ] Tests pass headless
- [ ] CI green on main
- [ ] Screenshots of all nine screens are attached to the Tack story
- [ ] Commit on main references the Tack story
