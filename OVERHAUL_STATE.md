# GT3 Overhaul State
Updated: 2026-12-18 12:42 AST (Halifax)
Session: build=gt3-20261218-19 phase=Pit parking and service field=unknown/4 layout=Nordschleife_GP_NoArena_24h laps=3

## Gates

Field and laps describe the pending AI race. The previous live results below are historical. D2 failed on Phase 1 builds 03 and 04. W1–W3 and G1–G4 in the D2 review are the original MISSION_PROMPT.md tests. Standalone W and G rows refer to weather and garage work.

| Gate | Last value | Unit | Run | Status |
|---|---|---|---|---|
| L1 | Pit and all seven seats, minimum grid wall clearance 5.049 m | Review L4–6 | P1-R3 live build 04 | PASS |
| L2 | race17/audit.js.log | Installed static route check | C18 | PASS |
| P1 | Prior peak 53.601 km/h, +10 s. Subsequent human start had no stop. Completed stop was AI-driven | Pit-01 gates.P1 and R3/live.log L1916,2202 | Pit-01 live | FAIL |
| P2 | Every AI stopped once, 26.633–29.050 s, 0 lane contacts, 0 unsafe releases | gates.P2 and pit.cars[].visits[] | C12-B | PASS |
| A1 | 523.348 s clean, no matched human reference | weekend.laps, 32970 lap 3 | C12-B | UNMEASURED (needs user run) |
| A2 | Prior six-opponent failure. Storm with three opponents had 4 DNFs and 6 gaps below 7 m | gates.A2 | Pace-09 B, C13 storm | FAIL |
| A3 | — | passes, aborts, contacts | — | UNMEASURED (needs user run) |
| A4 | — | cover moves, passes, contacts | — | UNMEASURED (needs user run) |
| A5 | — | rejoin seconds, places, contacts, DNFs | — | UNMEASURED (needs user run) |
| A6 | — | class passes, blue flags, contacts | — | UNMEASURED (needs user run) |
| W1 | — | rain, wetness, grip, lap seconds | — | UNMEASURED (needs user run) |
| W2 | — | time, light, temperature, headlights | — | UNMEASURED (needs user run) |
| R1 | — | flag transitions, false calls | — | UNMEASURED (needs user run) |
| R2 | — | penalties issued and served | — | UNMEASURED (needs user run) |
| R3 | — | lap loss and repair by damage level | — | UNMEASURED (needs user run) |
| S1 | — | stint times, skill | — | UNMEASURED (needs user run) |
| S2 | — | standings and reload | — | UNMEASURED (needs user run) |
| S3 | — | saved progression and unlocks | — | UNMEASURED (needs user run) |
| S4 | — | replay and CSV parity | — | UNMEASURED (needs user run) |
| D1 | Prior failure. Storm p95 172.869 ms, 4 DNFs, focused=no, three opponents | gates.D1 | C13 storm | FAIL |
| D2 | W1–W3, G1 and G4 passed. G2 minimum −0.077 m, G3 one contact | Review L7–9 and Cross-check L8 | P1-R3 live build 04 | FAIL |
| G1 | — | Garage data and handoff | — | UNMEASURED (needs user run) |
| G2 | — | Setup, tyres and presets | — | UNMEASURED (needs user run) |
| G3 | — | Garage warm-up and seating | — | UNMEASURED (needs user run) |
| G4 | — | Garage rollout | — | UNMEASURED (needs user run) |
| G5 | — | Garage UI | — | UNMEASURED (needs user run) |
| G6 | — | Garage matches 24h layout | — | UNMEASURED (needs user run) |

## Runs

| Run | Date | Test | Result | Failed gates | Report file | Log |
|---|---|---|---|---|---|---|
| Historical run 2 | 2026-12-13 | Earlier instrumentation | Rejected, previous contact test damaged a car | Original G2, G4, G5 | MISSION_REPORT.md L20–32, L78–91 | See that report's raw log references |
| Saved result | 2026-12-16 | Last classification on disk | Two crash DNFs, lap count conflict | No overhaul verdict | settings/gt3-session-intent.json, lastRun | Prior beamng.log excerpts below |
| PRE | 2026-12-16 | Last logged start before log rotation | Contact followed by mission stop | No overhaul verdict | None | Prior beamng.log 56257.71001–56306.52387 |
| OFF | 2026-12-16 | Bun, Fengari, LuaJIT syntax, JSON | Offline checks passed | No live gates tested | No game report written | C:/tmp/gt3-mission/tests/check.log |
| P0 | 2026-12-16 | Original route, 1 lap, 6 AI Pro | Finished, user confirmed focus and garage return, engine flag disagrees | Original G2, G3, G4 | settings/gt3-overhaul-20261216T192204Z-4-1.json | Tests/baseline-20261216T192204Z-4-1.log |
| P1 offline | 2026-12-16 | Installed route and Lua validation | L2 PASS | No live gates tested | No game report written | Layout/audit.log, surface.log, check.log, build.log |
| P1 live | 2026-12-16 | 24h layout, 1 lap 6 AI Pro | L1 PASS, D2 FAIL | Original G2 G3 G4 | settings/gt3-overhaul-20261216T201822Z-4-1.json | Tests/phase1-20261216T201822Z-4-1.log |
| P1-R1 offline | 2026-12-16 | D2 repair attempt 1 | L2 PASS, live gates pending | — | No game report written | Layout/audit-r1.log, surface-r1.log, approach-r1.log |
| P1-R1 stopped | 2026-12-16 | Build 02 earlier start | Stopped, diagnostic only | Incomplete | settings/gt3-overhaul-20261217T002103Z-4-1.json | Tests/phase1-20261217T002324Z-5-2.log L3906 |
| P1-R1 live | 2026-12-16 | Repeat P1 settings, lost focus, returned to garage | L1 PASS, D2 FAIL | Original G2 and G4 | settings/gt3-overhaul-20261217T002324Z-5-2.json | Tests/phase1-20261217T002324Z-5-2.log L4259–9775 |
| P1-R2 offline | 2026-12-16 | D2 repair attempt 2 | L2 PASS | — | No game report written | Layout/audit-r2.log, surface-r2.log, approach-r2.log |
| P1-R2 live | 2026-12-16 | Repeat P1 settings, focused, returned to garage | L1 PASS, D2 FAIL | Original G2 and G4 | settings/gt3-overhaul-20261217T004931Z-4-1.json | Tests/phase1-20261217T004931Z-4-1.log L2682–8369 |
| P1-R3 offline | 2026-12-16 | D2 repair attempt 3 | L2 PASS | — | No game report written | Layout/audit-r3.log, surface-r3.log, roll-r3.log, approach-r3.log |
| P1-R3 stopped | 2026-12-16 | Same build, three earlier starts | Excluded | Incomplete | See stopped archive table below | Log L3157, 5916, 6517 |
| P1-R3 live | 2026-12-16 | Focused, returned to garage | L1 PASS, D2 FAIL | Original G2 and G3 | settings/gt3-overhaul-20261217T015043Z-7-4.json | Tests/phase1-20261217T015043Z-7-4.log L6779–8896 |
| P1-R3 rollback | 2026-12-16 | Build 03 restored | L2 PASS | No new live run | No game report written | Layout/rollback-r3.log and rollback-l2.log |
| Pit-01 | 2026-12-17 | Garage flow, geometry, director, vehicle, HUD and route | Offline PASS, live P1 and P2 pending | D2 historical | No game report written | Pit/merged-check.log, merged-audit.log, timing.log, motion.log, director.log, lock.log, hud.log, overlay.log |
| Pit-01 live | 2026-12-17 | 2 laps, human, 3 AI Pro, focused yes, garage confirmed | Service 29.083 s, stationary 29.126 s, speed 53.601 km/h | P1 speeding | settings/gt3-overhaul-20261217T063146Z-9-6.json | ReviewPit/beamng.log L6011, 7008–7010, 7056–7071, 7093–7100, 7955–7957 |
| Pit-02 | 2026-12-17 | First P1 repair, AI traffic, mixed gate recording | Offline checks passed | Live P1 retest and P2 pending | No game report written | ReviewPit/check.log, audit.log, lock.log, director.log, envelopes.log |
| Additional start | 2026-12-17 | driver=ai, laps=2, carCount=4 | Started on pit build 01 during review and replaced latest JSON | Ineligible for P1 or P2 | settings/gt3-overhaul-20261217T070832Z-10-7.json | ReviewPit/additional.log L9217–9218, 9323, reason=green |
| Pit-01 additional stop | 2026-12-17 | 2 laps requested, 3 opponents, AI, focused=no | Stopped with one DNF | Ineligible for A2 or P2 | settings/gt3-overhaul-20261217T070832Z-10-7.json | Phase3/pre-phase3.log L9725–9726, 9874–9876 |
| AI-01 | 2026-12-17 | Traffic controller, passing, counters, garage and layout offline | Offline checks passed | Live A1–A5 pending | No game report written | Phase3/before.log, combined.log, check.log, audit.log |
| Pit-UI | 2026-12-17 | Pit strategy, alignment, crew, service, cleanup and regression fixtures | Offline checks passed | Live P1 retest and visuals pending | No game report written | Presentation/check.log, hud.log, artcheck.log, scene.log, envelopes.log, audit.log |
| Pit-UI human | 2026-12-17 | Human, focused per engine | Stopped before service | P1 retest unavailable | settings/gt3-overhaul-20261217T080519Z-2-1.json | R3/live.log L1855–1920 |
| Pit-UI AI | 2026-12-17 | 2 laps, 3 opponents, Pro Clean, AI player. User reports focused and back in garage. Engine focused=no | Pit visit confirmed, crew untextured, race stopped | P1 ineligible, A2 gap violations, timer error | settings/gt3-overhaul-20261217T080701Z-3-2.json | R3/live.log L2138–38899 |
| Pit-UV | 2026-12-17 | Textures, materials, garage and pit regression | Offline checks passed | P1 retest pending | No game report written | R3/validate.log, scene.log, check.log, audit.log |
| AI-candidate | 2026-12-17 | Traffic and timing, separate offline candidates only | Fixture results below | No live gate change | No game report written | R3/current.log, candidate.log |
| AI-04 | 2026-12-17 | Install requested Phase 3 timing and traffic changes together | Offline tests passed | Live A2, P2, D1 pending | No game report written | R4/installed.log, lifecycle.log, check.log, audit.log |
| AI-04 live | 2026-12-17 | 2 laps, 1 opponent, Pro Clean, AI player. Engine and user focused, user returned to garage | Both finished. Earlier timing error absent. Field and length ineligible | A2, P2, D1 unmeasured | settings/gt3-overhaul-20261217T084556Z-4-1.json | R5/live.log L1714,2375–3419 |
| AI-05 | 2026-12-17 | Pass planning, timer, pit and garage regression fixtures | Offline checks passed | Live validation pending | No game report written | R5/before.log, commit.log, traffic.log, check.log, audit.log |
| AI-05 live | 2026-12-17 | 5 laps, 6 opponents, Pro Clean, AI P1. User focused and returned to garage, engine focused=no | Finished, 3 cars flagged finished, 0 contacts and DNFs | A2 P2 D1 FAIL | settings/gt3-overhaul-20261217T152019Z-4-1.json | R6/live.log L2772–12677 with truncation at L11274 |
| AI-06 | 2026-12-17 | AI overlap and gap tests, garage, timer and route | Offline checks passed | Live A2 pending | No game report written | R6/before.log, after.log, traffic.log, previous.log, check.log, audit.log |
| P2 candidate | 2026-12-17 | Scheduling and fuel fixtures in scratch | Staged only | P2 still failed | No game report written | R6/wave-before.log, wave-after.log, pit-check.log |
| Pit-07 | 2026-12-17 | Combined pit strategy and BC1 texture installation | Offline checks passed | Live P2, graphics, A2 and D1 pending | No game report written | R7/wave.log, order.log, dds.log, scene.log, check.log, audit.log |
| Pace-08 | 2026-12-17 | GP merge, corner speed, trail braking and opponent wings | Offline checks only | A1 unmeasured, A2, P2, D1 pending retest | No game report written | R8/geometry.log, control.log, drive-after.log, check.log |
| Pace-08 live | 2026-12-17 | 5 laps requested, 6 opponents, AI P1 Pro Clean. User confirmed focus and garage. Engine focus mixed | Stopped during racing. One lap for each opponent, player car retired | A2 and D1 FAIL, A1 and P2 incomplete | settings/gt3-overhaul-20261217T174108Z-4-1.json | R9/live.log L2821–5622 |
| Pace-09 | 2026-12-17 | Downhill brake and throttle handoff | Installed, offline only | Live trial pending | No game report written | R9/check.log, settle-after.log, corner-installed.log, delta.log |
| Pace-09 A | 2026-12-17 | Race from garage, AI P1 Pro Clean, 5 laps requested and 6 opponents | Restart after a sand trap recovery and queue | A2 and D1 failed, P2 interrupted | settings/gt3-overhaul-20261217T181636Z-4-1.json | R10/live.log L2806–9764 |
| Pace-09 B | 2026-12-17 | Restart with same field | Stopped with 6 retirements | A2, P2 and D1 failed | settings/gt3-overhaul-20261217T185207Z-5-2.json | R10/live.log L10035–13089 |
| Recovery-10 | 2026-12-17 | Hazard handling in a race | Installed, offline checks only | Needs user run | No game report written | R10/hazards.js.log, check.js.log, map.log and audit.log |
| Staged work | 2026-12-17 | Pit scene, lateral space survey, telemetry export, metadata | Scratch only | No new gate verdict | No game report written | R10/pose.log, corridor.log, telemetry.log, polish.log |
| Crew-11 | 2026-12-17 | Requested installation of the staged pit presentation with Recovery-10 retained | Installed, no new user race | Live gates unchanged | No game report written | R11/scene.log, mesh.log, check.log, hazards.log and audit.log |
| Wide pass candidate | 2026-12-17 | Phase 3 surveyed straight and blocked-lane cases | Installed in Combined-12 | A3 remains unmeasured | No game report written | R11/traffic-before.log, traffic-after.log, sweep.log, verify-r3.log, verify-r5.log and verify-r6.log |
| Combined-12 | 2026-12-17 | User requested all staged work installed together and tested. Backup of build 11, install of the combined12 stage, offline checks, state and report update | Installed. Offline checks passed | No live gate rerun. A2, P2, D1 and D2 historical fails stand. A3-A6, W1-W2, R1-R3, S1-S4, G1-G6 UNMEASURED | No game report written | combined12/installed.sha256, test/check.js, integration.js, ui.mjs, layout/audit.js and phase3/r10/hazards.js runs on 2026-12-17 |
| C12-A | 2026-12-17 | Opening run | Stopped | Not a full race | No promotion | 20261217T212443Z-4-1 |
| C12-B | 2026-12-17 | Five laps, three opponents, AI drives P1 | Finished, wheel failure for 32970 | P2 PASS, zero-DNF requirement failed | D1 focused=no | 20261217T212702Z-7-2 |
| C12-C | 2026-12-17 | Storm | Stopped | Internal fallback | W1 remains unmeasured | 20261218T001554Z-8-3 |
| C13 | 2026-12-17 | Pit presentation and interface | Installed offline | L2 static PASS | Live checks pending | C13/installed.sha256 |
| C13 storm | 2026-12-17 | 3 AI, storm, 4 DNFs | Finished | A2 D1 | C:/Users/Rukky/AppData/Local/BeamNG/BeamNG.drive/current/settings/gt3-overhaul-20261218T021952Z-2-1.json | C:/tmp/gt3-mission/tests/weather14/storm13.log |
| C14 | 2026-12-17 | Garage, bookings and line | Installed offline | L2 static PASS, live pending | No game report | C:/tmp/gt3-mission/tests/garage14/installed.txt |
| C15 warm-up | 2026-12-17 | Build 15 garage warm-up, pit box path, race reset and pit HUD fix | Offline checks passed; not run live | L2 static PASS, live warm-up path/reset/HUD pending | No game report written | warmup15/check.mjs, run.mjs, warmup.mjs, combined15-test.log, integration13.log, audit15.log |
| C15 A | 2026-12-18 | 3 opponents, two AI stops | Stopped, 3 DNFs | No promotion | C:/Users/Rukky/AppData/Local/BeamNG/BeamNG.drive/current/settings/gt3-overhaul-20261218T063227Z-2-1.json | C:/tmp/gt3-mission/tests/service16/pre-install.log |
| C15 B | 2026-12-18 | Restart | Stopped before service | No promotion | C:/Users/Rukky/AppData/Local/BeamNG/BeamNG.drive/current/settings/gt3-overhaul-20261218T065359Z-3-2.json | C:/tmp/gt3-mission/tests/service16/pre-install.log |
| C16 | 2026-12-18 | Parking, support and crew | Installed offline | L2 static PASS, live pending | No game report | service16/installed.txt |
| C16 pit review | 2026-12-18 | Build 16 user pit stop run | 3 stops confirmed, 0 contacts, 1 DNF, wheelVisual prop_only | P1/P2 live still pending | settings/gt3-overhaul-20261218T072445Z-2-1.json | race17/live16.log |
| C17 | 2026-12-18 | Axle shared wheel set masking and stop offset | Installed offline | L2 static PASS, live pending | No game report | race17/installed.sha256, corners.log, pose.log, parking.log |
| C18 | 2026-12-18 | Planner straight check before following and hold-back cases | Installed offline | L2 static PASS, live pending | No game report | race17/holdback.log, holdback-before.log, control.log, test.js.log, integration.js.log, audit.js.log |
| Wear ON | 2026-12-17 | Requested by user. KTS wear preference switched on | `settings/kagoni_tyre_calibration/KTS_user_preferences.json` written as `schema=1, wear_enabled=true` | No mod file changed. Live effect not yet verified | No game report written | KTS `luukstyrethermalsandwear.lua` L9337-9390 reads `wear_enabled` on vehicle init and reset. Before this, no preference file existed, so KTS ran with `tyreWearEnabled=false`. Restart BeamNG before the next run. |

### Pre-baseline evidence from Phase 0 setup

All game paths below are relative to `C:/Users/Rukky/AppData/Local/BeamNG/BeamNG.drive/current/`. Code paths are relative to `mods/unpacked/scintillagt3races/`.

- Historical timings from MISSION_REPORT.md L83–91 are `421 samples at 1 Hz`, `Frame time median | 66.8 ms`, `Frame time p95 | 98.8 ms` and `PhysicsAndVLUA p95 | 39.45 ms`. The original gate table rounds the physics result differently. The detailed performance table is used here.
- Original start and racing evidence in MISSION_REPORT.md L24–32 includes `geared=7/7`, `attempt 1, no loss`, `100-108 km/h for all 7` at green plus two seconds, `20.0 s` to green, `0 contacts` since green and `4 DNF`. L78 says `Median ratio: 4.19. Minimum fgap: 3.10 m. Samples below 7 m: 2.` L20–21 records pre-existing damage and a counter reset. These measurements cannot establish D2 on the new layout.
- Saved garage choices in `settings/gt3-session-intent.json` have `updatedAt=1797443452`, `eventFormat=race`, `driverMode=ai`, `raceLaps=1`, `opponentCount=3`, `aiSkill=pro`, `aiRacecraft=assertive`, `gridSlot=3`, `raceDiagnostics=true`, `compound=supersoft`, `preheatMode=soaked`, `camera=pit`. The race-control preference in `settings/gt3-race-control.json` is `"enabled":true`.
- In the same intent file, `lastRun.gridSize=4`, `lastRun.raceLaps=1`, `lastRun.dnf=true`. The `lastRun.classification` rows for M. Jager and T. Carter each have `status=DNF, lap=1, reason=crash damage`. The rows for A. Rossi and L. Weber show `status=Finished, lap=5` with `bestLap=424.83051346615` and `bestLap=427.05601361766` seconds respectively. No lap count is inferred from this discrepancy. The garage reads saved intent in gt3SessionFlow.lua, while script.lua L2075–2083 takes the mission settings or default lap count.
- The initial `beamng.log` scan returned `total=9715 GT3=4204` including the final 400-line window. Its header was `0.00263 ... v 0.40.6.0 ... 2026-12-15 22:13:11 -0400`. Earlier entries included `452.29481 ... GT3-Contact ... car 23797 hit 23428 at 60 km/h`, `637.17613 ... AI 23797 DNF (severe_crash_damage)`, `771.78522 ... AI 23428 DNF (severe_crash_damage)`, then `54475.81498 ... Flowgraph state started: Finish Screen`. Elapsed log timestamps are unsuitable as lap times.
- The later start in that log has `56257.71001 ... launch roll from the pit box`, `56264.06097 ... formation confirmed on attempt 1, field ready to roll (0.7 s)`, `56275.05510 ... green_green_green/1.wav`, `56281.01132 ... GT3-Contact ... car 23797 hit 23428 at 72 km/h`, `56304.15024 ... payload ms=0.21 standings=4`, and `56306.52387 ... === GT3 Mission Stopped ===`. It is separate from the saved classification. A pre-existing engine error line was `56283.79869|E|GELua.core_input_actions.| Detected duplication of action: "scintilla__gt3_abs_down"`. Keep all Lua errors in future reviews regardless of source.
- BeamNG started a new log during preflight. The new scan in `tests/preflight.log` reads `2026-12-16 14:59:25 -0400`, `logLines=358 GT3=1 tail=358 LuaErrorLines=0`, `13.20191 ... GT3-Live| No matching active GT3 mission: nil` and `UNMEASURED (needs user run) - no settings/gt3-overhaul-last-run.json`. This log predates the code changes. There is no current field or focus measurement.

### Original static inventory and instrumentation before the baseline

- `C:/tmp/gt3-mission/tests/check.log` records `nodes=1039 first=-127.63,-2070.1,388.54 24hNodes=72 24hFirst=-666.921,-2540.134,390.907` from the selected `race.race.json` and the alternate `nordschleife_24h_custom.race.json`. Both GT3TrackMap/app.js L16 and GT3RaceControl/app.js L23 still contain `NODE_COUNT = 1039`. The original mission, route, surveyed model, calibrations, HUD, driver policy and car settings are unchanged.
- Read MK's weather Lua and metadata directly from the zip. The metadata field `mod_info/ML19RN2EK/info.json.version_string` is `1.2.2`. Phase 0 reports `backend=internal` with `weatherMode=fixed_mission_environment` for the mission's own fixed setup. No MK load, weather changes or new grip model in this build.
- Harness evidence in `check.log` includes `LuaJIT syntax files=33`, `planner revision=2026-12-15-battle-cap-hold pure + load checks=8`, `PASS assertions=63 disk report writes=0` and `PASS in-memory BeamNG pretty JSON pairs=14 build=gt3-p0-20261216-01`. Tests substitute game objects and filesystem handles. The real game load, timing buckets and file writes still need a user run.
- Run the offline checks from the mod root with Bun and `C:/tmp/gt3-mission/tests/check.js`. Use `C:/tmp/gt3-mission/tests/baseline.js` to read evidence after the user run. The latter checks file dates, build tag, archive, log ID, lap counts, field, focus, samples and p95 values. It issues no gate passes.
- The run starts after the garage accepts the request. One atomic pretty JSON snapshot goes to `settings/gt3-overhaul-<runId>.json` and the latest path at request, then at finish, failure or stop. A hard crash may leave only `status=requested`. Reject that snapshot and stale IDs. No periodic disk writes during racing.
- `laps`, `missionLaps` and `timingLaps` come from the garage, mission and active timing node respectively. Official `cars[].lapTimes` are seconds from race.lua L726–738, `historicTimes[].duration`. Valid HUD laps appear separately in `cars[].hudLaps`. Confirm results and Lua errors from the actual run and log.
- `gates.D2` records peak gearing, time, roll attempts, sticky loss, green timing and per-car snapshots. `followingGap.minM` uses all received follow-mode body gaps, without rounding or a speed cutoff. `followingGap.allModesMinM` is separate. The ratio uses nativeRacecraft.desiredFollowingGap. New lows are sent immediately. An abrupt end may omit queued vehicle messages or the last partial batch from the median. Inspect `cars[].lastProbeSec` and `followSamples` for coverage.
- Frame sampling uses the installed engine's `Engine.Debug.getLastPerformanceMetrics` and `Engine.isProgramFocused`, as in `lua/ge/extensions/telemetry/performanceSpatialSnapshot.lua` and `performanceMetrics.lua`. The sampler records one frame each elapsed second while racing, excludes pauses and never duplicates a stall. It sums timing buckets including limiter wait and excludes memory counters per MISSION_PROMPT.md §7.9. Only intervals continuously observed focused enter the median and nearest-rank p95. Missing focus is `unknown`, missing timings stay absent. Check `focused`, `frames.samples`, `frames.count`, `frames.physicsCount`, `frames.p95Ms`, `frames.PhysicsAndVLUAP95Ms` and the user's focus confirmation. A single-lap baseline cannot prove D1 or D2.


### Phase 0 live baseline

Evidence for **P0** comes from `settings/gt3-overhaul-20261216T192204Z-4-1.json` and the copy of `beamng.log` at `C:/tmp/gt3-mission/tests/baseline-20261216T192204Z-4-1.log`. Paths below use **Tests** for `C:/tmp/gt3-mission/tests/` and **Layout** for its `layout/` subfolder. **Archive** refers to that per-run JSON. The saved copy of the log protects the evidence from restart rotation. The archive and latest file matched at review, per Layout/evidence.log L2, SHA256 `142389a52b1b834b3ae454afb28ee16b3631acaa313c058dc15fe2856f2aebae`.

- Tests/baseline-audit.log L1–14 pairs `517.70876 ... run=20261216T192204Z-4-1 build=gt3-p0-20261216-01 ... reason=requested` with `536.86851 ... t=19.248 ... value=7 reason=green` and `1140.29105 ... reason=finished`. The game log has `1140.27112 ... Flowgraph state started: Finish Screen` and `1155.72330 ... GT3-Session ... camera cockpit`. The user confirmed return to the garage.
- Archive fields are `date=2026-12-16T19:22:04Z`, `status=finished`, `mode=race`, `laps=missionLaps=timingLaps=1`, `carCount=7`, `driver=ai`, `gridSlot=3`, `aiSkill=pro`, `aiRacecraft=clean`, `diagnostics=true`, `tyres.compound=supersoft`, `tyres.preheatMode=soaked`, `raceSec=442.20000658929`. The saved `settings/gt3-session-intent.json` now agrees on raceLaps, opponentCount=6, driverMode, gridSlot, aiSkill, aiRacecraft, raceDiagnostics, compound and preheatMode. This run resolves the lap selection for this case only.
- Archive `gates.D1` has `medianMs=67.695249999929`, `p95Ms=93.789599999923`, `PhysicsAndVLUAP95Ms=57.88670000004`, `count=physicsCount=594`. Log `1140.27711 ... value=frames=594 focused=no p95Ms=93.789599999923 physicsP95Ms=57.88670000004 dnfs=3 contacts=2 reason=summary`. User confirmed the window stayed focused throughout. The engine returned a conflicting result. Layout/evidence.log L4 counted `frames.samples[].focused` as `yes=594 no=8`, with `focused=no` at t≈557.09, 558.05, 559.00, 560.04, 561.09, 562.05, 565.02 and 566.07 s. Only continuously focused intervals contributed to the percentiles. Keep this baseline for comparison. D1 requires the focused five-lap test, clean log and no DNFs.
- Tests/baseline-audit.log L3–8 records `logLines=6328 GT3=1643 tail=400 LuaErrorLines=1421`. Full log counts were `GELua.core_input_actions. 1404`, `GELua.map 2`, `GELua.slotSystem 13` and `GELua.jbeam.fillSlots 2`. Layout/evidence.log L3 records `log 517.70876..1140.29641 errors=624 duplicateActions=624 otherErrors=0`. Example from the same boot is `340.03882 ... Detected duplication of action: "scintilla__gt3_timer_reset"`. These remain errors in the record.
- Original W1, W2, W3 and G1 thresholds were met on this layout. Archive `gates.D2` gives `maxGeared=7 total=7 stageSec=0.75000001117587 requestSec=8.1903145 rollAttempts=1 formationLost=false requestToGreenSec=19.248241 elapsedAtGreen=0`. W1 is measured from staging as defined in MISSION_PROMPT.md L43. Layout/evidence.log L5–6 and archive `sample2Sec=2.0186325 sample10Sec=10.0577994` give seven moving cars in each snapshot with minima `plus2=90.974140023008` and `plus10=32.656982054467` km/h.
- Original G2 failed. Archive `followingGap` gives `samples=15420 medianRatio=2.635240108246 minM=3.0299113796974 below7m=28 car=24051 kmh=40.786167289778 receivedSec=9.1992251`. The median cleared the threshold. The minimum violated the floor.
- Original G3 failed. Archive `contacts[]` gives `49.2` and `38.5` km/h. Game log L3178 and L3181 show `546.18450 ... car 24303 hit 24366 at 49 km/h` and `549.24259 ... car 24303 hit 24366 at 38 km/h`.
- Original G4 failed. Archive `dnfs[]` matches game log L4635, L5179 and L5317 with `896.29295 ... AI 24051 DNF (severe_crash_damage)`, `1126.23511 ... AI 24366 DNF (wheel_failure)` and `1133.26305 ... AI 24429 DNF (severe_crash_damage)`. Player ID 24051 was AI-driven.
- Archive `cars[].lapTimes` and Layout/evidence.log L8–14 give official seconds by car, 24114 = 425.25598861929, 24177 = 424.53567097715, 24240 = 423.45881717327 and 24303 = 420.27949582635. HUD lap durations differ, e.g. `24303 hudLaps.1=430.4500064142`. No clean pace claim. No baseline rerun requested.

