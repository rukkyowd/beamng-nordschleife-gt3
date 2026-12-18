# GT3 Mission State
Updated: 2026-12-15 11:40 (local)
Session: garage warm-up after two 1-lap races (6 AI cars at 120 km/h, player car 32213 parked at 0 km/h, log ~1800 s)
Original intent backup: /tmp/gt3-mission/backup-20261213-112531/gt3-session-intent.json

## Gates
| Gate | Last value | Unit | Run | Status |
|---|---|---|---|---|
| W1 | 7/7 in 1.9 s | geared/total | 1 | PASS (7/7 geared; log 3745.84 "formation confirmed on attempt 1") |
| W2 | attempt 1, no loss | attempts | 1 | PASS |
| W3 | min 94 km/h at green+2 s | km/h at +10 s | 1 | PASS (all 7 above 5 km/h by +2 s) |
| G1 | 20.0 | s from request | 2 | PASS (launch roll log 5221.16, CrewChief green log 5241.19) |
| G2 | median 4.19, min 3.10 m | ratio / m | 2 | FAIL: 2 samples below the 7 m floor |
| G3 | 0 | contacts | 2 | PASS: 0 `GT3-Contact` lines since the green |
| G4 | 4 | DNF | 2 | FAIL: aero x3, crash x1 |
| G5 | 98.8 | ms p95 | 2 | FAIL (PhysicsAndVLUA p95 39.4 ms) |
| G6 | - | evidence | 2 | PASS: this file, MISSION_REPORT.md, run1.log, run2.log, perf2.jsonl |

## Preflight (Phase 0)
- Mission: `gheo_nordschleife_2026/aiRace/001-Scintilla`, loaded, foreground.
- Session probe: token 5, phase `GARAGE_WARMUP`, ready=true, waiting=false, ids=4 (3 opponents + player),
  opp=3, laps=5, skill=pro, craft=assertive, diag=true, slot=3, geared=0, wheels=0, elapsed=218.58.
- `getRaceState`: state=`grid`, active=false, cars=4, dnf=0, scriptRetirements=0.
- `get_fps_limit_reason`: windowFocused=true, backgroundActive=false, backgroundCap=30, foregroundCap=60,
  fpsCap=0, vsync=false. Focused sample is valid, no active cap.
- UI: route `play`, gameState `temp_fg_2_7107973`, appLayout `timeTrialMission`.
- Log tail: 5000 lines saved to `/tmp/gt3-mission/preflight.log` (beamng.log tail).
- Fault seen in the garage: cars 23856 and 23919 are on track at 105-106 km/h
  (pos y~2410), player 23553 and car 23793 are parked. The garage warm-up kept two
  cars from the previous run on the circuit. warmupGrid = {23793,23856,23919}.
- Intent file says opponentCount=3, raceLaps=5, aiRacecraft=assertive, diag=true, driver=ai, slot=3.
- Last recorded run in the intent: all 7 cars DNF in 2 laps (wheel/tyre failure, aero damage, crash damage).
  This is the starting condition, not an accepted run.

## Runs
| Run | Date | Laps | Result | Failed gates | Log |
|---|---|---|---|---|---|
| 1 | 2026-12-13 11:31 | 1 | REJECTED: 4 DNF, best lap 421.75 s | G4, G3, G5, G2 | /tmp/gt3-mission/run1.log |
| 2 | 2026-12-13 11:53 | 1 | TEST (not accepted): 4 DNF, 0 contacts, best lap 419.20 s | G4, G5, G2 | /tmp/gt3-mission/run2.log |

## Observed race, 2026-12-15 (before the 2026-12-15 edits)
- Game restart 00:33 loaded the 2026-12-14 recovery modules. 1-lap race, 3 opponents (45122, 44996, 45059, 44933); green ~1765.4, finish ~2215.5.
- 2 DNF of 4 cars: 45122 `severe_crash_damage` at log 1914.68; 45059 `aero_damage` at 86 km/h then `severe_crash_damage` at 1955.86.
- 0 `GT3-Contact` lines in this race. 0 `GT3-Recovery` lines (no car got stuck).
- Both crashes were solo, mid-lap, at high speed: 45122 at 180 km/h and off=2.3 at 1911.55; 45059 at 213 km/h and off=1.6 at 1951.97. Dust telemetry at 1912.80 and 1955.43. The 5 s racecraft samples do not show the cause.
- Raw log: `beamng.log` in the BeamNG user folder (session ended at 3122 s; game closed).

