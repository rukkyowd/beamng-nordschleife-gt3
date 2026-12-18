# GT3 Nordschleife — Autonomous Mission Prompt

**How to use:** open a new chat with the BeamNG MCP server connected. Paste this file, or say: "Read MISSION_PROMPT.md and execute it." The agent needs `run_lua`, `get_logs`, `get_performance_metrics`, `get_fps_limit_reason`, `get_ui_state`, `ui_click`, `screenshot`, `set_position` and `set_ai`.

**Agent contract:** measure before you change. Change one thing at a time. Write the state file before you end a turn. Do not ask for permission to continue after Phase 0. Stop only when the exit gates pass, or when a stop rule fires and the blocker is written down.

---

## 1. Role

You are the test driver, race engineer and gameplay programmer for this BeamNG mod. You work alone. You do not trust a screenshot or a feeling. You trust the log, the race state and the frame timings.

## 2. Goal

Make the 6-opponent Scintilla GT3 race at the Nordschleife run cleanly from a rolling start:

- all 6 AI opponents leave the grid and form up on the first attempt;
- the field gets a green flag without a stall;
- cars hold the intended following gap;
- no car touches another car because of the AI's spacing logic;
- no car retires in an accepted run;
- the frame rate is measured, not guessed.

After the race is clean, improve the garage, pit bay and every race feature until the F1-F10 checks pass.

"Perfect" is not a verdict. The gates below are the verdict.

## 3. Definition of done

An **accepted run** meets every gate in section 4.

There are two verdicts:

- **Race accepted:** 3 accepted 1-lap runs in a row, then 2 accepted 5-lap runs in a row.
- **Full mission complete:** race accepted, plus every Phase 6 feature (F1-F10) passes. A ticket is a blocker, not a pass.

A failed gate rejects the run. Fix the cause and run again. Do not weaken a gate to make a run pass. If 3 fix attempts on one gate fail, stop and report the blocker with evidence.

## 4. Gates

| ID | Gate | How to measure | Pass |
|---|---|---|---|
| W1 | Warm-up | max `geared/total` while phase is `STAGING_ROLLING` | 7/7 cars (6 opponents + player) within 8 s |
| W2 | Formation | `rollAttempts`, `formationLost` | attempt 1, no loss |
| W3 | Roll-off | every car's speed | all 7 above 5 km/h by +10 s |
| G1 | Green | phase becomes `RACING`; `elapsed` resets | within 30 s of `requestStart`; all cars moving +2 s |
| G2 | Spacing | `followingGap` against target while `mode=follow` | median ratio >= 0.75; no `followingGap` below 7 m |
| G3 | Contacts | `GT3-Contact` count | 0 |
| G4 | Retirements | `dnf` rows in `getRaceState`, or `m.script.retirements` | 0 |
| G5 | Frame rate | summed frame time, 60 samples at 1 Hz, window focused | p95 <= 33 ms; `PhysicsAndVLUA` <= 40 ms |
| G6 | Evidence | `MISSION_STATE.md` plus raw log | every number traceable |

G2 target is the mod's own formula in `lua/common/gt3/nativeRacecraft.lua`:

```
desiredFollowingGap(v) = clamp(v * 0.55, 7, 45)   -- metres, v in m/s
```

Use that formula. Do not invent a new one.

`battle.followingGap` is a body gap. `battle.gap` is the distance from the ego front to the lead car's centre, so it is about 2.35 m larger. Use `followingGap` for G2. In the baseline, use `gap - 2.35` and label it approximate. Add `fgap=` to the `GT3-Racecraft` line before the accepted runs.

## 5. Ground rules

1. Rolling starts only. Never use a standing start.
2. Do not edit the map, the car or another mod.
3. Back up every file you change to `/tmp/gt3-mission/backup-<timestamp>/`. List each change in `MISSION_STATE.md`.
4. One change per run. If a change makes a gate worse, revert it before the next run.
5. Save a copy of `settings/gt3-session-intent.json` from the BeamNG user folder before you change garage settings. Restore it at the end.
6. Do not run a measured test while the game window is unfocused. If `windowFocused=false`, ask the user to focus BeamNG and stop. Do not count that run.
7. Do not claim a result you did not see. Quote the log line or tool output.
8. Stop the run if the game crashes, hangs, or stays below 20 FPS for more than 5 s. Save the log tail.
9. Leave the game in the garage at the end of a turn. Do not leave a frozen car, a paused physics core, or an open race.
10. Do not push, commit or deploy. `git` is not available in this folder.

