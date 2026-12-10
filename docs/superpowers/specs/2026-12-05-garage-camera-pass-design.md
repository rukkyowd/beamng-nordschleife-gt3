# Garage camera pass — design

**Date:** 2026-12-05
**Status:** built (2026-12-09). The 720p and Driver HUD checks in the game are still open.

**Current build (2026-12-09):** `pit` is the wide rear three-quarter (6.5 m back, 4 m side, 2.2 m up); `frame` front three-quarter is 2.2 m forward, 2.4 m side, 1.35 m up (inside the shut 2.85 m door), rear three-quarter 4.5/3.4 at 1.5 m, rear wing 6.2/0.5 at 1.55 m, front wheel 0.8/2.0 at 0.7 m. The old `pit` = stock orbit and the +4.5/3.4 front numbers below are the design baseline, not the built shot.
**Scope:** shortlist items 1–4 plus 12a (authored framing angles), from the camera shortlist.
**Size:** a small-to-medium change. One Lua module, one UI app, one new test file, one new harness page.

---

## Intent

The garage is the only pre-race surface in the mod, and the cameras are how you look at the
car and the warming-up field before you commit to a run. Four things currently make that
worse than it should be:

1. The camera buttons disappear exactly when you want them. "Fullscreen preview" hides the
   rail (`ng-if="!previewOnly"`), the whole rail waits for `session.ready`, and
   `extensions.gt3SessionFlow.setCamera` returns silently while a start is applying. A click
   during "Applying setup…" does nothing and says nothing.
2. "Trackside" is not a trackside camera. It is an 11 m chase cam with a trackside label,
   while the genuinely static camera (Gantry) is locked to one start-line shot.
3. Motion snaps. Camera position is eased (`dt*5`) but the look-at rotation is recomputed
   from raw car heading every frame, so pans jitter, and every mode switch is a hard cut
   because `cameraPosition` is set to `nil`.
4. A followed car cannot be released. `followCar` is never cleared, and clicking a warm-up
   row forces `chase`, so one click owns the camera for the rest of the session.

12a adds the missing showcase layer: four authored, car-relative angles (front three-quarter,
rear three-quarter, rear wing, front wheel) so the car can be looked at properly instead of
only through the stock orbit camera.

**Why now:** these are the dead ends and the roughness you hit every single session. They are
cheap relative to the setup-loop items, and the camera state machine is entirely local — no
racecraft, timing or scoring code is touched.

---

## Goals

- Every camera click does something visible, or says why not. No silent no-ops.
- A real trackside shot: a surveyed, stationary camera at the track edge that pans across the
  followed car, with clean handoffs between stations.
- Motion that reads as broadcast: eased pans, deliberate cuts only where a cut is natural
  (station handoffs), speed-aware chase distance.
- A follow target that you can set, change and clear, and that does not steal itself back.
- Four framing angles that show the parts a setup changes (wing, tyre, stance).
- All of it visible and changeable from the garage without leaving the shot.

## Non-goals

- No showroom props, stands, jacks, lighting or level changes (12b stays parked).
- No change to setup apply semantics, presets, grid selection or driver mode.
- No new HUD payloads at frame rate; `GT3SessionFlow` stays at 4 Hz. One small field is added
  (`cameraAngle`), and the existing `followCar` is reused.
- No replacement of the stock orbit camera. `pit` remains stock `orbit`.
- No cockpit / driver-eye camera, no replay or spectator camera.
- No new runtime dependencies (tests stay dependency-free; no jsdom).

## Anti-goals

- A mode that silently leaves the previous camera active (the current failure mode).
- A control that sits outside the checked interaction regions, so another app can swallow it.
- Turning the garage UI into a rendering hot path (per-frame DOM work, 10 Hz rebroadcasts).
- Frame-rate-dependent smoothing or camera math that depends on the display frame rate.
- Tests that only assert "a function was called" while free-camera placement is wrong.

---

## Constraints

- Camera state lives in `lua/ge/extensions/gt3SessionFlow.lua`; the camera whitelist exists in
  two places (`cameraModes`, and the mode guard in `setCameraMode`) and must stay in step.
- The camera must be placed from the surveyed surface (`surface.project`,
  `surface.sampleAtStation`), not from the native AI path or waypoints.
- The free camera only moves through `core_camera.setPosRot`; the existing
  `switchFreeCamera()` retry + `cameraMisses` / `cameraFault` logic stays the authority on
  whether the free camera actually engaged.