## Observed races, 2026-12-15 11:04-11:30 (before the 11:36 edits)
- 4-car, 1-lap race: green 271.16. Car 23560 retired `severe_crash_damage` at 315.33, station 1186 m. Incident ring: target jumped 106 -> 174 -> 230 km/h, then a 150-175 km/h sawtooth with brake/throttle pumping; spin at 84 km/h (yaw +4.67). 0 contacts, 0 recovery lines.
- 7-car, 1-lap race: grid seated 519.9, green 632.53, Finish Screen 1301.87 (669.3 s after green; the 00:33 4-car race finished in about 450 s). The 669 s is not a clean pace baseline: the field ran 527 s after the 774 s crash and was held up at the wreck and in stale pass states.
- Car 32339 spun and crashed in clear air at 267-272 km/h at station 3818 (samples in 9.8 s, incident at log 774.03, retired `severe_crash_damage` 774.16). Incident ring: target 267 -> 283 -> 237 (mode follow, brake .65) -> 266 (mode clear, throttle 1.00) -> 252 -> 209/195/188 (follow, brake .65) -> 213 -> 267 (clear, throttle) -> 244 -> 265 -> 267; steering went +0.24, +0.34, +0.50, +0.61 and yaw reached +2.00 at 184 km/h, grip 0.54. Mode and target flipped between follow and clear every 0.2-0.5 s.
- Car 32528 (clear at 267-283 km/h before) reached the 32339 wreck site at station 3833-3841; `battle_collision_brake` with target 73 -> 0, brake 1.00 at 185 -> 155 km/h, off -2.0 -> -3.8; retired `wheel_failure` at 781.41 (station 3841 m).
- Car 32150 spun at 939.44 (station 9111 m, `surface_drop` at 90 km/h; off -2.4 -> -3.5 while the left side room 20-40 m ahead was only 1.85-1.93 m); watchdog `re-issued native plan` at 959.48. No DNF line for 32150.
- DNF in the 7-car race: 32339 (`severe_crash_damage` 774.16), 32528 (`wheel_failure` 781.53). The race ran 527 s more after 774 s.
- After passing the wreck (log 787-1010) cars 32150, 32276, 32402 and 32465 showed `mode=attack pass=pass opp=- off=0.0` at 81-254 km/h for tens of seconds each.
- Racecraft census, green 633-1300 s: mode clear 390, follow 78, attack 24, hold_lane 8, defend 3; pass=pass 23, road_clearance 177, unreachable_offset 96, surface 54, transition_grip 3; rej no_target 304, throttled 131, no_forecast_inputs 26, out_of_range 19, junction 13, flagged 7, corner_forecast_none 3.
- From log ~1500 to 1800 s the 6 AI cars circulate at 120 km/h with the player parked (garage warm-up, not a race).

