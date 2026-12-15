# Story 10: Windows and Web exports, built in CI

## Goal
When done, every push to main produces a Windows build and a Web build of the Godot game, and the Web build passes a browser smoke test.

## Out of scope
- Publishing anywhere (itch.io, Steam, a public site). Builds are CI artifacts only.
- macOS, Linux desktop, mobile or console exports.
- Code signing.

## Context
Project: Jam Circuit, Godot build
Relevant files:
- `.gitignore` — already ignores `exports/` and `*.exe`
- `.github/workflows/test.yml` — from story 1; the export job joins it
- `../kuroko-jam/tests/e2e/smoke.spec.mjs`, `tests/e2e/helpers.mjs` — the shape of the browser smoke test
- `game/debug_hook.gd` — exposed to the page in Web builds so the browser test can read state
Stack: Godot 4.6 export templates, GitHub Actions, Playwright

## What to build
1. `export_presets.cfg` with two presets: `Windows Desktop` (x86_64, embedded pck) and `Web` (single-threaded so it runs without cross-origin isolation headers, which lets it be served from any static host).
2. `tools/export.sh`: runs both exports headless into `build/windows/` and `build/web/` and prints each output's size.
3. In Web builds, expose `state`, `speed` and frame-time stats to the page through `JavaScriptBridge` as `window.__jam`, the same shape the web game uses, so one Playwright helper can drive both.
4. `tests/web/smoke.spec.mjs` with a small `package.json`: serve `build/web/` on localhost, load it, wait for the title, start a match with key presses, assert the clock runs and no console errors appear.
5. CI: after tests, download the export templates for the pinned version, run `tools/export.sh`, run the browser smoke test, upload both builds as artifacts.

## Acceptance criteria
- [ ] `tools/export.sh` produces a Windows executable and a Web build from a clean checkout (verify: run it; both folders exist and the script prints sizes)
- [ ] The Windows build starts, reaches the title screen and exits cleanly when asked (verify: `tools/export.sh --smoke` launches it with a `--quit-after` argument and checks the exit code and log for errors)
- [ ] The Web build loads in headless Chromium from a plain static server, a match starts from key presses and the game clock decreases (verify: `tests/web/smoke.spec.mjs`)
- [ ] `window.__jam.state.phase` and `window.__jam.speed` work in the Web build (verify: same spec reads and sets them)
- [ ] CI uploads both builds on main and fails if either export or the smoke test fails (verify: `gh run view` shows the artifacts; break the main scene path on a branch to see it fail)

## Definition of done
- [ ] Tests pass headless
- [ ] CI green on main with both artifacts attached
- [ ] Build sizes recorded in the Tack story
- [ ] Commit on main references the Tack story