### Phase 1 route and pit findings

The read-only source is `mods/Gheo_Nordschleife_2026V05112026.zip`. The working copy in `C:/tmp/gt3-mission/map-24h/` is outside the mod tree. **Level** means `levels/Gheo_Nordschleife_2026/` in that archive. **Group** means its `main/MissionGroup/`. **TT** means `gameplay/missions/gheo_nordschleife_2026/timeTrial/003-24hourTT/`.

- Level/info.json, Level/mainLevel.lua and Group/LAYOUTS/items.level.json identify the same level with hidden `Nordschleife_GP_NoArena`. Its `LAYOUTS/Nordschleife_GP_NoArena/items.level.json` has `Block_4_11`, `Block_4_21`, `Block_2_211`, `Block_2_111`, `GP_Chicane_12`, `GP_Arena12`, `GP_No_Turn21`, `Into_GP` and `GP_Chicane_Nords`.
- TT/info.json L92 names `24 Hour Circuit`. TT/race.race.json lists `defaultStartPosition`, `finalPosFwd` and `RollingStart`. TT/mainPrefab.prefab.json contains `Block_2_1111`, `Block_2_2111`, `Block_4_111`, `Block_4_211`, `GP_Arena121`, `GP_Chicane_121`, `GP_Chicane_Nords1`, `GP_No_Turn211`, `Into_GP1` and cones. The mission registers this map-owned prefab with the flowgraph once for collision refresh and teardown. The author’s TT timing origin is upstream of the selected custom GP line. See Layout/build.log `TT anchors` and Layout/audit.log L1–3 for the cyclic correspondence.
- Group/PlayerDropPoints/items.level.json supplies `SpawnSphere_GP.position=[-649.065857,-2527.25952,391.263763]` and `SpawnSphere_Pits.position=[-539.882141,-2367.54028,392.402618]`. Group/OBJs/Nav/GP-Strecke/items.level.json supplies `aiRoad_GP`, `aiRoad_G1`, `aiRoad_G2`, `aiRoad_G5`, `aiRoad_G6` and one-way pit road `aiRoad_G4`. Group/OBJs/Nav/Nords holds the Nordschleife roads. The pit lane wall, apron and building are geometry in Level/art/shapes/GP/GP.cdae, including `nurburgring-wall_pitlane`, `pitsasph` and `SM_NUR_BuildingPitlane`. The object references are in Group/OBJs/DAEs/GP/items.level.json and Group/OBJs/DAEs/Nordschleife/items.level.json. Layout/mesh.log records the GP, GP_Colmesh, Nordschleife and Nordschleife_Colmesh triangle counts.
- No individual numbered box transforms, multi-car race grid, or speed-limit zone were identified in the map objects or TT files. The pit road has no speed-limit field. The player uses the mapped GP bay with an offset to the doorway centre. AI warm up on separate GP grid slots, then the field stages on that grid. The service boxes and rules remain Phase 2 work. No legal pit speed was inferred from the geometry.
- Layout/build.js uses the mod’s `nordschleife_24h_custom.race.json` start and checkpoint order, the GP navigation branches, mapped pavement, and the common Nordschleife survey. The GP preferred spline was smoothed inside the measured corridor. No existing Nordschleife driving thresholds were retuned. The corner and calibration references moved with the corresponding road positions. The GP sectors reuse existing tuning profiles by bend type. Coast and steering are vehicle measurements, retained with their provenance and linked to the new hashes. No new physical measurement or runtime validation is implied.

### Phase 1 offline results

From the mod root, run `node C:/tmp/gt3-mission/tests/layout/audit.js`, `bun C:/tmp/gt3-mission/tests/layout/surface.js` and `bun C:/tmp/gt3-mission/tests/check.js`. The results below are for installed files.

- Layout/audit.log L1–3 gives `nodes=1268 lengthM=25368.88576042124 timingChordM=25328.54693632682 start=-666.921,-2540.134,390.907`, ordered `anchors=72 maxErrorM=0.4479344934128685` and TT `anchors=12 maxErrorM=3.003454941569718`. The chord sum, navigation station length and preferred spline length describe different paths.
- Layout/audit.log L4 and Layout/build.log `screen` give `surfaceRows=5075 probes=51 maxHeightErrorM=0.00012840544553682776 minNormalDot=0.9999999986840228`, `lineLengthM=25276.655813585545`, `samples=60900 peakStep=0.4393851407149182 footprintViolations=0 wallFootprintViolations=0`, `minRoadM=0.48981667037462784 minBarrierM=0.5586987248862745`. These are static samples of the reference line with a kinematic rear axle, cross sections and overlapping discs against mapped road bounds, selected barrier meshes and TT closures. They exclude runtime physics, traffic and alternate lines. The original live collision probes and map verification remain mandatory.
- Layout/audit.log L5 gives `grid=13 minSeparationM=1.8640629380857319 minYawDot=0.9999390411796456 formationM=24968.88576042124 bay=-539.5293012300001,-2367.1860144300003,392.402618 slats=13`. Layout/build.log `grid` gives static barrier margin `1.8594227880209675` m. The `aligned bay` line reports `lane yaw 224.77353807630178` and `door and radius 5..10 margin 1.4261086837550065 1.4843702747472265` m. The exit arcs are geometric checks. Actual steering and vehicle clearance require L1.
- Layout/audit.log L6–8 gives `sectors=65 kinkNodes=311,744,507,558,458 advisorySamples=2115 turns=122 passWindows=10 calibrations=4 stationShiftM=3843.593750049738`, `activeSourcesScanned=79 hudApps=4 svgPoints=1268` and `PASS L2 installed static only`. The source checksums are in that log and surface_model.json L139–150. The three broadcast timing sectors still use lap fractions. The 65 sections are driving regions. The advisory turn and pass data are geometry estimates. The unreferenced race2 route, separate scenario routes and developer-only `001-Rehearsal` retain their independent content.
- Layout/surface.log verifies rejection of an unverified map and stale hash, then loads the whole surface through nativeSurface650 with test context. It reports `timingPlanes=1268 maxProjectionM=6.650898285443e-7 gridTransforms=14 maxGridStationErrorM=0.010456140524184`, `startM=0.0 formationM=24968.885760421 surveyedPaceKmh=110.0` and `spawns=1 registered=1` on duplicate fixture calls. Layout/check.log reports `LuaJIT syntax files=33`, `PASS assertions=78 disk report writes=0`, `PASS in-memory BeamNG pretty JSON pairs=14 build=gt3-p1-20261216-01`. No live result comes from a fixture.

### Phase 1 live verdict for build gt3-p1-20261216-01

**Run 20261216T201822Z-4-1 is rejected for D2. L1 passed for the pit and rolling grid.** The live evidence below applies to the original Phase 1 build. The new grid requires its own live check.

- **Report** means `settings/gt3-overhaul-20261216T201822Z-4-1.json` under the BeamNG current folder. **Log** means the preserved `beamng.log` in `Tests/phase1-20261216T201822Z-4-1.log`. **Live check** means `Layout/live1-20261216T201822Z-4-1.log` from `live1.js`. L1 records the matching latest/archive SHA256 `a3a1092963c1dbb993fe42d40a08b9be8dba3f37bc017d6c3a8d5892f3b61f6e`. Tests/phase1-20261216T201822Z-4-1-audit.log L1–14 gives `expectedBuild=gt3-p1-20261216-01 newestCodeUtc=2026-12-16T19:55:30.311Z`, `387.11870 ... reason=requested`, `403.30293 ... reason=green`, `1276.85203 ... reason=finished`. The latest report remains the same after the user resumed the task.
- Report `status=finished mode=race carCount=7 requestedOpponents=6 laps=missionLaps=timingLaps=1 gridSlot=3 driver=ai aiSkill=pro aiRacecraft=clean diagnostics=true`, tyres `supersoft` and `soaked`. Log L8667 `1276.82928 ... Flowgraph state started: Finish Screen`, L8852 `1290.98205 ... camera cockpit`. User confirmed return to the garage and uninterrupted focus. The saved session intent agrees on choices. Live check L11–17 records five official finishers. Report car 24385 has `lapTimes[1]=560.87711038809` s and `hudLaps.1=576.85000859573` s. Keep the timing difference open.
- **L1 PASS**. Log L2789 `Verified 51 collision landmarks, maximum height error 0.00014m`, L2792 `Seated 6 racers on the race grid.` L3004 matches Report `route` with `value=-666.921,-2540.134,390.907 layout=Nordschleife_GP_NoArena_24h nodes=1268 lengthM=25368.885760421 formationM=24968.885760421 prefabId=24941 present=true reason=start_line`. Report `garage[]` and L3005 give `car=24385 ... errorM=0.060978232513971 ... reason=pit_box`. L3029 and `launchExit` give `kmh=27.14 displacementM=15.819993902941 reason=pit_roll`. Report `grid[]` and L3076–3082 agree for all seven unique slots. Live check L4–6 gives `maxErrorM=0.64690731966261 minDot=0.99991687072079`. Against the mapped mesh, the vehicle half-diagonal envelope around the reported origins gives estimated margins `staticPitWallMarginM=0.3230400902234165 minGridWallMarginM=2.996523166918996`. Oriented body separation with heading uncertainty gives `minPairClearanceM=1.8085759610007612`. These are computed clearances from measured positions. The six AI cars were circulating at request time (L3006–3011). The placement check uses the stopped player and the field at actual rolling staging. It does not establish stationary warm-up seating or the later G3 garage gate.
- **D2**, original MISSION_PROMPT.md L43–49, uses Report `gates.D2`, `followingGap`, `contacts[]`, `dnfs[]` and Live check L7–10. All original gates are required.

| Original check | Result | Measurement |
|---|---|---|
| W1 | PASS | `maxGeared=7 total=7 stageSec=0.75000001117587 requestSec=7.4614759` |
| W2 | PASS | `rollAttempts=1 formationLost=false`, Log L3109 confirms attempt 1 |
| W3 | PASS | Seven cars at `sample10Sec=10.0792104`, minimum `plus10[].kmh=147.4762126082` |
| G1 | PASS | `requestToGreenSec=16.2414472 elapsedAtGreen=0 sample2Sec=2.0082457`, minimum `plus2[].kmh=115.01868230876` |
| G2 | FAIL | `samples=8477 medianRatio=5.2485736206569 below7m=22 minM=4.2930743605704 car=24637 kmh=38.047019256726 receivedSec=20.7011976`. The minimum position was unavailable. The request-time grid cannot establish the cause. |
| G3 | FAIL | `contactCount=5`, all 24574 against 24385, Report `contacts[].kmh` = 7.5, 0.4, 0.1, 0.1, 0.1. Log L3395, 3496, 3545, 3555, 3563. All five count. |
| G4 | FAIL | Log L4907 `540.55907 ... AI 24574 DNF (recovery_no_progress)` and L4968 `544.59263 ... AI 24763 DNF (recovery_no_progress)`. Report `dnfs[]` agrees. |

The first race on this route improved the minimum gap and DNF count over P0 but increased contacts from two to five. Log L3261–3262, 3305–3306 and 3445–3446 record `surface_drop` for 24385 at station 2069 m and 125 km/h, 24574 at 2070 m and 111 km/h and 24763 at 2056 m and 112 km/h. Incident end samples L3302, 3346 and 3486 give offsets −2.4, −2.6 and −2.7 m. Live check L18–22 estimates right body margins −1.189, −0.881 and −0.938 m at these departures from the rounded trace coordinates. The first contact followed both involved cars leaving the paved line. Log L4866 and L4927 place the retirements at 2093 m and 2081 m. The common departure and approach justify a local correction. The logs cannot establish that geometry was the only cause.

**D1 UNMEASURED (needs user run)**. Report `gates.D1`, Live check L2–3 and Log `1276.83389 ... value=frames=683 focused=no p95Ms=99.27679999987 physicsP95Ms=58.194699999945 dnfs=2 contacts=5 reason=summary`. Median 69.005800000014 ms. User confirmed focus. Engine samples counted `yes=683 no=186`. Keep the conflicting evidence and exclude intervals flagged no. The one-lap p95 exceeds the 98.8 ms reference. The race interval `387.11870–1276.86393` shows `logErrors=2730 duplicateInputs=2730`. Tests/phase1-20261216T201822Z-4-1-end-review.log L3–8 records the later full boot scan `logLines=11679 GT3=4369 tail=400 LuaErrorLines=3147`, including 3130 core_input_actions, 2 map, 13 slotSystem and 2 jbeam.fillSlots. The later tail includes `12482.08161 ... Detected duplication of action: "scintilla__gt3_abs_down"` and `12483.51672 ... === GT3 Mission Stopped ===`. No later race report was present.

### Phase 1 D2 repair attempt 1, build gt3-p1-20261216-02

This attempt replaces the tight launch spacing and the failed GP approach calibration. It retains the verified 24h layout, timing nodes, physical road bounds, AI code, gap floor, contact counting, recovery and DNF rules. The wider stagger addresses a possible opening compression problem. The D2 gap timestamp is the time a telemetry batch arrived and does not prove the location. Per-car minima now include a separately named receipt position.

- Layout/build-r1.log `GP S insetM 0.65 rowPitchM 28 staggerM 14` and `screen` show the shifted preferred line and `samples=60900 footprintViolations=0 wallFootprintViolations=0`. Layout/audit-r1.log L1–8 verifies unchanged checkpoint order and physical pavement limits, `grid=13 minSeparationM=9.131547788637846` and `PASS L2 installed static only`. Layout/surface-r1.log verifies rear depth by field size, including `size=7 rearDepthM=84.0 kmh=110.0` and `size=13 rearDepthM=168.0 kmh=110.0`. These are static geometry and calculated pace, separate from live moving gaps.
- Layout/approach-r1.log compares the original and revised GP inputs with the same Lua planner on fixed paths. For a −2.4 m offset, `at2000Kmh=198.82->176.30 at2045Kmh=156.35->138.50 at2070Kmh=165.28->145.77 rightMarginM=0.839->1.489`. All four sampled lines gained theoretical right-side space and lower planned speeds. The test excludes real tyre slip, other cars and transients.
- Layout/check-r1-stage.log verifies `PASS assertions=81 disk report writes=0` and the additional per-car diagnostics. Layout/installed-check-r1.log gives `LuaJIT syntax files=33 PASS assertions=78 disk report writes=0` and `PASS in-memory BeamNG pretty JSON pairs=14 build=gt3-p1-20261216-02`. Layout/install-r1.log gives per-file verified hashes and changed line ranges. Live L1 and D2 on this revision are UNMEASURED (needs user run).

### Phase 1 live verdict for gt3-p1-20261216-02

**L1 PASS and D2 FAIL.** The user confirmed focus loss and a return to the garage. The completed race counts for placement and regression. It cannot qualify for focused performance. Both starts used the same repair, so this consumes one D2 repair attempt.

Here **Archive** means `settings/gt3-overhaul-20261217T002324Z-5-2.json`. **Log** means the beamng.log snapshot `Tests/phase1-20261217T002324Z-5-2.log`. **Review** means `Layout/live2-20261217T002324Z-5-2.log`. Review L1 verifies identical latest and archive SHA256 `65e5e4d550bfcee077242d973f68c7ef869e076f100543056c5e8752c73c3ad3`. Tests/phase1-20261217T002324Z-5-2-audit.log L1 gives `newestCodeUtc=2026-12-17T00:04:00.905Z`. Log L4267, 4378 and 9593 show `392.99745 ... reason=requested`, `410.15973 ... value=7 reason=green`, `1181.88797 ... run=20261217T002324Z-5-2 build=gt3-p1-20261216-02 ... reason=finished`. Archive fields show `mode=race laps=missionLaps=timingLaps=1 carCount=7 driver=ai gridSlot=3 aiSkill=pro aiRacecraft=clean diagnostics=true tyres.compound=supersoft tyres.preheatMode=soaked`.

| Check | Result | Evidence |
|---|---|---|
| L1 | PASS | Log L4259 `value=-666.921,-2540.134,390.907 layout=Nordschleife_GP_NoArena_24h nodes=1268 lengthM=25368.885760421 formationM=24968.885760421 prefabId=24611 present=true`. Archive garage, launchExit and grid compared with mapped pavement, target yaw, bodies and barriers in Review L4–6. `pitErrorM=0.060860424594047 staticPitWallMarginM=0.3244024183251235 pitExitMarginM=4.612389723102651` and `grid=7 maxErrorM=0.63674048302031 minDot=0.99992361594426 minGridWallMarginM=3.027800314015421 minPairClearanceM=8.936778149497348`. The six moving garage entries at request are separate from the occupied rolling seats. |
| W1 | PASS | Archive gates.D2 `maxGeared=7 total=7 stageSec=0.75000001117587 requestSec=8.7501426`. MISSION_PROMPT.md L43 measures from STAGING_ROLLING. |
| W2 | PASS | gates.D2 `rollAttempts=1 formationLost=false`. |
| W3 | PASS | Review L7 and gates.D2.plus10 `minKmh=159.85249089036 sampleSec=10.029507`. |
| G1 | PASS | gates.D2 `requestToGreenSec=17.2283028 elapsedAtGreen=0 sample2Sec=2.0665432`, Review L8 `plus2MinKmh=104.7466982733`. |
| G2 | FAIL | Archive followingGap `samples=8864 medianRatio=4.765042973036 below7m=137 minM=1.157423233076 car=24244 kmh=69.686121798225 receivedSec=20.0767021`. Build 01 had `below7m=22 minM=4.2930743605704`. The ratio clears the threshold. The minimum violates the 7 m floor. |
| G3 | PASS | Archive `contactCount=0 gates.D2.contacts=0`, Review L9 `G3=0`. Empty contacts encoded as {}. No matching contact lines. |
| G4 | FAIL | Archive `gates.D2.dnfs=2`. Log L5092 `519.62366 ... AI 24307 DNF (recovery_no_progress)` and L6212 `601.43869 ... AI 24370 DNF (recovery_no_progress)`. |

Layout/r2-input.log L7–11 projects cars[].minimumFollow.posAtReceipt onto the route. `car=24244 below7m=8 ... receiptS=331.196`, `24370 ... 28 ... 342.361` and `24433 ... 41 ... 327.452` point to the first hairpin. `24307 ... 60 ... 902.863` points to the next sequence. Each position belongs to a minimum's batch receipt, so it cannot locate every short gap. Log L4470–4471 and 5050–5051 show `24307 surface_drop at 66 km/h` at `station=1057 m` near Ford Curve and retirement at `station=1064 m`. Log L5500–5501 and 5540 show `24370 surface_drop at 142 km/h` at `station=3325 m` in the GP kink and `yaw=+1.42 ... mode=attack reason=outside_tracking_envelope`. Neither recorded DNF occurred at Schumacher S. These observations do not isolate the cause.

Review L9–17 and Archive cars[].finished and lapTimes show three finishers. `settings/gt3-session-intent.json` lastRun.classification records Rossi, Weber and Jager as Finished, Carter and Novak as Unfinished, Voss and Burton as DNF. Log L9538–9539 show `1177.72035 ... car 24244 ... kmh=180` and `1177.91260 ... car 24433 ... kmh=133` shortly before L9591 `1181.86710 ... Flowgraph state started: Finish Screen`. Mission script.lua L1981–1988 captures classification at that transition. Neither unfinished car had a recorded lap or retirement. Review L11 still shows `car=24055 ... official=[514.26308504254] hud={"1":542.15000807866}`. Log L9775 `1195.89810 ... camera cockpit` and user confirmation document the return.

**D1 UNMEASURED (needs user run).** Log L9592 `1181.87144 ... value=frames=477 focused=no p95Ms=107.64400000005 physicsP95Ms=55.078699999967 dnfs=2 contacts=0 reason=summary`. Review L2–3 `samplesYes=477 samplesNo=288`, `logErrors=2730 duplicateInputs=2730` during the race. The audit L3–8 counts `logLines=9945 GT3=1854 tail=400 LuaErrorLines=3605`, grouped as 3588 core_input_actions, 13 slotSystem, 2 map and 2 jbeam.fillSlots errors in the captured boot log. No claim of an error-free run.

**Earlier stopped start excluded.** `settings/gt3-overhaul-20261217T002103Z-4-1.json`, Layout/r2-input.log L1–6 and Log L3906 `378.48319 ... reason=stopped` identify a different start. Its followingGap shows `below7m=70 minM=4.5689982830527`. Log L3050–3051 `24055 surface_drop at 121 km/h` at `station=1631 m` on the Dunlop descent and L3812–3813 `24433 retire:severe_crash_damage` at `station=1646 m` informed the route calibration only.

### Phase 1 D2 repair attempt 2, build gt3-p1-20261216-03

The wider grid coincided with worse G2, so it is reverted. The restored race file matches the original Phase 1 SHA256. Only the start transforms differed. The Schumacher S preferred line and calibration remain in place. The route calibration now requests earlier braking and lower planned speeds through the sections flagged above. These are candidate inputs to the existing planner. Driving code, battle logic, geometry limits, retirement rules, gap sampling and thresholds are unchanged.

- Layout/audit-r2.log L1–8 gives `nodes=1268 lengthM=25368.88576042124`, `surfaceRows=5075 probes=51 ... sweep=60900`, `grid=13 minSeparationM=1.8640629380857319`, `routeSHA=801e66f25ceeb75313cace18c725287f25c792d6917b0de16b13dd185069ada0 lineSHA=d2360d763b0be2c0804e6b4118d083ec5c65e848b73d6fe2cbe739eb8d5bc325` and `PASS L2 installed static only`. The initial staged audit caught stale coast linkage. All calibration hashes were refreshed before installation. The restored two-column grid is checked against the original file, physical clearance across columns and a longitudinal gap above 7 m within each column. The live G2 floor remains 7 m for every follow sample.
- Layout/surface-r2.log L1–10 checks the formation survey and projection. `formation size=7 rearDepthM=45.0 kmh=110.0`, `gridTransforms=14 maxGridStationErrorM=0.010456140524184` and `PASS prefab reuse in flowgraph fixture spawns=1 registered=1`.
- Layout/approach-r2.log L1–19 compares the same Lua planner before and after at offsets 0 and ±1 m. Centerline planned speeds 65 m before stations 350, 900, 1055, 1630 and 3290 m changed in km/h by `155.38->139.24`, `174.77->151.45`, `160.88->139.81`, `179.89->161.01` and `239.06->206.07`. Schumacher S at station 2045 retained `approach(-65m)Kmh=195.13->195.13 bendKmh=136.07->136.07`. These are offline calculations, with no live traffic or slip prediction.
- Layout/check-r2-stage.log L2–5 `PASS assertions=81 disk report writes=0`. Layout/installed-check-r2.log L2–5 `LuaJIT syntax files=33`, `PASS assertions=78 disk report writes=0`, `PASS in-memory BeamNG pretty JSON pairs=14 build=gt3-p1-20261216-03`. Layout/install-r2.log L1–10 records matching backup and installed hashes. L1 and D2 on this revision are UNMEASURED (needs user run).

### Phase 1 live verdict for gt3-p1-20261216-03

**L1 PASS, D2 FAIL.** The user confirmed uninterrupted focus and return to the garage. Engine focus agrees. Tests/phase1-20261217T004931Z-4-1-audit.log L1–14 shows `expectedBuild=gt3-p1-20261216-03 newestCodeUtc=2026-12-17T00:42:40.339Z`, followed by the new race. Here **Archive** is `settings/gt3-overhaul-20261217T004931Z-4-1.json`, **Log** is the beamng.log copy `Tests/phase1-20261217T004931Z-4-1.log`, and **Review** is `Layout/live2-20261217T004931Z-4-1.log`. Review L1 matched the archive and latest report, SHA256 `b4d64f5d690d9286cb750020a0a235272b46a79dd2aa4238b424c2364ec8dca6`. Log L2690, 2807, 8186 and 8188–8189 give `131.17322 ... reason=requested`, `148.01745 ... reason=green`, `952.39038 ... Flowgraph state started: Finish Screen` and `952.41631 ... run=20261217T004931Z-4-1 build=gt3-p1-20261216-03 ... reason=finished`. L8369 `966.63160 ... camera cockpit` followed the finish screen.

Archive fields were `mode=race driver=ai gridSlot=3 carCount=7 aiSkill=pro aiRacecraft=clean diagnostics=true laps=missionLaps=timingLaps=1 tyres.compound=supersoft tyres.preheatMode=soaked`. W1–G4 refer to MISSION_PROMPT.md L43–49. Review L7–10 uses gates.D2 and followingGap.

| Check | Verdict | Evidence |
|---|---|---|
| L1 | PASS | Log L2574 `Verified 51 collision landmarks, maximum height error 0.00014m`. L2682 `value=-666.921,-2540.134,390.907 layout=Nordschleife_GP_NoArena_24h nodes=1268 lengthM=25368.885760421 formationM=24968.885760421 prefabId=24574 present=true reason=start_line`. Review L4–6 matched garage, launchExit and grid positions with Log and surveyed road, barriers and body bounds. `pitId=24018 pitErrorM=0.060947747555858 staticPitWallMarginM=0.3230400902234165 pitExitMarginM=5.071361573420868`, `grid=7 maxErrorM=0.64739666473941 minDot=0.99991678498227 minGridWallMarginM=2.996393174325938 minPairClearanceM=1.8084658595832241`. Six moving warm-up cars were checked at actual staging. |
| W1 | PASS | `maxGeared=7 total=7 stageSec=0.75000001117587 requestSec=8.2854128`. The 8 s limit applies from STAGING_ROLLING. |
| W2 | PASS | `rollAttempts=1 formationLost=false`. Log L2793 `formation confirmed on attempt 1, field ready to roll (0.8 s)`. |
| W3 | PASS | gates.D2.plus10 minimum `119.96952835955` km/h at `sample10Sec=10.0253788`. |
| G1 | PASS | `requestToGreenSec=16.9089542 elapsedAtGreen=0 sample2Sec=2.0508192`, plus2 minimum `115.87289555342` km/h. |
| G2 | FAIL | Archive followingGap `samples=9835 medianRatio=4.9027287304215 below7m=87 minM=0.59599425487063 car=24396 kmh=32.89139366567 receivedSec=21.8703867`. Median above 0.75. Minimum below 7 m. Build 02 had `below7m=137 minM=1.157423233076`. The count fell but the minimum worsened. |
| G3 | PASS | `contactCount=0 gates.D2.contacts=0`, Review L9 `G3=0`, no GT3-Contact events in the race interval. Incident damage is recorded separately. |
| G4 | FAIL | `dnfCount=2 gates.D2.dnfs=2`. Log L7597 `519.79504 ... AI 24270 DNF (severe_crash_damage)` and L7603 `519.84844 ... AI 24333 DNF (severe_crash_damage)`. Review L9–17 `finished=5`, five official laps and two retirement rows. |

