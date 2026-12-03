# Continuous session — implementation plan

Status: ready to execute (2026-12-03)
Design: [`docs/superpowers/specs/2026-12-03-continuous-session-design.md`](../../superpowers/specs/2026-12-03-continuous-session-design.md)
Owner: one builder, tasks in order. T1–T3 are the spine; T4–T11 each depend on
the ones before.

## Why

The garage, the roll-up, the race and the finish are four separate experiences
that happen to share a mission. Every seam loses state: a missed gear costs the
whole session, a retry silently discards the setup you just built, and the finish
screen cannot tell you what to change. Meanwhile whether a human drives at all is
a compile-time constant, so the machine's capability on the day cannot be
accounted for.

This plan makes the session continuous and makes the driver a decision you take
in the box.

## Non-goals

- No player out-lap, no new HUD app, no racecraft or pace changes, no new
  telemetry, no new dependencies.
- No change to the all-AI exhibition behaviour that the calibration runs use.

## Shared contracts

Everything else in the plan is local to a task. These four are not.

### 1. The intent record — `settings/gt3-session-intent.json`

```json
{
  "version": 1,
  "setup": {"fuel": 40, "bias": 60, "tc": 7, "abs": 3,
            "frontPressure": 29, "rearPressure": 29, "wing": 8},
  "gridSlot": 10,
  "camera": "trackside",
  "driverMode": "human",
  "driverProfile": false,
  "lastRun": {
    "gridSlot": 10, "finishPos": 7, "bestLap": 468.412, "lastLap": 470.104,
    "sectors": [155.2, 162.9, 150.3], "fuelUsed": 14.6, "laps": 5, "at": 0
  },
  "updatedAt": 0
}
```

Rules:

- Written on every setup / slot / camera / driver / profile change, and at the
  finish. Read once in `enter()`.
- Every `setup` field is clamped to `setupLimits` on read; an out-of-range or
  non-numeric field is dropped, never applied. A missing or corrupt file behaves
  exactly like no file: the car's own config wins.
- `gridSlot` is clamped to `1..#ids` after the field is built.
- `camera` is a mode name the session already accepts (`pit`, `trackside`,
  `gantry`, `chase`, `drone`); anything else falls back to `pit`.
- Cleared only by an explicit **Reset session** action (T12 wires it into the
  diagnostics drawer, not into the normal flow). `resetSetup` is *not* a reset of
  the record's slot, camera or driver choice.

### 2. Payload additions — `GT3SessionFlow`

Optional fields; every app must tolerate their absence.

```lua
driverMode    -- 'ai' | 'human'  who owns the player's car right now
driverChoice  -- 'ai' | 'human'  what the garage control says
cameraRestore -- string          camera name recorded before the reveal
blockers      -- { {id, number, slot, reason} }  reason: gear|speed|lane|placement
field[].state -- 'moving' | 'slow' | 'stopped'
lastRun       -- the record's lastRun, or nil
intent        -- { gridSlot, camera, driverMode, driverProfile }
```

`GT3RaceState` gains nothing. The finish summary travels from `gt3RaceControl`
into the session flow, not into the broadcast payload.

### 3. New entry points

```lua
-- gt3SessionFlow
M.setDriverMode(token, mode)      -- 'ai' | 'human'
M.retryRollout(token)             -- in place, same token
M.recordRun(token, summary)       -- called by gt3RaceControl at the finish
M.leaveResult(token)              -- finish card dismissed -> back to the garage

-- gt3RaceControl
M.setDriverProfile(enabled)       -- mirrors setCompactLayout

-- mission script
C:returnToGarage(transData)       -- in place; falls back to a mission restart
```

### 4. Driver ownership

`script.lua` keeps one session-scoped stamp:

```lua
local ALL_AI_EXHIBITION = false      -- calibration / exhibition only
self.playerDriver = 'ai'             -- stamped at launch from the garage choice

function C:isAllAi()
  return ALL_AI_EXHIBITION or self.playerDriver == 'ai'
end
```

Ownership changes exactly twice: stamped at launch, flipped to `'human'` in
`greenFlag()` when the choice was human. Nothing else writes it.

## Tasks

### T1 — Intent record

Files: `lua/ge/extensions/gt3SessionFlow.lua`.

- `readIntent()` / `writeIntent()` over `settings/gt3-session-intent.json`, with
  `sanitiseSetup` applying `setupLimits`, and a `version` check.
- `enter()`: load the record, seed `self.changes` from its setup *before*
  `readSetup(player)` so the car's own config is the base and the record's values
  win, then apply `camera` (after `park`) and `gridSlot` (after `ids` is built).