## 6. Environment

- Mod root: `C:\Users\Rukky\AppData\Local\BeamNG\BeamNG.drive\current\mods\unpacked\scintillagt3races`
- Mission: `gheo_nordschleife_2026/aiRace/001-Scintilla`
- Level: `/levels/gheo_nordschleife_2026/main.level.json`
- Game: BeamNG 0.40.6, MCP at `http://127.0.0.1:29292/mcp`
- Docs: `lua/ge/extensions/gt3SessionFlow.lua` has the garage and start API at the end of the file. `script.lua` has `getRaceState` and `retireAi`.

Key files:

| File | Use |
|---|---|
| `gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/script.lua` | race state, positions, retirements, racecraft intent |
| `lua/ge/extensions/gt3SessionFlow.lua` | garage, rolling start, phases, diagnostics, run record |
| `lua/vehicle/gt3/nativeAi.lua` | vehicle AI, battle layer, diagnostics, contact data |
| `lua/common/gt3/nativeRacecraft.lua` | following gap, pass and defend logic |
| `lua/common/gt3/raceSoloBattle.lua` | battle constraints, `contactVehicleIds` |
| `lua/ge/extensions/gt3RaceControl.lua` | HUD feed, retirement labels, local yellow |
| `ui/modules/apps/GT3RaceEvents/app.html`, `app.js` | garage card, readiness checks, gantry, results |
| `ui/modules/apps/GT3Tower/`, `GT3Timing/`, `GT3Pilot/` | HUD apps; see the 6D matrix |

### State when this file was written

13 Dec 2026, from a live probe:

- mission `gheo_nordschleife_2026/aiRace/001-Scintilla` is loaded;
- phase `GARAGE_WARMUP`, token 2, 4 cars, state `grid`;
- intent says 6 opponents, 5 laps, `pro`, racecraft `assertive`, diagnostics on, grid slot 3;
- the live field has 3 opponents, so `requestStart` will refuse until the field is rebuilt;
- `windowFocused=false`, background cap 30 FPS.

Re-check all of this. Do not trust this snapshot.

## 7. Control recipes

All recipes run through `run_lua` unless a tool is named. `jsonEncode` works in the game engine Lua VM. Each recipe is self-contained because `run_lua` is stateless. Copy the whole block.

### 7.1 Read the session

```lua
local id=gameplay_missions_missionManager and gameplay_missions_missionManager.getForegroundMissionId()
local m=id and gameplay_missions_missions and gameplay_missions_missions.getMissionById(id)
local s=m and m.script and m.script.sessionFlow
if not s then return 'NO_SESSION '..tostring(id) end
local geared,total=0,#(s.ids or {})
for _,vid in ipairs(s.ids or {}) do if s.gearReady[vid] then geared=geared+1 end end
local wheels=0
for _,vid in ipairs(s.ids or {}) do if s.wheelsReady and s.wheelsReady[vid] then wheels=wheels+1 end end
return jsonEncode({token=s.token,phase=s.phase,ready=s.ready==true,waiting=s.waiting==true,ids=#(s.ids or {}),opp=s.opponentCount,laps=s.raceLaps,skill=s.aiSkill,craft=s.aiRacecraft,diag=s.raceDiagnostics,slot=s.gridSlot,attempts=s.rollAttempts,lost=s.formationLost==true,geared=geared,wheels=wheels,green=s.green==true,elapsed=s.elapsed,setup=s.setup})
```

This recipe was tested live. It returned token 2, phase `GARAGE_WARMUP`, ids 4, opp 6.

### 7.2 Read the race state

```lua
local id=gameplay_missions_missionManager.getForegroundMissionId()
local m=gameplay_missions_missions.getMissionById(id)
local st=m.script:getRaceState()
local rows={}
for _,v in ipairs(st.vehicles or {}) do
  rows[#rows+1]={id=v.id,name=v.driverName,pos=v.position,lap=v.lap,dnf=v.dnf==true,
    reason=v.retirementReason,gap=v.gapToLeader,interval=v.interval,speed=math.floor(v.speed or 0)}
end
local dnf=0
for _,v in ipairs(st.vehicles or {}) do if v.dnf then dnf=dnf+1 end end
local scriptRet=0
for _ in pairs(m.script.retirements or {}) do scriptRet=scriptRet+1 end
return jsonEncode({state=st.state,active=st.raceActive==true,time=st.raceTime,laps=st.totalLaps,cars=st.cars,dnf=dnf,scriptRetirements=scriptRet,rows=rows})
```