- The UI must keep its controls inside the regions `tools/layout_check.py` guards:
  garage card `(40, 60, 540, 1040)`, camera/preview `(1540, 20, 1900, 400)` in design pixels.
  Staying inside the top-right column keeps the check valid as-is.
- `docs/UI.md` is the contract for camera modes and must be updated in the same change.

---

## Approaches considered

**A. Extend `gt3SessionFlow.lua` (chosen).** Add the station camera and framing angles to the
existing camera block, extend `updateTrackside` for the new shots, add pending-request and
target handling to `setCamera` / `followCar`. One file already owns session camera state,
intent persistence and free-camera engagement. Reuses `surface.*` and the occlusion raycast.
Cost: medium; the state machine is already exercised by `test_gt3_session_flow.py`.

**B. A separate `gt3GarageCameras.lua` director with a declarative shot list.** Cleaner
separation and easier to reuse for a future spectator/replay camera, but it needs a load hook,
duplicates player/surface lookups, and splits camera state across two modules for no second
consumer today. Rejected as more moving parts than the feature warrants; revisit if a replay
camera appears.

**C. Style the UI over stock BeamNG camera modes only.** Nearly free, but stock orbit is what
the garage already has, and it cannot provide a surveyed trackside station or authored
framing angles. It delivers neither item 2 nor 12a, so it does not meet the request.

---

## The design

### Mode set

| id | Label | Camera | Notes |
|---|---|---|---|
| `pit` | Pit box | stock `orbit` | unchanged; clears the follow target |
| `trackside` | Trackside | free camera at a surveyed station | new: stationary, pans across the followed car, cuts between stations |
| `chase` | AI chase | free camera behind the car | existing 8 m shot, now speed-aware |
| `gantry` | Gantry | free camera at the start line | unchanged, now documented |
| `drone` | Drone | `chaseDrone` (external mod) | unchanged |
| `frame` | Detail | free camera, four authored angles | new (12a) |

`cameraModes` gains `frame`. `setCameraMode`'s mode guard gains `frame` and keeps falling back
to `pit` for anything unknown.

### 1. Controls that persist

UI:

- The rail renders whenever a `GT3SessionFlow` payload exists in `GARAGE_WARMUP`, not only when
  `ready`. Before ready, `pit` and `frame` are enabled and the rest are disabled with a
  `title` naming the reason ("Available when the garage is ready") instead of being absent.
- In `previewOnly`, a compact single-row rail stays pinned in the same top-right column at
  reduced opacity. Any pointer move or key restores full opacity; it dims again after ~4 s.
  The clear-view shortcut stays the preview toggle.
- Buttons stay enabled during `session.waiting`; the click is queued, not dropped.

Lua:

- `M.setCamera` replaces the `waiting` early-return with a single `pendingCamera` slot (last
  click wins). It is applied when `waiting` clears, in the same place the session finishes an
  apply or stages the grid.
- The existing "same mode and no fault" no-op stays, so repeated clicks do not re-seat the
  camera.
- A refused mode still returns `false`; the UI already reflects `payload.camera`, so the
  pressed state cannot drift from the engine.

### 2. Trackside as a station camera

For the followed car:

```
carS   = surface.project(carPos).s
leads  = parked and {20, 14, 10} or {60, 45, 30, 20}   -- first that can see the car
s      = first (carS + lead) % lapLength whose castRay(focus, pos) is clear
frame  = surface.sampleAtStation(s)
side   = outside of the bend from the centre drift between s±12 (normalised);
         on straights, the wider shoulder from roadHigh / roadLow
up     = frame.up normalised                  -- the survey frame is not unit length
pos    = frame.center + side * 9 + up * 3.2
focus  = carPos + world up * 1.7
```

- Measured in game (2026-12-05): a 60 m chord is blocked on most of the lap — crests and
  roadside trees — and the occlusion pull-in then put the camera on the road. The station
  therefore steps back through the lead ladder until the sightline is clear, chosen once at
  the cut so the shot cannot flicker, and 9 m / 3.2 m is unchanged.
- Occlusion: `castRay(focus, pos)` and pull in 0.4 m on a hit, as `updateTrackside` does now.
  It is now a last resort: a blocked station steps back first.
- Handoff: the station is fixed while the car approaches and passes. Once the car is 120 m past
  it, the camera **cuts** to a fresh station 60 m ahead and drops its smoothing seed, so it never
  flies through the scenery. Panning inside a station is eased (item 3).
- `gantry` stays the start-line shot. `trackside` is the one that follows cars around the
  circuit during warm-up.

### 3. Motion