**Spacing.** Layout/r3-input.log L6–9 projects each minimum's receipt position from Archive cars[].minimumFollow.posAtReceipt. `car=24396 below7m=80 ... receiptS=328.815`, `car=24207 below7m=3 ... receiptS=329.62`, `car=24018 below7m=4 ... receiptS=400.299`. Log L3070 `172.00236 ... car 24396 mode=follow opp=24207 gap=3.4 fgap=0.9 ... kmh=15` independently shows close following. The projected plus10 rows in Layout/r3-input.log show 24207 at `24.077/-2.361/143.699` and 24270 at `23.575/0.814/144.916` (station, lateral position, km/h). They were nearly level across the straight. The first hairpin was the local focus of the minima. A receipt position cannot establish where each sample occurred or prove why the field compressed.

**Departures.** Sector names come from Layout/r3-input.log final rows and the route's pathnode sector names. Log L5398–5399 `24018 surface_drop at 67 km/h` at `station=2836 m` in GP Right and L5521–5522 `impact+61 at 7 km/h` at `station=2845 m`. The player car recovered and finished, Review L11 `official=[595.64721182076] hud={"1":595.65000887588}`. Log L7463–7464 `24333 surface_drop at 125 km/h` at `station=10858 m`, then L7555–7556 `retire:severe_crash_damage at 46 km/h` at `station=10933 m` in Metzgesfeld. Log L7512–7513 `24270 retire:severe_crash_damage at 66 km/h` at `station=11388 m` in Kallenhard, L7553 `yaw=+3.53 ... reason=outside_tracking_envelope`. These were separate recorded locations. The zero car contact count does not mean a damage-free race.

**D1 UNMEASURED (needs user run).** Review L2–3 `samplesYes=803 samplesNo=0` and gates.D1 `medianMs=65.242799999965`. Log L8187 `frames=803 focused=yes p95Ms=88.677899999993 physicsP95Ms=52.464699999973 dnfs=2 contacts=0 reason=summary`. Frame p95 is below the 98.8 ms reference, but this was one lap, with retirements and errors. Review L2 `logErrors=2730 duplicateInputs=2730` during the race. The audit L3–8 reports `logLines=10708 GT3=3805 tail=400 LuaErrorLines=3059`, including 3042 core_input_actions duplicates, 13 slotSystem, 2 map and 2 jbeam.fillSlots errors. Repeated input definitions remain unresolved.

### Phase 1 D2 repair attempt 3, build gt3-p1-20261216-04

This is the final allowed D2 repair. It changes the 24h starting layout and its route calibration. The first hairpin risk and brake reserve entries from attempt 2 are removed because the minimum gap regressed there. The other GP inputs remain. The new file uses a single line of cars with an immediate leader per slot. The shorter roll keeps the rear on the surveyed approach and moves the green closer to the timing line. GP Right, Metzgesfeld and Kallenhard use the planner's existing local risk and brake reserve inputs. Driving algorithms, scoring, contact records, recovery and retirement rules remain unchanged. The offline checks cannot establish the live spacing or DNF outcome.

- Layout/prepare-r3.log L1–2 records `pitchM 32.5 rollM 260 greenM 50` and `roll center body bounding circle clearance 1.810629265512425` in metres. The formation anchor is a reference at pole, never an extra racer. Layout/audit-r3.log L1–8 `nodes=1268 lengthM=25368.88576042124`, `surfaceRows=5075 probes=51 ... sweep=60900`, `grid=13 minSeparationM=27.468016377662337`, `routeSHA=089574b90b399e6628a11d016a1fd6c40a151e41d81443e1d35da80fc6d9d649 lineSHA=d2360d763b0be2c0804e6b4118d083ec5c65e848b73d6fe2cbe739eb8d5bc325` and `PASS L2 installed static only`. The audit confirms the race file differs only in start transforms. Layout/surface-r3.log L1–10 `formation size=7 rearDepthM=195.0 kmh=110.0`, `gridTransforms=14 maxGridStationErrorM=0.006841819944384` and `PASS prefab reuse in flowgraph fixture`.
- Layout/roll-r3.log L1–5 runs the session's stage, planner formation pace, countdown and green code with mocked car motion for field sizes 1, 7 and 13. `fixture size=7 player=P3 dt=0.05 constantPaceKmh=110.0 countdownAndRollSec=6.95 distanceBeforeLineM=47.64` and `PASS offline slot order, leader links, pace caps, countdown and timing reset with mock cars`. The offline interval starts at the roll, excluding garage and staging.
- Layout/approach-r3.log L1–28 compares the same planner at offsets 0 and ±1 m. Centerline planned km/h 65 m before stations 2835, 10795, 10855 and 11375 changed by `160.59->141.42`, `206.82->182.41`, `175.84->163.53` and `184.99->161.03`. The rollback at station 350 restored `139.24->155.38`. Ford Curve, Dunlop, Schumacher S and the GP kink remained unchanged in the fixture. All three installed geometry, roll and planner test logs matched the staged logs.
- Layout/check-r3-stage.log L2–5 `PASS assertions=81 disk report writes=0`. Layout/installed-check-r3.log L2–5 `LuaJIT syntax files=33`, `PASS assertions=78 disk report writes=0`, `PASS in-memory BeamNG pretty JSON pairs=14 build=gt3-p1-20261216-04`. Layout/install-r3.log L11 confirms the backup and stage hashes. L1 and D2 on this build are UNMEASURED (needs user run).

### Phase 1 live verdict for gt3-p1-20261216-04

**L1 PASS. D2 FAIL on original G2 and G3. Stop after repair 3 of 3.** The user confirmed uninterrupted focus and return to the garage. The engine agrees on focus. The single-file grid cleared the barriers at placement. Spacing later fell below the floor and two cars made contact.

#### Evidence for the completed race

- Archive `C:/Users/Rukky/AppData/Local/BeamNG/BeamNG.drive/current/settings/gt3-overhaul-20261217T015043Z-7-4.json` matched `settings/gt3-overhaul-last-run.json` with SHA256 `a89fb1c9a9fc6a11c06f4276d8deecbe635bd5d10304eb636684f05cf26cc36e`. The original `beamng.log` was copied to `C:/tmp/gt3-mission/tests/phase1-20261217T015043Z-7-4.log` (Log). Tests means `C:/tmp/gt3-mission/tests/`, Layout means its `layout/` subfolder. Review is `Layout/live2-20261217T015043Z-7-4.log`. Cross-check is `Layout/verdict-20261217T015043Z-7-4.log`.
- Tests/phase1-20261217T015043Z-7-4-audit.log L1–14 gives `expectedBuild=gt3-p1-20261216-04 newestCodeUtc=2026-12-17T01:31:55.196Z`. Log L6787, 6897, 8710–8713 and 8896 give `608.84670 ... run=20261217T015043Z-7-4 build=gt3-p1-20261216-04 ... reason=requested`, `625.06795 ... t=16.280 ... value=7 reason=green`, `1384.86672 ... Flowgraph state started: Finish Screen`, `1384.88766 ... reason=finished` and `1399.00348 ... camera cockpit`. Only L6787–8713 count for race events.
- Archive fields give `status=finished mode=race laps=missionLaps=timingLaps=1 carCount=7 aiSkill=pro aiRacecraft=clean driver=ai gridSlot=3 diagnostics=true tyres.compound=supersoft tyres.preheatMode=soaked`.

| Check | Verdict | Measurement and source |
|---|---|---|
| L1 | PASS | Log L2766 `Verified 51 collision landmarks, maximum height error 0.00014m`. L6779 `value=-666.921,-2540.134,390.907 layout=Nordschleife_GP_NoArena_24h nodes=1268 lengthM=25368.885760421 formationM=25108.885760421 prefabId=24697 present=true reason=start_line`. Review L4–6 matched garage, launchExit and grid to individual logged positions, route targets and body bounds. `pitErrorM=0.060864149993018 staticPitWallMarginM=0.3240334032300307 pitExitMarginM=4.735604761470782` and `grid=7 maxErrorM=0.6332859927772 minDot=0.99994649469593 minGridWallMarginM=5.049226573407194 minPairClearanceM=27.68784818979296`. These are estimated clearances at placement. |
| W1 | PASS | Archive gates.D2 `maxGeared=7 total=7 stageSec=0.75000001117587 requestSec=7.7073602`. MISSION_PROMPT.md L43 uses 8 s from staging. |
| W2 | PASS | gates.D2 `rollAttempts=1 formationLost=false`. Log L6818 `formation pace 110 km/h over 260 m of roll`. |
| W3 | PASS | gates.D2.plus10, Review L7 `minKmh=197.9937160316 sampleSec=10.0201736`. |
| G1 | PASS | gates.D2 `requestToGreenSec=16.2798044 elapsedAtGreen=0 sample2Sec=2.0787016`. Review L8 `plus2MinKmh=116.37596044907`. |
| G2 | FAIL | Archive followingGap `samples=14803 medianRatio=2.4367854158498 below7m=99 minM=-0.07715108146533 car=24459 kmh=48.911772734464 receivedSec=576.6520231`. The median clears 0.75. The minimum violates the 7 m body-gap floor. Only follow mode counts. |
| G3 | FAIL | Archive `contactCount=1 gates.D2.contacts=1`, contacts entry `a=24522 b=24459 kmh=20.4 phase=RACING raceTime=12.700000189245`. Log L6927 `644.49621 ... GT3-Contact ... car 24522 hit 24459 at 20 km/h`. L6928–6929 and 6970–6971 record impacts at stations 330 m and 335 m in the GP short hairpin. |
| G4 | PASS | Original retirement gate in MISSION_PROMPT.md L49. Archive `dnfCount=0 gates.D2.dnfs=0`, empty dnfs, no car.dnf and no matching Governor DNF lines. Cross-check L1–9 verifies classifications, retirements and finish counts separately. |

**Finish coverage.** Review L10 prints G4 false because the older offline checker also required every car to complete a lap. That extra requirement is separate from the specified zero-retirement gate. The report writer reads script retirements and race-state DNF flags in overhaulReport.lua L256–274, 332–343. Cross-check L8 gives `G4 retirements only true official finishes 3 unfinished 4`. Archive cars[].finished and lapTimes and settings/gt3-session-intent.json lastRun.classification agree. Rossi, Weber and Jager finished. Carter, Burton, Voss and Novak were unfinished. Log L8309–8312 still shows `car 24333 ... kmh=196`, `24396 ... kmh=169`, `24459 ... kmh=141`, `24522 ... kmh=124` just before the finish screen. No retirement or extra finish was inferred.

**Spacing diagnosis.** Cross-check L1–7 projects cars[].minimumFollow.posAtReceipt. Five minima were received near the first hairpin, between `receiptStationM 322.39` and `339.81`. Voss's minimum was received later at `batchReceiptSec 576.6520231 receiptStationM 18306.70 Hohe Acht Apex`. Receipt locations are approximate. A negative longitudinal gap alone does not establish a second collision. The first-hairpin incident is separately corroborated by Log L6927.

**Earlier starts excluded.** The same build produced three stopped archives under settings. Cross-check L10–12 and Log L3156–3157, 5915–5916 and 6516–6517 confirm `reason=stopped` for each. These are separate starts within the same repair attempt. Their events are excluded from the completed race.

| Archive | followingGap.below7m | contactCount | dnfCount |
|---|---:|---:|---:|
| gt3-overhaul-20261217T014441Z-4-1.json | 36 | 0 | 2 |
| gt3-overhaul-20261217T014530Z-5-2.json | 116 | 1 | 1 |
| gt3-overhaul-20261217T014938Z-6-3.json | 24 | 1 | 3 |

**D1 UNMEASURED.** Log L8711 `frames=758 focused=yes p95Ms=97.982599999909 physicsP95Ms=55.132400000048 dnfs=0 contacts=1 reason=summary`. Review L2–3 `samplesYes=758 samplesNo=0`, `medianMs=67.397400000004`. This was one lap. D1 requires five laps and zero Lua errors. Review L2 and Cross-check L9 give `logErrors=324 duplicateInputs=312` and `Lua errors 312 scene errors 12` during the race. Log L7502–7513 includes `Failed to find Sceneobject in SceneOctree` and `Render octree fixed`. The full audit L3–8 records `logLines=9292 GT3=3018 tail=400 LuaErrorLines=1967`, including 1950 duplicate input errors, 13 slotSystem, 2 map and 2 jbeam.fillSlots errors.

#### Rollback and stop

The previous completed build 03 recorded `followingGap.minM=0.59599425487063 below7m=87 contactCount=0 dnfCount=2` in settings/gt3-overhaul-20261217T004931Z-4-1.json. Build 04 reduced retirements but worsened the minimum gap and contact count. Section 5 rules 3 and 7 require rollback and a stop after the third repair. The exact build 03 files were restored, including its original build tag. Build 03 itself failed G2 and G4. That rollback ended at build 03. A separate build 05 appeared later. The latest live evidence remains the build 04 archive.

Layout/rollback-r3.log L1–11 lists the SHA256 changes and confirms `PASS backed up 11 files, restored 10 exact build 03 files`. Layout/rollback-l2.log L7–8 shows `routeSHA=801e66f25ceeb75313cace18c725287f25c792d6917b0de16b13dd185069ada0` and `PASS L2 installed static only`. Layout/rollback-check.log L2–5 gives `LuaJIT syntax files=33`, `PASS assertions=78 disk report writes=0` and `build=gt3-p1-20261216-03`. Layout/rollback-surface.log L8–10 verifies the original formation and prefab. These results verify the files on disk. BeamNG was left running in the garage.

### Initial pre-run record · gt3-p2-20261217-01

The user requested "Work on Phase 2" after the Phase 1 stop. D2 remains failed at the original limit. This work does not make another D2 attempt. The one-lap report last saved in settings/gt3-overhaul-last-run.json still identifies buildTag=gt3-p1-20261216-04 and runId=20261217T015043Z-7-4. beamng.log at 615.39298 records "run=20261217T015043Z-7-4" and "reason=rolling_grid". No Phase 2 race has been scored.

A separate recovery edit appeared during testing. The original scratch check.log ended in "build=gt3-p1-20261216-05" and the initial pit tag audit failed. The new nativeAi.lua recovery blocks at 6166–6178 and 6277–6288, nativeRaceHealth.lua and the one-lap tag were preserved. They have no qualifying live result here. Multi-lap races write buildTag=gt3-p2-20261217-01 and baseBuildTag=gt3-p1-20261216-05. The two garage fixtures in Pit/merged-check.log L4–5 verify that selection. All other formats retain the base tag. Any later recovery changes need another integration check.

**Offline evidence only.** Pit/ means C:/tmp/gt3-mission/tests/pit/. Tests ran in JavaScript and Fengari with engine doubles, on-disk Lua and map samples.

- Pit/merged-check.log L2, L4–7 records "LuaJIT syntax files=36", "laps=2 cars=2", "laps=5 cars=7", "PASS assertions=89 disk report writes=0" and "PASS in-memory BeamNG pretty JSON pairs=18". Pit/merged-audit.log L8 records "PASS L2 installed static only". Pit/recovery.log L1–4 covers the separate recovery edits.
- Pit/lane.log L2 gives the player marker as "player [ -534.2283780292709, -2375.9139718289734, 392.60415786721865 ]". Pit/timing.log L1 records "timing intersections=533 box routes=13 minPlaneMarginM=4.623040313786121 ground/wall violations=0". These sample the authored GP approach, aiRoad_G4, service apron and return. Full vehicle clearance and timing still need a race.
- Pit/director.log L1–5 includes "P1 fixture serviceSec=29.0 stationarySec=31.6 fuelAddedL=20 condition=100 holdSec=2.6", "P2 fixture requested on lap 3 stops=1" and checks for cancellation, missed stops, stale replies, contacts, unsafe release, stop-go, fuel, wear, damage and neutralisation. Pit/motion.log L1 gives "bicycle path boxes=13 maxLateralErrorM=0.27487939470905 limitPeakKmh=47.020806045341".
- Pit/lock.log L1–3 records "mock limiter peakKmh=49.778152911907", "PASS numeric controller freeze, reset, relock" and the fuel, tyre and watchdog checks. BeamNG lua/vehicle/controller.lua L282–286 tests mode == 1. Pit/hud.log L1 covers request and advice bindings. Pit/overlay.log L1 records "PASS garage=9000 editor=9010". Visual positioning and real controller response are pending.
- The 50 km/h setting follows vehicles/scintilla/mechanical/scintilla_SSC_gt3.jbeam L113–115. Box locations and speed boundaries are mission choices in pitLane.lua L4–12. L48–80 defines the strategy and task estimates. Allow 4 s to secure, 10 s for tyres, 11 s for inspection/lowering and the longer of 2 s per 10 L or damage work capped at 14 s. Traffic holds count towards stationary time. The user gate stays 25–45 s.
- The plan pairs aero and mechanical repairs. If damage warrants it, the director requests a stopped vehicle reset in the box, then reapplies fuel, tyres and available player aids. Real reset behaviour, tyre wear restoration and the rejoin are unverified. A compound change alone cannot confirm a fresh set. Safety car strategy consumes the session signal when available. Safety car deployment and broader R2 tests remain pending.
- Inspect settings/gt3-overhaul-last-run.json and settings/gt3-overhaul-<runId>.json at buildTag, runId, focused, gates.P1, gates.P2 and pit.cars[].visits[]. Check limiterConfirmed, peakKmh, stationarySec, serviceSec, tasks, before, after, fuelAddedL, tyresOK, repairOK, confirmed, releaseGaps, mergeGaps and exitSec. Match GT3-Pit, GT3-Penalty, GT3-Perf, contacts and Lua errors in current/beamng.log by run and time. A recorded stop alone cannot prove service.

### P1 live review · 20261217T063146Z-9-6

**P1 FAIL on gt3-p2-20261217-01. P2 UNMEASURED (needs user run).** R1 below means the first repair for P1. It is separate from the race-control gate R1. Evidence folder ReviewPit is C:/tmp/gt3-mission/tests/pit/20261217T063146Z-9-6/. Line references to beamng.log use the saved snapshot there.

- BeamNG current/settings/gt3-overhaul-20261217T063146Z-9-6.json matched current/settings/gt3-overhaul-last-run.json byte for byte at review. ReviewPit/verify.log L1 records SHA256 9d3dbef84b6a2e57d46f9fa518a6ca0a3e29abe8af0f91d22afcb67d826f60a5. GT3-Perf L6011 and L7956 match runId and buildTag, with reason=requested and reason=finished. L7955 reports "frames=1583 focused=yes p95Ms=65.182599999844 physicsP95Ms=26.673699999719 dnfs=0 contacts=0". The user confirmed focus, visible limiter and service HUD, and return to the garage.
- Actual report fields are driver=human, laps=2, aiSkill=pro, aiRacecraft=clean, gridSlot=3, requestedOpponents=3, setup.fuel=40 and tyres.compound=supersoft. The field and fuel differed from the suggested setup. P1 has no field-size requirement. ReviewPit/verify.log L2–3 shows all four finished both laps and zero error-level lines during L6006–7957. Warnings L6016–6023 concern launch globals. After results L8222–8224 report "Ignoring ffbId" mismatches. Earlier same-build starts were stopped per verify.log L6–10 and GT3-Perf L2761, 4290, 4636, 5004 and 5430. None recorded service.
- The following visit fields are from gates.P1.visits[0], cross-checked against pit.cars[id=24263].visits[0]. gates.P1.stopCount=1. GT3-Pit L7008 records "s=-479.01 value=87.981682907149 reason=entry". pit.limitInM=-435 and entryM=-479.00811384637 give 44.008 m of braking distance. limiterConfirmed=true and limiterReadbacks=59 prove engagement. peakKmh=53.600655037738 exceeded gates.P1.limitKmh=50. speeding=true and gates.P1.penaltySec=10 agree with GT3-Penalty L7010 "value=10 reason=speeding" and GT3-Pit L7093 "value=53.600655037738 reason=limit_exit". The exact peak location was unavailable. overspeedSec is the final consecutive interval, not a cumulative measure.
- serviceSec=29.083001278341 and stationarySec=29.126001283526 meet the 25–45 s requirement. GT3-Pit L7070–7071 confirm both. fuelAddedL=19.99879354, tasks.fuelSec=4, tasks.tyreSec=10, after.compound=medium, after.condition=100, after.tyreAction=fresh_set_requested, fuelOK=true, tyresOK=true and confirmed=true. L7056 says "thermalWheels=4" and L7059 "value=confirmed reason=service_readback". The pre-service sample already reported medium and 100, so this run cannot demonstrate reversal of wear or a compound change. repairChecked=true, before.damage=2.688623667, tasks.repairSec=0 and repairOK=true. Damage stayed below the intervention threshold. Physical repair remains unproven.
- releaseGaps.clear=true, mergeGaps.clear=true and exitGap.clear=true match L7096 "value=true reason=merge_clear" and L7100 "value=open reason=rejoin". gates.P2.laps=2, laneContacts=0, unsafeReleases=0, and each gates.P2.ai[].stopCount=0. This run cannot score the five-lap AI gate.

### Pit build gt3-p2-20261217-02 · offline checks

- The limiter's acceleration feedback could ask for power during braking in the full-throttle model. The director now admits an aligned requested car earlier on the pit branch. The vehicle caps power before adding brake. The posted zone, speed, sanction and service time requirements are unchanged. ReviewPit/lock.log L1–5 records "simulated 87.9817 km/h approach cases=20 peakKmh=48.627030795065" and brake restoration. This is a synthetic sweep with 65 m available, not a reconstruction of the user's throttle inputs. ReviewPit/director.log L3–6 verifies speeding, stop-go, merge, cancellations, adjacent road exclusion and unchanged unbooked detection.
- An initial traffic simulation deadlocked when an exiting car stopped across the next occupied box. The release check now holds the rear car inside its box until the departure arc clears. A temporary centre-distance diagnostic also flagged side-by-side cars. ReviewPit/envelopes.lua checks simultaneous oriented 5.4 m × 2.4 m rectangles. ReviewPit/envelopes.log L1–7 records six simulated AI stops over laps 2 and 3 with stationarySec from 25.0 to 38.1 and "minimum separating margin=1.6319032798379". ReviewPit/motion.log L1 records "bicycle path boxes=13 maxLateralErrorM=0.27487939470905 limitPeakKmh=47.020806045341". These approximations cannot establish in-game clearance.
- ReviewPit/check.log L4–8 verifies build selection, "PASS both gates in human 5 lap / 6 AI fixture", "PASS assertions=92 disk report writes=0" and "PASS in-memory BeamNG pretty JSON pairs=20". ReviewPit/audit.log L8 gives "PASS L2 installed static only". P1 repair attempt 1 awaits live measurement. P2 has no qualifying run yet.

### Phase 3 · AI traffic and passing decisions

The user moved the work to Phase 3 before live verification of pit build 02. Its changes remain installed. D2 and P1 retain their failing verdicts. P2 and A1–A5 are unmeasured. The first Phase 3 build isolates traffic decisions and their reporting under the one-subsystem rule. No scripted scenario is active.

**Live evidence before this change**

- settings/gt3-overhaul-20261217T063146Z-9-6.json, followingGap, recorded samples=8821, below7m=10, minM=5.2311996073886, car=24326, kmh=112.51114679872. This completed human pit race supplied a traffic baseline. It was not a qualifying five-lap AI test.
- settings/gt3-overhaul-20261217T070832Z-10-7.json identifies buildTag=gt3-p2-20261217-01, status=stopped, laps=2, driver=ai, focused=no, dnfCount=1, dnfs[0].id=24263 and reason=severe_crash_damage. Phase3/pre-phase3.log L9874–9876 confirms "focused=no" and "dnfs=1 contacts=0 reason=summary". Error-level entries L9269–9270 and L9823–9824 say "Ignoring ffbId" and concern force feedback. No Lua errors were found between the request and stop.
- In that snapshot L9725–9726 reports "damage 992 (+989)" and "station=12973 m". L9750, L9754 and L9804 show "t=-4.00 kmh=196" at "off=+0.0" in attack, then "t=-3.00 kmh=194" at "off=-3.0", then "reason=outside_tracking_envelope". This documents a lateral transition before loss of control. It cannot isolate the cause of the crash.

**Implementation and offline evidence**

Phase3/ means C:/tmp/gt3-mission/tests/phase3/. The histories below are synthetic. The driver model uses a simplified acceleration response to the actual battle planner outputs. It cannot measure BeamNG physics, human pace, passes completed or race reliability.

- Phase3/before.log L4–7 gives "frames=80 transitions=0 caps=0", "matched gap=12 mode=clear speedCap=nil" and "minimum=5.9236436687697 transitions=50" during the braking case. The previous closing-speed test dropped the constraint at matched speeds. The independent planner timer could hold an old cap even after a change of lane.
- Phase3/combined.log L4–11 gives "frames=80 transitions=0 caps=80 emergency=0", "matched gap=12 mode=follow speedCap=32.88" and "dt=0.05 minimum=15.049888912651 transitions=0". Braking runs at dt=0.025, 0.075, 0.1 and 0.15 also held above 15 m in this model. L6 gives "stopped at 200m mode=follow cap=57.854668376768 demand=10". L12–15 cover cut-ins, stale targets, overlap, separated roads, stopping, handoffs, resets and 100 straight transition bounds. The straight distance check uses a zero initial slope. The existing surface and footprint checks still run on the proposed path.
- Phase3/check.log L2–8 records "LuaJIT syntax files=37", "planner revision=2026-12-17-traffic-01", the garage and mixed-field fixtures, "PASS assertions=94 disk report writes=0" and "PASS in-memory BeamNG pretty JSON pairs=20 build=gt3-p3-20261217-01". Phase3/audit.log L8 says "PASS L2 installed static only".
- Look for buildTag=gt3-p3-20261217-01 and baseBuildTag=gt3-p2-20261217-02 for a multi-lap race. Compare gates.A2.minimumGapM, below7m, finishedCars, reportedCars, contacts, dnfs, followClearChanges, quickReversals and predictionSamples against followingGap, cars[].traffic, lapTimes, GT3-Racecraft, GT3-Incident and GT3-Contact. A quick reversal is a follow/clear change followed by its reverse in under 0.65 s. Traffic counters use the last vehicle batch received. The gap floor remains 7 m, and the report records raw observations without awarding a pass.

### Pit box and service presentation

The first Phase 3 traffic changes and first P1 repair remain installed. This revision changes driver guidance, rendering and reporting. The current vehicle retains its wheels and ride height. Crew and spare tyres are non-colliding props. The service controller remains responsible for the actual fuel, tyres, repairs, timing and release. The pit plan can also be edited or cancelled via Request pit / Edit stop while racing on track.

Presentation = C:/tmp/gt3-mission/tests/pitPresentation/ . [HUD preview](C:/tmp/gt3-mission/tests/pitPresentation/hud-v2.png) and [mesh preview](C:/tmp/gt3-mission/tests/pitPresentation/crew.png) use mock data and offline rendering. These are not BeamNG screenshots.

- Presentation/check.log L2,4–8 records 38 Lua files, both garage fixtures, 94 assertions, zero disk report writes and 20 in-memory JSON pairs on gt3-p3-20261217-02. Presentation/audit.log L8 records the L2 static result.
- Presentation/hud.log L1–2 covers strategy, speed, alignment, 291 service ticks, traffic holds, penalties, interruptions, a missed stop and teardown. Presentation/artcheck.log L1–9 checks the mesh and material set.
- Presentation/scene.log L1–3 records a peak of 14 props in the fixture, STOP through a hold, release, AI and cleanup. The models_unavailable line is an injected error to check that lane markers survive a graphics failure. Presentation/envelopes.log L7 covers six AI in the pit fixture.
- No live race for this revision. Inspect settings/gt3-overhaul-last-run.json, its archive, pit.cars[].visits[] (visualsStarted, crewStarted), and beamng.log GT3-Pit reasons box_models_started, crew_animation, models_unavailable, paint_unavailable, service_readback, release and rejoin plus Lua errors. Flags show which code ran. Driver feedback is needed for visibility, material loading, camera placement and focus.