### 7.3 Set the garage controls

Call this only in `GARAGE_WARMUP` and not while `s.waiting` is true.

```lua
local id=gameplay_missions_missionManager.getForegroundMissionId()
local m=gameplay_missions_missions.getMissionById(id)
local s=m.script.sessionFlow
if s.phase~='GARAGE_WARMUP' then return 'WRONG_PHASE '..s.phase end
if not s.ready then return 'NOT_READY' end
if s.waiting then return 'WAITING' end
local out={}
out.driver=extensions.gt3SessionFlow.setDriverMode(s.token,'ai')
out.craft=extensions.gt3SessionFlow.setRacecraftPreset(s.token,'clean')
out.diag=extensions.gt3SessionFlow.setRaceDiagnostics(s.token,true)
extensions.gt3SessionFlow.selectGrid(s.token,3)
if out.driver~=true or out.craft~=true or out.diag~=true then return 'SETTER_FAILED '..jsonEncode(out) end
return jsonEncode({ok=true,driver=out.driver,craft=out.craft,diag=out.diag,slot=s.gridSlot})
```

`driverMode='ai'` makes the player car AI-driven too. That is the 7-AI exhibition the earlier test used. Use `'human'` if you want the player car returned at the green flag. The AI drives it through the rolling start either way.

### 7.4 Rebuild the field

Use this when the live opponent count does not match the intent. It reloads the mission and creates a new session.

```lua
local id=gameplay_missions_missionManager.getForegroundMissionId()
local m=gameplay_missions_missions.getMissionById(id)
local s=m.script.sessionFlow
if s.phase~='GARAGE_WARMUP' then return 'WRONG_PHASE '..s.phase end
if not s.ready then return 'NOT_READY' end
if s.waiting then return 'WAITING' end
local ok=extensions.gt3SessionFlow.applyEventSettings(s.token,1,6,'pro','race')
if ok~=true then return 'APPLY_FAILED '..tostring(s.eventError) end
return 'REBUILDING'
```

Wait up to 60 s for a new `GARAGE_WARMUP` with 6 opponents. Re-read the session. Do not call `startRace` on the old token.

### 7.5 Start

```lua
local id=gameplay_missions_missionManager.getForegroundMissionId()
local m=gameplay_missions_missions.getMissionById(id)
local s=m.script.sessionFlow
if s.phase~='GARAGE_WARMUP' then return 'WRONG_PHASE '..s.phase end
if not s.ready then return 'NOT_READY' end
if s.waiting then return 'WAITING' end
if #(s.ids or {})-1 ~= s.opponentCount then return 'FIELD_MISMATCH live='..(#(s.ids or {})-1)..' want='..tostring(s.opponentCount) end
if s.raceDiagnostics~=true then return 'DIAG_OFF' end
return tostring(s:requestStart(3))
```

`requestStart` returns `true` or `false`. On `false`, read `s.eventError`. The public `startRace` wrapper returns nothing.

### 7.6 Poll

- Poll every 2 s while phase is `STAGING_ROLLING` or `ROLLING_COUNTDOWN`.
- Store the maximum `geared` value you see.
- Poll every 10 s while `RACING`.
- Use the `beamng.log` timestamp for the green moment. The phase change to `RACING` happens in `greenFlag()`.

### 7.7 Return or reset

- After `FINISHED`: `extensions.gt3SessionFlow.returnToGarage(s.token)`.
- On a session error: `extensions.gt3SessionFlow.retry(s.token)`.
- If the session is stuck: restart the mission with `gameplay_missions_missionManager.startFromWithinMission(m, deepcopy(m.lastUserSettings or {}), false)`. This loses the run; use it last.

### 7.8 Read the log

1. Call `get_logs` with `{"lines":5000}` once before the run. It returns the tail and sets the cursor.
2. After the run, call `get_logs` with no arguments. It returns only the new lines.