## Changes
| File | Line | Old | New | Why | Run | Effect |
|---|---|---|---|---|---|---|
| lua/vehicle/gt3/nativeAi.lua | 5888 | `gap=%s` only | added `fgap=%s` from battle.followingGap | G2 needs the body gap | 2 | live in run 2 (log shows fgap=) |
| lua/vehicle/gt3/nativeAi.lua | 5760 | none | `M._gt3ReportContacts`: one line per other car per 2 s, snapshot fallback in formation | G3 needs contacts with diagnostics off | 2 | proven in the garage test; formation coverage added after the audit, not yet run |
| lua/ge/extensions/gt3SessionFlow.lua | 2791 | none | contactProbe + 2 s pair debounce (one line per pair) | G3 evidence | 2 | proven in the garage test |
| gameplay/.../script.lua | 3017 | none | recordContact, contactCount, contacts in getRaceState, reset at the formation launch | G3 counter | 2 | proven; counter reset in run 2 |
| lua/common/gt3/nativeRaceHealth.lua | 17-253 | one reverse-first unstick attempt; a car behind cancelled it; 30 s no-progress retirement | 4 reverse/forward cycles with 0.8 s pause; a phase whose space is occupied by a car behind (`rearClear`) or ahead (`frontClear`) is skipped; no phase while both are blocked; opposite steer and more throttle per cycle; forward progress clears the stuck record; retire at 45 s stuck only (also mid-cycle) | log: 24477 and 24288 sat at 0 km/h for 35-50 s with no `GT3-Recovery` line; 24477 retired `recovery_no_progress` at 394.4 while 24288 blocked its rear | new | fengari harness: 18/18 cases pass; not yet run in game |
| lua/vehicle/gt3/nativeAi.lua | 614-628, 6231, 7524 | watchdog retirement accepted any stopped car with no hold; no forward-clear check | `gt3FrontClear()` guard (6 m ahead, 1.9 m side) passed to health; `recoveryReadyToRetire()` gate before `retire('recovery_no_progress')` | keep a pinned car in its recovery cycles when the 30 s watchdog asks; do not drive a forward escape into a car ahead | new | luaparse OK; harness only |
| lua/common/gt3/raceSoloBattle.lua | 2038-2042 | local-yellow speed floor 24 m/s (86 km/h) | 18 m/s (65 km/h) from 65 m before the incident and past it | lower approach speed to a stopped car while a local yellow is active (the yellow was not yet on at the 349.9 s approach of 24477; this is a margin for later yellow periods, not a proven fix for that contact) | new | luaparse OK; formula checked by hand |
| lua/common/gt3/nativeRaceHealth.lua | 13-17, 107 | impact settle 15 s at 150 km/h | 20 s; 45 s when cumulative impact damage is 500+ | a heavily hit car needs longer at reduced pace | new | fengari harness passes |
| lua/common/gt3/nativeIncidentRecorder.lua | 1-101 | none | new module: 10 s ring buffer at 4 Hz; update returns GT3-Incident lines on damage state change, 25+ damage rise within 1 s, retirement, or a ground-grip drop at speed (>50 km/h, ratio < 0.72, 3 s cooldown); 40 samples max, 0.9 s dump gap | 2026-12-15 race: 45122 and 45059 retired severe_crash_damage with dust 1-3 s before the hit and no state data | new | fengari test_incident.js 22/22 PASS; not yet run in game |
| lua/vehicle/gt3/nativeAi.lua | 46, 393-396, 6247-6268 | no data from the seconds before a solo crash; GT3-Damage did not repeat after a state returned to nil | health tick passes the car state to the recorder and logs GT3-Incident lines plus a track line (x, y, z, lap station, road distance); reset M.gt3DamageState when the state clears | solo crashes had no telemetry before the hit | new | luaparse OK; not yet run in game |
| lua/vehicle/gt3/nativeAi.lua | 5860, 5880 | none | vehicle queues gt3RaceControl.reportRecovery(id) on the first frame of each recovery and once when it stops | tell the mission watchdog that a recovery cycle is running | new | luaparse OK; not yet run in game |
| lua/ge/extensions/gt3RaceControl.lua | 256-273 | reportRetirement repeated the mission lookup | callMissionScript(method, ...) helper; reportRetirement(id, reason) and reportRecovery(id) forward to script:retireAi and script:noteRecovery | bridge from the vehicle to the mission watchdog | new | luaparse OK; not yet run in game |
| gameplay/.../script.lua | 2539-2557, 3033-3047 | stuck watchdog re-issued the native plan at >10 s and reset racing state at >20 s for any stopped car | noteRecovery(id) gives the car a 1.5 s grace; while grace is active no plan or steering is sent and the 10 s / 20 s attempts are consumed, so they do not fire together after the grace ends; the >30 s retirement ask is unchanged | the vehicle runs its own 4 pedal cycles; do not send extra plan and steering commands into a car that is freeing itself | new | luaparse OK; not yet run in game |
| lua/common/gt3/raceSoloPlanner.lua | 22, 75-76, 1087-1107 | raw `battle.speedCap` used the same tick as `target`/pedals | caps above 4 m/s are held 0.9 s after release; drops apply at once; stop/crawl caps (4 m/s or less) are never held; M.reset clears the hold; revision `2026-12-15-battle-cap-hold` | 32339 target/mode flicker (237<->266<->188<->267 km/h) and 23560 106->174->230 jump in trains | luaparse OK; test_caphold.js 22/22 PASS; not yet run in game |
| lua/common/gt3/raceSoloBattle.lua | 1155 | far-narrowing check always covered min(190, 2.7v) m | while not overlapping, the horizon is capped to max(live horizon, opponent.forward + ego.length + 24, 1.5v), so a pinch beyond pass completion does not abort the pass; full horizon stays once alongside | 177 samples `pass=road_clearance`; may let a pass commit shortly before a pinch (then handled alongside) | luaparse OK; not yet run in game |
| lua/common/gt3/raceSoloBattle.lua | 1134-1142 | anchored pass line that returned to the racing line kept `M.pass` active while the rival was still within 260 m; the log showed `mode=attack pass=pass opp=- off=0.0` and no following cap | once not overlapping, past the lane change, on the line (ego and path offset <0.25 m) and the rival is still ahead: drop the pass so normal following and a fresh pass check resume | 32150/32276/32465/32402 stayed in `mode=attack pass=pass opp=- off=0.0` for tens of seconds at 81-254 km/h | luaparse OK; not yet run in game |
| lua/common/gt3/raceSoloBattle.lua | 1281-1300 | pass with a vanished opponent stayed committed while off-line (merge needed the opponent) | after 1 s unseen on a pass in progress (`phase=='pass'`): return-to-line merge, or drop the pass with `pathRejection=pass_target_lost`; a merge already in progress keeps running | edge case only; the logged `opp=-` samples had a car ahead in the traffic window, see the row above | luaparse OK; not yet run in game |
| lua/vehicle/gt3/nativeAi.lua | 6031, 6045-6049 | racecraft log `pass=` printed pathRejection first | `pass=` shows passPhase or path kind; new trailing `prej=` shows pathRejection | logs said `pass=road_clearance` with no pass and hid active phases | luaparse OK; not yet run in game |