### Pit run review and Phase 3 investigation

R3 = C:/tmp/gt3-mission/tests/phase3/r3/. R3/live.log is the saved C:/Users/Rukky/AppData/Local/BeamNG/BeamNG.drive/current/beamng.log. Report paths in Runs are relative to that current/ folder. Both starts used buildTag=gt3-p3-20261217-02. settings/gt3-overhaul-last-run.json matched the second archive by SHA-256.

- Human archive 20261217T080519Z-2-1 has driver=human, raceSec=21.933, focused=yes, status=stopped and player stopCount=0. Log L1855 says “player driver: human” and L1916 says “value=0 reason=stop_count”.
- Archive 20261217T080701Z-3-2 has driver=ai, playerId=23391, laps=2, requestedOpponents=3, aiSkill=pro, aiRacecraft=clean, status=stopped, endPhase=RACING. L2138 and L2145 say “driver choice ai” and L2202 says “player driver: ai”. The player car is pit.cars[2], ai=true, box=1, stopCount=1, penaltySec=0. gates.P1 is absent. The earlier P1 failure stands. The repair has no completed human retest.
- In pit.cars[2].visits[0], limiterConfirmed=true, limiterReadbacks=70, peakKmh=46.7101 against pit.limitKmh=50, overspeedSec=0, stationarySec=29.0700, confirmed=true, fuelAddedL=19.9997, fuelOK/tyresOK/repairChecked/repairOK=true. L2996 says “value=confirmed reason=service_readback”, L3007 “value=29.070001274347 reason=release”, L3045 “value=open reason=rejoin”. releaseGaps.clear, mergeGaps.clear and exitGap.clear are true. before and after show medium, condition=100, damage=2.68216. after.tyreAction=fresh_set_requested, tasks.repairSec=0. This verifies the request and inspection. It cannot prove a damaged component was repaired or show a compound change.
- visualsStarted and crewStarted are true. L2947 says “value=1 reason=box_models_started” and L2970 “value=1.2000000178814 reason=crew_animation”. L2946/2955/2962/2968/2969/2974/2986/3009 record the COLLADA imports. User saw missing textures. The prior meshes had no TEXCOORD input and the material file had no baseColorMap. Trigger and import evidence does not verify motion quality or final appearance.
- User confirms focus and garage return. L38896 records “frames=1237 focused=no p95Ms=78.421100000014 physicsP95Ms=35.514799999987 dnfs=0 contacts=0”. frames.total=1264, frames.count=1237, frames.medianMs=51.3943. The 27 frames.samples entries with focused=no fall at t≈969–981 and 1248–1261 s. L38898 ends “reason=stopped”. The 2-lap run does not measure D1.
- gates.A2 has contacts=0, dnfs=0, finishedCars=0, quickReversals=47, below7m=42. cars[3].id=23760 and cars[3].below7m=42. followingGap.minM=0.89844 at kmh=62.6086, receivedSec=15.0856. L2252 has “mode=hold_lane” and L2260 “mode=follow” for this car. The exact cause of the minimum is unresolved. gates.P2.laneContacts=0, unsafeReleases=0, laps=2. Neither A2 nor P2 receives a qualifying result.
- R3/live.log L4287 “hotlapping.lua"]:567: attempt to index a nil value”, L4293 checkpoint 1269, L4296 cp=1268, L4302–4304 digestEvents at race.lua:1106 for car 23760. L7711–38852 repeat the exception. The stock timer compares a missing checkpoint in the best lap. The GT3 route already owns its timing. The stock callback follows the currently selected car, which can mix car histories.

### Verification and staged work

- R3/validate.log L1–9 verifies all 8 meshes, 21,160 UV triangles and 11 DDS bindings against the original positions and normals. R3/scene.log L1–4 covers crew movement, hold, GO, deletion, material lookup and missing/failed assets. The graphics failure is injected. R3/check.log L2–8 records 38 syntax checks, both garage setups, 94 assertions, 20 in-memory JSON pairs and zero disk report writes. See R3/director.log, lock.log and envelopes.log for pit regressions. R3/audit.log L8 is the static L2 result.
- R3/current.log and candidate.log L25–26 show follow/clear switches of 2 and 6 falling to 0 and 0 in fixed-distance boundary tests. L36–37 show 16 of 36 braking merges below 7 m with the installed logic, worst 1.892 m. The staged predictor had 0 of 36, worst 10.403 m, with parallel, separating and lost-target checks. R3/corner.lua supplies synthetic local-frame motion, a delayed controller and straight-line braking, not live telemetry.
- L38 shows the separate timing candidate reducing stock callbacks on the owned route from 4 to 0 while preserving both native finish hooks and 4 stock callbacks on a different route. This exercises dispatch only. Both were offline candidates at this stage. See AI-04 below for the subsequent installation.

### Phase 3 installation

Both staged fixes were installed together at the user's express request. This supersedes the earlier plan to test each in a separate build. The pit texture revision remains in place. No new live evidence was available at install time. The latest report still had runId=20261217T080701Z-3-2 and buildTag=gt3-p3-20261217-02. Prior gate results stand.

R4 = C:/tmp/gt3-mission/tests/phase3/r4/. Each installed Lua candidate matched the corresponding R3 file by SHA-256. R4/staged.log and installed.log also matched byte for byte. All results here use offline fixtures.

- R4/before.log vs installed.log L25–26 and L36–37 show follow/clear switches falling from 2 and 6 to 0 in both boundary tests. Merges below 7 m fell from 16/36 to 0/36 and minimum clearance rose from 1.892 to 10.403 m. Parallel, separating and lost-target tests passed. L12–15 cover traffic, stopped hazards, stale passes, overlap and reset.
- L38 shows stock timer callbacks on the owned route falling from 4 to 0, with both native finish hooks and all 4 stock callbacks on the other route preserved. R4/lifecycle.log L1 covers 8 timer combinations through start, suspend, resume, vehicle switch, finish and stop using mocked engine APIs.
- R4/check.log L2–8 records 38 Lua syntax checks, both garage configurations, 94 assertions and 20 in-memory JSON pairs with zero disk report writes. R4/audit.log L8 confirms static L2. R4/director.log, lock.log, envelopes.log, scene.log and validate.log cover pit logic, limiter, crew and assets. The scene test intentionally injects a graphics failure.

### AI-04 race evidence

R5 = C:/tmp/gt3-mission/tests/phase3/r5/. R5/live.log is a snapshot of C:/Users/Rukky/AppData/Local/BeamNG/BeamNG.drive/current/beamng.log. Raw report C:/Users/Rukky/AppData/Local/BeamNG/BeamNG.drive/current/settings/gt3-overhaul-20261217T084556Z-4-1.json matched settings/gt3-overhaul-last-run.json by SHA-256 (R5/review.log L1–2). buildTag=gt3-p3-20261217-04, status=finished. L1714 says “rebuilding event: 2 laps, 1 opponents, pro skill, rolling start”. Report laps=2, requestedOpponents=1, carCount=2, driver=ai, gridSlot=1, aiSkill=pro, aiRacecraft=clean, setup.fuel=40. L2431 confirms “value=2 reason=green”. The three requested gates remain unmeasured because this configuration was ineligible.

- **A2.** gates.A2.finishedCars=2, contacts=0, dnfs=0, samples=1552, below7m=0, minimumGapM=32.89716. All follow samples are from cars[1].id=24239. followingGap.allModesMinM=-4.76574 includes non-follow modes and is not a same-lane clearance measurement. No incident, contact or recovery entries within L2375–3419 (R5/review.log L3). L3467–3477 contains recovery after finish. gates.A2.followClearChanges=68, quickReversals=10. L2476 records “mode=attack opp=-” with “front=129.5”, L2546 “mode=attack opp=24176 gap=122.4 fgap=119.9”, L2603 “mode=attack opp=-” with “front=111.5”. Sparse samples cannot establish that this was a single continuous pass. No qualifying A2 race yet.
- **P2.** L2430 “value=Box 01 · +20 L · medium · repair reason=requested”. L3415–3416 record stop_count values 0 for 24239 and 1 for 24176. gates.P2.ai and pit.cars agree. gates.P2.laneContacts=0 and unsafeReleases=0. pit.cars[0].visits[0] has stationarySec=29.01450, peakKmh=46.67218, overspeedSec=0, limiterConfirmed=true, confirmed=true, releaseGaps.clear, mergeGaps.clear and exitGap.clear true. L2974 “value=confirmed reason=service_readback”, L2980 “value=29.014501214027 reason=release”, L2999 “value=open reason=rejoin”. No numeric rear gap is recorded for this clear rejoin. The normal due rule in lua/common/gt3/pitLane.lua L54 applies from 5 laps. The other AI made no stop in this shorter race.
- **D1.** Engine and user confirm focus. frames.hz=1 and frames.count=frames.total=1171. gates.D1.medianMs=32.6404, p95Ms=51.0060, PhysicsAndVLUAP95Ms=15.4184, dnfs=0, result=finished. L3414 “Flowgraph state started: Finish Screen”, L3417 “frames=1171 focused=yes p95Ms=51.006000000029 physicsP95Ms=15.418400000044 dnfs=0 contacts=0”, L3419 “reason=finished”. User confirmed garage return. No repeat of hotlapping.lua:567 or Lua exception in this log. R5/review.log L3–7 counts 36 GELua duplicate input-action errors and 11 engine DDS errors in the run window. L2499 cites both Scintilla action files. No external car assets were edited. The p95 is below the 98.8 ms threshold in section 6 only for this smaller field.
- **Pit graphics.** L2920 “value=mapped=11 reason=material_check” and L2956 “reason=crew_animation” verify mapping and start. L2923–2984 report “only RGB formats are supported!” on all 11 uncompressed DDS files. Registration did not prove decoding. R5/bc1.log L1–12 verifies the staged BC1 replacements by decoding each mip level. They are outside the live mod to isolate the single AI change per section 5 rule 3.

### AI-05 implementation and verification

New pass commitments use the road-relative gap, closing speed, attainable acceleration, remaining straight and forecast pace. An out-of-reach target must remain beyond the margin before a checked return. The cooldown does not prevent a response to an imminent catch or stationary obstruction.

R5/before.log vs R5/commit.log L4–10 reproduce premature pull-outs on a synthetic straight. The 60, 90 and 120 m slow-closing cases now stay on line. The 14 and 19 m passes, 70 m fast approach and 80 m stopped obstruction still choose paths. R5/commit.log L11–15 covers bounded acceleration, expiry, cooldown, handoff, side-by-side and third-car clearance. R5/traffic.log L36–38 shows 0/36 braking merges below 7 m, minimum 10.403 m and preserved finish callbacks. R5/lifecycle.log L1 checks the timing lifecycle. R5/check.log L2–8 records 38 Lua syntax checks, both garage configurations, 94 assertions, 20 in-memory report pairs and zero disk report writes. R5/audit.log L8 confirms L2. See R5/director.log, envelopes.log, lock.log and scene.log for pit regressions. All AI-05 tests are offline. The smaller race does not demonstrate a change in full-field behaviour.

### AI-05 full-field review

R6 = C:/tmp/gt3-mission/tests/phase3/r6/. R6/live.log is a saved C:/Users/Rukky/AppData/Local/BeamNG/BeamNG.drive/current/beamng.log. Raw report C:/Users/Rukky/AppData/Local/BeamNG/BeamNG.drive/current/settings/gt3-overhaul-20261217T152019Z-4-1.json matched settings/gt3-overhaul-last-run.json byte for byte (R6/review.log L1). Report buildTag=gt3-p3-20261217-05, laps=5, requestedOpponents=6, carCount=7, driver=ai, aiSkill=pro, aiRacecraft=clean, gridSlot=1, setup.fuel=40. L2885 says “value=7 reason=green”. L12667 says “Flowgraph state started: Finish Screen” and L12677 “reason=finished”. User confirmed focus and garage return.

**A2 FAIL.** gates.A2 has samples=22049, below7m=24, minimumGapM=4.024, contacts=0, dnfs=0, finishedCars=3, followClearChanges=1538 and quickReversals=168. The two affected cars' minimumFollow fields show 24165 at 30.971 km/h (4.024 m, receivedSec=27.225) and 24354 at 28.517 km/h (4.057 m, receivedSec=30.431). These are receipt times. L2919 and L2922 both show “mode=hold_lane” with “pass=pass” in the opening traffic. The old report does not give speed for every short gap. Retain all measured follow-mode breaches. No qualifying success in the streak. Four cars had four lap times at result capture and finished=false. They are neither counted as five-lap finishers nor relabelled DNFs. No retained race incident lines in R6/review.log L2. The damage entry L14425 is after results.

**P2 FAIL.** gates.P2 reports laneContacts=0 and unsafeReleases=0. See pit.cars[].visits[], pit.events and L12668–12674. R6/review.log L6–7 confirms all 11 services, box releases and merge decisions. L8581 reads “value=26.400000393391 reason=service_end” and L8633 reads “value=54.550000812858 reason=release”. Car 24102 visit 0 had serviceSec=26.4, holdSec=28.15 and stationarySec=54.55 versus the 45 s ceiling. The apron hold propagated through boxes 1, 3, 5 and 7 (L8421–8464 and L8626–8633, apronHoldM fields). There were four extra strategy_fuel events for 1–2 L. Eight exitGap.clear flags were false even though mergeGaps.clear was true. The current exit check still references lane.merge=145 at lane.exit=208 (pitDirector.lua L337–351 and pitLane.lua L4). These flags warrant a rejoin audit and are not direct vehicle-to-vehicle clearances.

Source R6/review.log L8–14 groups cars[].lapTimes, below7m, pit.cars[].visits[].stationarySec and exitGap.clear by ID.

| Car | Laps recorded | Below 7 m | Stationary seconds | Exit checks |
|---|---|---|---|---|
| 24102 | 5 | 0 | 54.55 | clear |
| 24165 | 4 | 17 | 41.25, 28.70 | flagged, clear |
| 24228 | 5 | 0 | 41.40 | flagged |
| 24291 | 4 | 0 | 34.65, 28.85 | flagged, flagged |
| 24354 | 4 | 7 | 32.80, 25.40 | flagged, clear |
| 24417 | 5 | 0 | 26.40 | flagged |
| 24480 | 4 | 0 | 26.20, 25.40 | flagged, flagged |

**D1 FAIL.** L12675 “frames=4149 focused=no p95Ms=103.50290000002 physicsP95Ms=47.566899999993 dnfs=0 contacts=0”. gates.D1.medianMs=69.8432. The user confirmed focus. R6/review.log L3–5 independently recomputed the p95 from 4,149 focused samples after excluding 16 samples at t=2535.048–2550.114 s. This exceeds section 6's 98.8 ms target. The focus discrepancy prevents a fully focused benchmark. R6/review.log L2 counts 3,666 duplicate input action errors (e.g. L2957), 11 DDS errors (e.g. L8497), and no Lua exception in the retained race window. L11274 “The maximum of 15000 logs was reached” means the log is incomplete. The input definitions are outside this mod. No external files changed.

### AI-06 evidence

- R6/before.log vs after.log L4–15 shows a synthetic 35 m/s return previously accepted at 4.024 and 6.99 m. The revised planner holds the lane until a gap opens, still accepting 12 m. R6/after.log L16–28 tests both sides at 8.6, 13 and 35 m/s, rear clearance and no new attack while abreast. This is a reproducible risk, not proof of the precise trajectory in the live race.
- R6/traffic.log L36–38 confirms no sub-7 m result in the 36 earlier braking-merge cases, minimum 10.403 m. R6/previous.log L11–15 retains pass, obstacle and abort checks. R6/check.log L2–8 covers Lua syntax, both garage configurations, 95 assertions and 20 in-memory JSON pairs, zero disk report writes. R6/audit.log L8 confirms static L2.
- Separate candidate in R6 only. R6/wave-before.log vs wave-after.log L1–9 shows the longest stationary time in the seven-car synthetic pit test changing from 55.1 to 27.8 s. The separate fuel fixture reduced four repeat stops to zero. R6/pit-check.log covers safety, scheduling, task bounds and service. No apron threshold or timer was changed. No live result is claimed for either candidate.

### Pit strategy and texture installation

The user requested both staged fixes together. Build gt3-p3-20261217-07 installs them on top of AI-06. The last game report at install time still had runId=20261217T152019Z-4-1 and buildTag=gt3-p3-20261217-05. There is no new live verdict.

Normal AI stops for a five-lap race are staggered by physical box number. Boxes 1, 4 and 7 are due from lap 2, boxes 2 and 5 from lap 3, and boxes 3 and 6 from lap 4. Low fuel, wear, damage or neutralisation can bring a stop forward. The strategy reserves 0.65 laps of estimated fuel when more than one lap remains, otherwise 0.3 (pitLane.lua L54–60). Manual plans, speed limiter, apron clearance, traffic holds and stationary timing are unchanged. The crew and boards use the original material names with BC1 textures.

**Offline evidence.** R7 = C:/tmp/gt3-mission/tests/phase3/r7/. The installed pit modules and 11 textures match the staged files by SHA-256.

- R7/wave.log L1–9 matches R6/wave-after.log byte for byte. In the synthetic seven-car test all cars stopped once and stationary times ranged from 26.8 to 27.8 s. The separate fuel fixture had no extra fuel stops. The corresponding R6/wave-before.log recorded a 55.1 s maximum and 4 repeats. R7/order.log L1 covers 147 decisions with varied grid positions.
- R7/dds.log L1–12 verifies the 11 installed BC1/DXT1 files, all 8 mip levels per file, material names and decoded colours against backups. R7/scene.log L1–4 covers crew motion and fallback, including an intentionally injected failure. Actual texture loading and camera appearance require a live stop.
- R7/check.log L2–8 shows both garage fixtures, 95 assertions, zero disk report writes and 20 in-memory JSON pairs. R7/director.log, lock.log and traffic.log cover service, limiter and overlap regression tests. R7/audit.log L8 records the installed static L2 result.

### Pace-08 offline evidence

The user reported braking where the Nordschleife returns to the GP straight and requested more race pace and setup variety. The previous live archive settings/gt3-overhaul-20261217T152019Z-4-1.json has buildTag gt3-p3-20261217-05. R6/live.log L14421 is an example of the old GT3-Racecraft sample without a station. It cannot identify where a car lifted. No new live verdict is available.

**Using the changes.** Normal race grids apply rear wing settings to the opponent group in spawn order. M/script.lua L2032 defines 8, 6, 10, 7, 9, 8, repeated for larger grids. The intended tradeoff is drag against rear grip. Player setup, livery parts and pressures are preserved. A missing configuration keeps the original car. Matched validation retains identical cars. An absent wingLoaded means JBeam did not provide a readable value. The live speed and balance effect of these settings remains unmeasured. With diagnostics enabled, the merge samples include the planner command before the final driveCar overrides, with a separate pit indicator. The regular counters show controller activity between samples.

**Reproduction and checks.** R8 = C:/tmp/gt3-mission/tests/phase3/r8/. The Fengari tests use the installed surface and calibration with a fixture for map verification. The ideal-line driving comparison integrates the controller command with a simplified acceleration model and no wheel torque actuator or other cars. It cannot establish lap pace, tyre behaviour or a safe live speed.

- R8/before.log L95 shows `24865  target 125 max 125 k  12.1` in km/h and curvature per km. The profile traced the short centreline jog. R8/geometry.log L1–2 reports 889 body samples at 0.25 m (geo.lua), left and right clearances 3.167 and 3.406 m, maximum deviation 1.708 m, peak curvature 0.001668/m and minimum planned speed 284.255 km/h across the repair. This is a ceiling. A different source hash kept the original survey.
- R8/drive-before.log and drive-after.log L1–2, car.lua cases from 24780 to 24965 m at 46 and 56 m/s entry. Brake ticks above 0.015 changed from 25 and 34 to zero in both cases. Both now have minThrottle=1.00. The modelled 46 m/s case ended at 208.34 km/h. L4–7 measure largest single brake release in a bend at dt=0.050 s. Drops changed from 0.384 to 0.256, 0.450 to 0.450, 0.371 to 0.227 and 0.450 to 0.273. The 24400 m case retains the original peak drop. Some cases spend an additional step on the brake.
- R8/sweep.log L1 compares support enabled against disabled on the new line under ideal conditions. Of 5074 plan rows, 18 corner ceilings and 26 target speeds rose. The largest corner ceiling gain was 0.992 km/h at 2860 m. No blanket lap gain is inferred. R8/control.log L1–4 tests the merge, traffic, low grip, slide, GP turn and stop at four control intervals. R8/probe.log L1 checks aero response bounds and 12 merge sample bins.
- R8/check.log L1–9 checks 38 LuaJIT syntax files, engine configuration loader with mock vehicle data, unchanged liveries and fallback, garage starts, 97 assertions and 20 in-memory JSON pairs. R8/audit.log L8 has PASS L2 installed static only. R8/traffic.log, commit.log and merge.log retain the traffic checks. No BeamNG launch or settings write.

### Pace-08 live review

R9 = C:/tmp/gt3-mission/tests/phase3/r9/. The archive C:/Users/Rukky/AppData/Local/BeamNG/BeamNG.drive/current/settings/gt3-overhaul-20261217T174108Z-4-1.json matched gt3-overhaul-last-run.json by SHA-256 at review. Log references below use R9/live.log, captured from current/beamng.log before shutdown. L2821 and L2932 show the request and green on gt3-p3-20261217-08. L5620 says “reason=stopped”. The report has status=stopped, endPhase=RACING, raceSec=831.720, laps=5 requested, gates.A2.finishedCars=0. The user confirmed focus and return to garage. The record cannot verify a normal results screen.

- **GP merge verified for the observed passes.** R9/review.log L4–10 aggregates L4119–4229. All 6 opponents logged 12 clear, non-pit samples apiece. Speed rose at every sample, from 149.4–150.6 to 218.7–220.1 km/h. All 72 samples have brake=0.000. L4176 has “throttle=0.974 brake=0.000 pit=false mode=clear”. The other 71 show full requested power. The retired car never reached this sector. These are sampled commands before final pedal guards.
- **Setup verified.** cars[0..6].wingRequested and wingLoaded match at 8, 8, 6, 10, 7, 9, 8. This verifies the loaded values only. One lap per opponent cannot isolate the drag or cornering benefit.
- **A1 UNMEASURED.** cars[1..6].lapTimes[0] ranges from 538.192 s (L. Weber) to 553.036 s (S. Novak), spread 2.758% of fastest (R9/review.log L4–10). For context, settings/gt3-overhaul-20261217T152019Z-4-1.json cars[0].lapTimes[0] was 540.462 s. The fastest observed opening lap was 2.269 s quicker, with a different leader and a retirement. Neither the recorded human comparison nor clean multi-lap medians are available.
- **Trail braking active, smoothness incomplete.** R9/review.log L10 sums 3789 trailSteps and 309 exitSteps over 1048 regular samples, with positive trailSteps in 510 windows. L3484 shows “trailSteps=14”. L3493 has “s=10835.8 brake=0.280 trailSteps=0”. Counters establish activation, not a continuous pressure trace. The crash cannot be attributed to the trail filter or wing alone.
- **A2 FAIL.** gates.A2 has samples=10276, minimumGapM=8.8843, below7m=0, contacts=0, dnfs=1, followClearChanges=571 and quickReversals=52. followingGap.allModesMinM=4.394 includes other modes. The qualifying streak remains 0/5. dnfs[0] identifies AI-driven 24096, lap 1, severe_crash_damage. In clear air L3531–3534 shows “thr=0.00 brk=0.11”, then “thr=1.00 brk=0.00”, then “thr=0.00 brk=0.99” and yaw reaching -0.77. L3498–3499 shows surface_drop at 136 km/h and station=10844. L3544–3545 shows “damage 1881 (+1879)” at station=10859. L3586 records the retirement. The old off field measures battle offset, so the exact tracking error is unknown.
- **P2 incomplete.** gates.P2.ai[].stopCount and L5612–5618 show zero stops. Crew rendering and the staggered strategy were not exercised. Earlier P1 and P2 failures remain.
- **D1 FAIL.** gates.D1 has medianMs=72.2698, p95Ms=102.5609 against 98.8 ms, PhysicsAndVLUAP95Ms=43.2259 and count=1179. L5619 says “focused=no”. Of frames.total=1236, 57 samples were marked unfocused between t=1124.096 and 1232.009 (R9/review.log L2). The 1121st focused sample sorted by frameMs confirms the reported p95. R9/review.log L1 counts 546 error lines from GELua.core_input_actions during L2821–5621, including duplicate Scintilla actions at L5382. No other error source appeared in that interval.

### Pace-09 offline review

The incident motivated one change to AI corner entry. The survey did not change. The GP merge geometry and wing setup remain installed. The planner now keeps the apex minimum when its preview extends past the apex, tests coasting before adding power between brake applications and reduces power while yaw diverges. It discounts short-lived compression support only on the measured downhill bend. The first offline candidate affected unrelated corners and was narrowed before installation. There is no imposed speed cap or change to damage rules.

- R9/plan-before.log and plan-installed.log at station 10805 show a nominal 168 to 160 km/h target. R9/delta.log compares 5074 plan rows, 7 lower ceilings and 40 targets reduced by more than 0.05 km/h. Peak target reduction was 7.554 km/h at 10790 m. This comparison concerns the envelope, not live lap time.
- R9/before.log and corner-installed.log, final three rows. The ideal-line simulation tried five entries at each of 0.050, 0.075 and 0.100 s. Brake-to-power pulses with a slower corner ahead fell from 3+1+2 to 0+0+0. Power-to-hard-brake transitions fell from 5+4+3 to 3+4+3. Peak brake still reached 1.00. Mean segment time increased from 3.130–3.160 to 3.220–3.240 s. The fixture has no suspension, full tyre dynamics or wheel torque actuator. This cannot certify stability.
- R9/settle-before.log and settle-after.log L3–6 show the synthetic 177 km/h entry after a 0.11 brake command changed from full throttle to coast. The yaw divergence and apex probes also suppressed premature power. Settled exit remained 1.00 and emergency braking was unchanged. R9/control-installed.log and car-installed.log L1–2 retain the merge, traffic, grip, stop and slide checks. R9/geometry-installed.log retains 889 clearance checks. R9/probes.log verifies 17 downhill bins and 12 merge bins. Race diagnostics enable the new downhill trace of commands sent to input.event.
- R9/check.log verifies LuaJIT syntax, engine configuration fixture, garage starts, 97 assertions and 20 in-memory JSON pairs. R9/audit.log L8 passes static L2. R9/traffic.log, commit.log and merge.log cover the traffic regressions. Build 09 requires a live run.

### Historical installation notes for build 12

User request: backup installed build 11, install every existing implemented and staged change in one build, run essential checks, update state and report. No new feature code was written.