- Keep a smoothed position and a smoothed aim point. Ease both frame-rate independently, e.g.
  `k = 1 - exp(-dt * 6)` for the aim and `1 - exp(-dt * 4)` for the position. (Shipped: 10 for
  the aim, 6 for the position and 12 for chase, where a moving target would otherwise sit a
  frame-rate-dependent distance behind the car.)
- Rotation is derived from the smoothed aim and the station's up, never from raw heading.
- Mode switches ease over ~0.5 s: seed position and aim from the current free-camera pose when
  `core_camera.getPosition` / `getRotation` are available; if they are not, keep the last known
  seeded pose, and if there is none, cut. This fallback is checked in game, not assumed.
- Chase distance: `8 + clamp(kmh * 0.03, 0, 6)` metres, height `3 + kmh * 0.004`. Distance only;
  no FOV change unless the running build exposes one, in which case a small widening at speed
  is permitted. (Shipped: `min(14, 8 + speed * 0.12)` metres at 3 m height.)
- Station handoffs cut. Everything else eases.

### 4. Follow targets

- `followCar` is cleared when the mode becomes `pit`, when a session is entered, and when
  `followCar(id)` is called with `nil`.
- Row click in the warm-up feed sets the target but does **not** force a camera change; if the
  current mode is `pit`, switch to `trackside` (the natural "look at that car" shot).
- Three target controls beside the camera rail: `Me` (the player's car), `Leader` (the car
  furthest along the surveyed lap from `startStation`, wrap-aware, chosen when pressed), `Next`
  (cycle through `ids`, skipping the player, wrapping).
- On first entry into `trackside` with no target, keep today's behaviour: pick the fastest
  moving car, falling back to the player's car when the field is parked. Once a target is set,
  it is not stolen back.
- The followed row in the warm-up feed gets a pip so the current target is visible; `followCar`
  is already in the payload.

### 5. Authored framing angles (12a)

Car-relative shots from the player car's heading (`h`), side (`h × up`) and up:

| # | Shot | Camera offset | Focus |
|---|---|---|---|
| 1 | Front three-quarter | `+h*4.5 + side*3.4 + up*1.35` | `+h*0.4 + up*0.85` |
| 2 | Rear three-quarter | `-h*5.0 + side*3.4 + up*1.6` | `-h*0.8 + up*1.0` |
| 3 | Rear wing | `-h*2.4 + side*1.2 + up*1.45` | `-h*1.6 + up*1.05` |
| 4 | Front wheel | `+h*1.6 + side*1.9 + up*0.55` | `+h*1.1 + side*0.75 + up*0.42` |

- Occlusion clamp as trackside, so a shot cannot end up inside the pit wall or a parked car.
- A `Next angle` control appears in the rail only while `frame` is active; the current angle is
  published as `cameraAngle` (1–4). Number keys 1–4 are an optional extra, not required.
- Angle choice is session-local in v1 (not added to `gt3-session-intent.json`), so intent stays
  compatible and the diff stays small.
- `frame` requires only the player car object, which exists from `enter`, so it can be enabled
  before `ready` alongside `pit`.

---

## Payload additions

- `cameraAngle` (integer 1–4, present only in `frame`) — no other new field.
- `followCar` already exists in the session payload and is reused for the target pip.
- No change to `GT3RaceState` v4.

---

## Test impact

**`tools/test_gt3_session_flow.py`** (the main coverage — extend the existing camera block):

