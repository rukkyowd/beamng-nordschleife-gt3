# Continuous session: garage → roll-up → handoff → race → garage

Date: 2026-12-03
Status: built (2026-12-09). The garage, rolling start, black cover, green handoff and finish return are live; the checklists below stay as the record.

## Intent

Today the mission is five separate experiences glued together: a garage panel, a
teleport onto a grid, a five-second countdown, a broadcast HUD, and a finish card
that leads nowhere. Each hand-off between them is a place where the run dies —
a missed gear costs the whole session, a restart silently throws away the setup
you just built, and the finish screen cannot tell you what to change for the next
attempt.

The goal is one session: you tune in the box, the AI warms the field and holds
your car in formation on the grid, you take the car at the lights, you race, and
the finish puts you back in the box with that run as the baseline. A failure
anywhere costs seconds, not the session.

Who drives is a garage choice, not a build-time constant: **You drive** is the
default, and **AI drives** is one press away for the days the machine cannot
hold a frame with a human at the wheel. The AI holds the player's Scintilla from
the grid until the green flag either way; with AI selected it keeps it.

## Goals

1. The player's car is held by AI from the grid through the roll-up, and driven
   by the human from the green flag. One atomic handoff at the lamps. (During
   `GARAGE_WARMUP` the car is parked and frozen — the AI does not drive it
   anywhere.)
2. Gear, speed, gaps, flags and fuel margin readable at a glance in a compact
   driver layout; the full broadcast suite available on a toggle.
3. A failed roll-up names the car that caused it and recovers in place, with
   setup, grid slot and camera preference intact.
4. Warm-up shows the field's real state (moving / slow / stopped) and never gates
   `Start Race`.
5. After the finish, the garage opens with the completed run as the baseline:
   grid position vs finish, best lap, sector deltas, fuel used vs fuel required.
6. Start Race again = same setup, same slot, same camera, one press.
7. "You drive" / "AI drives" is a garage control, remembered between sessions,
   settable until the moment Start Race is pressed and never mid-race.

## Non-goals

- No player out-lap. Applying tyre pressure or wing reloads the vehicle
  (`core_vehicle_partmgmt.setConfigVars(..., true)`), so those fields are only
  changeable while the car is parked. The launch already applies
  tyre-blanket-equivalent preheat (`kts.preheatTyres('soaked')` in
  `NATIVE_BOOTSTRAP`), so grip is not missing at the green.
- No new HUD application. The driver view is a layout profile over the existing
  apps.
- No change to the racecraft layer, the surface model, or the AI's race pace.
- No new invented telemetry. Values come from `GT3RaceState`, `GT3SessionFlow`
  and `electrics`.

## Anti-goals

- Any flow where a start failure ends the session, or where the only recovery is
  a mission reload.
- A reveal that hides the gantry lamps or the pack from the driver.
- A "retry" that inherits stale timing, a stale finish card, or a stale grid.
- A handoff where one of the three transfers (geometry, input, gearbox) can land
  a frame late, leaving the human fighting an AI-driven car at 110 km/h in a
  pack.

## What exists today

- `ALL_AI_MODE = true` in `gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/script.lua`.
  `C:isAllAi()` gates: enrolment of the player in the AI roster, the `clearance`
  tuning, the telemetry `role`, `onVehicleReset` control handling, and the early
  return for the player in `updateRacecraft`. The human path has never run.
- `lua/ge/extensions/gt3SessionFlow.lua` owns the phases: `GARAGE_WARMUP` →
  `STAGING_ROLLING` → `ROLLING_COUNTDOWN` → `RACING` → `FINISHED`, and
  broadcasts `GT3SessionFlow` at 4 Hz.
- `enter()` parks the player in the box (`C:park`), reads the setup, and calls
  `launchRaceChecked(transData, 'warmup')`, which sends every *opponent* out at
  120 km/h with `gt3SoloBattleFollowOnly`. The player is excluded from that
  launch and stays frozen.
- `stage()` teleports every car, including the player's, to a surveyed slot at
  `start.s - 400`, 14 m rows, ±2.2 m lanes, then asserts each car is within 5 m
  of its slot (`prepareRolling`).