- Full rollback copy of build 11: C:/tmp/gt3-mission/backup-20261217-build11-full (913 files, 582 MB, same count as the mod at copy time).
- Installed source: C:/tmp/gt3-mission/tests/combined12/stage (19 files, built 16:45 UTC-4 by the earlier development session). Installed hashes: combined12/installed.sha256. Build tag in lua/common/gt3/overhaulReport.lua L3 is now gt3-20261217-12. UI asset stamp is 2026-12-17-weekend-12. Mod description info.json message is the staged build 12 text. version_string stays 3.1.
- New files: lua/common/gt3/gt3WeatherBridge.lua, raceWeekend.lua, weekendRules.lua, weekendTrials.lua, lua/vehicle/gt3/weekendCar.lua.
- Changed files: mission script.lua, overhaulReport.lua, pitDirector.lua, raceSoloBattle.lua and raceSoloBattlePath.lua (R11 wide pass candidate), gt3RaceControl.lua, gt3SessionFlow.lua, nativeAi.lua, mod_info/MEVJ59AKQ/info.json, GT3RaceEvents app.html/app.js/session.css, GT3Timing/app.js, GT3Tower/app.js.
- Checks run on the installed files from the mod root with Bun 1.4.2 on 2026-12-17: combined12/test.js gave LuaJIT syntax files=43, 97 assertions, 20 JSON pairs, build=gt3-20261217-12. combined12/integration.js gave combined fixtures 32, combined checks 62, vehicle checks 10, service boxes 12. combined12/ui.mjs passed garage save, replay, CSV, HUD flag and classification checks. tests/check.js gave 78 assertions and 14 JSON pairs. combined12/audit.js gave PASS L2 installed static only with activeSourcesScanned=90. phase3/r10/hazards.js gave 22 hazard and 18 integration checks. JS parse checked app.js, GT3Timing and GT3Tower; info.json parsed.
- Stale test: tests/layout/audit.js L29 still checks for the build 01 tag string gt3-p1-20261216-01 in overhaulReport.lua and fails. combined12/audit.js is the current audit and passes. The mod file is correct.
- Not checked live: BeamNG was not started. No archive or log exists for build gt3-20261217-12. Focus, garage start, weather behaviour, Cup class pace, replay playback, CSV export and crew visuals are all unverified in game.

### Crew-11 installation and Phase 3 offline work

R11 is C:/tmp/gt3-mission/tests/phase3/r11. The latest engine archive is still settings/gt3-overhaul-20261217T185207Z-5-2.json with buildTag gt3-p3-20261217-09. The prior game log ends the mission at L13166. No live build 10 data exists. The user requested the staged visual installation now, so the next report will identify the combined build 11. Recovery, retirement filtering, flag logic and the driving planner are unchanged from build 10.

- The user can see the new models by following the stop board into the box and watching service in an exterior view. The two wheel props represent removal and fitting. The car keeps its physical wheels. The gun pulses at the centre-lock operations and the refueller leans in with a curved hose. There is no change to pit service time, control or physics.
- Staged and installed scene and mesh checks passed. R11/mesh.log L1 verifies UVs, normals, indices, material references and DDS files across 26320 triangles. R11/scene.log L1–5 covers repeated pose caching, up to 18 visible objects, two wheel props, stop and release cues, nearby AI, cleanup and deliberate asset failures. The injected error is a test of the graphics fallback. Actual appearance and performance require the user run.
- R11/check.log L2–9 covers LuaJIT syntax, garage start fixtures, 97 assertions and 20 in-memory JSON pairs. R11/hazards.log L1–5 repeats 22 hazard and 18 integration checks. R11/pit.log checks pit scheduling, service, penalties and release. R11/audit.log L8 is static L2 only.
- R11/candidate is an uninstalled Phase 3 pass planner. R11/traffic-before.log L5 reproduces an occupied side and unreachable_offset at 3.70 m on the other side at station 23500 m. R11/traffic-after.log L5 allows 4.25 m where additional road exists. The normal lane keeps priority when already usable. New lanes require a moving rival, grip, front and rear body clearance, verified road through the expected return and the existing pace and traffic checks. Corner candidates still require an advantage in the planner comparison.
- R11/sweep.lua samples the surveyed lane with synthetic cars at fixed speeds and ideal path tracking. R11/sweep.log L1–8 covers an ego speed of 46 m/s, lead speeds of 25 and 36 m/s and initial separations of 52 and 32 m respectively. Both plans return to zero offset. Minimum sampled body margin is 0.697 m and minimum lateral body separation during overlap is 0.768 m in these fixtures. An earlier candidate ran short of road during the slower closing pass with a 52 m separation. The corrected version rejects that case before commitment (L9). L10–15 also check short gaps, low grip, stationary traffic, downhill clearance and the ordinary lane. These checks exclude steering error and live physics. They cannot establish A3, actual corner speed or an improved lap time.
- R11/verify-r3.log, verify-r5.log and verify-r6.log exercise the candidate in the existing traffic, pass expiry, overlap and return fixtures. Keep the candidate outside the mod pending the build 11 review. The earlier metadata and CSV work remains separate.

### Pace-09 A and B live review

R10 is C:/tmp/gt3-mission/tests/phase3/r10. Log lines below refer to R10/live.log copied before shutdown. Report A is settings/gt3-overhaul-20261217T181636Z-4-1.json and B is settings/gt3-overhaul-20261217T185207Z-5-2.json in the BeamNG current folder. The SHA-256 of B matches settings/gt3-overhaul-last-run.json. Both have buildTag gt3-p3-20261217-09, driver ai, aiSkill pro and aiRacecraft clean. L2917 and L10144 show "value=7 reason=green". Both status fields say stopped and both gates.A2.finishedCars are 0. User confirmed focus, a restart and a return to garage. Engine focus disagrees in frames.samples[].focused for 4/1638 and 84/3962 samples respectively (review.log L1,8). This does not establish a results-screen return.

| Evidence | A | B |
|---|---|---|
| cars[1].lapTimes and name | L. Weber 539.144 then 534.606 s | L. Weber 538.899 then 545.451 s. Opening laps include the start |
| gates.A2.contacts, dnfs, below7m / samples and minimumGapM | 1 contact, 1 DNF, 101/13314 below 7 m, min 0.406 m | 0 contacts, 6 DNFs, 3/17667 below 7 m, min 6.024 m |
| followingGap.fastestBelow7m.kmh | 41.103 | 0.306. No race-speed breach shown here |
| gates.D1 count, medianMs, p95Ms, PhysicsAndVLUAP95Ms | 1634, 70.199, 94.985, 42.594 | 3878, 70.129, 103.0735, 40.946. Limit 98.8 ms in prompt D1 |
| gates.P2.ai[].stopCount, laneContacts, unsafeReleases | No completed stop, 3 interrupted visits (review.log L4–6) | 6 cars stopped once, 24166 retired on lap 4 without a stop. 0 lane contacts and 0 unsafe releases |
| Downhill, GT3-Racecraft, review.log L2,9 | L5158–8251, 204 samples across 12 passes, min marginM 0.52 | L10694–10855, 119 samples across 7 passes, min marginM 0.53 |

- Downhill observations come from 17 distance bins per complete pass. No adjacent thr ≥0.80 to brk ≥0.80 and no brk >0.10 to thr >0.80 before station 10805 in either sample set (review.mjs). A recorded trail=true at L5169, 5217, 8156, 8172 and 8180. B recorded none. These are sampled commands. Continuous smoothness, clean laps and the matched human pace comparison are unmeasured. cars[].wingRequested and wingLoaded agree in both runs, including opponent values 8, 6, 10, 7, 9, 8. A has 119 GP samples and both brake events were in follow mode (L8807,8824). B has no retained GP samples.
- A L3121–3188 and L4959–4961 place 24292 off line near station 2833 with low grip. Review.log L3 counts 8 starts of reverse_straight and 8 of reverse_steer_b. L5001 says "AI 24292 DNF (recovery_no_progress)". L6030 and L6039 still show "mode=attack opp=24292" for 24103 and 24229. L6036,6860–6872,6914 show the queue and L6869 says "car 24229 hit 24040 at 0 km/h". The retired target persisted. The contact involved active cars.
- B dnfs[] has severe_crash_damage for 24040, 24166, 24229, 24292 and 24355 plus wheel_failure for 24418. L11288–11291 say "The maximum of 15000 logs was reached". L12536–12584 and L12764–12805 retain the late incidents near stations 17418 and 17521. L12489 alone cannot date the retirement of 24166. The cause of every crash cannot be recovered. During green through summary, retained error lines were GELua.core_input_actions (2730 and 936) plus the 4 cut notices (review.log L3,10). The missing interval cannot certify absence of Lua errors.
- B pit.cars[].visits[] has stationarySec 26.8–27.4, confirmed, crewStarted, fuelOK and exitGap.clear on all 6 stops (review.log L11–16). after.tyreAction says fresh_set_requested. L8855 says "value=mapped=11 reason=material_check" in A. Neither confirms appearance or tyre response. The user reported a yellow during service. Build 09 has no per-stop flag record. The unchanged yellow function fired and stayed active in a simulated sector 2 service stop (before.log L1–2). No strategy changes this run.
- A2 and D1 fail on retirements, B also exceeds D1 timing. B P2 fails the every-car rule. Neither was human-driven. No new A1 adjustment or clean-lap claim. Prior P1 and D2 failures remain. These incomplete races cannot isolate a performance regression to the downhill change.

### Recovery-10 offline review

- hazards.js.log L1–5 covers 22 hazard and 18 integration checks. Before and after compare the same stopped visitor and forward-facing runoff cases. Track incidents during pit service still trigger a yellow. Parked exclusions are withdrawn on contact, movement, rotation or an encroaching body. Map.log L1–9 uses the real surface, logged coordinates and an assumed tangent heading, not a replay of the original car orientation. Directed recovery, gap holds and stalled fallback need live verification.
- check.js.log L2–9 records LuaJIT syntax on 38 files, vehicle setup fixtures, garage fixtures, 97 assertions and 20 JSON pairs without writing engine reports. audit.log L8 checks L2. See map.log, geometry.log, control.log, settle.log, r6-battle.js.log, r5-battle.js.log, r3-compare.js.log and pit.log for the installed regressions. An initial pit test command used the battle fixture with the pit loader. The correct battle and pit suites ran separately.
- Width probe only. R10/width.lua and width.log test constant lanes. R10/corridor.lua and corridor.log use grip-limited paths, 0.25 m increments and full footprint samples every 0.5 m with a 0.55 m reserve, no rivals. At 2833 m and 12 m/s, offsets of −3.25 and +3.75 m retained 0.71 and 0.59 m. At 23500 m and 46 m/s, −4.00 and +4.25 m retained 0.66 and 0.75 m. The same templates had no qualifying option at 10765 m. This bounds selected manoeuvres only. A global width increase or a flat-out target is unsupported. Track-wide pass selection remains pending.
- R10/visual was the staging source for Crew-11. pose.log L1–5 checks 40 repeated updates with 0 redundant object moves, staged wheel props, signal, refueller, fault handling and cleanup. polish.log L1 checks 26320 triangles across the set, UVs, indices and DDS references. Physical wheels remain in place. No game rendering verdict. R10/polish contains an uninstalled metadata revision preserving the credits and dependency links.
- R10/telemetry.mjs accepts the copied log and matching archives as arguments. Each run ID prefixes its inputs, frames and hazards CSVs. Missing data stays blank. These logs predate hazards[]. telemetry.log L1–8 records 323 and 119 retained control samples, 67 and 225 focused frames above the D1 threshold. PhysicsAndVLUA exceeded half the frame on 8 and 13 of those. This does not isolate the remaining cost. No performance gate or replay claim.

## Waiting for user runs

**Build gt3-20261218-19 is installed on disk.** Restart BeamNG before testing. Leave scripted tests off.

1. Open Scintilla GT3 Races on gheo_nordschleife_2026. Choose Single race, Mission sky, 3 laps, 3 AI opponents, Pro, Clean, P1 with AI driving your car. Enable diagnostics and race control. Apply the settings, then choose 40 L, Supersoft and Soaked preheat.
2. In Pit strategy clear old stops. Book the end of lap 1 only, +20 L, Medium with repair. Use a rear three-quarter exterior view as the car approaches. Watch the white rails, turn-in, centre marks, rising car, four wheel crews, lowering and release.
3. Keep focus through the finish or exit normally if blocked. Watch each corner during a stop: the rim and tyre mesh should hide while its prop is fitted, and shared axle meshes hide together. Report focus, return, wheel visibility and any clipping, missing parts or movement after release. This short check exercises the pit system. P1 still needs a human and P2 needs its complete five-lap run. Also watch whether an AI car starts a pass earlier on a long straight or stays behind when the straight is short.

### Build 19 planner step profile and projection cache

- Installed build 19 on 2026-12-18. Build tag `gt3-20261218-19`. Backup of the two replaced files: C:/tmp/gt3-mission/backup-20261218-perf/. Offline only; no game run was launched.
- Profile of one race step with 12 opponents in three scenes (C:/tmp/gt3-mission/tests/race17/profile.lua and sampler.lua): planner.step cost about twice battle.update. buildPlan was the largest planner function; inside it the repeated spline work of projectPreferred and sample, with its helper tables, was the largest single cost. The live 13-car run at 18:23Z-18:27Z (current/beamng.log, report settings/gt3-overhaul-20261218T182356Z-14-9.json) had 3.0-4.0 ms per planner step per car at 20 steps/s, which is 60-80 ms/s per car; 7 cars had reported before the log was read. Its 26 frame samples had median 184.5 ms, p95 314.0 ms and physics p95 123.3 ms. Fengari CPU time is not LuaJIT time; use the ratios, not the absolute ms.
- Change: lua/common/gt3/nativeSurface650.lua caches endpoint samples (t=0 and t=1) for the projection refinement, returns the refined sample already computed when projectPreferred gets the same position twice in one generation (battle.update and planner.step of one vehicle step), and clears both caches with the sample cache. No formula, threshold or race rule changed.
- Back-to-back bench of the old and installed surface module in one process (race17/bench.mjs, bench.lua, bench.log; 3 scenes, 60 steps, 3 rounds each): per-step time (old to new) 21.61 to 18.99 ms straight (-12.2%), 16.62 to 14.29 ms corner (-14.0%), 16.80 to 14.50 ms clear (-13.7%); mean 18.33 to 15.92 ms (-13.2%). All 9 output checksum pairs were equal.
- Checks on installed files: test.js (LuaJIT syntax, 97 assertions, 20 JSON pairs, build gt3-20261218-19), integration.js (62 combined, 10 vehicle, 12 box checks), audit.js L2 PASS, hud.mjs, ui.mjs, mesh.mjs (27,412 triangles), show.js, combined15/control.lua, corners.lua, pose.lua and parking.lua (36 stops, max yaw 1.48 degrees, min centre gap 2.52 m), holdback.lua (14 checks). The old planner still fails holdback.lua. Race logic equality beyond these checks and the live effect need the user run.

### Build 18 planner straight check and build 17 axle wheel fix

- Installed build 17 and then build 18 on 2026-12-18. Backup of the build 16 files: C:/tmp/gt3-mission/backup-20261218-0349-race/. Backup of the build 17 planner, battle and report files: C:/tmp/gt3-mission/backup-20261218-0620-planner/. Hashes: C:/tmp/gt3-mission/tests/race17/installed.sha256 and installed18.txt. Build tag: gt3-20261218-18.
- Build 17 files: lua/common/gt3/pitPresentation.lua, lua/common/gt3/pitLane.lua and lua/common/gt3/overhaulReport.lua. pitPresentation now exchanges a shared rim/tyre mesh set together when one mesh name covers both sides of an axle. It reads names from mesh, partOrigin, group and part tags, keeps one opacity snapshot per name and records wheelMapping mode shared, individual or no_vehicle_data with the mesh count. The wheel motion, tool contact and rack targets also changed: the old tyre clears the studs, the fresh tyre rolls in before it seats, hands release and reach again, and the rack reaches further in and back. pitLane docking target changed from 3.4*(d-.15) and (d-.04)*1.25 to 3.4*(d-.05) and (d+.06)*1.25 to shorten the 23 cm early stop.
- Build 16 user pit run: settings/gt3-overhaul-20261218T072445Z-2-1.json, copied to C:/tmp/gt3-mission/tests/race17/live16.log. Three stops confirmed: car 23795 lap 1 and lap 2 at 29.02 and 29.06 s, car 24192 lap 2 at 27.45 s. Parking errors for 23795: longitudinal -0.234 and -0.229 m, lateral +0.137 and +0.136 m, yaw 1.19 and 1.10 degrees. Car 24192: -0.203 m, +0.144 m, 1.12 degrees. jackPeakM 0.1524-0.1526, hubPeakM 0.1322-0.1327, jackOK, confirmed, fuelOK, tyresOK and repairOK true on all three stops. wheelVisual for both 23795 stops is prop_only on all four corners, with crewStarted true. The run ended stopped in RACING at 07:46:21Z: 1 DNF (car 24066 severe_crash_damage), 0 contacts, 12 samples below 7 m, minimum gap 6.129 m, frame p95 69.20 ms, focused=no in the report. The user reported the window stayed focused and returned to garage.
- Build 18 planner fix: raceSoloPlanner.lua L1125-1131 now measures passPreviewDistanceM from battle.observedLeadSpeedMps in every profile. Before, the stable race profile ignored it and measured the straight only after followingVehicleId existed. The battle layer can now check the remaining straight before it starts following a car.
- Hold-back checks (race17/holdback.lua, 14 checks) pass on installed files and fail on the saved old planner with `long straight runway nil`. The planner returns 300 m at station 23500, 40 m at 9000 and 5 m at 1000 before following, and nil with no lead; the following path is retained. On the long straight at gap 40 the first battle tick returns pass_out_of_reach, the planner measures 300 m from that battle output, and the next tick attacks with a pass phase. On short straight stations 1000 and 9000 the car stays in follow with no path (corner_forecast_loss and corner_forecast_none). A 5 m runway still rejects gap 40 as pass_out_of_reach at both stations, so no lane is taken.
- Other checks on installed files: test.js (LuaJIT syntax 45 files, 97 assertions, 20 JSON pairs, build gt3-20261218-18), integration.js (62 combined, 10 vehicle and 12 box checks), audit.js L2 PASS, hud.mjs, ui.mjs, mesh.mjs (27,412 triangles), show.js, combined15/control.lua, corners.lua (shared axle masking, selective fallback and restoration), pose.lua, parking.lua (36 approaches, max yaw 1.48 degrees, min centre gap 2.52 m). Old planner failure is saved in race17/holdback-before.log. Offline only; no game run was launched.

### Build 16 installation and build 15 evidence

- C:/Users/Rukky/AppData/Local/BeamNG/BeamNG.drive/current/settings/gt3-overhaul-20261218T063227Z-2-1.json recorded two AI-driven stops. See pit.cars for car 23798, visits 1 and 2, stationarySec 29.01 and 29.02, confirmed true. The engine logged s=-211.45 at both service starts at C:/tmp/gt3-mission/tests/service16/pre-install.log L3010 and L3843, 1.45 m before box 1 at -210. The previous code accepted a 1.55 m longitudinal error and heading cosine above .96. The old report did not measure the actual angle or lift.
- L2997 “value=mapped=11 reason=material_check”, L3012 and L3846 “reason=crew_animation”, L3074 and L3858 “value=confirmed reason=service_readback”. Those events measure loading, timing and service state only. L3102 and L3923 show 46.699 and 46.667 km/h peaks. L3971 reports stopped. gates.D1 has three DNFs, p95 68.857 ms and focused=no. The second run at C:/Users/Rukky/AppData/Local/BeamNG/BeamNG.drive/current/settings/gt3-overhaul-20261218T065359Z-3-2.json also stopped, L4639, before service. L4818–4822 and L5595–5597 show subsequent garage warm-up seating and returns. L1820–1825 contain pre-existing duplicate Scintilla input errors.
- Backup C:/tmp/gt3-mission/backup-20261218-0258-pits/. Installed hashes and all test logs are in C:/tmp/gt3-mission/tests/service16/. The changed files match staged hashes. Weather remained untouched.
- baseline.log and parking.log use a simplified bicycle model with six boxes, three steering gains and two reference offsets. The maximum absolute yaw fell from 12.57° to 1.64° in 36 synthetic approaches. New maximum longitudinal and lateral errors were .160 m and .207 m. The controller now requires ±.48 m length, ±.36 m width and heading within 4° for service. Opponent clearance under live traffic still needs observation.
- jack.log simulated 160 mm lift, full return and support cutouts. actual.log covers axle midpoint, rise and off-mark rejection. corners.log checks tool contact and selective mesh restoration. pose.log checks scene teardown, materials and failure isolation. mesh.mjs.log checked 27,412 triangles including retained meshes. service16.png is a geometry preview. Engine lighting, surface interaction, suspension response and crew contact require a live stop.
- The vehicle controller uses bounded support across the car cluster during the hold. Jack geometry follows measured travel. This approximates four physical jacks. Wheel physics stays attached. Individually named wheel and tyre render meshes are temporarily hidden only when identifiable. Shared meshes stay visible and may overlap service props. If wheel axes are unavailable, the display uses nominal geometry. The report flags these fallbacks.
- Other installed checks passed in director.log, warmup.log, lock.log, booked.log, stint.log, test.js.log, integration.js.log, hud.mjs.log, ui.mjs.log and audit.js.log. No new game run was launched.

### Build 15 installation and build 14 evidence

- Changed files: ui/modules/apps/GT3RaceEvents/app.html, app.js, lua/common/gt3/pitLane.lua, lua/common/gt3/warmupDirector.lua (new), lua/ge/extensions/gt3SessionFlow.lua, lua/vehicle/extensions/gt3PitService.lua, gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/script.lua, lua/common/gt3/overhaulReport.lua, OVERHAUL_STATE.md and OVERHAUL_REPORT.md. Backup of the prior mod tree: C:/tmp/gt3-mission/backup-20261217-232852-warmup/.
- Checks under C:/tmp/gt3-mission/tests/warmup15/: check.mjs (LuaJIT syntax + HUD condition), run.mjs (box offset geometry, entry into boxes 2-5 with heading 0.982 and 3.35+ m lateral clearance, box exit to pit exit), warmup.mjs (state machine with stubs: release timing 5 s + 4.5 s gap, LANE_OUT, TRACK, APPROACH, LANE_IN, box return, repeat, pause teleport, stuck recovery, nil token), combined15-test.log (97 assertions, 20 JSON pairs, build gt3-20261218-15), integration13.log (62 combined checks, 10 vehicle checks, 12 service boxes), ui13.log, hud13.log, audit15.log (L2 PASS). combined13/audit.js fails only because it hardcodes the old build 13 tag.
- Follow-up fix: removed the extra `slot.car:reset(0)` from `stage()`; `map.safeTeleport` already resets each car. The temporary `green step` markers in `beamng.log` show `greenFlag()` completes in 0.9–2.3 ms (queue release, timing, pits, report, weekend, broadcast), so the ~1.7–2.0 s stall is the first RACING frame after it, not a Lua call in the green flag. `PhysicsAndVLUA` is about 1 ms on that frame and the stall is the same 1.5–2.2 s in reports from build 01 onward. The race HUD panels that are hidden during formation are shown for the first time at green, with `backdrop-filter` blur. Their blur is now off (intro/wipe bands too). `prepareRace` now treats damage up to 5 as the healthy warm-up baseline (same floor as `pitLane`), never resets while the grid teleport reset can still be pending, and repairs only real residual damage once through `obj:requestReset(RESET_PHYSICS)`. The `gridReset=true` flag is passed with the launch packet; markers were removed. Backup: C:/tmp/gt3-mission/backup-20261218-greenfix/.
- Offline only. The real game was not launched. Warm-up driving physics, race-start reset in engine, green-frame timing, pit HUD visibility and box entry dynamics need the user run.

### Build 14 installation and build 13 evidence

- C14 files and test logs are under C:/tmp/gt3-mission/tests/garage14/. See installed.txt for hashes. Backups are under C:/tmp/gt3-mission/backup-20261217-2211-weather/. The new file is lua/common/gt3/pitSchedule.lua. The two record files track this revision in their waiting, gates, runs, changes and blockers sections.
- before.log and adv.log compare the same surface and dry attack planner with 0.98 reserve. At 0.5 m intervals over 3040–3520 m, peak absolute curvature fell from 0.006812 to 0.004508 per metre. Minimum surveyed clearance fell from 3.165 to 1.343 m. The planner ceiling rose from 205.13 to 275.37 km/h. This is a local prediction. Traffic, load, braking and steering limits remain active. Full throttle and lap time need live evidence.
- dir.log exercised scheduled AI approaches on laps 1–5 and a service fixture. hud.mjs.log checked the garage intent payload, independent stop quantities and removal. integration.js.log checked schedule validation, service locks and other race systems. ui.mjs.log, test.js.log and audit.js.log passed offline. bay.png and box.png are offline template previews with sample values. No BeamNG run was launched or game report edited.
- C13 storm archive C:/Users/Rukky/AppData/Local/BeamNG/BeamNG.drive/current/settings/gt3-overhaul-20261218T021952Z-2-1.json. The engine recorded finished after 116.25 race seconds with all four cars retired on lap 1. gates.A2 records zero contacts and six gaps under 7 m, minimum 0.4054 m. gates.D1 records p95 172.869 ms and focused=no. This was a three-opponent run. It cannot certify the dry field or a wet transition. See C:/tmp/gt3-mission/tests/weather14/storm13.log L2935 “AI 24264 DNF (severe_crash_damage)”, L3077, L3225, L3917 and L3997 “build=gt3-20261217-13 value=settings/gt3-overhaul-20261218T021952Z-2-1.json reason=finished”.
- Weather bridge, weekend model, vehicle AI and both optional archives verified unchanged. No WeatherFX adapter or shaders installed.

### Build 13 installation and build 12 review

C13 is C:/tmp/gt3-mission/tests/combined13. The preserved engine log is C13/build12.log. Full run paths below are relative to C:/Users/Rukky/AppData/Local/BeamNG/BeamNG.drive/current/. All three archives identify gt3-20261217-12 in buildTag. The gate table shows the last measured values. **Every live gate for build 13 is UNMEASURED (needs user run).** Older installation notes refer to their own dates.

- C12-A, settings/gt3-overhaul-20261217T212443Z-4-1.json, status stopped. gates.A2 reports 13 cars, minimumGapM 6.3265 and below7m 17. This start crossed the 7 m floor.
- C12-B, settings/gt3-overhaul-20261217T212702Z-7-2.json, log L10441 “reason=finished”. laps 5, requestedOpponents 3, driver ai, weekend.settings.weather fixed. garage[].errorM is under 0.61 m for all four. launchExit records 16.349 m at 29.266 km/h, log L4916 “launch cut at 29 km/h after 3.8 s”. These are partial garage observations.
- P2 passes for this race. gates.P2.ai[].stopCount is 1 each. pit.cars[].visits[].stationarySec in ID order 32970, 33033, 33096, 33159 is 29.050, 27.404, 26.633, 27.490 s. Each visit reports confirmed, fuelOK, tyresOK, repairOK and exitGap.clear true. laneContacts and unsafeReleases are both 0. P1 requires a human stop. The six-opponent check remains pending.
- L6913 “value=mapped=11 reason=material_check”. L6932, L7774 and L8521 “reason=crew_animation”. These identify material bindings and nearby scene activation. They cannot demonstrate visual alignment. The only race_control changes in weekend.events are chequered. No yellow appears in those transitions. No inference about the new green release is made.
- C12-B gates.A2 reports 0 contacts, 0 samples below 7 m, minimumGapM 9.268, 3 finishers and 1 DNF. L9470 “impact+26 at 68 km/h”, L9558 “impact+490 at 56 km/h”, L9965 “retire:wheel_failure at 38 km/h”, L10008 “AI 32970 DNF (wheel_failure)”. dnfs records lap 5. Cause of the first impact is unresolved. The best marked clean lap in weekend.laps is 523.348 s, car 32970 lap 3. No matched human reference.
- gates.D1 reports 3077 samples, median 51.518 ms, p95 75.071 ms, PhysicsAndVLUAP95Ms 32.708, focused=no, dnfs 1. The log also contains car slot errors at L4494 and duplicate input action errors at L11018. No external mod was edited. weekend.replay reports 5661 frames in 48 chunks. Full playback and CSV parity remain unverified.
- C12-C, settings/gt3-overhaul-20261218T001554Z-8-3.json, status stopped. L10787–10789 “Failed to load extension: level not supported”. L10790 “value=stormy reason=internal”. weekend.samples at 10.566 s shows sector wetness 0.1144, 0.1042, 0.0957 and grip 0.97484. Expect simulation effects without MK sky or precipitation on this level.

#### Build 13 checks and use