Backup for the crash-rate changes: `/tmp/gt3-mission/backup-20261214-231538/` (nativeRaceHealth.lua, nativeAi.lua, raceSoloBattle.lua).
Backup for the incident recorder and watchdog recovery grace (2026-12-15): `/tmp/gt3-mission/backup-20261215-013207/` (nativeAi.lua, gt3RaceControl.lua, script.lua, MISSION_STATE.md).
Backup for the battle cap hold, pass horizon, vanished pass target and racecraft log (2026-12-15 11:36): `/tmp/gt3-mission/backup-20261215-113604/` (raceSoloPlanner.lua, raceSoloBattle.lua, nativeAi.lua, MISSION_STATE.md).

## Phase 2 contact proof (token 4, garage, 2026-12-13 11:48)
- Vehicles 75496 (rear) and 75433 (front) placed on the start straight, 7.7 m apart, same heading.
- Front car moved back 3.2 m so the bodies overlapped by about 0.2 m at 0 km/h.
- Log: `GT3-Contact car 75496 hit 75433 at 0 km/h`, then `recorded 75496-75433 total=1..15`.
  One event per 2 s while the cars stayed in contact, as the design says.
- Cars separated by 2 m: counter stayed at 15 for more than 6 s. No repeat.
- Note: the garage holds the cars frozen; the vehicle-side detector needs the car armed. It was armed here.

## Open blockers
- Mission script edits need a mission restart to load; the running mission keeps the old script.
  A restart through the mission manager was used, then the field was rebuilt.

## Next action
Restart the game (vehicle Lua files `raceSoloPlanner.lua`, `raceSoloBattle.lua`, `nativeAi.lua` load with each vehicle) and run a race. In `beamng.log` check: (1) `GT3-Incident` blocks for target steps instead of 0.2-0.5 s sawtooth and for `battle_collision_brake` only near stopped cars; (2) `GT3-Racecraft` with the new `prej=` field: more `pass=pass` and fewer `prej=road_clearance`, no long `pass=pass opp=-` runs; (3) DNF list and finish time against the 450 s of the 00:33 race. No in-game run has checked the 2026-12-15 11:36 edits yet.

## Session at end of turn
- Game running, garage warm-up after the 7-car race (car 32213 at 0 km/h, six AI cars at 120 km/h).
- Not touched during this turn; old files still loaded by the running game.
- Intent file and mission state on disk were not changed.