- `changeSetup`, `selectGrid`, `setCameraMode` and the new T2/T9 setters call
  `writeIntent()`.
- `C:broadcast()` publishes `intent`.

Acceptance: garage → change three fields, slot and camera → finish → reopen →
identical setup, slot and camera. A record with `wing = 99` and `tc = "x"`
loads with the car's own values for both and no error.

Check: `tools/test_gt3_session_intent.py` (new) drives the real module with a
stubbed car and asserts read-merge, clamping and the round trip.

### T2 — Garage driver control

Files: `ui/modules/apps/GT3RaceEvents/app.html`, `session.css`,
`ui/modules/apps/GT3RaceEvents/app.js`, `lua/ge/extensions/gt3SessionFlow.lua`.

- Two-button group beside the camera group, same visual language as
  `garage-camera`: **You drive** / **AI drives**, `aria-pressed` on the active
  one, disabled while `session.waiting`.
- `scope.setGarageDriver(mode)` → `sendSession('setDriverMode', [mode])`.
- `M.setDriverMode` refuses outside `GARAGE_WARMUP`, while `waiting`, or once a
  start has been requested; otherwise sets `self.driverMode`, writes the record
  and broadcasts.
- `C:enter()` seeds `self.driverMode` from the record (default `'human'`).

Acceptance: the choice survives a finish/reopen and a mission restart; the next
start respects it; pressing it during a start does nothing.

Check: `tools/test_gt3_session_intent.py` covers persistence; the UI wiring is
`node --check` plus `tools/test_gt3_hud.js`-style scope assertions where cheap.

### T3 — Driver ownership and the `isAllAi` audit

Files: `gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/script.lua`,
`docs/STATE.md`.

- Replace `ALL_AI_MODE` with `ALL_AI_EXHIBITION` + `self.playerDriver` per the
  contract above. `C:setPlayerDriver(mode)` is the only writer.
- `greenFlag()` path: the session flow calls `script:setPlayerDriver('human')`
  only when `driverMode == 'human'`; otherwise nothing changes.
- Two modes must not diverge where it matters: with the human driving, the
  governor must not apply `govClearance`, `updateRacecraft` must return for the
  player, `onVehicleReset` must not touch the player, and `GT3RaceState` must
  publish `aiControlled = false` for the player.
- Record in `docs/STATE.md`: each of the eight `isAllAi()` sites (752, 817, 899,
  1169, 1369, 1752, 1954, 2671) classified as *exhibition* or *live ownership*,
  and why.

Acceptance: `ALL_AI_EXHIBITION = true` reproduces today's behaviour exactly;
`false` + human choice leaves the player's car untouched by the governor after
green. Manual driven run for the second half.

Check: `tools/test_gt3_driver_mode.py` (new) — drives `isAllAi()` across the four
combinations (exhibition on/off × choice ai/human) and asserts the transition
happens only at green; plus a guard that fails when the number of `isAllAi()`
call sites in `script.lua` changes, with the message "classify the new site in
docs/STATE.md".

### T4 — Atomic handoff

Files: `lua/ge/extensions/gt3SessionFlow.lua`.

- `greenFlag()` composes one `queueLuaCommand` for the player's car when the
  driver is human: stop the AI pace/geometry, restore the gearbox mode, release
  the parking brake and freeze, then clear the allowed input sources.
- Gearbox: read `controller.mainController.getGearboxMode()` under `pcall`
  *before* `prepareRolling` sets `realistic`; restore it at the handoff. If the
  getter is unavailable, leave `realistic` — never force `arcade` on a human.
- Camera: record `core_camera.getActiveCamName()` and whether the game camera
  was current when the reveal starts; restore by the matching mechanism
  (`setByName(0, name)` or `commands.setGameCamera()`). Publish as
  `cameraRestore`.
- With AI driving, keep today's command exactly (release + arcade gearbox).

Acceptance: the handoff command is queued only when `phase == 'RACING'` and the
driver is human; the AI path's command is unchanged byte for byte.

Check: `tools/test_gt3_handoff.py` (new) — real module, stubbed cars, asserts the
composed string contains all four transfers in order, that it is absent on the AI
choice, and that no other phase queues it.

### T5 — Reveal and camera handoff

Files: `lua/ge/extensions/gt3SessionFlow.lua`,
`ui/modules/apps/GT3RaceEvents/app.html`, `app.js`, `session.css`.

- The last lamp triggers the restore from T4; `startCover` must never cover the
  gantry (`STAGING_ROLLING`, `ROLLING_COUNTDOWN` only).