- C13/test.js.log, integration.js.log, ui.mjs.log, hud.mjs.log and audit.js.log cover parsing, 97 assertions, 20 JSON pairs, 62 combined checks, 10 vehicle checks, 12 box positions, 291 HUD ticks, individual wheels, replay and the installed static route check. C13/mesh.mjs.log checks 28316 mesh triangles including normals, UVs, indices, material bindings and DDS paths. C13/show.js.log tracks 32 peak visible props, cleanup and the deliberate graphics failure fixture. C13/wide.log, controls.log, hazards.log, race.log, battle5.log, battle6.log and pit.log are offline AI and service regressions.
- Race setup and Car setup now share a navigation row with Race weekend. Open Standings for the season table and career. Select Replay & data or Latest replay from garage results for map playback, car and channel selection or CSV export. Career scoring and adaptive pace require driving yourself. Race options and replays persist under settings. Use the Garage button on short screens.
- During a stop the four wheel symbols change with the corresponding crew timers. They represent scheduled actions. Check service readback if the car reports a failed operation. Wait for the green signal and a clear lane. Wheels are visual service props. The car keeps its physical wheels and collision geometry. The preview files C13/rig.png and C13/states.png show offline poses and UI fixtures only.
- C13/installed.sha256 lists installed files. Rollback with BeamNG closed uses C:/tmp/gt3-mission/backup-20261217-2155-ui/ for the prior versions. The six new meshes are airjack, checklight, gunner, helmet, standing and takeoff. They can be removed on rollback. Build 12 AI code and settings are unchanged.

## Changes

Backup root is `C:/tmp/gt3-mission/backup-20261216-150129/`. Existing files were copied before modification with their relative paths. The original settings are under `user-before/`. Pre-edit hashes matched the backup. A post-edit byte comparison returned `other files byte-identical=850`, `gt3-race-control.json unchanged=true` and `gt3-session-intent.json unchanged=true`. New files had no original. No game, map, weather archive, car mod or previous mission document was edited.

Line numbers refer to the resulting files. **Mission** is `gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/script.lua`, **Flow** is `lua/ge/extensions/gt3SessionFlow.lua`, **Vehicle** is `lua/vehicle/gt3/nativeAi.lua`, **Writer** is `lua/common/gt3/overhaulReport.lua`. **Tests** means `C:/tmp/gt3-mission/tests/`.

| File | Line | Old | New | Why | Run | Effect |
|---|---|---|---|---|---|---|
| Writer | 1–73 | Absent | Build ID, protected JSON saves, focus and timing sampler | Preserve run identity and engine measurements | OFF / P0 | In-memory checks pass, disk and runtime unmeasured |
| Writer | 74–154 | Absent | Per-request metadata, grid, green and contact snapshots | Keep event settings and start evidence | OFF / P0 | Separate each requested run |
| Writer | 156–216 | Absent | Gap ratios, official lap and HUD history, DNF sources | Avoid stale samples and destructive progress reads | OFF / P0 | Retain final timing even after graph teardown |
| Writer | 217–303 | Absent | Stage sampling, focused frame summaries, final report | Capture D1 and D2 evidence before reset | OFF / P0 | No automatic live verdict |
| Flow | 12–25 | No observer | Guarded module load and event calls | Isolate a report failure | OFF / P0 | Garage and control flow continue on test faults |
| Flow | 1055, 1426 | Start and stage only | Observe accepted request and actual placement | Exclude rejected settings | OFF / P0 | Create run and grid snapshot |
| Flow | 1459–1460, 1475 | Release command with pace delay | Also send run ID and mark green | Correlate vehicle samples | OFF / P0 | Same pace delay and release |
| Flow | 1793–1795 | Sim and real deltas | Forward raw frame delta to observer | Avoid capped real-time measurements | OFF / P0 | Existing session clock retained |
| Flow | 2248–2249, 2258 | Finish and cleanup | Save once on finish, fail or stop | Preserve counters before restaging | OFF / P0 | Stop after finish leaves results intact |
| Flow | 2825–2829, 2846 | Text diagnostics and mission contact counter | Gap receiver and copy of debounced contacts | Cover launch through race | OFF / P0 | Includes phase and time |
| Mission | 2021, 2260 | Finish without state, update without raw delta | Pass state name and dtRaw | Distinguish failure and record elapsed time | OFF / P0 | No launch or route changes |
| Vehicle | 5821–5822 | Session pace only | Arm or clear per-run gap buffer | Reject leftovers from prior race | OFF / P0 | Active on AI green command only |
| Vehicle | 5841–5864, 6049 | Diagnostic gap line at intervals | Observe planner steps and send minima and batches | Detect short body-gap dips | OFF / P0 | No additional opponent scan or pedal command |
| Tests/package.json, bun.lock, node_modules, .bun-cache | Manifest L1 and generated dependencies | Absent | Local Fengari and luaparse install | Run offline outside the mod | OFF | Reproducible dependency lock |
| Tests/check.js | 1–127 | Absent | JSON inventory, Lua loader, pure checks, memory serializer | Check modules without game writes | OFF | See check.log |
| Tests/report.lua | 1–189 | Absent | Mocked lifecycle and fault tests | Verify reporting and isolation | OFF | No game reports created |
| Tests/baseline.js | 1–61 | Absent | Read-only archive, timing and log validator | Reject stale evidence | PRE | No matching report yet |
| Tests/check.log, Tests/preflight.log | Generated stdout | Absent | Offline results and timestamped preflight | Preserve evidence | OFF / PRE | Referenced above |
| OVERHAUL_STATE.md | Entire file | Absent | Gate register, evidence, changes, run steps | Resume from disk | P0 | Waiting for baseline |

### Phase 1 change log

The backup at `C:/tmp/gt3-mission/backup-20261216-153348/` includes the prior state and all modified files. Layout/installed.log has the original and resulting SHA256 of each mod file. Layout/lines.log gives the affected line spans. Layout/evidence.log L1 reports `changed=24 matchingStage=true unchanged=830 excludingState`. This is a single layout change with placement reporting, pending the first P1 live run. **M** is the 001-Scintilla mission directory, **S** is levels/gheo_nordschleife_2026/scenarios, **GE** is lua/ge/extensions, **Common** is lua/common/gt3 and **Apps** is ui/modules/apps. The Phase 0 change log above is historical.

| File | Line | Old | New | Why | Run | Effect |
|---|---|---|---|---|---|---|
| M/info.json | 25, 82, 133–145 | Nordschleife trigger and start text | GP marker and 24h text | Move menu entry to the GP start | P1 | Same mission and settings |
| M/race.race.json | 2–76335 | 1039-node T13 route and seats | 1268-node closed route, tangent normals, GP grid and anchor | Follow the selected layout | P1 | Timing and grid share the GP origin |
| M/surface_model.json | 19–5416 | Original route profile and hashes | GP pavement, shared survey, reindexed repairs, formation offset and rescreened line | Supply physical route inputs | P1 | Native guards pass offline, runtimeValidated=false |
| M/script.lua | 275–342, 417–459, 1501, 1525, 1794, 1811, 1861 | T13 sectors, old node ranges, duplicated kink lists and heading window | GP sectors, rebased shared ranges and one kink list | Preserve the physical corners | P1 | Warm-up and race use matching positions |
| M/coast_calibration.json | 18–26 | Gear bins without route identity | Existing physical bins with route and line hashes | Retain measured resistance | P1 | Live transfer unverified |
| M/matched_coast_calibration.json | 14–300 | Absolute telemetry paths | Run basenames and measurement hashes with layout provenance | Remove machine-local sources | P1 | Same measured values |
| M/steering_calibration.json | 13–92 | Unbound static points | Same points linked to route both here and in surface | Keep axle data consistent | P1 | No fabricated driving samples |
| M/solo_pace_calibration.json | 3–141 | Original station windows and line hash | Windows shifted along the common road and new hash | Keep reserves at measured bends | P1 | No GP pace measurement claimed |
| Common/raceSoloPlanner.lua | 42–48, 784–785, 802 | Old station coordinates and examples | Same keepout locations in new station units | Preserve the road positions | P1 | Decision logic and thresholds unchanged |
| S/gt3_ai_model.json | 2–7627 | Pure Nord route, obsolete sources and qualifying target | 24h geometry, advisory sectors, turns and straight windows | Rebuild route-dependent model | P1 | No lap forecast inherited |
| S/trail_brake_zones.json | 3–18685 | Other installation and old road order | New route source, ordered GP branches, shared loop and curvature zones | Match the advisory model | P1 | Matched station and apex indices |
| M/deco_bay_v2.prefab | 24–685 | Shutter off the marker axis | Centred shutter and shifted bay props | Align player and mapped doorway | P1 | Preserves stepped slats |
| GE/gt3SessionFlow.lua | 83–91, 332, 572–595, 822, 864–888, 1115, 1265, 1356 | Original pit marker, relative exit turn and fixed formation distance | Map-owned closure prefab, centred GP pit seat, lane bearing, survey formation distance and exit observation | Load the 24h layout through the garage | P1 | Flowgraph owns layout lifetime, unchanged launch sequence |
| Common/overhaulReport.lua | 3, 96–184 | P0 tag and basic target snapshots | P1 tag, prefab presence, start, pit, warm-up, rollout, grid errors and headings | Collect L1 evidence | P1 | New per-run fields and GT3-Session lines |
| GE/gt3RaceControl.lua | 77, 181, 843–849 | 1039 nodes, original title and 41600 progress steps | 1268 nodes, 24H and 50738 steps | Match the circuit | P1 | Half-metre progress quantization |
| GE/gt3HudDemo.lua | 30 | 1039 | 1268 | Keep demo consistent | P1 | Correct fallback |
| GE/gameplay/race/race.lua | 492 | Comment naming obsolete count | Route-independent comment | Remove stale count | P1 | No timing logic change |
| Apps/GT3RaceEvents/app.js | 12–22, 53, 58 | Prior stamp, outline, 20760 m, 48 regions, old profile and count | GP stamp, 24h outline, length, surveyed width range, elevation, regions and node count | Refresh garage and results | P1 | Uses current circuit geometry |
| Apps/GT3RaceEvents/app.html | 3, 55, 391, 427 | Old stylesheet stamp, start dots and name | Matching stamp, GP start dots and 24H name | Align overlays | P1 | Both markers on new line |
| Apps/GT3RaceControl/app.js | 14, 23, 30 | Cached template, old count and title | Versioned template, 1268 and 24H | Update main feed fallback | P1 | Matches GE |
| Apps/GT3RaceControl/app.html | 310, 318 | T13 race map | New visible and measurement paths | Match feed progress | P1 | Same outline as garage |
| Apps/GT3TrackMap/app.js | 8, 16, 20 | Cached template, old count and title | Versioned template, 1268 and 24H | Update standalone fallback | P1 | Matches GE |
| Apps/GT3TrackMap/app.html | 67, 75 | T13 race map | New visible and measurement paths | Match feed progress | P1 | Same outline as garage |
| Apps/GT3Tower/app.js | 25, 199 | Old name and divisor | 24H and 1268 | Keep alternate feed aligned | P1 | Correct node fraction |
| Tests/baseline-audit.log and saved game log | Entire files | Absent | Baseline output and log snapshot | Preserve the P0 evidence | P0 | No report modified |
| Layout/mesh.js, geo.js, probe.js, build.js and local package files | Entire files | Absent | Map extraction, spatial tests and candidate builder | Reproduce the survey and generated data | P1 | Generated files staged outside the mod |
| Layout/audit.js, surface.js, check-stage.js, evidence.js and logs | Entire files | Absent | Static checker, Lua probes, staging checks and hash comparison | Prove L2 and preserve the findings | P1 | No game, report or settings writes |
| OVERHAUL_STATE.md | Header, gates, runs, evidence, changes, blockers and next action | Awaiting P0 | Recorded P0 and P1 offline work | Resume at the live check | P1 | L1 and D2 pending |

### Phase 1 D2 repair change log

The backup is `C:/tmp/gt3-mission/backup-20261216-1634-run1/`. Layout/install-r1.log records the ten byte-verified replacements. The existing state file was backed up separately in the same directory. File aliases match the preceding table. The run column identifies the pending live retry.

| File | Line | Old | New | Why | Run | Effect |
|---|---|---|---|---|---|---|
| M/race.race.json | 76131–76315 | Row pitch 15 m, stagger 3 m | Pitch 28 m, stagger 14 m | Give cars merging longitudinal space | P1-R1 | Pole, lanes and anchor retained |
| M/surface_model.json | 20–785 | Original GP reference, hashes and grid metadata | Smooth inside offset between 1880 and 2190 m, refreshed derivatives, hashes, validation and grid dimensions | Address repeated outer-edge losses | P1-R1 | Extra right-side room, surveyed edges unchanged |
| M/solo_pace_calibration.json | 3–159 | No S approach windows | GP risk [1960,2160,0.50] and braking [1870,2060,0.10] with source run and new hashes | Budget for the observed grip loss | P1-R1 | Tested with existing planner, live effect unknown |
| M/coast_calibration.json | 23–24 | Previous route and line hashes | New linkage | Keep data consistent | P1-R1 | Physical measurements unchanged |
| M/matched_coast_calibration.json | 298–299 | Previous hashes | New linkage | Match current geometry | P1-R1 | Existing coast bins retained |
| M/steering_calibration.json | 89–90 | Previous hashes | New linkage | Match embedded calibration | P1-R1 | Axle measurements retained |
| S/gt3_ai_model.json | 9–5693 | Prior hashes and GP normals | Rebuilt from updated profile | Track the shifted line | P1-R1 | Advisory data aligned |
| S/trail_brake_zones.json | 8–9 | Previous hashes | New linkage | Match route references | P1-R1 | Existing apex stations retained |
| GE/gt3SessionFlow.lua | 1325–1329, 2120 | Fixed 90 m tail and 400 m timeout input | Survey through final occupied slot, use active formation distance | Cover changed row spacing | P1-R1 | Uses actual grid size |
| Common/overhaulReport.lua | 3, 228–238 | Build 01 and aggregate gap only | Build 02 and per-car below-floor count and minimum with receipt time and location | Locate close following without changing measurement | P1-R1 | Preserves all samples and thresholds |
| Tests/phase1-* and Layout/live1.js, live1-*.log, phase1-live-audit-*.log | New | Absent | Read-only report check, log copy, geometry and regression analysis | Preserve original run | P1 live | No edits to game reports |
| Layout/prepare-r1.js, build-r1.js, formation-r1.js, stage-r1/ | New | Absent | Derived candidate and formation survey | Reproduce the layout repair | P1-R1 | Original generator and stage retained |
| Layout/audit-r1.js, surface-r1.js, check-r1.js, report-r1.lua, make-approach.js, approach-r1.js, approach-r1.lua and corresponding logs | New | Absent | Static, reporting, projection and planner checks | Validate repair before live use | P1-R1 | No live gate awarded |
| OVERHAUL_STATE.md | Header, gates, runs, live review, changes, next action | Awaiting initial Phase 1 | L1 passed, D2 failed, first repair pending | Preserve evidence and retry count | P1-R1 | Awaiting a live run |

### Phase 1 D2 repair attempt 2 change log

Backup `C:/tmp/gt3-mission/backup-20261216-203817/` includes the state and every edited mod file. M is the mission directory, S is `levels/gheo_nordschleife_2026/scenarios`, Common is `lua/common/gt3`. Exact file hashes and changed spans are in Layout/install-r2.log. P1-R2 means the installed candidate for the next race.

| File | Line | Old | New | Why | Run | Effect |
|---|---|---|---|---|---|---|
| M/race.race.json | 76131–76315 | 28 m pitch, 14 m stagger | Restored 15 m pitch, 3 m stagger | Revert wider grid after G2 worsened | P1-R2 | Original Phase 1 slots, unchanged nodes and anchor |
| M/surface_model.json | 142, 145–148, 259, 339–340 | Build 02 hashes and 28/14 | Restored route and updated calibration hashes, 15/3 | Keep formation and surface references consistent | P1-R2 | Survey covers occupied rows |
| M/solo_pace_calibration.json | 109–130, 141–162, 194–222 | Schumacher S only on GP link, previous route hash | Added risk windows [240,495,.32], [785,1150,.52], [1480,1780,.50], [3150,3410,.55] and brake reserves [120,400,.10], [675,1080,.10], [1390,1680,.10], [3050,3325,.11], source runs and route hash | Address compression and departures | P1-R2 | Lower approach forecasts, live effect unmeasured |
| M/coast_calibration.json | 23 | Route 12c93a80… | Route 801e66f2… | Grid rollback | P1-R2 | Coast data preserved |
| M/matched_coast_calibration.json | 298 | Route 12c93a80… | Route 801e66f2… | Grid rollback | P1-R2 | Matched data preserved |
| M/steering_calibration.json | 89 | Route 12c93a80… | Route 801e66f2… | Match embedded calibration | P1-R2 | Steering points preserved |
| S/gt3_ai_model.json | 9 | Route 12c93a80… | Route 801e66f2… | Match restored route | P1-R2 | Advisory samples preserved |
| S/trail_brake_zones.json | 8 | Route 12c93a80… | Route 801e66f2… | Match restored route | P1-R2 | Zones preserved |
| Common/overhaulReport.lua | 3 | Build 02 | Build 03 | Distinguish next report | P1-R2 | No metric changes |
| Tests/phase1-20261217T002324Z-5-2*.log, Layout/live2.js, live2-*.log, inspect-r2.js, r2-input.log, before-r2.log | New | Absent | Log copy and offline analysis, including empty event lists | Check both starts separately | P1-R1 live | Source reports untouched |
| Layout/prepare-r2.js, stage-r2/, install-r2.js and logs | New | Absent | Restore slots, prepare and verify candidate | Limit changes to verified files | P1-R2 | Backup matches checked before writes |
| Layout/audit-r2.js, surface-r2.js, check-r2.js, approach-r2.js, approach-r2.lua and logs | New | Absent | Route, projection, report and planner tests | Verify installed data and preserved line | P1-R2 | Offline results only |
| OVERHAUL_STATE.md | Header, gates, runs, verdict, waiting, changes, blockers and next action | Awaiting build 02 | Build 02 failed D2, build 03 pending | Preserve evidence | P1-R2 | Tracks remaining attempts |

### Phase 1 D2 repair attempt 3 change log

Backup `C:/tmp/gt3-mission/backup-20261216-212913/` includes every edited file. Layout/install-r3.log L1–11 lists exact hashes. M is the mission directory, S is the level scenarios directory, Common is `lua/common/gt3`, GE is `lua/ge/extensions`. P1-R3 denotes the new build.

| File | Line | Old | New | Why | Run | Effect |
|---|---|---|---|---|---|---|
| M/race.race.json | 76115–76329 | Two columns, staggered 15/3 m | Centered single file at 32.5 m intervals with pole and formation anchor 260 m from line | Remove the first-turn merge from the starting layout | P1-R3 | New start positions, identical route nodes and order |
| M/surface_model.json | 142, 145–148, 259, 338–340 | Prior hashes, 400 m roll, 15/3 m | Refreshed references, 260 m roll, 32.5 m spacing, 50 m green target | Cover final slot and load release point from profile | P1-R3 | Consistent geometry and calibration |
| GE/gt3SessionFlow.lua | old 91–92, new 863–864, 1324–1327, 1385, 2114, 2118 | Fixed 190 m green target, staggered depth, leader two slots ahead | Profile release point, depth by occupied rows, immediate predecessor | Follow single-file slot order | P1-R3 | Countdown and lost-formation guard use same distance |
| M/solo_pace_calibration.json | 109–181, 214–262 | Risk [240,495,.32] and brake [120,400,.10], old linkage | Remove both, add risk [2720,2950,.50], [10725,11040,.58], [11125,11530,.60] and brake [2590,2865,.10], [10600,10910,.11], [11000,11425,.11], update sources and hash | Roll back first hairpin change and address observed departures | P1-R3 | Lower planned approaches at three affected sectors |
| M/coast_calibration.json | 23 | Route 801e66f2… | Route 089574b9… | Match new slots | P1-R3 | Physical data retained |
| M/matched_coast_calibration.json | 298 | Route 801e66f2… | Route 089574b9… | Match new slots | P1-R3 | Coast bins retained |
| M/steering_calibration.json | 89 | Route 801e66f2… | Route 089574b9… | Match embedded steering | P1-R3 | Points retained |
| S/gt3_ai_model.json | 9 | Route 801e66f2… | Route 089574b9… | Updated route reference | P1-R3 | Advisory samples retained |
| S/trail_brake_zones.json | 8 | Route 801e66f2… | Route 089574b9… | Updated route reference | P1-R3 | Existing zones retained |
| Common/overhaulReport.lua | 3 | Build 03 | Build 04 | Distinguish next race | P1-R3 | Reporting logic retained |
| Tests/phase1-20261217T004931Z-4-1*.log, Layout/live2-20261217T004931Z-4-1.log, inspect-r3.js, r3-input.log, before-r3.log | New | Absent | Log copy, regression, projections, static audit | Preserve live evidence | P1-R2 live | Original report unchanged |
| Layout/prepare-r3.js, stage-r3/, install-r3.js and logs | New | Absent | Reproducible candidate and installation | Verify backups and stage | P1-R3 | Only listed mod files updated |
| Layout/audit-r3.js, surface-r3.js, check-r3.js, approach-r3.js, approach-r3.lua, roll-r3.js, roll-r3.lua and logs | New | Absent | Route, session, planner and report checks | Validate stage and installation | P1-R3 | No live result inferred |
| Layout/record-r3.js and OVERHAUL_STATE.md | New script, state header, gates, runs, verdict, changes, waiting, blockers and next action | Awaiting build 03 | Build 03 rejected for D2, build 04 pending | Preserve results and attempt limit | P1-R3 | Final D2 attempt awaiting live evidence |

### Phase 1 rollback after D2 repair 3

The rejected build and prior state are in `C:/tmp/gt3-mission/backup-20261216-220605/`. The restore source is `C:/tmp/gt3-mission/backup-20261216-212913/`. The installation manifest was checked against both sides before writing. Lines refer to the restored files. Each row is the rollback for P1-R3 under §5 rule 3.

| File | Line | Old | New | Why | Run | Effect |
|---|---|---|---|---|---|---|
| M/race.race.json | 76115–76329 | Single file | Two columns, 15 m pitch and 3 m stagger | G2 and G3 regression | P1-R3 rollback | Restores build 03 slots and anchor |
| M/surface_model.json | 142, 145–148, 259, 338–340 | Build 04 linkage, 260 m roll | Build 03 linkage, 400 m roll | Restore consistent placement | P1-R3 rollback | Two-column survey |
| M/solo_pace_calibration.json | 109–226 | Build 04 local inputs | Exact build 03 inputs and sources | Revert trial as a unit | P1-R3 rollback | Original approach forecasts restored |
| M/coast_calibration.json | 23 | Route 089574b9… | Route 801e66f2… | Restore linkage | P1-R3 rollback | Consistent coast reference |
| M/matched_coast_calibration.json | 298 | Route 089574b9… | Route 801e66f2… | Restore linkage | P1-R3 rollback | Consistent matched reference |
| M/steering_calibration.json | 89 | Route 089574b9… | Route 801e66f2… | Restore linkage | P1-R3 rollback | Matches embedded steering |
| S/gt3_ai_model.json | 9 | Route 089574b9… | Route 801e66f2… | Restore linkage | P1-R3 rollback | Matches grid file |
| S/trail_brake_zones.json | 8 | Route 089574b9… | Route 801e66f2… | Restore linkage | P1-R3 rollback | Matches grid file |
| GE/gt3SessionFlow.lua | 91–92, 865–866, 1325–1329, 1387, 2116, 2120 | Single file and 50 m green | Two lanes and 190 m green | Match restored grid | P1-R3 rollback | Earlier rollout logic restored |
| Common/overhaulReport.lua | 3 | Build 04 | Build 03 | Identify exact restored version | P1-R3 rollback | Existing reports unchanged |
| Tests/phase1-20261217T015043Z-7-4*.log, Layout/live2-20261217T015043Z-7-4.log, checked-20261217T015043Z-7-4.log, verdict-r3.js, verdict-20261217T015043Z-7-4.log | New | Absent | Snapshot, audit, independent retirement and contact review | Separate finished race from stops | P1-R3 live | G4 and completion coverage recorded separately |
| Layout/rollback-r3.js, rollback-r3.log, rollback-l2.log, rollback-check.log, rollback-surface.log | New | Absent | Hash checks, backup, restore and offline verification | Preserve both versions | P1-R3 rollback | Restore verified |
| Layout/record-stop.js, OVERHAUL_STATE.md, OVERHAUL_REPORT.md | New writer and report, state header, gates, runs, evidence, changes, blockers and next action | Awaiting final attempt | Stop record, report and evidence | Three-attempt limit | P1-R3 live | No further run queued |

### Phase 2 changes

Original paths copied and checked under C:/tmp/gt3-mission/backup-20261216-221342/. The additional pre-integration snapshot C:/tmp/gt3-mission/backup-20261217-0138-pit/ includes the separate recovery edits and new pit files. New paths had no predecessor. Common = lua/common/gt3, GE = lua/ge/extensions, App = ui/modules/apps/GT3RaceEvents, Mission = gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/script.lua. Pit = C:/tmp/gt3-mission/tests/pit. The car limiter controller was read and remains unchanged.

| File | Line | Old | New | Why | Run | Effect |
|---|---|---|---|---|---|---|
| Common/pitSurvey.lua | All | Absent | GP survey points | Locate lane and return | Pit-01 | Shared position reference |
| Common/pitLane.lua | All | Absent | Projection, boxes, steering, tasks, strategy, gaps | Use the same geometry for each driver | Pit-01 | Pure pit decisions |
| Common/pitDirector.lua | All | Absent | Per-visit states, release, telemetry, radio, penalties, gate summaries | Coordinate pit traffic | Pit-01 | Records service and unresolved work |
| lua/vehicle/extensions/gt3PitService.lua | All, especially 10–15 and 146–149 | Absent | Fuel tank writes, tyre service, numeric freeze, controller restoration, timeout | Apply tasks to the car | Pit-01 | Readbacks and automatic cleanup |
| Common/overhaulReport.lua | 3–4, 10, 135–138 | Single tag 03, then separate 05 | Per-race pit build and base tag | Keep recovery and pit evidence identifiable | Pit-01 | Matching log and JSON |
| GE/gt3SessionFlow.lua | 3, 326, 335–342, 411 | Route timing radius | Include pit apron in multi-lap timing planes | Count crossings during a visit | Pit-01 | Keeps plane order and direction |
| GE/gt3SessionFlow.lua | 547, 1511, 1833–1839, 2293, 2303, 2340–2348, 2681–2683, 2903–2906 | No pit lifecycle | Plan, start, update, finish, reply, fuel and contact hooks | Integrate race sessions | Pit-01 | Finish before report save |
| lua/vehicle/gt3/nativeAi.lua | 570–572, 6342–6359, 6391 | Normal drive only | Approach cap and directed lane driving | Drive to assigned box and rejoin | Pit-01 | Commands expire outside a visit |
| GE/gt3CrewChief.lua | 1533–1541 | No pit call | Recorded cues and plan captions | Announce plan and release | Pit-01 | Respects mute |
| Mission | 2490–2496, 3234–3236, 3318–3319, 3376–3385 | Stuck relaunch and raw finish order | Exempt commanded stops, account for outstanding time | Avoid false relaunch and rank penalties | Pit-01 | Adjusted results when due |
| GE/gameplay/race/race.lua | 626, 761 | No pit carry | Clear on start and add outstanding seconds at finish | Apply unserved penalties | Pit-01 | Official elapsed time includes debt |
| App/app.js | 12, 598–639, 1557–1558 | No pit controls | Plan, commands, advice, cleanup and cache stamp | Make requests editable | Pit-01 | Garage and live HUD bindings |
| App/app.html | 3, 5–25, 113 | No pit controls | Plan editor, HUD strip and Event options button | Guide player | Pit-01 | Service and release visible |
| App/session.css | 1004–1027 | No pit styles | Position above garage and HUD, style traffic and clear | Keep controls accessible | Pit-01 | Stacking verified offline |
| Pit/survey.js, entry.js, lane.js, timing.js, integrate.js, fix.js, review.js, tests/layout/audit-p2.js | New | Absent | Survey, edits and audit helpers | Reproduce geometry checks | Pit-01 | Scratch only |
| Pit/run.js, director.lua, motion.lua, vehicle.lua, lock.lua, hud.js, build.js, check.js, report.lua, audit.js, record.js, logs and hashes | New | Absent | Offline cases, serializer, evidence and change record | Test the pit subsystem | Pit-01 | No game data writes |
| OVERHAUL_STATE.md, OVERHAUL_REPORT.md | Session, gates, runs, steps, changes, blockers, next action | Phase 1 stop | Phase 2 pending and archived stop | Record new user scope | Pit-01 | D2 verdict retained |