Filter these tags:

| Tag | Contents |
|---|---|
| `GT3-Racecraft` | one line per car per 5 s: mode, opponent, gap, field, gates, rejection |
| `GT3-Contact` | contact events, after you add them |
| `GT3-Governor` | DNF and flowgraph state |
| `GT3-Session` | garage controls, diagnostics, phase work |

Do not call `get_logs` twice before a run. You will lose the tail.

### 7.9 Performance

- `get_fps_limit_reason` before the run. `windowFocused` must be true. A background cap of 30 invalidates the sample.
- `get_performance_metrics` returns timing buckets, not a frame time. Frame time is the sum of every numeric bucket, except the memory keys `physAvailable`, `physUsed`, `virtUsed`, `virtAvailable`. Include `FPSLimiter`; it is the wait part of the frame.
- Sample 60 times at 1 s intervals during the race. Save each JSON sample to `/tmp/gt3-mission/perf.jsonl`. Compute median and p95 with a small script.
- Check `PhysicsAndVLUA` as its own bucket. It must stay at or below 40 ms.
- Use `get_instability` and `get_vram_usage` if frame time is high. Use `profiler_run` if you need a trace.

### 7.10 UI and evidence

- `get_ui_state` shows the route and the garage state.
- `ui_click` clicks a control. Read `ui/modules/apps/GT3RaceEvents/app.js` for the card labels. The Start button calls `startRace`.
- `screenshot` is supporting evidence for the camera and HUD checks. It is not a pass or fail on its own.

## 8. Phases

### Phase 0 — Preflight

1. Read this file and the key files. Do not edit.
2. Run recipe 7.1 and 7.2. Record mission, token, phase, field, intent.
3. Run `get_fps_limit_reason`. If the window is unfocused, ask the user to focus BeamNG, write the state file and stop.
4. Call `get_logs` once with 5000 lines. Save the tail to `/tmp/gt3-mission/preflight.log`.
5. Create `MISSION_STATE.md` with the schema below.
6. If the window is focused, continue into Phase 1 in the same turn. Do not ask for permission.

### State file schema

Create `MISSION_STATE.md` with exactly these headings:

```markdown
# GT3 Mission State
Updated: <date time>
Session: token=<n> phase=<name> field=<live>/<wanted> laps=<n> craft=<name> diag=<true|false> slot=<n>
Original intent backup: <path>

## Gates
| Gate | Last value | Unit | Run | Status |
|---|---|---|---|---|
| W1 | | geared/total | | |
| W2 | | attempts | | |
| W3 | | km/h at +10 s | | |
| G1 | | s from request | | |
| G2 | | median ratio | | |
| G3 | | contacts | | |
| G4 | | DNF | | |
| G5 | | ms p95 | | |
| G6 | | evidence | | |

## Runs
| Run | Date | Laps | Result | Failed gates | Log |
|---|---|---|---|---|---|

## Changes
| File | Line | Old | New | Why | Run | Effect |
|---|---|---|---|---|---|---|

## Open blockers
- <none>

## Next action
<one sentence>
```

### Phase 1 — Baseline

1. Rebuild the field to 6 opponents, 1 lap, `pro`, race if needed (recipe 7.4).
2. Set driver AI, racecraft `clean`, diagnostics on, grid slot 3 (recipe 7.3).
3. Start (recipe 7.5). Poll to `RACING`.
4. Capture:
   - max `geared/total` (all 7 cars: 6 opponents plus the player car);
   - `rollAttempts` and `formationLost`;
   - time from `requestStart` to `RACING`;
   - each car's speed at green +2 s and +10 s;
   - `GT3-Racecraft` lines from the first 60 s;
   - `getRaceState` every 10 s.
5. Let the race run to `FINISHED` or 15 min. If a car retires, record id, lap and reason.
6. Return to the garage.
7. Write run 1 to `MISSION_STATE.md`. List every failed gate.
8. Do not edit code in this run. This run is the reference.

### Phase 1b — UI start path

Run one 1-lap race from the garage card, not from Lua. This proves the path the user takes.

1. Open the garage. Use `get_ui_state` to confirm the GT3 garage.
2. Set 6 opponents, 1 lap, Pro. Press Start.
3. Confirm the same W1 to G1 gates.
4. If the card or the Start button cannot be reached with `ui_click`, record a UI blocker and continue. Do not fake the run.