- `prepareRolling()` applies `formation` pace to each car, giving it
  `setGearboxMode('realistic')`. `C:update` requires **every** car to confirm
  gear 3 within 5 s, then requires every car inside 95–122 km/h with
  `wheelsConfirmed` before the lamps start, with a 12 s timeout.
- `greenFlag()` transfers control: `ai.setMode("disabled")` + `unlock` + `release`
  for the player, `unlock` + arcade gearbox for opponents. In all-AI mode the
  player gets `release` + arcade gearbox and keeps the AI.
- `C:finish()` sets `FINISHED` and broadcasts. The mission hook
  (`onFlowgraphStateStarted`) calls it on `Finish Screen` / `Fail Screen` and
  then `stageGrid()`, which parks the AI grid motionless.
- `openGarage()` (mission script) drops the session and creates a new one with a
  new token. The UI treats a new token as a fresh session: it clears
  `garage.setup`, the baseline, presets in memory, overlays and the finish card.
  **This is why a retry loses your setup today.**
- `M.retry(token)` restarts the whole mission through
  `startFromWithinMission(mission, lastUserSettings, false)`.
- Persisted state precedent: `settings/gt3-scintilla-fuel.json` holds the rolling
  fuel history (`fuelRate`, `fuelSamples`), read once per session.
- Layouts: `settings/ui_apps/layouts/mission/aiRaceMission.uilayout.json` and
  `aiRaceMissionCompact.uilayout.json`. `gt3RaceControl.lua` re-asserts the
  layout while the mission is foreground; `isOurLayout()` already accepts any
  `aiRaceMission*` key, and `setCompactLayout()` is the existing profile switch.
- `python tools/run_checks.py` runs 74 checks, including
  `tools/test_gt3_flow_sequences.py` (real `openGarage` /
  `onFlowgraphStateStarted` sequence matrix) and `tools/layout_check.py`
  (paint order / click-through).

## Approaches considered

**A — Handoff first, then the rest.** Flip to human driving and make the three
transfers atomic, with the reveal and camera restore around them. Small and
testable; the riskiest moment is de-risked first. Cost: the first slice is
invisible outside the car, and the results loop lands last.

**B — Session record first.** Build the persisted record and in-place re-stage,
then hang everything off it. Cleanest foundations; recovery and results fall
out. Cost: nothing is felt until late, and the handoff stays untested longest.

**C — The whole arc in one pass (chosen).** All of it, one continuous
experience, one driven acceptance run at the end. Best result, highest risk: a
handoff bug can hide behind three new screens.

