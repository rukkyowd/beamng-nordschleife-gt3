# Garage camera pass — implementation plan

Status: T1–T5 implemented (2026-12-05); in-game checklist items 1–7 verified (item 3 measured
live), item 8 verified in the harness only — the in-game Driver HUD and in-game 720p remain.
Design: [`docs/superpowers/specs/2026-12-05-garage-camera-pass-design.md`](../../superpowers/specs/2026-12-05-garage-camera-pass-design.md)
Owner: one builder, tasks in order. T1 is independent; T2–T3 build the shots, T4 exposes them,
T5 captures the final shape.

## Why

The garage camera buttons disappear when they are needed most, a click during an apply is
silently dropped, "Trackside" is really a chase cam, motion snaps, and a followed car cannot be
released. This plan fixes the camera state machine first, then the shots, then the controls.

## Non-goals

- No showroom props, stands, jacks, lighting or level changes.
- No setup/preset/session-flow changes, no racecraft or timing changes.
- No new runtime dependencies; no jsdom.
- No change to `GT3RaceState` v4.

## Shared contracts

- Camera modes: `pit`, `trackside`, `chase`, `gantry`, `drone`, `frame`. `pit` is stock `orbit`
  and is the neutral view; it releases the follow target.
- `cameraModes` (intent whitelist) and the `setCameraMode` mode guard must list the same modes.
- `session.pendingCamera` holds at most one camera click made while `waiting`; the last click
  wins and it is seated once the apply finishes. Cleared when the garage is left.
- Follow target: a car id, the player's own id (`Me`), or `nil` (automatic). API:
  `followCar(token, id|nil)`, `followNext(token)`, `followLeader(token)`. Choosing a target from
  the pit box opens `trackside`; it never forces `chase`.
- `GT3SessionFlow` keeps its 4 Hz cadence; `followCar` already travels in the payload.
  `cameraAngle` is added in T4, not before.
- Garage controls stay inside the guarded regions in `tools/layout_check.py`
  (`camera/preview` `(1540, 20, 1900, 400)` in design pixels).

## Tasks

### T1 — Lua camera state machine (implemented 2026-12-05)

Files: `lua/ge/extensions/gt3SessionFlow.lua`,
`tools/test_gt3_session_flow.py`, `tools/test_gt3_session_intent.py`.

- `frame` added to `cameraModes` and to the `setCameraMode` guard, with one fixed showcase angle
  (front three-quarter) so the mode is not a silent orbit. The warned-about fallback is avoided:
  the mode is real from the first commit; T3 adds the remaining angles.
- `M.setCamera` queues a click made during `waiting` in `session.pendingCamera`, seats it in the
  garage update once the apply finishes, and validates against `cameraModes`.
- `setCameraMode('pit')` clears `followCar`; `stop()` and `stage()` clear pending state.
- `M.followCar` accepts `nil` (clear), the player's id (`Me`) and any field car, sets the target
  without changing the shot, and opens `trackside` when called from the pit box.
- `M.followNext` cycles the field, skipping the player, wrapping. `M.followLeader` picks the car
  furthest along the surveyed lap from `startStation`, chosen when pressed.
- Tests: pending camera (last click wins, seated after the apply), `frame` placement, row/Me/Next/
  nil/pit target behaviour, leader selection; intent whitelist round-trips `frame`.

Acceptance: `python tools/test_gt3_session_flow.py` and
`python tools/test_gt3_session_intent.py` pass; `python tools/run_checks.py` stays green.

### T2 — Trackside station camera (implemented 2026-12-05)

Files: `lua/ge/extensions/gt3SessionFlow.lua`, `tools/test_gt3_session_flow.py`.

- The camera stands at a surveyed station 60 m ahead of the followed car (20 m when the car is
  parked), 9 m off the road centre and 3.2 m up, on the outside of the bend (centre-drift test
  over ±12 m) or the wider shoulder on straights. The station frame's `left`/`up` are normalised
  before use: the survey does not guarantee unit vectors, and on a banked section they are not
  orthogonal.
- The station holds while the car approaches and passes; once the car is 120 m past it, the
  camera cuts to a new station ahead and drops the smoothing seed so the cut is a cut. Occlusion
  pull-in reuses `castRay`; `chase` keeps the moving 8 m shot.
- Tidied from T1: `frame` always frames the player's car, whatever target the trackside shot had;
  station state resets on every mode change and on `stop`.
- Tests: 9 m lateral offset, 3.2 m height along the road normal (bank-aware), focus on the car,
  near station for a parked car, position unchanged within a station, and a handoff once the car
  is 130 m past.

