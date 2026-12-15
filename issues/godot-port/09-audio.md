# Story 9: Sound that matches the web game

## Goal
When done, the Godot build plays the same sounds as the web game for every sim event and menu move, with mute, volume and pause behaving the same way.

## Out of scope
- New sounds, recorded music or voice.
- Re-synthesising the sounds in Godot. The samples come from the web synth so the comparison is not about sound design.

## Context
Project: Jam Circuit, both repos
Relevant files:
- `../kuroko-jam/src/audio.js` — every sound as a WebAudio graph; `handle(event)` maps events to sounds; `observe` makes menu move and select sounds and dribble ticks; mute, volume, pause, the music beat
- `../kuroko-jam/tests/audio.test.mjs` — behaviours to carry over
- `../kuroko-jam/tools/export-godot.mjs` — extended here to write the samples
Stack: Node 20+, Playwright (OfflineAudioContext in headless Chromium), Godot 4.6 audio buses, GUT

## What to build
1. In the web repo, refactor `audio.js` just enough that each sound can be rendered into any `BaseAudioContext`. Behaviour in the browser must not change.
2. `tools/export-audio.mjs`: in headless Chromium, render each sound with an `OfflineAudioContext` at 44.1 kHz and write 16-bit WAV files to `assets/audio/` in the Godot repo, plus `data/audio.json` mapping event types and menu actions to files and gains. Render the music beat as one loopable bar.
3. `game/audio/audio_director.gd`: reads `state.events` and `data/audio.json`; plays through a pool of `AudioStreamPlayer` nodes on `SFX`, `Music` and `UI` buses under `Master`. Menu move and select sounds follow the same cursor-change rule as `observe`.
4. Mute (M), volume down and up (- and =) in 10% steps with a toast, music stops when paused and on quit to menu. Volume and mute persist in `user://settings.cfg`.

## Acceptance criteria
- [ ] Every event type `audio.js` handles has an entry in `data/audio.json` and a WAV that exists, is non-silent and is under 3 seconds, except the loop (verify: `tests/unit/test_audio_data.gd`; the exporter fails on a missing sound)
- [ ] Feeding one event of each type starts the mapped stream on the right bus (verify: `tests/scene/test_audio_events.gd`)
- [ ] The beat plays only while a match wants it and sound is on, and stops when paused (verify: `tests/scene/test_music.gd`, ported from `audio.test.mjs`)
- [ ] Mute and volume change the Master bus, show a toast and survive a restart (verify: `tests/scene/test_audio_settings.gd` writes, reloads and reads the config)
- [ ] The web game's audio tests and browser tests still pass after the refactor (verify: `npm run check` in the web repo)

## Definition of done
- [ ] No GDScript warnings
- [ ] Tests pass headless in the Godot repo; `npm run check` passes in the web repo
- [ ] CI green on main
- [ ] Commits on main in both repos reference the Tack story