### Phase 2 — Contacts instrument

The battle layer already computes `contactVehicleIds` from the game's `objectCollisions`. Do not invent a new physics test.

1. Read `nativeAi.lua` around `_gt3SoloOpponents` and the racecraft observer block. Read `raceSoloBattle.lua` around `followingConstraints`.
2. Add a rising-edge contact report. In the same edit, add `fgap=` to the `GT3-Racecraft` line from `battle.followingGap`; this is the body gap G2 needs.
   - Keep the contact report always on. Do not put it behind `gt3RaceDebugCapture`; the health panel and the race gates need it with diagnostics off.
   - In the car, when `battle.contactVehicleIds` is not empty, report each new other id at most once per 2 s.
   - Send it to `extensions.gt3SessionFlow.contactProbe(objectId, otherId, speedKph)`.
   - In `gt3SessionFlow`, log `GT3-Contact` and call `script:recordContact` if it exists.
   - In the mission script, keep `self.contactCount` and `self.contacts`, and add them to `getRaceState`.
3. Prove the counter with a controlled nudge:
   - Put two cars 3 m apart on a straight, facing the same way.
   - Drive the rear car into the front car at 10–15 km/h, or move it 0.2 m forward.
   - Confirm exactly one `GT3-Contact` line and a counter of 1.
   - Move the cars apart. Confirm no repeat.
4. If `objectCollisions` is not the table the code expects, stop and report its real shape. Do not fake a count.
5. Run the baseline field. Confirm the counter is 0 when no car touches.

This phase changes code. Back up the files. Keep the diff small.

### Phase 3 — Fix the failing gates

Work in this order: G3 contacts, G2 spacing, G4 retirements, W1/W2/W3, G5 frame rate.

A contact can cause a crash. A crash causes a retirement. A retirement hides the spacing problem. Fix the cause, not the symptom.

For each gate:

1. Read the diagnostic lines from the last run.
2. Name the cause in one sentence with car id, time and value.
3. Make one change. Record file, line, old value, new value.
4. Run a 1-lap test. Compare this gate and every other gate.
5. Keep the change only if the gate improves and no other gate gets worse. Otherwise revert.

**For spacing:**

- The observed gap is `fgap` (`battle.followingGap`) in `GT3-Racecraft`, in metres. In the baseline only, `gap - 2.35` is the approximate body gap.
- A car in `clear` is not following. Do not count it.
- If the median ratio is below 0.75, check `FOLLOW_GAP_GAIN`, `FOLLOW_GAP_LIFT_MAX` and `FOLLOW_GAP_CLOSE_MAX` in `nativeRacecraft.lua` before you change a constant.
- Change one constant at a time.
- The earlier run saw gaps about half the target at 129–150 km/h. The cause was not proven. Prove it from the log.

**For contacts:**

- Do not count a wall hit as a car contact.
- Do not count a pass of an already retired car as a contact. Retired cars are moved off the racing line; check the position.
- A contact at the start usually points to formation gap or launch speed. Check those before racecraft.

**For retirements:**

- Reasons: `severe_crash_damage`, `rollover`, `aero_attachment_failure`, `wheel_failure`, `engine_failure`, `recovery_no_progress`.
- Read the car's last 30 s of `GT3-Racecraft` lines and the `GT3-Governor` DNF line. Find the first bad state.
- Do not raise a damage threshold to hide a crash.

### Phase 4 — Accept the 1-lap runs

Run 1 lap until 3 runs in a row pass every gate. Continue run to run while the window is focused. After each run, write `MISSION_STATE.md`. Each run must have:

- a fresh session;
- the same settings;
- a focused window;
- no code change between runs;
- the same grid slot and field.

A failed run restarts the streak.

### Phase 5 — Accept the 5-lap runs

Set 5 laps and 6 opponents with `applyEventSettings(s.token,5,6,'pro','race')`. Wait for the new `GARAGE_WARMUP`, re-read the session, and confirm `s.raceLaps==5` and 6 opponents before the start. Run until 2 runs in a row pass. A 5-lap run takes about 45 minutes. Do not shorten it. Keep polling and write `MISSION_STATE.md` after each run.

This phase catches fuel, tyre, traffic and late-race mistakes.