- Existing trackside assertions change from "position z between 4 and 8" to the station shot:
  camera is lateral to the car (|offset along the car's side axis| ≥ 6 m), height within
  2–5 m of the road, and the recorded rotation looks at the car (dot of the aim direction with
  the normalised focus-to-camera vector above ~0.9). The mock `setPosRot` must capture rotation.
- New: a camera click while `waiting` is stored and applied when the apply completes, and the
  last of two clicks wins.
- New: `pit` clears `followCar`; a row selection does not emit a camera change; `followCar(playerId)`
  clears; `Next` cycles and wraps; `Leader` picks the furthest-along car.
- New: `frame` places the camera within 6 m of the car, off the car's forward axis, for all four
  angles, and publishes `cameraAngle`.
- New: station handoff changes the station only past the 25 m hysteresis and does not move the
  camera within a station beyond the pan.
- Existing gantry and drone assertions stay.

**`tools/test_gt3_session_intent.py`:** `frame` is accepted by the whitelist, round-trips through
`settings/gt3-session-intent.json`, and an unknown mode still falls back to `pit`.

**`tools/test_gt3_garage.js`** (new, dependency-free, same `vm` mounting style as
`test_gt3_hud.js`): mount the `gt3RaceEvents` link function with a stub scope/element, feed
`GT3SessionFlow` payloads, and assert the JS side:

- payload `camera` drives `garageCamera`;
- `setGarageCamera('chase')` emits exactly one `extensions.gt3SessionFlow.setCamera(<token>,"chase")`;
- `togglePreview()` does not clear or re-send the camera;
- a warm-up row click emits `followCar` and no `setCamera`;
- `frame` payload exposes the angle state;
- the diagnostics drawer's new dump action emits `extensions.gt3SessionFlow.dumpLog()`.

That test cannot see rendered `ng-if` visibility (the link function runs without template
compilation) and must not pretend to. Template-level behaviour is covered by the harness page
and the in-game checklist below.

**`tools/run_checks.py`:** include the new JS test. The suite currently reports 78 checks; the
new test makes 79, and README/`docs/UI.md` (both still say 74) must be corrected in the same
change.

**`tools/layout_check.py`:** unchanged if the rail stays in the top-right column. If any new
control (target chips, angle control) is placed outside `(1540, 20, 1900, 400)`, the region must
be extended in the same change or the click-through guard will not protect it.

**No new dependency.** The garage DOM is not unit-tested with jsdom; adding it would be the
first runtime dev dependency in a deliberately dependency-free toolchain.

---

## Harness impact

`docs/mockups/apps_harness/` renders the real app files but only ever broadcasts `GT3RaceState`.
`demo.js` has no `GT3SessionFlow` fixture, which is why none of the garage has ever been
viewable outside the game.

Add:

- `docs/mockups/apps_harness/garage.html` — mounts `gt3-race-events` on the 1920x1080 stage with
  the same stubs as `events.html`.
- `docs/mockups/apps_harness/garage-demo.js` — a scripted `GT3SessionFlow` feed: `GARAGE_WARMUP`,
  nine cars with mixed `moving`/`slow`/`stopped`, `ready`, `setup`, `field`, `intent`,
  `lastRun`, `fuelRate`. Query flags: `?preview=1` starts in fullscreen preview, `?notready=1`
  starts before `ready`, `?frame=1` starts in `frame` with angle 3.
- `docs/UI.md` preview-harness section: the new URL, and the camera table rewritten from three
  modes to six (Gantry, AI chase and Detail are currently undocumented).

The page is a development fixture, not a CI check: the harness is served by
`tools/ui/serve-harness.js` and needs a browser, so `run_checks.py` does not cover it. Its value
is that items 1, 4 and 12a can be iterated and screenshotted without loading the mission.

---

## In-game verification (required; the offline checks cannot see placement)

1. Garage opens; each of the six modes engages without `cameraFault` and without a silent no-op.
2. Trackside: camera sits off the road on the outside, car stays framed, no clipping through
   barriers or terrain, handoff is a clean cut, no oscillation at the boundary.
3. Chase: pull-back with speed, no jitter in the pan.
4. Detail: four angles, no clipping into the pit wall or neighbouring cars; wing and front
   wheel are legible.
5. Preview mode: compact rail visible, dims and restores, and exiting preview restores the full rail.
6. Click a camera while "Applying setup…" is showing: it applies after the apply, and the pressed
   state matches the payload.
7. Follow: row click, Me, Next, Leader; Pit box releases the target; no sticky follow afterwards.
8. The 720p compact layout and the Driver HUD profile still show the rail; `layout_check` green.

---

## Work order

1. Lua state machine + tests: `frame` in the whitelist, pending camera, follow targets, clearing.
   Shippable alone (fixes item 1's Lua half and item 4). Ships one fixed showcase angle so the
   mode is real; the angle set and its control arrive in step 3.
2. Station camera + motion, with the updated flow tests. (Items 2–3.)
3. UI: rail visibility, preview rail, target chips, angle control. (Item 1's UI half, 12a control.)
4. Harness fixture + docs. Last, so it captures the final shape.

## Calls I made

- `frame` / "Detail" as the new mode id and label; session-local angle, not persisted.
- Rail stays in the top-right column, so the layout guard needs no change.
- One pending camera slot, last click wins.
- Station handoffs cut; everything else eases.
- Target selection sticks; the "fastest car" auto-pick only applies while no target is set.
- Chase distance changes with speed, FOV only if the build allows it.
- No jsdom; template-level checks stay manual.

## What is left to the builder

Exact constants (station lead, lateral, height, hysteresis, easing time constants), the four
framing offsets, the compact-rail dim delay, the labels of the target chips, and whether
`core_camera.getPosition` / `getRotation` exist in the running build (with the documented
hard-cut fallback if not).