Checked in game (2026-12-05, live Nordschleife session, all 104 stations sampled): the
camera always stands 2.5–3.5 m above the ground where it lands, but the sightline from
the car 60 m back was blocked on 144 of 207 samples — crests and roadside trees — so the
occlusion pull-in dragged the camera onto the road and the station was never seen. The
station now steps back to 45, 30 or 20 m until the sightline is clear (chosen once, at the
cut, so it cannot flicker), and keeps the 9 m / 3.2 m shoulder pose. Fixed from the same
session: `stage()` put the orbit camera back but left `camera = 'trackside'`, so the
payload claimed a shot that was not running and the next click on it was swallowed.

Re-checked in a live solo garage session (2026-12-05, screenshots): the pit box is off the
surveyed line, and the old fallback for "no station" put the camera in the garage roof, where
the occlusion ray pulled it to 4 m and framed the windscreen from above. The garage now uses a
low pit-wall three-quarter (6.5 m back, 4 m to the side, 2.2 m up, aimed at the car). Station
sampling with the shipped `pickStation` over 208 points: 60 m at 180, 45 m at 10, 30 m at 12,
20 m at 6. The 20 m station is a full shoulder shot with the car on the road ahead, not a
chase, so the ladder is unchanged. Known limit: foliage is not collidable, so a ray-clear
station can still stand inside trees on some of the lap (seen at two of five sampled spots).

Acceptance: flow test passes; in-game checklist items 2 and 3.

### T3 — Motion (implemented 2026-12-05)

Files: `lua/ge/extensions/gt3SessionFlow.lua`.

- Smoothed aim point as well as position, frame-rate independent (`1 - exp(-dt * k)`); rotation
  derived from the aim.
- Mode switch eases over ~0.5 s, seeded from `core_camera.getPosition` / `getRotation` when the
  build exposes them, with a documented hard-cut fallback.
- Chase pull-back with speed (8 m at rest to ~14 m), no FOV change unless the build allows it.
- Tests: aim smoothing is monotonic and settles; a switch does not teleport the first frame
  further than the seeded blend allows.

Implemented: `ease()` uses `1 - exp(-dt * k)` (rate 6 for position, 10 for the aim, 12 for
chase), so the curve is the same at 4 Hz and at 120 Hz — the old `dt * 5` was already 1 at
4 Hz, which is why the shot snapped. A mode switch seeds `cameraPosition` from
`core_camera.getPosition` and lets the first station pick keep the seed (`cameraSeed`); a
later station hand-off still drops it, so a cut stays a cut. Chase runs 8 m at rest and
`min(14, 8 + speed * 0.12)` with speed. The aim is eased separately from the position, so a
pan no longer steps four times a second.

Acceptance: flow test passes; in-game checklist item 3.

### T4 — Garage UI and the remaining framing angles (implemented 2026-12-05)

Files: `ui/modules/apps/GT3RaceEvents/app.html`, `app.js`, `session.css`,
`lua/ge/extensions/gt3SessionFlow.lua`, `tools/test_gt3_garage.js` (new).

- Rail renders whenever a garage payload exists; `pit` and `frame` enabled before `ready`, the
  rest disabled with a reason. Compact rail in fullscreen preview, auto-dim after ~4 s.
- Target controls (`Me`, `Leader`, `Next`) and an angle control shown only in `frame`.
- Angles 2–4 (rear three-quarter, rear wing, front wheel), `cameraAngle` in the payload.
- New `tools/test_gt3_garage.js` (dependency-free, `vm`-mounted like `test_gt3_hud.js`): payload
  drives `garageCamera`, camera and target clicks emit the expected engine calls, preview toggle
  does not re-send the camera, diagnostics dump emits `dumpLog`.

Re-checked in game (2026-12-05): `session.css` was being served from the UI cache — its
`?v=` stamp never changed, so every CSS edit since was invisible in game. The stamp is now dated
and must be bumped whenever `session.css` changes. The compact rail was one row of 40 px
buttons; it is now 336 px of six 50 px buttons (one row), readable at 10.5 px. The `Wing` angle
was cut off at the rear bumper and showed mostly garage roof: it now stands 6.2 m behind, 0.5 m
to the side and 1.55 m up (roof height), so the whole tail and wing sit in frame. The `Wheel`
angle needed no change. The rolling-start reveal was still the old 11 m trailing fallback; it is
now the station camera on the player's car (measured in game: 13 m as the car draws level, hold
to 57 m past, then a cut to the next station).