- Gantry status: `You have control` only when `driverMode == 'human'` and
  `green`; otherwise `AI driving`.
- The reveal cut uses the recorded camera, and `stop()` restores the same one
  instead of forcing `pit`.

Acceptance: lamps and pack visible for the whole countdown; the camera after the
cut is the one you had before the reveal; the status text matches `driverMode`.
Manual driven run.

### T6 — Blockers and the silent re-arm

Files: `lua/ge/extensions/gt3SessionFlow.lua`.

- Replace both anonymous errors with `self.blockers`, filled from `gearReady`,
  `wheelsReady` and the per-car speed sample. `reason` = `gear`, `speed`,
  `lane` or `placement`; `number` and `slot` from the roster and `self.slots`.
- Before publishing a blocker, re-arm each offender once per attempt: `hold` +
  gear 3 + formation pace. Only a second failure for the same car in the same
  attempt becomes a blocker. Track `self.rearmed[id]`.
- `error` stays only for genuine faults (route missing, camera fault); blockers
  are not errors.

Acceptance: one car fails gear → one silent re-arm → success. Same car fails
twice → blocker names it by number and slot. No mission restart is offered.

Check: `tools/test_gt3_handoff.py` grows these cases against the real module.

### T7 — Retry rollout in place

Files: `lua/ge/extensions/gt3SessionFlow.lua`,
`ui/modules/apps/GT3RaceEvents/app.html`.

- `C:stage()` additionally clears `self.prepared`, `self.settledFor`,
  `self.distanceToLine`, `self.rearmed` and `self.wheelsReady`.
- `M.retryRollout(token)`: clears `blockers`, `error`, then `stage()` and lets
  `update()` run `prepareRolling` again. Same token, same `changes`, same
  `gridSlot`, same camera.
- Gantry error card routes to `Retry rollout` when `blockers` is non-empty.

Acceptance: force a settle timeout, press Retry rollout, watch a second attempt
with the same setup and slot inside the same token. Manual driven run; the
`prepared` reset is offline-testable.

### T8 — Warm-up honesty and the Start gate

Files: `lua/ge/extensions/gt3SessionFlow.lua`,
`ui/modules/apps/GT3RaceEvents/app.js`.

- `field[].state` from the broadcast speed: `moving` > 60 km/h, `slow` 5–60,
  `stopped` < 5.
- Garage status: `AI warm-up · N moving, M stopped` instead of the two-state
  text; the car list shows the state.
- `Start Race` stays enabled whenever `ready` and not `waiting`. The readiness
  list explains what is still settling; it never disables the button.

Acceptance: with two cars stopped the race still starts and the list names them.

### T9 — Driver layout profile

Files: `settings/ui_apps/layouts/mission/aiRaceMissionDriver.uilayout.json`
(new), `lua/ge/extensions/gt3RaceControl.lua`, `tools/layout_check.py`,
`lua/ge/extensions/core/input/actions/` (the GT3 actions file).

- New layout: `gt3Timing` (top right), `gt3Relative` (right, under timing),
  `gt3Cluster` (bottom right), `gt3Draft` (above cluster), ticker bottom centre,
  crew chief above the ticker, damage bottom left, `gt3RaceEvents` **last**.
  No leaderboard, tower, track map, pilot or thermals.
- `DRIVER_LAYOUT_KEY = 'aiRaceMissionDriver'`; `layoutState.driver`;
  `desiredLayoutKey()` returns the driver key whenever `driverProfile` is true,
  and the compact key only refines the broadcast layout. `M.setDriverProfile`
  mirrors `setCompactLayout` and persists through the session flow.
- One input action toggles it. Add `gt3_hud_profile` to the existing GT3 actions
  file (or a new `gt3_hud.json` registered the same way); the toggle writes the
  intent record.
- `tools/layout_check.py`: add the new file to `LAYOUTS`; `OVERLAY` and the
  region checks stay as they are.

Acceptance: `layout_check.py` passes with the new entry; the toggle survives a
session restart; the broadcast layout still reflows at 720p.

### T10 — Results as the garage baseline

Files: `lua/ge/extensions/gt3RaceControl.lua`,
`lua/ge/extensions/gt3SessionFlow.lua`, `ui/modules/apps/GT3RaceEvents/app.js`,
`app.html`.

- `gt3RaceControl` builds the summary at the finish from the state it already has
  (`standings[]`: `pos`, `sectors`, `bestLap`, `lastLap`; plus the session's
  `fuelUsed` from `fuelAtLine`) and calls
  `extensions.gt3SessionFlow.recordRun(token, summary)`.
