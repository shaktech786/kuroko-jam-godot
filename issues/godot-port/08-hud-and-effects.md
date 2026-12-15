# Story 8: HUD and effects built with engine features

## Goal
When done, a match shows the full HUD and every hit, dunk, block, steal and special lands with effects made from Godot's particles, shaders, tweens and camera, driven by sim events.

## Out of scope
- Sound (story 9).
- New effects for events the web game shows nothing for.
- Any change to the sim. Hit-stop stays a presentation pause, as in `main.js`.

## Context
Project: Jam Circuit, Godot build
Relevant files:
- `../kuroko-jam/src/render/fx.js` — `consumeEvents`, `updateFx`: event to effect mapping, hit-stop lengths, pool caps
- `../kuroko-jam/src/render/effects.js`, `features.js`, `overlays.js` — callout text, flash, dust, trails, auras, tip-off banner
- `../kuroko-jam/src/render/hud.js`, `scoreboard.js` — scoreboard, shot clock, turbo and special meters, controlled-player label
- `../kuroko-jam/src/render/hoops.js`, `crowd.js` — net ripple, rim rattle, crowd bounce
- `../kuroko-jam/tests/flow.test.mjs` — effect tests: pool caps, hit-stop on dunks and blocks, shake scaling
Stack: Godot 4.6, GDScript, GPUParticles2D or CPUParticles2D, CanvasItem shaders, Tween, GUT

## What to build
1. `game/hud/hud.tscn` on a `CanvasLayer`: team names, score, half clock, shot clock with a low-time warning, turbo meter, special meter, on-fire indicator, key hints.
2. `game/fx/fx_director.gd`: reads `state.events` after each sim step and triggers effects. One table maps event type to effect, mirroring `consumeEvents`.
3. Effects, each using the engine feature that fits:
   - dust on sprint start and landed shove, sparks on steals and blocks: particles (`CPUParticles2D` if the Web export's compatibility renderer needs it)
   - speed trail on turbo and special auras: a shader on the player sprite
   - score, block, steal and special callouts: `Label` with a `Tween`
   - white flash and hit-stop on dunks, blocks and specials; camera shake scaled by event: `Camera2D` offset
   - net ripple, rim rattle, crowd bounce: `Tween` or `AnimationPlayer`
   - on-fire: flame particles on the ball and holder
4. Pool or cap every effect so a long match cannot grow the node count.
5. A reduced-motion flag (project setting) that disables shake and flash; the web game has no such setting, so list it in the comparison report as a Godot-only extra.

## Acceptance criteria
- [ ] Every sim event type that has an effect in `fx.js` triggers its Godot effect, and no event type is silently ignored (verify: `tests/scene/test_fx_map.gd` feeds one event of each type and asserts the effect node activated; an unmapped type fails the test)
- [ ] Dunks, blocks and specials pause sim stepping for the same number of frames as the web game; a jump-shot three does not (verify: `tests/scene/test_hit_stop.gd`)
- [ ] After a 240-second match at 20x speed the scene's node count is within 10 of its count at tip-off (verify: `tests/scene/test_fx_pool.gd`)
- [ ] The HUD shows the sim's score, clocks and meters on the same frame they change (verify: `tests/scene/test_hud.gd`)
- [ ] With the Web-compatible renderer, median frame time during a 20-second effect-heavy scripted sequence stays under 8 ms in a windowed run on this machine (verify: `tools/capture.gd --bench fx`, number recorded in the Tack story)

## Definition of done
- [ ] No GDScript or shader warnings
- [ ] Tests pass headless
- [ ] CI green on main
- [ ] A short capture of a dunk, a block and a special is attached to the Tack story
- [ ] Commit on main references the Tack story