### Pit repair 1 and P2 preparation

Pre-edit copies verified in C:/tmp/gt3-mission/backup-20261217-0301-p1r1/. ReviewPit paths are under C:/tmp/gt3-mission/tests/pit/20261217T063146Z-9-6/. No game report, car controller or map edits.

| File | Line | Old | New | Why | Run | Effect |
|---|---|---|---|---|---|---|
| lua/common/gt3/pitDirector.lua | 123, 219–222, 246, 259–270 | Capture 8 m before reference, peak only | Allow 32 m lead for aligned booked cars, retain original late cutoff, record entry and first limit speeds, peak position and longest overspeed | L7008–7010 | Pit-02 | More braking distance and auditable limit crossing |
| lua/vehicle/extensions/gt3PitService.lua | 130–144 | Brake above 13.65 m/s with independent throttle feedback | Taper existing throttle override toward 13.55 m/s, preserve stronger brake input | Power under braking in approach simulation | Pit-02 | Brake and throttle assists act in separate speed ranges |
| lua/common/gt3/pitLane.lua | 87–105 | Release checked moving lane only | Include occupied apron ahead within 27 m | Blocked pair in fixture | Pit-02 | Front car leaves first |
| lua/common/gt3/pitDirector.lua | 275–280, 308–314 | Recompute stationary time from session clock | Continue accumulated service interval through hold and record apron gap | Avoid subtraction rounding and identify queues | Pit-02 | Measures whole wait without clamping |
| lua/common/gt3/overhaulReport.lua | 4 | Pit build 01 | Pit build 02 | Separate retest | Pit-02 | Single-lap base tag unchanged |
| ReviewPit/verify.js, beamng.log, verify.log | New | Absent | Snapshot and archive comparison | Preserve live evidence | Pit-01 live | P1 failure isolated |
| ReviewPit/build.js, check.js, audit.js, run.js, report.lua, lock.lua, motion.lua, director.lua, probe.lua, entrycheck.lua, traffic.lua, trafficdebug.lua, trace.lua, trafficgap.lua, clearance.js, envelopes.lua, logs, installed.sha256 | New | Absent | Approach, traffic and mixed field checks | Test changes in memory | Pit-02 | Offline evidence |
| ReviewPit/record.js, OVERHAUL_STATE.md, OVERHAUL_REPORT.md | Writer, session, gates, runs, review, changes, next action | First run pending | P1 live verdict and combined run | Preserve attempt history | Pit-02 | P2 pending |

### Phase 3 traffic changes

Existing files backed up and verified under C:/tmp/gt3-mission/backup-20261217-0311/. Phase3 is the scratch directory C:/tmp/gt3-mission/tests/phase3/. Lines refer to the installed revision.

| File | Line | Old | New | Why | Run | Effect |
|---|---|---|---|---|---|---|
| lua/common/gt3/raceTraffic.lua | All | Absent | 2.5 s lead forecast, confirmed deceleration, separate engage/release thresholds, stopping reserve, lane transition and pass expiry functions | Matched leader was dropped | AI-01 | Per-opponent longitudinal state |
| lua/common/gt3/raceSoloBattle.lua | 16, 80, 280–411, 2110–2111 | Closing-only awareness and binary pace-matching branch | Carry predictions across observations, retain physical gap and emergency demand | Train spacing and toggling | AI-01 | Keeps genuine conflicts at matched speed |
| lua/common/gt3/raceSoloBattle.lua | 834–836, 1081–1091, 1140, 1300, 1421–1425 | Timed missing checks at a fixed increment, shortened pull-out to opponent distance | Elapsed-time expiry, progress and overlap checks, checked return, speed-based lane-change distance | Stale targets and compressed pull-out | AI-01 | Reject late turn-in when the transition cannot fit |
| lua/common/gt3/raceSoloPlanner.lua | 4–5, 1089–1093 | Independent 0.9 s hold for all caps | Use battle release timing on predictive traffic and label planner revisions | Avoid double hold | AI-01 | No leftover cap after clearing an observed car |
| lua/vehicle/gt3/nativeAi.lua | 5852–5864, 5876–5878 | Gap batches only | Add direct mode switches, reversals and predictive sample totals | Audit traffic stability | AI-01 | Per-vehicle totals without extra map queries |
| lua/ge/extensions/gt3SessionFlow.lua | 2882–2884 | Gap-only bridge | Forward counters alongside samples | Route traffic reports | AI-01 | Uses existing run ownership check |
| lua/common/gt3/overhaulReport.lua | 3, 136, 214–219, 355–367 | Separate previous phase tags and no A2 rollup | Unified AI build, parent build, car counters and A2 summary | Link evidence to version | AI-01 | Keeps D2 and pit records |
| Phase3/drive.js, traffic.lua, more.lua, bounds.lua, combined.js, suite.js, trace.js, trace.lua, check.js, prepare.js, audit.js, report.lua, snapshots, logs, installed.sha256 | New | Absent | Baseline comparison, planner checks and garage tests | Verify before live run | AI-01 | Offline only |
| Phase3/record.js, OVERHAUL_STATE.md, OVERHAUL_REPORT.md | Writer, header, gates, runs, evidence, instructions and history | Pit retest next | AI traffic milestone | User moved on | AI-01 | Retain previous verdicts |

### Pit presentation

Pre-edit copies are under C:/tmp/gt3-mission/backup-20261217-0327-pit/ with relative paths intact. App = ui/modules/apps/GT3RaceEvents/. Art = art/shapes/gt3/pitcrew/. Presentation paths refer to the scratch test directory above.

| File | Line | Old | New | Why | Run | Effect |
|---|---|---|---|---|---|---|
| lua/common/gt3/pitDirector.lua | 3,239,370–393,406–444,468 | Dots, line guides and basic phase data | Presentation lifecycle, pose, heading, limit and merge distance, plan, elapsed work and results | Use the same controller for the scene and HUD | Pit-UI | Adds visit flags and cleans up on reset |
| lua/common/gt3/pitPresentation.lua | 1–256 new | None | Lane arrows, stop rectangle, number board, crew, spares, hose, STOP and GO, error handling | Locate the stall and show progress | Pit-UI | Simulation-time animation with paint fallback |
| lua/common/gt3/overhaulReport.lua | 3 | gt3-p3-20261217-01 | gt3-p3-20261217-02 | Identify live evidence | Pit-UI | Reject stale reports |
| App/app.html | 3,5–85 | Basic plan and pit status | Strategy controls, alignment diagram, service jobs and release | Guide the stop | Pit-UI | Shows pending and completed work |
| App/app.js | 12,605–698 | Basic pit data mapping | Plan estimates, alignment, speed, hold and release states, cache revision | Connect HUD to director | Pit-UI | Shows corrections and task timing |
| App/session.css | 1005–1129, line ending normalization elsewhere | Prior pit styles | Compact and reduced-motion styles, job and tyre indicators | Fit in race view | Pit-UI | Responsive panels |
| Art/board.dae, stop.dae, release.dae | Entire new files | None | Number, STOP and GO boards | Mark stall and release | Pit-UI | World props |
| Art/marshal.dae, kneel.dae, operator.dae, slick.dae, fuel.dae, ssc_pit.materials.json | Entire new files | None | Original models and material definitions | Show service | Pit-UI | Local non-colliding artwork |
| Presentation/models.js, hook.js, install.js, prepare.js, artcheck.js, audit.js, check.js, report.lua, run.js, scene.lua, director.lua, lock.lua, envelopes.lua, hud.js and associated logs | Entire new files | None | Generation, integration and offline fixtures | Exercise controller, rendering, models and UI | Pit-UI | Evidence above |
| Presentation/preview.js, preview.html, smoke.png, hud.png, hud-v2.png, narrow.png, crew.png, edge-test/ | New scratch outputs | None | Offline mockups and renderer profile | Inspect geometry and layout | Pit-UI | No live claims |
| Presentation/record.js, installed.sha256, OVERHAUL_STATE.md, OVERHAUL_REPORT.md | Writer, hashes, headings, L2, runs, evidence, handoff and history | AI test next | Human pit check first | User requested pit improvements | Pit-UI | Prior verdicts preserved |

### Pit textures and offline Phase 3 candidates

Backup C:/tmp/gt3-mission/backup-20261217-0430/ contains the 13 pre-existing files with original paths and matching hashes. Art = art/shapes/gt3/pitcrew/. New DDS files were created exclusively. R3 files are outside the mod.

| File | Line | Old | New | Why | Run | Effect |
|---|---|---|---|---|---|---|
| Art/board.dae, marshal.dae, stop.dae, kneel.dae, operator.dae, slick.dae, fuel.dae, release.dae | Images, effects, UV sources, triangle inputs and material bindings | Flat colours | Local images and projected UVs | Missing surface detail | Pit-UV | No geometry changes |
| Art/ssc_pit.materials.json | All stages | Constant colour | White tint and mapped base colour | Resolve PBR maps | Pit-UV | Colours carried by DDS |
| Art/ssc_pit_{carbon,cloth,gold,ice,led,mint,orange,red,rubber,silver,visor}.dds | Entire new files | None | Mipmapped material patterns | Surface detail | Pit-UV | Cloth, rubber, panels, metal and lights |
| lua/common/gt3/pitPresentation.lua | 205–224,246–249 | Unchecked loader | Protected binding and file diagnostic | Distinguish material errors from model creation | Pit-UV | Logs material_check once and keeps graphics fallback |
| lua/common/gt3/overhaulReport.lua | 3 | gt3-p3-20261217-02 | gt3-p3-20261217-03 | Separate retest | Pit-UV | Reject stale report |
| R3/live.log, texture.js, validate.js, setup.js, audit.js, check.js, report.lua, scene.lua, run.js, validation and pit logs | New scratch files | None | Log snapshot, asset generator and regression fixtures | Review and test | Pit-UV | Evidence above |
| R3/raceSoloBattle.lua, raceTraffic.lua | 320–344 and follow() | Short lateral horizon and separate sweep timers | Predict converging lanes and share release timer | A2 gap and mode reversals | AI-candidate | Offline only |
| R3/race.lua | stockHotlap and four call sites | Stock hotlap stream on owned route | Respect gt3TimingOwned | Avoid mixed checkpoint streams | AI-candidate | Offline only |
| R3/candidate.js, combined.js, compare.js, traffic.lua, more.lua, bounds.lua, corner.lua, timing.lua, before.log, current.log, candidate.log | New scratch files | None | Comparison harness | Test timing and traffic without mixing live changes | AI-candidate | Results above |
| R3/record.js, installed.sha256, OVERHAUL_STATE.md, OVERHAUL_REPORT.md | Writer, hashes, session, gates, runs, evidence, changes and handoff | Pit presentation pending | Separate human and AI starts, texture retest next | Preserve evidence | Pit-UV | No gate relaxed |

### Installed Phase 3 fixes

Backup C:/tmp/gt3-mission/backup-20261217-0439-phase3/ preserves the six pre-existing files with verified pre-edit hashes. R3 and R4 are scratch directories under C:/tmp/gt3-mission/tests/phase3/.

| File | Line | Old | New | Why | Run | Effect |
|---|---|---|---|---|---|---|
| lua/common/gt3/raceSoloBattle.lua | 320–326,336,344 | Short lateral sweep | Project convergence up to 2.5 s, check longitudinal overlap and pass occupancy into follow | Anticipate braking merges | AI-04 | Reserve space before overlap |
| lua/common/gt3/raceTraffic.lua | 15,29–33 | Independent closing and release checks | Share occupied state and require continuous clearance | Reduce repeated mode switches | AI-04 | Retain conflicting leader until clear |
| lua/ge/extensions/gameplay/race/race.lua | 7–11,347,486,652,1097 | Stock timer follows spectated car | Guard stock hotlap lifecycle with gt3TimingOwned | Avoid comparing unrelated checkpoints | AI-04 | Keep GT3 timing and other route hooks |
| lua/common/gt3/overhaulReport.lua | 3 | gt3-p3-20261217-03 | gt3-p3-20261217-04 | Identify combined build | AI-04 | Separate live reports |
| R4/audit.js, check.js, report.lua, lifecycle.js and logs | New scratch files | Prior build tests | Installed build, route and lifecycle fixtures | Check regressions | AI-04 | Offline evidence above |
| R4/record.js, installed.sha256, OVERHAUL_STATE.md, OVERHAUL_REPORT.md | New writer and hashes, status, gates, runs, evidence and handoff | Staged candidates | Combined install | User requested both fixes | AI-04 | Preserve previous evidence |

### Phase 3 pass planning

Pre-edit backups of all five existing files are under C:/tmp/gt3-mission/backup-20261217-1049-phase3/ with relative paths intact and matching hashes. R5 is the scratch directory above.