- `recordRun` stores it as `lastRun`, writes the record and broadcasts.
- Garage: a `last run` strip above the setup groups — `P10 → P7`, `best 7:48.412`,
  `sectors +0.4 / −0.2 / +1.1`, `fuel 14.6 L used · 14.5 L needed`. Sector deltas
  against the run's own best and the field best, both already available.
- Fuel field gains a requirement marker under the slider:
  `ceil(laps × fuelRate)` litres, using the persisted `fuelRate`.
- No per-field "last run" comparison — the strip carries the run, the existing
  `Loaded:` comparison keeps carrying the baseline.

Acceptance: finish, reopen: the strip shows the run, and Start Race reuses the
same setup with no dialog. Manual driven run for the numbers; offline for the
payload shape.

### T11 — In-place return to the garage

Files: `gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/script.lua`,
`lua/ge/extensions/gt3SessionFlow.lua`,
`ui/modules/apps/GT3RaceEvents/app.js`.

- `C:returnToGarage(transData)`: if the current session is `FINISHED`, drop it and
  `openGarage()`, `loadNodes()`, then `sessionFlow:enter(transData)`. No
  `startFromWithinMission`.
- Fallback: if `openGarage()` cannot produce a session (validation grid, no
  foreground mission, no graph), call `startFromWithinMission(mission,
  deepcopy(lastUserSettings), false)` — the record carries the setup back.
- `C:returnToGarage` is idempotent and guards against re-entry from both the
  12 s timer and a dismissal.
- `M.leaveResult(token)` is the dismissal path; the UI's `dismissFinish()` calls
  it before clearing the card. The 12 s timer lives in Lua (so it fires even when
  the overlay is hidden) and the two paths share the guard.
- `onFlowgraphStateStarted` keeps its current behaviour for `Fail Screen`
  (restart), and the finish path calls `returnToGarage` instead of leaving the
  session `FINISHED` forever.

Acceptance: cross the line, dismiss the card (or wait 12 s) → garage over the
parked grid, new token, run loaded as baseline, without a reload. Manual driven
run; the guard logic is offline-testable in the sequence test.

Check: `tools/test_gt3_flow_sequences.py` gains a finish → return case asserting
`openGarage` + `enter` are called once, the record survives, and a second call in
the same finish does nothing.

### T12 — Docs, guard rails and the reset action

Files: `docs/UI.md`, `docs/STATE.md`, `docs/TROUBLESHOOTING.md`,
`ui/modules/apps/GT3RaceEvents/app.js`, `tools/run_checks.py`.

- `docs/UI.md`: driver profile, payload additions, the garage driver control, the
  in-place return.
- `docs/STATE.md`: the `isAllAi()` classification, the record file, the new
  checks, and the known `test_gt3_player_identity.py` stub failure (unchanged).
- `docs/TROUBLESHOOTING.md`: blocker reasons, `Retry rollout` vs restart, the
  fallback path when the in-place return cannot run.
- **Reset session** in the diagnostics drawer clears the record and re-reads the
  car's config; it is the only thing that clears it.
- `tools/run_checks.py` picks up new `test_gt3_*.py` automatically; confirm the
  three new suites are discovered and green.

## Verification

Offline (must pass): `python tools/run_checks.py` — with the three new suites
discovered automatically — plus `tools/layout_check.py` including the new layout
and the four `node --check` app passes. Known tolerable failure:
`tools/test_gt3_player_identity.py`, whose slice stub predates this work.

Manual driven runs (cannot be verified offline, one each):

1. You drive: garage → start → handoff at the lamps → one lap → finish → garage
   with the run as the baseline.
2. AI drives: same flow, no handoff, `AI driving` cue, arcade gearbox.
3. Forced failure: hold one car's gear, confirm the silent re-arm, then the named
   blocker, then Retry rollout with the setup intact.
4. 720p: driver profile and broadcast profile both readable.

## Risks

- **The human path has never run.** T3 is the largest unknown; every
  `isAllAi()` site is a place where a governor decision that used to apply stops
  applying.
- **Handoff input state.** The composed command must leave throttle, brake and
  steering at zero contribution, not at whatever the AI last wrote.
- **In-place return.** `openGarage()` assumes the graph will re-enter the Race
  state; the fallback exists because that assumption is untested after a finish.
- **Two records.** `settings/gt3-scintilla-fuel.json` and the intent record both
  persist per-machine state. Keep them separate; do not merge them in this pass.