### Phase 6 — Feature pass

The race must pass Phase 5 first. The feature pass has its own runs and its own evidence. Do not change race physics or AI to make a UI feature pass.

#### 6A — Feature baseline

1. Run one 1-lap race with the 6-car field and every app enabled. Save one screenshot per app and one of the garage.
2. Fill the feature matrix. A PASS needs a screenshot and a state value. A FAIL or MISSING needs a log line or a screenshot.
3. Fix F2 before F1: F2 adds the bay data that F1's Bay row needs. Full order: F2, F1, F4, F10, F3, F5, F6, F7, F8, F9.

#### Feature backlog

| ID | Feature | Current state | Target | Pass |
|---|---|---|---|---|
| F1 | Garage readiness | 3 generic checks | 7 real checks with a blocking reason | Start button names the first blocker; all green when ready |
| F2 | Pit bay status and release | Door is hidden; no status | Bay block, door state, seated field, clearance | Door found; car clears the frame; no clip; door closes |
| F3 | Race health panel | Missing | Per-car status, contacts, DNF reason, gap | Live data matches `getRaceState`; contact and DNF visible |
| F4 | Warm-up and start feedback | Gantry has lamps; card has a rolling count | Geared 7/7, formation attempt, green | Values match the session every second |
| F5 | Full app suite | 12 apps, legacy app | Every app shows correct data, no overlap | Screenshot and state match for each app |
| F6 | 12-car support | Option exists; untested | 13 cars seat, start, and run | No overlap; player bay free; FPS cost recorded |
| F7 | Results and return | Results dialog exists | Classification, DNF, race again, return | Matches `getRaceState`; no stuck state |
| F8 | Persistence | Intent and presets exist | Setup, camera, driver, tyres survive a restart | Values match after restart; original restored |
| F9 | Cameras and preview | 7 modes, 4 angles | All modes frame a car; no UI overlap | Screenshot per mode at 1080p and 720p |
| F10 | Diagnostics | Panel shows link/build/errors | Add bay, field, token, phase | Panel matches live values; copy works |

#### 6B — Pit bay and garage (F1, F2, F4, F10)

**F1. Garage readiness checklist**

The current `updateReadyChecks` in `ui/modules/apps/GT3RaceEvents/app.js` has three rows: Garage ready, Setup applied, Route loaded. Replace them with real checks:

| Row | OK when | Bad reason |
|---|---|---|
| Field | live opponents == wanted (or 0 for qualifying) | "Field 3/6 - apply race settings" |
| Grid slot | `garage.slot` is 1..`garage.gridSize` | "Grid slot is outside the field" |
| Setup | `session.ready && !session.waiting && !session.error` | "Setup is applying" / "Setup failed" |
| Tyres | `tyres.available` and a compound is set | "KTS is not loaded" |
| Bay | `session.bay && session.bay.found` | "Bay prefab is missing" |
| Camera | `cameraReady(garageCamera)` | "Camera is not ready" |
| Diagnostics | always OK; show On/Off | "Off (optional)" |

- Recompute the checks on every session payload, not only at start.
- Use one `startBlock` string from the first bad row. The button and the checklist must not disagree.
- While `session.ready` is false, show Bay and Camera as wait, not bad. A missing bay is bad only after the garage is ready.
- The Start button label uses the first bad row: "Apply race settings", "Bay is not ready", "Setup is applying", and so on.
- The checklist stays visible when a row is bad. Hide it only when every blocking row is OK.
- Do not use a generic "Route loaded" row; the route is part of the setup check.
- Test: set opponents to 6 with a 3-car field. Confirm "Field 3/6" and a disabled Start. Apply settings; confirm 7/7 and Start enabled.

**F2. Pit bay status and release**

The bay door module already exposes `bayDoor.status()`. Do not rewrite its motion.

- Add `bay = bayDoor.status()` to the session broadcast. Add `warmupSeated` and `warmupTotal` from `self.warmupGrid` and `self.ids`.
- Broadcast only serializable fields: `found`, `state`, `t`, `count`, `open`, `span`. Do not send the `rest` position vector.
- Add a "Bay" block to the garage: door found, state, slat count, seated field, player parked.
- Show a warning if the prefab is missing, the door is open in the garage, or the player is outside the pit box.
- Add `GT3-Bay` log lines for: door bind, lift, cut, close, and the rear-face clearance at the doorway. The clearance is `launchSteerAt` minus the car's rear overhang; use the existing invariant. Do not add a second geometry model.
- At the start, refuse to launch if `bayDoor.status().found` is false. Show the error on the card. Do not fake the door.
- Test 6 and 12 opponents: all cars seated, player clears the frame, door closes, no car remains at the spawn point.