| File | Line | Old | New | Why | Run | Effect |
|---|---|---|---|---|---|---|
| lua/common/gt3/raceTraffic.lua | 49–88 | Progress and lost-target checks | Relative gain over 2.5 s, 10 m exit margin and 0.75 s grace | Avoid committing to unreachable cars | AI-05 | Preserve overlap and brief closing changes |
| lua/common/gt3/raceSoloBattle.lua | 86,898–904,984–1002,1014–1015,1115–1126,1656 | Long preview could trigger immediate attack and stale steering on abort | Road-relative pass window, retry control, measured lane hold and cleared rejection | Reduce unnecessary pull-outs | AI-05 | Keep collision and escape paths available |
| lua/common/gt3/overhaulReport.lua | 3 | gt3-p3-20261217-04 | gt3-p3-20261217-05 | Identify new races | AI-05 | Separate evidence |
| R5/live.log, review.log | New snapshot and counts | None | Archived review | Preserve log across restarts | AI-04 live | Run evidence above |
| R5/battle.js, commit.lua, check.js, audit.js, report.lua and regression logs | New scratch files | None | Installed controller and garage checks | Measure before and after | AI-05 | Offline only |
| R5/bc1.js, bc1/*.dds, bc1.log | New scratch files | None | Compressed copies and local decode checks | Engine rejected uncompressed art | AI-04 live | Staged only |
| R5/record.js, installed.sha256, OVERHAUL_STATE.md, OVERHAUL_REPORT.md | New writer and hashes, gates, history and handoff | Combined build awaiting review | Live review and pending AI-05 test | Track eligibility | AI-05 | Retain prior gate history |

### Phase 3 traffic after side-by-side driving

Backup C:/tmp/gt3-mission/backup-20261217-1246-p3/ contains all five pre-existing files with verified pre-edit hashes and relative paths intact.

| File | Line | Old | New | Why | Run | Effect |
|---|---|---|---|---|---|---|
| lua/common/gt3/raceSoloBattle.lua | 522–549,1833–1835,1851,1958–1971 | New pass possible during overlap, no current return gap test | Hold lane when abreast, check current space on return, open a slot behind moving traffic | Opening traffic gap violations | AI-06 | Existing pass and hazard checks retained |
| lua/common/gt3/raceSoloBattlePath.lua | 247,252,382,413 | Collision margin only | Use projected return gap on both path checks | Avoid cutting into traffic | AI-06 | Test approaching and trailing cars |
| lua/common/gt3/overhaulReport.lua | 3,234–242 | Build 05, minimum only | Build 06, fastestBelow7m per car and overall | Identify fast breaches even when slow gap is smallest | AI-06 | Original sample and violation counts unchanged |
| R6/live.log, review.js, review.log | New scratch files | None | Archived log and report cross-check | Preserve truncated evidence | AI-05 live | Field and focus audit |
| R6/battle.js, situations.lua, checks.lua, commit.lua, report.lua, check.js, audit.js and test logs | New scratch files | None | Regression and overlap fixtures | Compare pre/post | AI-06 | Offline only |
| R6/stage.js, pitDirector.lua, pitLane.lua, pit.js, director.lua, wave.lua, stint.lua, wave-before.log, wave-after.log, pit-check.log | New scratch files | None | Stagger normal AI stops by box over three laps, add fuel reserve and compare | Diagnose long apron hold and repeats | P2 candidate | Staged only, no live pit edits |
| R6/record.js, installed.sha256, OVERHAUL_STATE.md, OVERHAUL_REPORT.md | Writer, hashes, status, evidence, handoff | Build 05 pending | AI-05 review and AI-06 installed | Preserve gate history | AI-06 | Retest pending |

### Combined pit installation

Backup C:/tmp/gt3-mission/backup-20261217-1313-pit/ contains 16 verified pre-existing files with relative paths preserved.

| File | Line | Old | New | Why | Run | Effect |
|---|---|---|---|---|---|---|
| lua/common/gt3/pitDirector.lua | 186 | Grid slot | Physical box number | Keep wave assignment tied to the apron | Pit-07 | Same plan after grid reorder |
| lua/common/gt3/pitLane.lua | 54–60 | Two waves, 0.3-lap reserve | Three waves, 0.65-lap reserve with multiple laps left | Reduce holds and fuel repeats | Pit-07 | Retains urgent stops and checks |
| art/shapes/gt3/pitcrew/ssc_pit_{carbon,cloth,gold,ice,led,mint,orange,red,rubber,silver,visor}.dds | Entire binary files | Uncompressed BGRA | BC1/DXT1 mip chains | Build 05 DDS decoder errors | Pit-07 | Same material paths and mesh UVs |
| lua/common/gt3/overhaulReport.lua | 3 | gt3-p3-20261217-06 | gt3-p3-20261217-07 | Distinguish combined install | Pit-07 | Reject stale evidence |
| R7/dds.js, order.js, order.lua, pit.js, report.lua, check.js, audit.js and logs | New scratch files | None | Texture, schedule and regression checks | Validate installed files | Pit-07 | Offline only |
| R7/record.js, installed.sha256, OVERHAUL_STATE.md, OVERHAUL_REPORT.md | Writer, hashes, session, runs, evidence, changes and handoff | Both fixes staged | Installed together as requested | Track status | Pit-07 | Prior results retained |

### Race pace and grid tuning

Backups verified before editing under C:/tmp/gt3-mission/backup-20261217-1322-pace/. M is gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla. The build is installed in the unpacked race mod. R8/installed.sha256 identifies the resulting files.

| File | New lines | Old | New | Why | Run | Effect |
|---|---|---|---|---|---|---|
| lua/common/gt3/nativeSurface650.lua | 22–41, 91–95, 178–188 | Centreline kink | Hash-bound horizontal quintic from 24800 to 25020 m matching both end derivatives | Remove the spurious bend | Pace-08 | Steering, projection and force planning share a continuous line. Road edges and altitude unchanged |
| lua/common/gt3/raceSoloPlanner.lua | 4–5, 178–187 | Traffic revision and binary straight allowance | Pace revision and tapered clearance, vertical and curvature allowance | Reduce target steps | Pace-08 | Original risk limits and force solve remain |
| lua/common/gt3/raceSoloPlanner.lua | 282–323, 354–366, 880, 917–918, 999–1009 | Attack-only margin recovery, fixed exit reserve | Loaded stable bends, bounded approach braking and slip-dependent exit | Spend available grip | Pace-08 | Conditional on support, clear road and usable load |
| lua/common/gt3/raceSoloPlanner.lua | 1317–1348, 1361 | Fixed pressure release and small-demand pedal spike | Grip-sensitive trail release with bounded residual pressure | Reduce brake steps on turn-in | Pace-08 | Unchanged emergency, traffic, edge and recovery priority |
| M/script.lua | 16–25, 212–213, 829, 1773–1779, 2030–2056, 2064–2068, 2116 | Named configs, validation-only spawn wrapper | Resolve bundled livery, vary wing in memory, recover filename, request aero measurement | Physical setup differences | Pace-08 | No writes to car files or player setup |
| lua/vehicle/gt3/nativeAi.lua | 6092–6096, 6149–6163, 6273–6288 | Optional draft-only aero and sparse samples | Bounded measured aero on race approaches, trail and exit counters, GP samples every 25 m | Verify pace and adjust for lost downforce | Pace-08 | Preview cannot exceed the calibrated aero model |
| lua/common/gt3/overhaulReport.lua | 3, 154–159 | Build 07, no per-car wing | Build 08, requested and loaded wing | Detect clamping and stale runs | Pace-08 | Missing data stays absent |
| OVERHAUL_STATE.md and OVERHAUL_REPORT.md | Session, gates, runs, evidence, test, changes, next action | Pit-07 handoff | Pace-08 handoff and historical results | Track open gates | Pace-08 | No new live pass |
| R8 scratch folder | New files | None | Lua and Bun probes, edit scripts, logs and hashes | Compare before and after | Pace-08 | No test scenarios shipped |

### Phase 3 downhill braking

Backups verified under C:/tmp/gt3-mission/backup-20261217-1403-pace/ before editing. R9/installed.sha256 records the installed result.

| File | New lines | Old | New | Why | Run | Effect |
|---|---|---|---|---|---|---|
| lua/common/gt3/raceSoloPlanner.lua | 4, 75, 147–154, 161–162 | Revision 08, uniform compression credit | Revision 09, reset brake history and taper vertical support at 10765–10840 m | Avoid relying on transient compression in the recorded run-off | Pace-09 | Earlier downhill braking |
| lua/common/gt3/raceSoloPlanner.lua | 1076–1080, 1247–1270, 1400 | Preview could skip apex and reapply full power | Retain apex minimum, coast forecast after braking and yaw-sensitive power release | L3531–3534 alternating pedals | Pace-09 | Fewer synthetic throttle pulses, reports bendHold |
| lua/vehicle/gt3/nativeAi.lua | 6297–6312 | Sparse summaries, tactical offset | Distance bins with final input commands, yaw, line and body margins | Check actual approach | Pace-09 | Diagnostics only |
| lua/common/gt3/overhaulReport.lua | 3 | gt3-p3-20261217-08 | gt3-p3-20261217-09 | Separate new evidence | Pace-09 | Reject stale reports |
| R9 scratch | New files | None | Live log snapshot, review, planner and telemetry probes, stage scripts and regression logs | Verify before installation | Pace-08 live and Pace-09 | No test files shipped |
| OVERHAUL_STATE.md and OVERHAUL_REPORT.md | Session, gates, runs, evidence, changes, blockers and handoff | Awaiting build 08 | Partial race and installed 09 | Retain failures and distinguish offline results | Pace-09 | New run pending |

### Recovery-10 changes

Backups checked against originals under C:/tmp/gt3-mission/backup-20261217-1600-p3/. Installed hashes in R10/installed.sha256. All staged paths below are external scratch copies.

| File | Line | Old | New | Why | Run | Effect |
|---|---|---|---|---|---|---|
| gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/script.lua | 15, 524, 538, 3366–3371 | 650109, missing pit state | 650110 and validated visitor station in separated lane, obstructing DNF status | Pit yellow | Recovery-10 | Feed carries hazard context |
| Same script | 3054–3072, 3109–3123, 3166, 3179–3182 | Recovery grace and unreported parking, allowance 1.5 m | Store up to 256 hazard transitions with overflow count, notify peers after DNF, allowance 2 m and heading check | A L6030 and B L11288 | Recovery-10 | Preserve DNF location, parking and control transitions in the archive |
| lua/ge/extensions/gt3RaceControl.lua | 271–272, 309–311, 336–338, 371–373, 393, 403–405, 517, 600 | All stopped visitors eligible, every DNF exempt | Classify stops and active watch on both feeds, log flag transitions and forward recovery phases | False yellows and retained obstruction | Recovery-10 | Keep live warnings for track stops |
| lua/common/gt3/nativeRaceHealth.lua | 53–126, 141, 158, 229–261, 301 | No parked footprint test, reverse first | Project body and nearby ego, check approach traffic and merge path, yield or drive forward then retain pinned fallback | A L3164–5001 | Recovery-10 | Keep moving or obstructing cars visible, avoid unnecessary reverse |
| lua/vehicle/gt3/nativeAi.lua | 70, 5766–5769, 5786–5794, 5836 | 650109, all targets retained | 650110, session retirement registry and verified parked exclusion | A L6030–6039 | Recovery-10 | Drop a parked pass target only when clear |
| Same native AI | 5914–5937, 6351–6362 | Reverse command for any recovery | Forward-only escape, parking hold, phase reporting and low-speed probe | A L3164–5001 | Recovery-10 | Avoid Arcade reverse while yielding |
| lua/common/gt3/overhaulReport.lua | 3 | gt3-p3-20261217-09 | gt3-p3-20261217-10 | Identify evidence | Recovery-10 | Separate build tag |
| R10/visual/lua/common/gt3/pitPresentation.lua and visual/art/shapes/gt3/pitcrew/{fuel,marshal,operator,slick}.dae | 121–132, 175–230 and model geometry | Single tyre motion, rigid hose, repeated poses | Two wheel props, socket timing, nozzle lean, hose curve, pose caching, helmet, glove, tool and rim detail | User presentation request | Staged | Scene and mesh checks only |
| R10/polish/mod_info/MEVJ59AKQ/info.json | tag_line and message | One-lap copy | 24h layout, garage instructions, limitations and requirements | Phase 8 | Staged | No live metadata change |
| R10 scratch | New files | None | Evidence snapshots, staging scripts, regression fixtures, lateral probes and CSV exports | Evaluate and isolate changes | A, B and Recovery-10 | No test code in mod |
| OVERHAUL_STATE.md and OVERHAUL_REPORT.md | Session, runs, gates, evidence, changes, blockers and next run | Waiting for 09 | A and B evidence, installed 10, uninstalled candidates | Keep live and offline results distinct | Recovery-10 | Handoff updated |

### Crew-11 changes

Backups verified under C:/tmp/gt3-mission/backup-20261217-1619-crew/. R11/installed.sha256 lists the installed files. R11/candidate.sha256 covers the separate AI candidate.

| File | Line | Old | New | Why | Run | Effect |
|---|---|---|---|---|---|---|
| lua/common/gt3/pitPresentation.lua | 121–132, 175–186, 190–206, 213–230 | Repeated transforms, single tyre, rigid hose | Cached pose, gun timing, used and replacement tyres, refueller lean and hose curve | User requested staged crew | Crew-11 | Visuals only |
| art/shapes/gt3/pitcrew/fuel.dae | 4, 11–12, 19–22, 24–31, 39–40 | Earlier refueller mesh | Staged harness, helmet and glove geometry with mapped UVs | Crew detail | Crew-11 | Refuelling model |
| art/shapes/gt3/pitcrew/marshal.dae | 4, 11, 19, 21–22, 24–31, 39 | Earlier signal marshal | Staged helmet, harness and gloves | Crew detail | Crew-11 | Stop board attendant |
| art/shapes/gt3/pitcrew/operator.dae | 4, 10–12, 18–22, 24–31, 38–40 | Earlier gun operator | Detailed centre-lock socket, tool, gloves, helmet and harness | Wheel service | Crew-11 | Articulated upper body mesh |
| art/shapes/gt3/pitcrew/slick.dae | 15–16, 20, 22 | Earlier rim | Staged rim accent and fasteners | Wheel service | Crew-11 | Used and replacement props |
| lua/common/gt3/overhaulReport.lua | 3 | gt3-p3-20261217-10 | gt3-p3-20261217-11 | Distinguish visual installation | Crew-11 | Future archives carry new build tag |
| R11/candidate/lua/common/gt3/raceSoloBattle.lua | 1407–1409, 1441–1449, 1481–1482, 1566, 1614–1623 | Fixed reach | Conditional extra offset and return check on straights and corner candidates | Reproduced unreachable_offset | Wide pass candidate | Offline only |
| R11/candidate/lua/common/gt3/raceSoloBattlePath.lua | 4–6, 298–316, 333–339, 353, 372–378 | Uniform clearance checks | Reserve the return, check rear road width, reject uncertain junctions | Failed early narrowing experiment | Wide pass candidate | Offline only |
| R11 scratch | New files | None | Stage copy, mesh and scene checks, passing simulations, hashes and logs | Verify installed and candidate work separately | Crew-11 | No fixtures shipped |
| OVERHAUL_STATE.md and OVERHAUL_REPORT.md | Header, L2, runs, checks, change tables, blockers and next action | Waiting for 10 | Installed 11 and separate passing experiment | Record evidence and pending validation | Crew-11 | No live gate promoted |

### Combined-12 changes

Source stage: C:/tmp/gt3-mission/tests/combined12/stage. Installed hashes: combined12/installed.sha256. Rollback: C:/tmp/gt3-mission/backup-20261217-build11-full. No new feature code was written for this install; the table lists what the installed stage contains.

| File | Old | New | Why | Run | Effect |
|---|---|---|---|---|
| lua/common/gt3/raceSoloBattle.lua, raceSoloBattlePath.lua | R11 installed pass planner | R11 wide pass candidate: WIDE_OFFSET 4.25, M.roomToClear, rear corner margin on wide lanes, wideLane flag | User requested staged work installed | Combined-12 | AI may use the outer strip on a surveyed straight when 3.7 m is not enough. A3 unverified live |
| lua/common/gt3/gt3WeatherBridge.lua | None | Internal weather model with 3 sector wetness and drying line, fixed/single event/6-step cycle, optional Dynamic Weather MK 1.2.2 backend, day/night clock and lights when minutes > 0 | Phase 5 | Combined-12 | Grip, AI pace and lighting scale with wetness and hour. W1, W2 unmeasured |
| lua/common/gt3/raceWeekend.lua, weekendRules.lua, lua/vehicle/gt3/weekendCar.lua | None | Race options, single race, championship with points and drops, career tiers and unlocks, GT3 and Cup classes, adaptive AI, damage loss and repair, penalties, flags, replay chunks, CSV export | Phases 4, 6, 7 | Combined-12 | New Race weekend UI and per-car grip/power/pace modifiers. Car physics changes are reversible |
| lua/common/gt3/weekendTrials.lua | None | Settings-file test scenarios a3_straight, a3_entry, a3_overlap, a4_defence, a5_slow, a5_fast, a5_crest, a5_kerb, a5_wet, plus flags, weather, damage, engine, gearbox, penalties | Phase 3 scripts | Combined-12 | Only active when settings/gt3-overhaul-tests.json has enabled=true and driver is AI |
| gameplay/missions/.../001-Scintilla/script.lua | Build 11 | Weekend hooks, class and penalty sums, flag feed to racecraft, warm-up grid placement fix | Integrate weekend | Combined-12 | Mission reports classes, penalties and weekend state |
| lua/ge/extensions/gt3SessionFlow.lua | Build 11 | Weekend calls on begin, green, update, finish, stop and contact; weekend settings/reply/replay entry points; weather hooks; replay chunk reader | Integrate weekend | Combined-12 | Garage payload carries weekend data; replay and CSV served to UI |
| lua/ge/extensions/gt3RaceControl.lua | Build 11 | Weekend flag, class and penalty fields in the feed | Phase 6 | Combined-12 | HUD and timing show flags, penalties, class positions |
| lua/vehicle/gt3/nativeAi.lua | Build 11 | M.applyWeekend and use of M.gt3Weekend for condition, grip reserve, power, pace, lights and red flag; class pace limit | Phases 4-6 | Combined-12 | Car-side weekend modifiers. Logic only; no live run |
| lua/common/gt3/pitDirector.lua | Build 11 | Weekend weather passed to pit strategy | Phase 5 | Combined-12 | Strategy sees weather state |
| lua/common/gt3/overhaulReport.lua | gt3-p3-20261217-11 | gt3-20261217-12; service_box placement | Identify build | Combined-12 | New archives carry the combined tag |
| mod_info/MEVJ59AKQ/info.json | Build 11 description | Build 12 message: Race weekend, classes, weather, replay and CSV, requirements and credits | Phase 8 | Combined-12 | Version 3.1, credits and dependency links preserved |
| ui/modules/apps/GT3RaceEvents/app.html, app.js, session.css | Build 11 pit crew UI | Race weekend and Replay & data buttons, settings pages, season and career standings, replay player with charts and CSV export, class and penalty columns, seated-in-boxes garage status | Phases 7-9 | Combined-12 | Asset stamp 2026-12-17-weekend-12. Layout not viewed in game |
| ui/modules/apps/GT3Timing/app.js, GT3Tower/app.js | Build 11 | Class name prefix with class position | Phase 4 | Combined-12 | Timing and tower show class position |
| OVERHAUL_STATE.md and OVERHAUL_REPORT.md | Build 11 | Installed build 12, checks, features, limits, rollback | Record exact state | Combined-12 | No live gate promoted |

### Build 13 file changes

Line ranges use old start,count → new start,count. A missing count means one line. New geometry uses the source file line range.

| File | Lines | Old | New | Why | Effect | Run |
|---|---|---|---|---|---|---|
| mod_info/MEVJ59AKQ/info.json | 39 → 39 | Build 12 notes | Build 13 features | Describe the changes in the mod menu | JSON parsed | C13 offline |
| lua/common/gt3/overhaulReport.lua | 3 → 3 | Build 12 | Build 13 | Match archives to installed code | Tag checked | C13 offline |
| lua/common/gt3/pitPresentation.lua | 135,0 → 136,14 / 152 → 166,9 / 168 → 190,10 / 186,0 → 218,3 / 188,2 → 222,11 / 198 → 241 / 210,0 → 254,10 / 214,4 → 267,5 / 219,3 → 273,3 / 227 → 281,2 | Linked static poses | Pivoted heads and tools, jacks, hose, inspection and release | Synchronise the visible stages with service | Scene and failure isolation fixtures passed | C13 offline |
| art/shapes/gt3/pitcrew/airjack.dae | new 1–21 | No separate mesh | Smooth shaded, UV mapped airjack model | Show the tool, suit, signal or equipment as a separate physical shape | Geometry checks passed, live appearance pending | C13 offline |
| art/shapes/gt3/pitcrew/board.dae | 13,2 → 13,2 / 16,3 → 16,3 | Build 11 mesh | Smooth shaded, UV mapped board model | Show the tool, suit, signal or equipment as a separate physical shape | Geometry checks passed, live appearance pending | C13 offline |
| art/shapes/gt3/pitcrew/checklight.dae | new 1–17 | No separate mesh | Smooth shaded, UV mapped checklight model | Show the tool, suit, signal or equipment as a separate physical shape | Geometry checks passed, live appearance pending | C13 offline |
| art/shapes/gt3/pitcrew/fuel.dae | 4,2 → 4,2 / 7,2 → 7 / 10,0 → 10 / 12,2 → 12,2 / 15,2 → 15 / 18,0 → 18 / 20,3 → 20,3 / 24,8 → 24,8 / 33 → 33 / 35,2 → 35 / 38,0 → 38 / 40 → 40 | Build 11 mesh | Smooth shaded, UV mapped fuel model | Show the tool, suit, signal or equipment as a separate physical shape | Geometry checks passed, live appearance pending | C13 offline |
| art/shapes/gt3/pitcrew/gunner.dae | new 1–37 | No separate mesh | Smooth shaded, UV mapped gunner model | Show the tool, suit, signal or equipment as a separate physical shape | Geometry checks passed, live appearance pending | C13 offline |
| art/shapes/gt3/pitcrew/helmet.dae | new 1–33 | No separate mesh | Smooth shaded, UV mapped helmet model | Show the tool, suit, signal or equipment as a separate physical shape | Geometry checks passed, live appearance pending | C13 offline |
| art/shapes/gt3/pitcrew/kneel.dae | 4 → 4 / 8 → 8,2 / 12,3 → 13,4 / 17 → 19 / 19 → 21,2 / 24 → 27,2 | Build 11 mesh | Smooth shaded, UV mapped kneel model | Show the tool, suit, signal or equipment as a separate physical shape | Geometry checks passed, live appearance pending | C13 offline |
| art/shapes/gt3/pitcrew/marshal.dae | 4,2 → 4,2 / 7,2 → 7 / 11,3 → 10,3 / 15,2 → 14 / 19,4 → 17,4 / 24,8 → 22,7 / 33 → 30 / 35,2 → 32 / 39,2 → 35,2 | Build 11 mesh | Smooth shaded, UV mapped marshal model | Show the tool, suit, signal or equipment as a separate physical shape | Geometry checks passed, live appearance pending | C13 offline |
| art/shapes/gt3/pitcrew/operator.dae | 4 → 4 / 10,3 → 10,2 / 18,5 → 17,4 / 24,8 → 22,7 / 38,3 → 35,2 | Build 11 mesh | Smooth shaded, UV mapped operator model | Show the tool, suit, signal or equipment as a separate physical shape | Geometry checks passed, live appearance pending | C13 offline |
| art/shapes/gt3/pitcrew/release.dae | 11,2 → 11,2 / 14,3 → 14,3 | Build 11 mesh | Smooth shaded, UV mapped release model | Show the tool, suit, signal or equipment as a separate physical shape | Geometry checks passed, live appearance pending | C13 offline |
| art/shapes/gt3/pitcrew/slick.dae | 4 → 4 / 9 → 9,2 / 14,3 → 15,4 / 18 → 20 / 20,3 → 22,4 / 28 → 31,2 | Build 11 mesh | Smooth shaded, UV mapped slick model | Show the tool, suit, signal or equipment as a separate physical shape | Geometry checks passed, live appearance pending | C13 offline |
| art/shapes/gt3/pitcrew/standing.dae | new 1–29 | No separate mesh | Smooth shaded, UV mapped standing model | Show the tool, suit, signal or equipment as a separate physical shape | Geometry checks passed, live appearance pending | C13 offline |
| art/shapes/gt3/pitcrew/stop.dae | 11,2 → 11,2 / 14,3 → 14,3 | Build 11 mesh | Smooth shaded, UV mapped stop model | Show the tool, suit, signal or equipment as a separate physical shape | Geometry checks passed, live appearance pending | C13 offline |
| art/shapes/gt3/pitcrew/takeoff.dae | new 1–29 | No separate mesh | Smooth shaded, UV mapped takeoff model | Show the tool, suit, signal or equipment as a separate physical shape | Geometry checks passed, live appearance pending | C13 offline |
| ui/modules/apps/GT3Cluster/app.html | 2 → 2 | Unversioned shared theme | Theme version 13 | Refresh shared surfaces and focus styling | Link checked | C13 offline |
| ui/modules/apps/GT3CrewChief/app.html | 2 → 2 | Unversioned shared theme | Theme version 13 | Refresh shared surfaces and focus styling | Link checked | C13 offline |
| ui/modules/apps/GT3Draft/app.html | 2 → 2 | Unversioned shared theme | Theme version 13 | Refresh shared surfaces and focus styling | Link checked | C13 offline |
| ui/modules/apps/GT3Health/app.html | 2 → 2 | Unversioned shared theme | Theme version 13 | Refresh shared surfaces and focus styling | Link checked | C13 offline |
| ui/modules/apps/GT3Leaderboard/app.html | 2 → 2 | Unversioned shared theme | Theme version 13 | Refresh shared surfaces and focus styling | Link checked | C13 offline |
| ui/modules/apps/GT3Pilot/app.html | 2 → 2 | Unversioned shared theme | Theme version 13 | Refresh shared surfaces and focus styling | Link checked | C13 offline |
| ui/modules/apps/GT3RaceControl/app.html | 2 → 2 | Unversioned shared theme | Theme version 13 | Refresh shared surfaces and focus styling | Link checked | C13 offline |
| ui/modules/apps/GT3RaceEvents/app.html | 2,2 → 2,2 / 12 → 12 / 20,0 → 21,2 / 31 → 33 / 42 → 44 / 167 → 169 / 181 → 183 / 196 → 198 / 200,0 → 203 / 251 → 254 / 253 → 256 / 612,0 → 616 | Older navigation and service card | Weekend shortcut, small-screen fallback, replay link and individual indicators | Expose controls and reduce race clutter | Template and HUD fixtures passed | C13 offline |
| ui/modules/apps/GT3RaceEvents/app.js | 12 → 12 / 70 → 70 / 743 → 743,2 / 757 → 758,2 / 765 → 767,12 | Common tyre flash | Staggered timers, meter and clearance feedback | Identify individual work stages | HUD checks passed | C13 offline |
| ui/modules/apps/GT3RaceEvents/session.css | 1175,0 → 1176,96 | Two-tab layout and common flash | Three tabs, contrast, compact styles, wheel and job states | Fit controls and prioritise driving cues | Offline layout preview | C13 offline |
| ui/modules/apps/GT3Relative/app.html | 2 → 2 | Unversioned shared theme | Theme version 13 | Refresh shared surfaces and focus styling | Link checked | C13 offline |
| ui/modules/apps/GT3Shared/gt3-theme.css | 2 → 2 / 16,2 → 16,2 / 24 → 24 / 28 → 28 / 30 → 30 / 34,2 → 34,2 / 42,0 → 43,28 | Previous shared palette | HUD surfaces, focus rings, type and reduced motion | Improve legibility across apps | Styles linked | C13 offline |
| ui/modules/apps/GT3Ticker/app.html | 2 → 2 | Unversioned shared theme | Theme version 13 | Refresh shared surfaces and focus styling | Link checked | C13 offline |
| ui/modules/apps/GT3Timing/app.html | 2 → 2 | Unversioned shared theme | Theme version 13 | Refresh shared surfaces and focus styling | Link checked | C13 offline |
| ui/modules/apps/GT3Tower/app.html | 2 → 2 | Unversioned shared theme | Theme version 13 | Refresh shared surfaces and focus styling | Link checked | C13 offline |
| ui/modules/apps/GT3TrackMap/app.html | 2 → 2 | Unversioned shared theme | Theme version 13 | Refresh shared surfaces and focus styling | Link checked | C13 offline |
| OVERHAUL_STATE.md and OVERHAUL_REPORT.md | Active sections above Historical evidence | Build 12 pending | C12 archives and C13 checks | Preserve run provenance | Live review pending | C13 offline |

### Build 14 file changes

Old start,count → installed start,count. A missing count means one line.

| File | Lines | Old | New | Why | Effect | Run |
|---|---|---|---|---|---|---|
| ui/modules/apps/GT3RaceEvents/app.html | 3 → 3, 7,2 → 7,2, 64 → 64,18, 70,0 → 88, 82 → 100, 84,2 → 102,2, 103 → 121, 110 → 128, 118 → 136, 149,2 → 167,2, 152,2 → 170,2, 199,0 → 218,29, 207 → 254, 212,15 → 258,0, 253 → 285,2, 273 → 306, 387,3 → 420,3, 396 → 429, 399 → 432 | Native dropdowns and single stop | Inline selectors, route and elevation, per-lap service | Make race and setup options reachable | Select individual visits before the finish | C14 |
| ui/modules/apps/GT3RaceEvents/app.js | 12 → 12, 599 → 599, 719,0 → 720,75, 723,0 → 799, 1035 → 1111, 1055,0 → 1132,4, 1071 → 1151, 1075 → 1155, 1078 → 1158, 1090 → 1170, 1891,0 → 1972,4, 1902 → 1986 | Child-scope preset values and one draft | Parent-scope preset editing and independent stop drafts | Avoid lost selections | Save, remove and edit bookings with fuel forecast | C14 |
| ui/modules/apps/GT3RaceEvents/session.css | 1271,0 → 1272,113 | Narrow overlay | Scrollable controls, overview and pit editor | Keep strategy accessible | Compact layout for smaller windows | C14 |
| lua/common/gt3/pitDirector.lua | 3,0 → 4, 58 → 59,10, 62,0 → 73,9, 68,0 → 88, 73,0 → 94, 185 → 206,10, 217,0 → 248, 351,0 → 383, 407 → 439,4 | Single call or auto | Use scheduled visits for the player car at pit approach | Link service to lap | Own AI follows the schedule. Opponents retain automatic strategy | C14 |
| lua/common/gt3/pitSchedule.lua | New 1–63 | Absent | Validate, sort, save and activate stops | Reject stale, duplicate and final laps | Guard service and support future changes | C14 |
| lua/ge/extensions/gt3SessionFlow.lua | 3,0 → 4, 270,0 → 272, 297,0 → 300, 563 → 566, 871,0 → 875,2, 2219,0 → 2225, 2403,0 → 2410,5 | Single request | Garage intent list, broadcast and session command | Persist across garage visits | Live edits stay in this race | C14 |
| lua/common/gt3/nativeSurface650.lua | 162,0 → 163,20, 188,0 → 209 | Centre path at the fast GP right | Cubic lateral spline from 3040 to 3520 m gated by the verified route hash | Use more road with smooth joins | Dry planner minimum ceiling 205.13 to 275.37 km/h | C14 |
| lua/common/gt3/overhaulReport.lua | 3 → 3 | Build 13 tag | gt3-20261217-14 | Identify evidence | Separate prior reports | C14 |
| mod_info/MEVJ59AKQ/info.json | 39 → 39 | Development build 13 | Garage and pit instructions for build 14 | Explain new controls | Visible in mod description | C14 |

### Build 15 file changes

Line ranges are mod file lines. New file uses 1–310. Backup is C:/tmp/gt3-mission/backup-20261217-232852-warmup/.

| File | Lines | Old | New | Why | Effect | Run |
|---|---|---|---|---|---|---|
| ui/modules/apps/GT3RaceEvents/app.html | 3, 5 | CSS stamp 2026-12-17-weekend-12; pit HUD hidden when session.green | Stamp 2026-12-18-garage-15; HUD shown during green when pit view is open | Pit HUD did not show during the race | HUD stays visible while pitting | C15 offline |
| ui/modules/apps/GT3RaceEvents/app.js | 12 | Stamp 2026-12-17-weekend-12 | Stamp 2026-12-18-garage-15 | Refresh cached UI assets | New HTML/JS loads | C15 offline |
| lua/common/gt3/pitLane.lua | 8–27, 103–137 | 30 m diagonal box slide; 7.5 m/s near box; stop margin 0.35; apron hold | 9 m blend, 5 m flat box line; gain 7.5; 6.0 m/s near box; stop margin 1.5; look-ahead at flat section | Cars cut diagonally across the apron and stopped misaligned | Lane-centred entry/exit and aligned stop in box | C15 offline lane check |
| lua/common/gt3/warmupDirector.lua | New 1–310 | No warm-up controller | Per-car BOX_WAIT, LANE_OUT, TRACK, APPROACH, LANE_IN state machine with release gaps, stuck recovery, pause and repeat | AI warm-up during garage | AI cars leave, lap, return and can go out again | C15 stub test |
| lua/ge/extensions/gt3SessionFlow.lua | warm-up hooks, requestStart, update, finish/stop | No warm-up lifecycle or damage reset | Start/update/pause warm-up; teleport AI to boxes on wait; no extra grid reset in stage | Warm-up control without duplicate rolling-start reset | AI warm-up pauses at start; safeTeleport alone resets cars at grid | C15 offline |
| lua/vehicle/extensions/gt3PitService.lua | 3, 102–125, 148 | Fuel only during stop; no baseline | Per-run raceFuel baseline; prepareRace repairs remaining damage, resets fuel and tyres; resetTyres/setFuel helpers | Restore fuel, fresh tyres and clean damage at race start | Race start repairs damage only if safeTeleport left any, then resets fuel and tyres | C15 offline |
| gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/script.lua | 1591–1598 | No race-start service reset | Queue prepareRace for each formation car with player setup fuel and compound | Reset all cars at race start | AI and player fuel/tyres reset | C15 offline |
| lua/common/gt3/overhaulReport.lua | 3 | gt3-20261217-14 | gt3-20261218-15 | Identify build | Archives carry new tag | C15 offline |
| OVERHAUL_STATE.md and OVERHAUL_REPORT.md | Active sections | Build 14 pending | Build 15 changes, checks and pending live items | Record exact state | Handoff updated | C15 offline |

### Build 16 file changes

Old start,count → installed start,count. A missing count means one line. Model changes cover the whole geometry.

| File | Lines | Old | New | Why | Effect | Run |
|---|---|---|---|---|---|---|
| art/shapes/gt3/pitcrew/sleeve16.dae | new 1–25 | Absent | Upper arm and elbow pad | Move independently | Shoulder follows suit | C16 |
| art/shapes/gt3/pitcrew/glove16.dae | new 1–33 | Absent | Forearm, cuff and glove | Articulate wrist | Follows tool and tyre grip | C16 |
| art/shapes/gt3/pitcrew/collar16.dae | new 1–25 | Absent | Sliding sleeve | Show actual ram extension | Sleeve follows car height | C16 |
| art/shapes/gt3/pitcrew/operator.dae | 1–37 → 1–33 | Oval torso | Tailored suit, radio, seam panels | Improve silhouette | Separate shoulder anchors | C16 |
| art/shapes/gt3/pitcrew/kneel.dae | 1–29 → 1–29 | Static leg forms | Kneeling legs, boots and pads | Lower centre of effort | Grounded stance | C16 |
| art/shapes/gt3/pitcrew/standing.dae | 1–29 → 1–29 | Standing primitives | Boots, cuffs and coveralls | Support fuel and inspection poses | Foot contact | C16 |
| art/shapes/gt3/pitcrew/helmet.dae | 1–33 → 1–37 | Round shell | Profiled full-face shell and wraparound visor | Improve head detail | Separate radio and chin guard | C16 |
| art/shapes/gt3/pitcrew/gunner.dae | 1–37 → 1–33 | Arms fused to tool | Independent socket and impact wrench | Anchor to nut | Measured wheel alignment | C16 |
| art/shapes/gt3/pitcrew/fuel.dae | 1–41 → 1–45 | Old suit and hose | Fitted suit and coupling | Coordinate hose | Refuelling posture | C16 |
| art/shapes/gt3/pitcrew/marshal.dae | 1–37 → 1–33 | Old signal suit | Fitted suit and wand | Match crew kit | Inspection and release | C16 |
| art/shapes/gt3/pitcrew/airjack.dae | 1–21 → 1–25 | One static prop | Foot and piston | Separate ground and car motion | Extends with matching collar | C16 |
| lua/common/gt3/pitLane.lua | 8,5 → 8,3, 16,9 → 14,2, 99 → 90, 123,0 → 115,2, 128,0 → 122,11, 133 → 137,4, 135,0 → 143,3 | 4 m turn, 1.5 m early stop | Longer entry and exit curves, reduced approach speed and heading correction | Stop straight | 36 offline approaches, max yaw 1.65 degrees rounded up | C16 |
| lua/common/gt3/pitDirector.lua | 155,0 → 156,37, 161,0 → 199,7, 167,0 → 212, 172 → 217,20, 318 → 382,6, 403 → 472,7, 420 → 495,11, 458,4 → 543,2 | Root marker and service timer | Measured wheel centre, support commands and readback, tighter missed-stop handling | Match visible car to box | Records position, lift and return | C16 |
| lua/common/gt3/pitPresentation.lua | 18,0 → 19,66, 20,0 → 87, 75 → 142,13, 77 → 156, 80,2 → 159,2, 83 → 162, 85 → 164, 153,0 → 233,3, 184,0 → 267, 186 → 269, 190,4 → 273,11, 195 → 285,5, 198,2 → 292,16, 202 → 310, 204 → 312,9, 206,9 → 321,0, 216,16 → 323,19, 233,9 → 343,32, 243,7 → 376,12, 253,0 → 392,2, 340,0 → 481, 350,0 → 492 | Estimated corners and rigid tools | Wheel axes, two-link arms, jointed jacks and conditional mesh swap | Match car and work | Restores individual alpha on interruption | C16 |
| lua/vehicle/extensions/gt3PitService.lua | 23,0 → 24,2, 178,0 → 181 | Freeze and limiter | Pass support command only during service hold | Release on timeout | Clears support on stop | C16 |
| vehicles/scintilla/lua/controller/gt3PitLimiter.lua | 82,0 → 83,62, 83,0 → 146 | Speed controller only | Bounded cluster acceleration during locked service | Raise and lower vehicle | Cutout on motion, unfreeze and heartbeat loss | C16 |
| lua/vehicle/gt3/nativeAi.lua | 6460,0 → 6461,3 | Root-node steering | Use measured axle offset | Match stop reference | Shared box target | C16 |
| ui/modules/apps/GT3RaceEvents/app.js | 12 → 12, 838 → 838,5, 852 → 856, 869,2 → 873,2 | Duration only | Lift height in mm and revised alignment cues | Report physical movement | Check warning on failed raise | C16 |
| ui/modules/apps/GT3RaceEvents/app.html | 3 → 3 | Garage 15 cache key | Service 16 cache key | Load updated JS and CSS | Versioned HUD | C16 |
| lua/common/gt3/overhaulReport.lua | 3 → 3 | Build 15 | gt3-20261218-16 | Identify evidence | Fresh report tag | C16 |
| mod_info/MEVJ59AKQ/info.json | 39 → 39 | Development 14 | Development 16 | Describe service | Updated mod listing | C16 |
| OVERHAUL_STATE.md and OVERHAUL_REPORT.md | Active sections | C15 pending | C15 evidence and C16 installation | Record changes | Live checks pending | C16 |

### Build 17 and 18 file changes

| File | Lines | Old | New | Why | Effect | Run |
|---|---|---|---|---|---|---|
| lua/common/gt3/pitPresentation.lua | 16-121, 346-432 | Corner-only mesh names, per-corner swap, old prop motion | Shared axle mesh set exchange, name and tag lookup, wheelMapping report, revised tyre and hand motion | Hide mounted wheels also when a mesh is shared | corners.log, pose.log | C17 |
| lua/common/gt3/pitLane.lua | 139 | 3.4*(d-.15), (d-.04)*1.25 | 3.4*(d-.05), (d+.06)*1.25 | Shorten the 23 cm early stop | parking.log max yaw 1.48 degrees | C17 |
| lua/common/gt3/overhaulReport.lua | 3 | Build 16 | Build 18 | Identify installed evidence | Fresh report tag | C18 |
| lua/common/gt3/raceSoloPlanner.lua | 1125-1131 | observedLeadSpeed only in attack profile | observedLeadSpeed in every profile | Measure remaining straight before following starts | holdback.log, control.log | C18 |
| OVERHAUL_STATE.md and OVERHAUL_REPORT.md | Active sections | Build 16 waiting notes | Build 17/18 notes and checks | Record exact state | Handoff updated | C18 |

### Build 19 file changes

| File | Lines | Old | New | Why | Effect | Run |
|---|---|---|---|---|---|---|
| lua/common/gt3/nativeSurface650.lua | 8-15, 268-310 | Uncached endpoint samples and repeated projection of the same position | Endpoint sample cache and same-position memo, cleared with the sample cache | Cut repeated spline work in one planner step | bench.log -13.2% mean, equal checksums; test.js, control.log | C19 |
| lua/common/gt3/overhaulReport.lua | 3 | Build 18 | Build 19 | Identify installed evidence | Fresh report tag | C19 |
| OVERHAUL_STATE.md and OVERHAUL_REPORT.md | Active sections | Build 18 waiting notes | Build 19 profile, bench and checks | Record exact state | Handoff updated | C19 |

## Open blockers

Build 19 requires in-game verification. Gate evidence remains historical. Human P1, full-field performance, actual jack height, wheel visibility including shared axle meshes, the new stop offset and earlier AI pass checks are open. Keep prior attempt limits. Weather is deferred.

## Next action

Match buildTag gt3-20261218-19 and runId after the first fresh stop. Check pit.cars[].visits[] fields parking, jackPeakM, hubPeakM, jackOK, jackDownM, wheelVisual, wheelMapping, confirmed and releaseSec against GT3-Pit box_pose, jack_raised or jack_unverified, jack_down and service_readback. Watch mounted wheels hide during service and review any GT3-Pit or Lua errors. For AI racing, compare GT3-Racecraft attack decisions on long and short straights.