Chosen: **C**, with the session record (B's core) built first inside it because
the handoff needs somewhere to keep your setup, slot and camera anyway.

## The session, phase by phase

```
GARAGE_WARMUP   player parked, garage card up, car frozen (hold)
                opponents lapping at 120 km/h — the trackside content
                setup edits: pressures/wing reload the car (parked, safe);
                fuel/bias/tc/abs apply live
                Start Race enabled whenever the car is settled

START           card closes; the cover goes up and your car is placed on the
                grid at P<n> (teleport, as today — not a driven transit);
                bias/tc/abs applied as the cars are released from the freeze

STAGING_ROLLING field assembles around you; gear confirm; any offender re-armed
                silently once, named only if it fails again

ROLLING_COUNTDOWN camera: gantry / trackside; lamps burn down; the pack is framed
                last lamp → cut to the driving camera recorded before the reveal

GREEN           one atomic handoff: geometry, input source, gearbox, aids
                cluster shows YOU; crew chief calls your car

RACING          driver layout by default, broadcast on the profile toggle

FINISH          finish card, then back to the garage with the run as baseline
                Start Race = same setup/slot/camera
                (the mechanism for this return is the one open decision below)
```

## Work items

### W1 — Per-phase driver ownership

`script.lua`: the constant becomes `ALL_AI_EXHIBITION` (calibration and
exhibition runs only, off by default) plus a session-scoped
`self.playerDriver` (`'ai'` | `'human'`) stamped once at launch from the garage
choice. `C:isAllAi()` returns `ALL_AI_EXHIBITION or self.playerDriver == 'ai'`.
From the grid through `ROLLING_COUNTDOWN` the stamp is `'ai'`; at `greenFlag()`
it becomes `'human'` when the garage choice was "You drive", and stays `'ai'`
otherwise.

Do not make `isAllAi()` a live query of the session phase: roster enrolment
(`:899`), the telemetry role (`:752`) and the launch TC level (`:1369`) are
computed once at launch and read the stamp, while `govClearance` (`:817`),
`onVehicleReset` (`:1752`) and the `updateRacecraft` early return (`:1954`) read
it per frame. `aiControlled` in `GT3RaceState` (`:2671`) follows the same rule
so the player leaves the pilot drawer exactly when the human takes the car.

Audit every `isAllAi()` call site (752, 817, 899, 1169, 1369, 1752, 1954, 2671)
and record in `docs/STATE.md` whether it means "all-AI exhibition" or "this car
is AI-driven right now".

Visible consequence: the player disappears from the `GT3Pilot` drawer (whose
eligibility is `aiControlled`) once the human takes the car. Intended, but the
drawer must not look empty or broken.

Acceptance: with the garage choice on **You drive**, one driven run in which the
player's car holds formation under AI, is handed over at green, and is not
touched by the governor afterwards. With the choice on **AI drives**, and
separately with `ALL_AI_EXHIBITION` forced, the governor drives exactly as today
and every offline check still passes. **Manual driven run — cannot be verified
offline.**

### W1b — The garage driver control

A two-button group in the garage card, styled like the existing camera group in
`ui/modules/apps/GT3RaceEvents/app.html`: **You drive** / **AI drives**, with the
current choice pressed. `M.setDriverMode(token, mode)` writes the session and the
intent record and broadcasts; it is refused while `waiting`, outside
`GARAGE_WARMUP`, and after the start has been requested.

With **AI drives** selected:

- `driverMode` stays `'ai'` after green, the handoff is skipped, the car keeps
  the arcade gearbox the opponents get;
- the reveal and the gantry status read "AI driving" instead of "You have
  control";
- the garage shows the choice as the active state on the next session, and the
  driver layout profile is left as the driver set it (do not silently switch
  layouts on the basis of the choice).

Acceptance: pick AI, start, finish, reopen — the choice persists and the reveal
never claims the human has control. Pick You drive, start — the handoff runs.
Both are **manual driven runs** for the cue and the feel; the persisted choice and
the `driverMode` transitions are covered offline.

### W2 — Atomic handoff

`gt3SessionFlow.lua`: `greenFlag()` composes the player's handoff into a single
`queueLuaCommand`, ordered: stop the AI pace/geometry, restore the gearbox mode,
release the parking brake and freeze, then clear the allowed input sources.

Two details the code does not settle on its own:

- **Gearbox.** `prepareRolling` puts the car in `realistic`. If
  `controller.mainController.getGearboxMode()` exists, read the player's mode
  before that call and restore it in the handoff; if it does not exist, do not
touch the mode at green (leave `realistic`) rather than forcing `arcade` on a
human. Never inherit the `arcade` the opponents get.
- **Camera.** `core_camera.getActiveCamName()` reports the free/orbit/drone
  cameras; the ordinary driving view is the game camera. Record both the active
  name and whether the game camera was current, and restore by the matching
  mechanism (`core_camera.setByName(0, name)` or `commands.setGameCamera()`).
  A name that is not in `{free, orbit, chaseDrone}` means "game camera".

Acceptance: offline harness asserts the composed command string contains all
transfers and is queued only when `phase == 'RACING'` and the driver is human.
The absence of AI corrections after green is a **manual driven run**.

### W3 — Session intent record

New `settings/gt3-session-intent.json`, written on every setup/slot/camera
change and read in `enter()` before `readSetup`, so `openGarage()` and a full
mission reload both come back to what you had. Schema:

```json
{ "version": 1,
  "setup": {"fuel":40,"bias":60,"tc":7,"abs":3,"frontPressure":29,"rearPressure":29,"wing":8},
  "gridSlot": 10, "camera": "trackside", "driverMode": "human",
  "driverProfile": false, "lastRun": null, "updatedAt": 0 }
```

Guard every field against its `setupLimits` range on read; a stale or corrupt
record must fall back to the car's own config, never to a silent no-op. Clear it
only on an explicit "Reset session" action.

Acceptance: sequence test — garage, change three fields, start, finish, reopen
the garage: the three fields, the slot and the camera are identical.

### W4 — Reveal and camera handoff

The gantry/trackside camera already exists. Add: the last lamp triggers a short
dip and the restore of the recorded driving camera; the `startCover` overlay
never covers the lamps; in all-AI mode the reveal ends with an explicit
"AI driving" cue instead of "You have control".

Acceptance: lamps and the pack stay visible for the whole countdown; the driving
camera is the one you had before the reveal; the cue matches `driverMode`.

### W5 — Blockers and in-place re-stage

`gt3SessionFlow.lua`: replace the two anonymous failures
("A car did not confirm…", "The field did not settle…") with a `blockers` list
`{ id, number, slot, reason }` published in the payload, where `reason` is one of
`gear`, `speed`, `lane`, `placement`. Re-arm an offender once (hold + gear +
formation pace) before publishing anything.

On a second failure, **Retry rollout** re-stages in place: `stage()` then
`prepareRolling()` with the same `slots`, no mission reload and no new token.
`C:stage()` must also clear `self.prepared`, `self.settledFor` and
`self.distanceToLine`; today it resets `phase`, `rollingVisible`, `elapsed` and
`gearReady` but not `prepared`, so `C:update` would never call `prepareRolling`
again and the second attempt would time out with the same error. Teleporting a
field that drifted needs the same clearance assert `stage()` already does.

`retryRollout` (in place) and `reopenGarage` (fresh session) are two different
entry points. Do not route one through the other.

Acceptance: force a gear timeout on one car in the harness and assert one
silent re-arm, then a named blocker, then a successful in-place re-stage with
the same slot and setup. The session token must not change.

### W6 — Warm-up honesty

Publish per-car `state` (`moving` / `slow` / `stopped`) from the speed already
broadcast, and drop the "Waiting for cars to roll" garage status in favour of the
count. `Start Race` stays enabled whenever the car is settled and the route is
loaded; the readiness list explains any blocker instead of disabling the button.

Acceptance: with two cars stopped, the garage still starts the race and the list
says which two are stopped.

### W7 — Driver layout profile

New `settings/ui_apps/layouts/mission/aiRaceMissionDriver.uilayout.json` keeping
`GT3Timing`, `GT3Relative`, `GT3Cluster`, `GT3Draft`, `GT3Ticker`,
`GT3CrewChief`, damage; dropping leaderboard, tower, track map, pilot and
thermals. `gt3RaceControl.setDriverProfile(bool)` mirrors `setCompactLayout`. One input
action toggles it; the choice persists in the intent record. The full-screen
overlay must remain the last entry in every layout.

Profile and compact are not four combinations: `desiredLayoutKey()` returns the
driver key whenever the driver profile is on, and the compact key only refines
the broadcast layout. The driver profile is built to read at 720p already.

`tools/layout_check.py` carries a hardcoded `LAYOUTS` tuple; the new file must be
added there or it is silently unchecked.

Acceptance: `layout_check.py` passes including the new entry; the toggle
survives a session restart; the broadcast layout still reflows at 720p.

### W8 — Results as the garage baseline

The run summary does not live in `gt3SessionFlow`: lap times, sectors, finish
position and `referenceTrace` live in the `GT3RaceState` payload (`recordTiming`
in the mission script, published by `gt3RaceControl.lua`); the session only owns
`fuelAtLine` / `fuelHistory`. So `gt3RaceControl.lua` builds the summary at the
finish and hands it over through a new
`extensions.gt3SessionFlow.recordRun(summary)` for the session flow to persist
and publish.

Summary shape per car: `{gridSlot, finishPos, bestLap, lastLap, sectors, laps}`
plus the player's `fuelUsed`. The garage's existing `fieldComparison` /
`fieldChanged` comparison gains a `Last run:` reference, and the fuel field gains
a requirement marker: `ceil(laps × fuelRate)` litres. Sector deltas use the
existing `sectorBest` and `referenceTrace` — where you lost the time, not a guess
at which setup fixes it.

Acceptance: finish a run and reopen the garage: position change, best lap,
sector deltas and fuel used are shown against the fields they bear on; `Start
Race` reuses the same setup without any new dialog.

### W9 — Remove the reload path from start failures

`M.retry` stays for a genuinely broken mission, but it must not be reachable from
any start failure: those use W5. The garage and gantry error cards route to
`Retry rollout` when a blocker is the cause. Note that `M.retry` refuses unless
`session.error` is set, so the finish path cannot borrow it — that is why W5 and
the post-race return need their own entry points rather than a relabelled
button.

### W10 — Documentation and the guard rails

Update `docs/UI.md` (driver profile, payload additions), `docs/STATE.md` (the
`isAllAi()` classification, the record file, the new checks) and
`docs/TROUBLESHOOTING.md` (blocker reasons, `Retry rollout` vs restart). Add a
check that every `isAllAi()` call site is classified, and a sequence case in
`tools/test_gt3_flow_sequences.py` for finish → reopen with the intent record
intact. Add every new check to `tools/run_checks.py`.

## Contracts

`GT3SessionFlow` payload additions (all optional, old UIs must ignore them):

```
phase, error                       unchanged
driverMode  = 'ai' | 'human'       who owns the player's car now
cameraRestore = <camera name>      recorded before the reveal
blockers    = { {id, number, slot, reason} }
field[].state = 'moving'|'slow'|'stopped'
lastRun     = { gridSlot, finishPos, bestLap, lastLap, sectors, fuelUsed, laps }
intent      = { gridSlot, camera, driverProfile }
```

## Constraints

- Lua 5.1 (LuaJIT), AngularJS 1.x in CEF, no new dependencies.
- `setConfigVars` reloads the vehicle: pressures and wing only while parked.
- The formation needs AI steering on the player's car; the handoff is the only
  moment ownership changes.
- Gear confirm window 5 s, settle window 12 s, formation speed band 95–122 km/h,
  greens 190 m before the line.
- Every existing check must stay green, with one exception already recorded in
  `docs/STATE.md`: `tools/test_gt3_player_identity.py` fails in its own
  `updateVehicleIds` slice stub (`self:isAllAi` is absent from the cut chunk).
  That failure predates this work and is not made worse by it. New behaviour gets
  new checks in `tools/run_checks.py`.

## Risks

- **The human path is unexercised.** `isAllAi()` has been `true` for every run
  recorded in `docs/STATE.md`. W1's audit is the largest unknown; a bug here
  shows up as the governor fighting a human mid-corner.
- **Handoff timing.** Taking the AI controller off a car at 110 km/h in a pack
  hands the driver the AI's last input state. The composed command must leave
  throttle, brake and steering at zero contribution, not at whatever the AI last
  wrote.
- **In-place re-stage.** Re-using `slots` assumes the cars are still where they
  were; teleporting a car that drifted needs the same clearance assert.
- **Layout profile churn.** One more layout to keep in step with the others.

## Post-race return (settled)

**In place, with a mission restart as the fallback.** There is no flowgraph
transition from `Finish Screen` back to a garage state, so the return is made by
the mission script, not the graph: `C:returnToGarage(transData)` drops the
finished session and opens a fresh garage over the already-parked grid, the way
`openGarage()` does on a restart, then enters it. Instant — no reload, no
respawn, cars stay staged. If `openGarage()` cannot run (validation grid, no
foreground mission, no graph), it falls back to `startFromWithinMission` with the
intent record restored, so the drive is at worst a reload.

The finish card stays until dismissed or 12 s, whichever comes first; the
garage opens with the run already loaded as the baseline.

## Decisions taken here (builder should check these)

- Record file name and location: `settings/gt3-session-intent.json`, next to the
  existing fuel file.
- The driver choice defaults to **human**, is stored in the record, and is
  editable only while the garage is open and no start is being applied.
- The finish stays in the mission; the in-place return is the primary path and
  the mission restart is the fallback.
- The session token does not survive a re-stage; the record does.
- One silent re-arm per offender per attempt.
- Driver profile drops the track map. If a map is wanted in the driver view, it
  replaces `GT3Draft` rather than joining it.
- Blockers name cars by number and slot, never by internal id.