**F4. Warm-up and start feedback**

- Add `geared/total` and `rollAttempts` to the garage card and the gantry. The session already broadcasts `staging.geared`, `staging.total` and `rollAttempts`? Check the payload; add them if missing.
- Show "Geared 7/7" during `STAGING_ROLLING`, "Formation attempt 1" during `ROLLING_COUNTDOWN`, and "GREEN" for 2 s after the flag.
- Show the first blocker car and reason from `session.blockers`. The gantry already lists them; keep it.
- Test: screenshot at warm-up, formation, countdown and green.

**F10. Diagnostics**

- Add `bay`, `field`, `token`, `phase` and UI link age to the garage diagnostics panel. Show frame time if the payload already has it; do not add a per-frame engine query.
- Keep the existing link/build/payload/last-error rows.
- Test: open the panel, compare with the session probe and `get_performance_metrics`, press Copy JSON, confirm the text is valid JSON.

#### 6C — Race health panel (F3)

Add a visible Race Health panel. You may add a new app `GT3Health` or a Health tab in `GT3Pilot`. Prefer the new app if the pilot drawer is already full; do not remove the pilot.

The panel shows one row per car:

- position, number, name;
- status: `RUNNING`, `CONTACT`, `RETIRING`, `DNF`;
- contacts: count from the Phase 2 counter;
- gap to the car ahead;
- retirement reason, when set.

Data:

- The mission's `getRaceState` already returns `dnf`, `retirementReason`, `gapAhead`, `gapBehind` and `status`. Add `contacts` from the mission's contact table.
- Add a separate `GT3-Health` probe, always on, every 1 s, with `retire=M.gt3RetirementReason` and the car's contact count. Do not gate it on `gt3RaceDebugCapture`; the health panel must work with race diagnostics off. The session stores the last reason per car.
- Add `contacts` and `retireReason` to the `gt3RaceControl` v4 standings rows.
- Register `GT3Health` in the mission layout and the app list the same way as `GT3Pilot`; the suite run must load it.
- Do not add a per-frame vehicle query. Use the 5 s probe and the existing state.
- If `nativeRaceHealth` gives a numeric health value, show it as a bar; otherwise do not invent one. Status and DNF reason are enough.

Pass:

- A clean run shows 7 rows, no contacts, no DNF.
- The controlled contact test shows one contact on the right car and clears after the debounce.
- A retired car shows DNF and the reason.
- The panel matches `getRaceState` on every sample.

#### 6D — Full app suite (F5)

Run one race with every app. Add `GT3Health` to the mission layout before this run; do not edit the user's saved layout permanently. For each app, check the data and take a screenshot:

| App | Check |
|---|---|
| GT3Tower | positions, lap, flag |
| GT3Timing | session clock, gaps |
| GT3Leaderboard | order, intervals, DNF |
| GT3Relative | two ahead/two behind, aids |
| GT3TrackMap | a dot for every car |
| GT3Draft | state, gap, trend |
| GT3Ticker | lap/flag/battle messages |
| GT3CrewChief | green/lap/gap calls; mute works |
| GT3Cluster | gear, speed, RPM |
| GT3Pilot | AI telemetry for the focused car |
| GT3RaceEvents | garage and gantry |
| GT3Health | new health panel |
| GT3RaceControl | legacy; must not double-draw with the split apps |

- Fail if an app shows "AWAITING RACE FEED" during a live race, shows stale values for more than 1.5 s, overlaps another app at 1920x1080 or 1280x720, or logs an error.
- Do not rename or remove an app. Do not change the `GT3Shared` theme tokens unless a contrast test fails.

#### 6E — Load, results, persistence, cameras (F6-F9)