Shipped: the rail renders for the whole `GARAGE_WARMUP` phase (pit and detail enabled before
`ready`, the other four disabled with a reason), adds `Me` / `Leader` / `Next` in trackside and
chase, and the four-angle control only in `frame`; fullscreen preview swaps it for a compact
six-button strip and it dims after 4 s idle. Engine side: `cameraAngle` in the payload,
`M.setCameraAngle`, the four shots, and `M.setCamera` accepting pit/frame before `ready`.
Verified in game on the solo garage (screenshots): Detail renders the front three-quarter and
the angle row, RQ switches to the rear quarter, Trackside shows the target chips.

In-game checklist re-check (2026-12-05, 6-car grid): Gantry, AI chase and Drone each engage
(`active` = free / free / chaseDrone) with `cameraMisses` 0 and no `cameraFault`; the chips work
(Me -> player id, Leader -> an AI further along the lap, Next cycles the two AI cars and skips the
player, Pit box clears the target). A camera click while "Applying setup..." is up is queued
(`pendingCamera` set) instead of dropped, and a garage setup reload now seats it: `applySetupReload`
publishes `waiting` with `garageReload`, holds the click until the car respawns, seats it on
`onVehicleSpawned`, and on the six-second timeout logs a `W` and seats it anyway (the car exists).
A garage reload no longer raises `startCover`, and `stage()` / `stop()` clear the reload fields.
Covered by `tools/test_gt3_session_flow.py`.

Item 3 measured in game with AI chase following a lapping car: 94-97 km/h held 13.1 m from the
car, 119-120 km/h held 14.4 m, flat within 0.3 m at constant speed (no jitter in the pan). Item 8
verified in the harness at 1280x720 (`?h=720`): all six rail chips sit inside the rail, the card
footer is sticky so "Begin rolling start" stays above the fold, and `toggleDriverProfile` flips
the label to "Driver HUD" with the rail still rendering. Still open: the same Driver HUD and
720p checks in game (the game resolution is the user's to change).

Acceptance: `node tools/test_gt3_garage.js` and `python tools/run_checks.py` (now 80 checks with
the UI stamp guard; README corrected from 74); in-game checklist items 1, 4–7.

### T5 — Harness fixture and docs (implemented 2026-12-05)

Files: `docs/mockups/apps_harness/garage.html`, `garage-demo.js`, `docs/UI.md`, `README.md`.

- `GT3SessionFlow` fixture page with `?preview=1`, `?notready=1`, `?frame=1`.
- `docs/UI.md`: camera table from three modes to six; garage section covers the rail, targets,
  framing angles and the pending-camera behaviour.

Shipped: `garage.html` feeds `GT3SessionFlow` at 4 Hz from `garage-demo.js`, with a small
`GT3RaceState` feed so the app's HUD stage does not sit on "awaiting race feed". The demo parses
the rail's `engineLua` calls back into its own state, so the six modes, target chips, framing
angles and preview strip all drive from clicks. Flags: `?notready=1`, `?frame=1`,
`?trackside=1`, `?preview=1`, `?h=720`. Checked in the browser at 1920x1080: the card renders the full
setup, P1-P6 grid and start button; `?frame=1` selects Detail and Wing; `?notready=1` leaves
only Pit and Detail enabled with "available once the car is ready" on the rest; `?preview=1`
hides the card and shows the 336 px compact strip, and a click on Track reaches the (fake)
engine and comes back pressed.

Also `tools/check_ui_stamps.py` (a run_checks guard): the `?v=` stamp in app.html must equal the
digest of the stylesheet it versions, so a CSS edit without a stamp bump fails the gate.

Acceptance: page renders the garage in a browser; no CI change for the page itself (needs a
browser). The stamp guard is a CI check.

## Verification matrix

| Layer | Command / action |
| --- | --- |
| Camera state machine | `python tools/test_gt3_session_flow.py` |
| Intent whitelist | `python tools/test_gt3_session_intent.py` |
| Garage JS handlers | `node tools/test_gt3_garage.js` (T4) |
| Whole suite | `python tools/run_checks.py` |
| Placement, occlusion, feel | in-game checklist in the design doc |

## Risks

- Free-camera engagement differs between builds; the existing `cameraMisses` / `cameraFault`
  retry stays the authority and a failure is logged, never silent.
- Station choice can land in scenery on the Nordschleife; the occlusion pull-in and the
  outside-of-corner rule are the mitigations, verified in game.
- The UI rail must not leave the guarded regions, or `layout_check.py` stops protecting it.