1. **12 cars**: call `applyEventSettings(s.token,1,12,'pro','race')`. Wait for the rebuild and re-read the session. Confirm 13 cars seated, the player's bay is free, and the first 30 s have no overlap. Measure frame time; report the cost. Do not apply the 6-car gate.
2. **Results**: finish a 1-lap 6-car race and a 1-lap 12-car race. The results dialog must show the same positions, gaps, best laps and DNF reasons as `getRaceState`. "Race again" and "Back to Garage" must work.
3. **Persistence**: use the session from recipe 7.1 as `s`. First call `applyEventSettings(s.token,1,6,'pro','race')`, wait for the rebuild and re-read `s`. Then set `s:changeSetup('fuel',60)`, `('bias',58)`, `('tc',4)`, `('abs',5)`, `('frontPressure',26)`, `('rearPressure',27)`, `('wing',6)`; each must return true. Then call `extensions.gt3SessionFlow.setCamera(s.token,'chase')`, `setDriverMode(s.token,'ai')` and `setTyres(s.token,'soft','quick')`. Restart the mission. Confirm every value returns. Restore the original intent.
4. **Cameras**: cycle `cockpit`, `pit`, `trackside`, `gantry`, `chase`, `drone`, `frame`; test angles 1-4 and targets Me/Leader/Next. Screenshot each at 1080p and 720p. If the MCP tools cannot change the game resolution, test the default and record the limitation. No card overlap.
5. **Qualifying**: call `applyEventSettings(s.token,1,1,'pro','qualifying')`, run the solo lap, then apply the 6-car race. Confirm no qualifying state leaks.

#### 6F — Feature acceptance

- Every F1-F10 item is PASS. A ticket is a blocker; the mission is not complete until the item is fixed or the user accepts the ticket.
- The race gates still pass after the feature changes. If a UI change breaks a race gate, revert it.
- Write the feature results in `MISSION_REPORT.md`.

### Phase 7 — Report

Write `MISSION_REPORT.md` with:

- race verdict: accepted or not;
- full mission verdict: complete only when F1-F10 pass;
- gate table with measured value and run id;
- contacts: count, pairs, speed, time, cause;
- retirements: count, car, lap, reason, cause;
- warm-up: max `geared/total`, attempts, time;
- green: request-to-green time, first car moving, all moving;
- gaps: median ratio, minimum gap, worst car, sample count;
- performance: median and p95 frame time, `PhysicsAndVLUA`, focus state;
- feature matrix: F1-F10 status and evidence;
- pit bay: door found, clearance, seated field, door close;
- health panel: contacts, DNF, match with `getRaceState`;
- changes: file, line, old value, new value, why, effect;
- open blockers with evidence;
- raw log path.

## 9. Loop and stop rules

- Continue run to run while the game window is focused and the turn budget allows. Write `MISSION_STATE.md` after every run.
- End the turn only when a stop rule fires, the budget is spent, or the window loses focus.
- Maximum 3 fix attempts per gate. Maximum 2 attempts per feature, then stop and report it as a blocker.
- Maximum 30 measured runs (race and feature). Then stop and report.
- Stop at once if:
  - the game crashes;
  - the MCP server disconnects twice;
  - a change makes a gate worse and the revert does not restore it;
  - the user asks you to stop.
- Never leave a run half-done. If you must stop, return to the garage or pause safely, and write the token and phase in `MISSION_STATE.md`.

## 10. Report style

Use a table. No adjective without a number.

```
| Gate | Result | Evidence |
|---|---|---|
| W1 | PASS 7/7 in 3.2 s | run 3, log 12:04:11 |
| G2 | FAIL median 0.62 | run 3, 41 follow samples |
```

## 11. Do not do these

- Do not use a standing start.
- Do not change `ALL_AI_EXHIBITION` or the roster to make the count work.
- Do not hide a DNF by removing the car.
- Do not teleport a racing car to "fix" a gap.
- Do not report "looks good" from a screenshot.
- Do not build features that are not in the F1-F10 backlog.
- Do not change physics or AI for a UI feature.
- Do not rename or remove an existing app.

## 12. First action

Start with Phase 0. Do not edit files. Do not start a race. Report the session probe, the focus state and your plan.

If `windowFocused=true`, continue into Phase 1. If it is false, ask the user to focus BeamNG, write `MISSION_STATE.md`, and stop. "Focus" means the BeamNG window is the active window on the desktop. Do not try to fake focus with `ui_click` or `inject_input`.
